import Foundation

/// Una página de resultados del filtro avanzado: las filas en el orden del filtro y cuántos hay.
public struct FilterResultsPage: Sendable, Equatable {
    public var rows: [FilterRow]
    public var count: FilterCount
    public init(rows: [FilterRow], count: FilterCount) { self.rows = rows; self.count = count }
}

/// Las páginas del filtro avanzado, una tras otra, en su orden (revisión del 14 dic 2026). El filtro se arma con varias
/// búsquedas de /discover (por tipo, por país, por lo reciente, por década); cada una ya viene en el orden del filtro, y la
/// unión toma siempre la mejor de sus cabezas. Lo que sobra de cada búsqueda se guarda, y la página siguiente de una búsqueda
/// se pide solo cuando su cabeza es la que sigue: antes cada página juntaba la página N de todas, y el orden se rompía entre
/// páginas. «Repartido» (cada década) y «Taquilleras» (películas y series) llevan una cuota cada una: se turnan.
/// No es para usarse desde dos tareas a la vez.
public final class FilterCursor: @unchecked Sendable {
    public let filter: AdvancedFilter
    private let tmdb: Tmdb
    private struct Lane { var ask: FilterAsk; var group: Int; var rows: [FilterRow] = []; var next = 1; var done = false }
    private var lanes: [Lane]
    private let groups: Int
    private var turn = 0
    private var seen = Set<String>()
    /// Cuántos hay (lo de TMDB en la primera página de las búsquedas de siempre); nil hasta la primera página.
    public private(set) var count: FilterCount?
    /// Las filas que ya se entregaron.
    public private(set) var delivered = 0
    public var exhausted: Bool { lanes.allSatisfy { $0.done && $0.rows.isEmpty } }
    /// TMDB no da más de 500 páginas por búsqueda.
    static let maxPages = 500, maxRounds = 5
    public static let pageSize = 20

    public init(_ filter: AdvancedFilter, tmdb: Tmdb) {
        self.filter = filter; self.tmdb = tmdb
        let asks = filter.asks
        let quota = filter.spread || (filter.fame == .blockbusters && filter.sort == .popular)
        let keys: [String] = asks.map { ask in
            if filter.spread { return "\(ask.from ?? 0)-\(ask.to ?? 0)" }   // por década (lo reciente y los países, dentro)
            return quota ? ask.kind : ""
        }
        let order = keys.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        lanes = zip(asks, keys).map { Lane(ask: $0, group: order.firstIndex(of: $1) ?? 0) }
        groups = max(order.count, 1)
    }

    /// Las siguientes `size` filas (la primera vez, también el número).
    public func next(_ size: Int = FilterCursor.pageSize) async throws -> [FilterRow] {
        if count == nil { count = try await firstCount() }
        var out: [FilterRow] = [], rounds = 0
        while out.count < size {
            let empty = lanes.indices.filter { lanes[$0].rows.isEmpty && !lanes[$0].done }
            if !empty.isEmpty {
                // A una búsqueda se le acabó lo pedido: lo que ya está en orden se entrega, y su página siguiente se pide en la
                // próxima vuelta (no se pide de más).
                if !out.isEmpty { break }
                rounds += 1
                if rounds > Self.maxRounds { break }   // páginas que solo traen repetidas: con tope
                try await fetch(empty)
            }
            guard let row = pick() else { break }
            if seen.insert(row.key).inserted { out.append(row) }
        }
        delivered += out.count
        return out
    }

    /// El número: con las filas por calificación, de las búsquedas de siempre (una consulta aparte de cada una, solo la
    /// primera página); si no, sale de la primera página de las filas.
    private func firstCount() async throws -> FilterCount {
        guard filter.ratedRows else {
            try await fetch(Array(lanes.indices))
            return totals
        }
        let asks = filter.asks, filter = filter, tmdb = tmdb
        let sums = try await withThrowingTaskGroup(of: (String, Int).self) { group in
            for ask in asks {
                group.addTask {
                    let data = try await tmdb.get("/discover/\(Tmdb.kinds[ask.kind] ?? "movie")", filter.params(ask) + [("page", "1")])
                    return (ask.kind, data["total_results"]?.intValue ?? 0)
                }
            }
            var c = FilterCount()
            for try await (kind, n) in group { if kind == "movie" { c.movies += n } else { c.series += n } }
            return c
        }
        return sums
    }
    private var totals = FilterCount()

    /// La página siguiente de esas búsquedas, a la vez.
    private func fetch(_ which: [Int]) async throws {
        let wanted = which.map { (i: $0, ask: lanes[$0].ask, page: lanes[$0].next) }
        let filter = filter, tmdb = tmdb
        let got = try await withThrowingTaskGroup(of: (Int, [FilterRow], Int, Int).self) { group in
            for w in wanted {
                group.addTask {
                    let data = try await tmdb.get("/discover/\(Tmdb.kinds[w.ask.kind] ?? "movie")", filter.params(w.ask, rated: filter.ratedRows) + [("page", String(w.page))])
                    let rows = (data["results"]?.array ?? []).compactMap { Tmdb.filterRow($0, kind: w.ask.kind) }
                    return (w.i, rows, data["total_results"]?.intValue ?? rows.count, data["total_pages"]?.intValue ?? 0)
                }
            }
            var out: [(Int, [FilterRow], Int, Int)] = []
            for try await r in group { out.append(r) }
            return out
        }
        for (i, rows, total, pages) in got {
            if lanes[i].next == 1 { if lanes[i].ask.kind == "movie" { totals.movies += total } else { totals.series += total } }
            lanes[i].rows += rows
            // La última página: la que TMDB dice (o, si no lo dice, una que no llega a 20).
            lanes[i].done = rows.isEmpty || (pages > 0 ? lanes[i].next >= min(pages, Self.maxPages) : rows.count < Self.pageSize)
            lanes[i].next += 1
        }
    }

    /// La que sigue: por turnos entre las cuotas, y dentro de cada una la mejor de las cabezas (en empate, la búsqueda de
    /// antes).
    private func pick() -> FilterRow? {
        for step in 0..<groups {
            let g = (turn + step) % groups
            let open = lanes.indices.filter { lanes[$0].group == g && !lanes[$0].rows.isEmpty }
            // Una búsqueda de esta cuota sin filas a la mano pero sin terminar: no se puede saber cuál sigue (ya se pidió
            // su página; si llegó vacía, quedó terminada).
            guard !open.isEmpty else { continue }
            let best = open.min { a, b in
                let x = lanes[a].rows[0], y = lanes[b].rows[0]
                return before(x, y) || (!before(y, x) && a < b)
            }!
            turn = (g + 1) % groups
            return lanes[best].rows.removeFirst()
        }
        return nil
    }

    /// El orden del filtro entre dos filas (el mismo con que TMDB ordena cada búsqueda). «Taquilleras»: TMDB no dice cuánto
    /// ganó cada una; dentro de su cuota van por popularidad.
    private func before(_ a: FilterRow, _ b: FilterRow) -> Bool {
        switch filter.sort {
        case .popular: return a.row.popularity > b.row.popularity
        case .rating, .letterboxd: return a.row.voteAverage > b.row.voteAverage
        case .votes: return a.votes > b.votes
        case .newest: return a.date > b.date
        case .oldest: return (a.date.isEmpty ? "9" : a.date) < (b.date.isEmpty ? "9" : b.date)
        }
    }
}

extension Tmdb {
    /// Las primeras `count` filas del filtro avanzado (los estantes de Explorar): solo esas piden su ficha después (antes
    /// «Repartido» traía la primera página de cada década, cientos de filas, y pedía la ficha de todas).
    public func discover(_ filter: AdvancedFilter, count: Int = FilterCursor.pageSize) async throws -> [TmdbRow] {
        try await FilterCursor(filter, tmdb: self).next(count).map(\.row)
    }

    /// La primera página del filtro, con cuántos hay.
    public func discoverPage(_ filter: AdvancedFilter) async throws -> FilterResultsPage {
        let cursor = FilterCursor(filter, tmdb: self)
        let rows = try await cursor.next()
        return FilterResultsPage(rows: rows, count: cursor.count ?? FilterCount())
    }

    /// Lo mismo, con el total (las pruebas).
    public func discoverCounting(_ filter: AdvancedFilter) async throws -> (rows: [TmdbRow], total: Int, count: FilterCount) {
        let found = try await discoverPage(filter)
        return (found.rows.map(\.row), found.count.total, found.count)
    }

    static func filterRow(_ r: JSON, kind: String) -> FilterRow? {
        guard let id = r["id"]?.intValue else { return nil }
        return FilterRow(row: TmdbRow(kind: kind, id: id, voteAverage: r["vote_average"]?.doubleValue ?? 0, popularity: r["popularity"]?.doubleValue ?? 0),
                         title: (r["title"]?.nonEmptyString ?? r["name"]?.nonEmptyString ?? "").trimmingCharacters(in: .whitespaces),
                         posterPath: r["poster_path"]?.string.flatMap { $0.hasPrefix("/") ? $0 : nil },
                         date: r["release_date"]?.string ?? r["first_air_date"]?.string ?? "", votes: r["vote_count"]?.intValue ?? 0)
    }
}
