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
    private struct Lane { var ask: FilterAsk; var group: Int; var rows: [FilterRow] = []; var next = 1; var done = false; var failed = false }
    private var lanes: [Lane]
    private let groups: Int
    private var turn = 0
    private var seen = Set<String>()
    /// Cuántos hay (lo de TMDB en la primera página de las búsquedas de siempre); nil hasta la primera página. Si ya se sabía
    /// (el cajón lo contó), se da al crear el cursor y no se vuelve a pedir.
    public private(set) var count: FilterCount?
    /// Las filas que ya se entregaron, por tipo (al acabarse todas, ese es el número de verdad).
    public private(set) var delivered = FilterCount()
    public var exhausted: Bool { lanes.allSatisfy { $0.done && $0.rows.isEmpty } }
    /// TMDB no da más de 500 páginas por búsqueda; páginas que solo traen repetidas, con tope por vuelta.
    static let maxPages = 500, maxRounds = 5
    public static let pageSize = 20
    /// Cuántas peticiones a TMDB a la vez, como mucho («Repartido» con países llegaba a 30 juntas y TMDB contestaba 429).
    static let maxConcurrent = 8
    /// Cuánto se espera antes de volver a pedir lo que TMDB rechazó por prisa (429), y cuántas veces.
    nonisolated(unsafe) static var retryDelay: UInt64 = 800_000_000   // las pruebas lo acortan
    static let retries = 2

    public init(_ filter: AdvancedFilter, tmdb: Tmdb, count: FilterCount? = nil) {
        self.filter = filter; self.tmdb = tmdb; self.count = count
        let asks = filter.asks
        // «Repartido»: una cuota por década (lo reciente y los países, dentro, por su orden). «Taquilleras»: TMDB no dice
        // cuánto ganó cada una, así que cada búsqueda lleva su cuota y se turnan (unirlas por popularidad mezclaba lo popular
        // de hoy con las taquilleras; revisión del 14 dic 2026).
        let blockbusters = filter.fame == .blockbusters && filter.sort == .popular
        let keys: [String] = asks.enumerated().map { i, ask in
            if filter.spread { return "\(ask.from ?? 0)-\(ask.to ?? 0)" }
            return blockbusters ? String(i) : ""
        }
        let order = keys.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        lanes = zip(asks, keys).map { Lane(ask: $0, group: order.firstIndex(of: $1) ?? 0) }
        groups = max(order.count, 1)
    }

    /// Las siguientes filas: hasta `size`. Sin `fill`, entrega lo que ya está en orden en cuanto a una búsqueda se le acaba
    /// lo pedido (no se pide de más); con `fill`, sigue pidiendo hasta juntar `size` (los estantes, que piden una vez).
    public func next(_ size: Int = FilterCursor.pageSize, fill: Bool = false) async throws -> [FilterRow] {
        var out: [FilterRow] = [], rounds = 0
        if count == nil {
            // El número y la primera página, a la vez.
            async let counted = firstCount()
            try await fetch(Array(lanes.indices))
            if let c = try await counted { count = c }
        }
        while out.count < size {
            let empty = lanes.indices.filter { lanes[$0].rows.isEmpty && !lanes[$0].done && !lanes[$0].failed }
            if !empty.isEmpty {
                if !out.isEmpty, !fill { break }
                rounds += 1
                if rounds > Self.maxRounds { break }
                try await fetch(empty)
            }
            guard let row = pick() else { break }
            if seen.insert(row.key).inserted {
                out.append(row)
                if row.row.kind == "movie" { delivered.movies += 1 } else { delivered.series += 1 }
            }
        }
        for i in lanes.indices { lanes[i].failed = false }   // la que falló se vuelve a pedir en la próxima
        return out
    }

    /// Solo el número (el cajón cerrado: no hace falta la página).
    public func countOnly() async throws -> FilterCount {
        if let count { return count }
        let c = try await firstCount(always: true) ?? FilterCount()
        count = c
        return c
    }

    /// El número: de las búsquedas de siempre, sin el piso de «Mejor calificadas» (ordenar no lo cambia). Si las filas usan
    /// esos mismos parámetros, sale de su primera página (`totals`) y no se pide aparte.
    private func firstCount(always: Bool = false) async throws -> FilterCount? {
        guard filter.ratedRows || always else { return nil }
        let asks = filter.asks, filter = filter
        return try await limited(asks.map { ask in (ask, filter.params(ask) + [("page", "1")]) }).reduce(into: FilterCount()) { c, r in
            if r.ask.kind == "movie" { c.movies += r.total } else { c.series += r.total }
        }
    }
    private var totals = FilterCount()

    /// Pide esas consultas con tope de `maxConcurrent` a la vez y reintento en 429. Una que falla no tira a las demás: sale
    /// con `error`. Si fallan todas, se avisa.
    private func limited(_ wanted: [(ask: FilterAsk, params: [(String, String)])]) async throws -> [(ask: FilterAsk, rows: [FilterRow], total: Int, pages: Int)] {
        let tmdb = tmdb
        var out = [(ask: FilterAsk, rows: [FilterRow], total: Int, pages: Int)?](repeating: nil, count: wanted.count)
        var lastError: Error?
        for chunk in stride(from: 0, to: wanted.count, by: Self.maxConcurrent) {
            let slice = Array(wanted.indices.dropFirst(chunk).prefix(Self.maxConcurrent))
            await withTaskGroup(of: (Int, Result<(rows: [FilterRow], total: Int, pages: Int), Error>).self) { group in
                for i in slice {
                    let w = wanted[i]
                    group.addTask { (i, await Self.ask(tmdb, w.ask, w.params)) }
                }
                for await (i, r) in group {
                    switch r {
                    case .success(let v): out[i] = (wanted[i].ask, v.rows, v.total, v.pages)
                    case .failure(let e): lastError = e
                    }
                }
            }
        }
        if out.allSatisfy({ $0 == nil }), let lastError { throw lastError }
        return out.compactMap { $0 }
    }

    /// Una consulta, con reintento si TMDB pide calma (429).
    static func ask(_ tmdb: Tmdb, _ ask: FilterAsk, _ params: [(String, String)]) async -> Result<(rows: [FilterRow], total: Int, pages: Int), Error> {
        var attempt = 0
        while true {
            do {
                let data = try await tmdb.get("/discover/\(Tmdb.kinds[ask.kind] ?? "movie")", params)
                let rows = (data["results"]?.array ?? []).compactMap { Tmdb.filterRow($0, kind: ask.kind) }
                return .success((rows, data["total_results"]?.intValue ?? rows.count, data["total_pages"]?.intValue ?? 0))
            } catch TmdbError.http(429) where attempt < retries {
                attempt += 1
                _ = await Task.nap(nanoseconds: retryDelay * UInt64(attempt))
            } catch { return .failure(error) }
        }
    }

    /// La página siguiente de esas búsquedas (con tope a la vez). La que falla queda marcada y se salta en esta vuelta.
    private func fetch(_ which: [Int]) async throws {
        let filter = filter
        let wanted = which.map { (ask: lanes[$0].ask, params: filter.params(lanes[$0].ask, rated: filter.ratedRows) + [("page", String(lanes[$0].next))]) }
        let tmdb = tmdb
        var results = [Int: Result<(rows: [FilterRow], total: Int, pages: Int), Error>]()
        for chunk in stride(from: 0, to: which.count, by: Self.maxConcurrent) {
            let slice = Array(which.indices.dropFirst(chunk).prefix(Self.maxConcurrent))
            await withTaskGroup(of: (Int, Result<(rows: [FilterRow], total: Int, pages: Int), Error>).self) { group in
                for j in slice { let w = wanted[j]; group.addTask { (j, await Self.ask(tmdb, w.ask, w.params)) } }
                for await (j, r) in group { results[j] = r }
            }
        }
        var lastError: Error?, anyOK = false
        for (j, i) in which.enumerated() {
            switch results[j] {
            case .success(let v)?:
                anyOK = true
                if lanes[i].next == 1, !filter.ratedRows { if lanes[i].ask.kind == "movie" { totals.movies += v.total } else { totals.series += v.total } }
                lanes[i].rows += v.rows
                // La última página: la que TMDB dice (o, si no lo dice, una que no llega a 20).
                lanes[i].done = v.rows.isEmpty || (v.pages > 0 ? lanes[i].next >= min(v.pages, Self.maxPages) : v.rows.count < Self.pageSize)
                lanes[i].next += 1
            case .failure(let e)?: lanes[i].failed = true; lastError = e
            case nil: lanes[i].failed = true
            }
        }
        if !anyOK, let lastError { throw lastError }
        if count == nil, !filter.ratedRows, which.count == lanes.count { count = totals }
    }

    /// La que sigue: por turnos entre las cuotas, y dentro de cada una la mejor de las cabezas (en empate, la búsqueda de
    /// antes). Una búsqueda que falló en esta vuelta no detiene a las demás.
    private func pick() -> FilterRow? {
        for step in 0..<groups {
            let g = (turn + step) % groups
            let inGroup = lanes.indices.filter { lanes[$0].group == g }
            // Una búsqueda de esta cuota sin filas a la mano pero sin terminar (ni fallida): no se sabe cuál sigue.
            if inGroup.contains(where: { lanes[$0].rows.isEmpty && !lanes[$0].done && !lanes[$0].failed }) { continue }
            let open = inGroup.filter { !lanes[$0].rows.isEmpty }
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

    /// El orden del filtro entre dos filas (el mismo con que TMDB ordena cada búsqueda).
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
        try await FilterCursor(filter, tmdb: self).next(count, fill: true).map(\.row)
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
