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
    /// Cuántos hay (lo de TMDB en la primera página de las búsquedas de siempre); nil hasta que llega. Si ya se sabía (el
    /// cajón lo contó), se da al crear el cursor y no se vuelve a pedir. Con «Mejor calificadas» llega aparte, después de las
    /// filas: avisa con `onCount` (los pósters no lo esperan; revisión 5 del 14 dic 2026).
    public private(set) var count: FilterCount? {
        get { lock.withLock { _count } }
        set { lock.withLock { _count = newValue } }
    }
    private var _count: FilterCount?
    private let lock = NSLock()
    /// El número que se está contando aparte (uno a la vez).
    private var countTask: Task<FilterCount?, Never>?
    /// El total de cada búsqueda que ya contestó: si otra falla, al reintentar solo se pide la que falta.
    private var countParts: [Int: Int] = [:]
    /// Avisa cuando llega el número que se contaba aparte (desde otra tarea; se guarda con el mismo candado).
    public var onCount: (@Sendable (FilterCount) -> Void)? {
        get { lock.withLock { _onCount } }
        set { lock.withLock { _onCount = newValue } }
    }
    private var _onCount: (@Sendable (FilterCount) -> Void)?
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

    public convenience init(_ filter: AdvancedFilter, tmdb: Tmdb, count: FilterCount? = nil) {
        self.init(filter, tmdb: tmdb, count: count, gate: RequestGate(Self.maxConcurrent))
    }

    /// `gate`: un tope compartido con otros cursores (las cuentas de la salida con cero van juntas bajo uno solo).
    package init(_ filter: AdvancedFilter, tmdb: Tmdb, count: FilterCount? = nil, gate: RequestGate) {
        self.filter = filter; self.tmdb = tmdb; self._count = count; self.gate = gate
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
    /// lo pedido (no se pide de más); con `fill`, sigue pidiendo hasta juntar `size`. Si una vuelta falla después de juntar
    /// algo, se entrega lo juntado (lo que falta, en la próxima).
    public func next(_ size: Int = FilterCursor.pageSize, fill: Bool = false) async throws -> [FilterRow] {
        // «Mejor calificadas»: el número va aparte (sin el piso de las filas), en su propia tarea: las filas no lo esperan.
        // La que falló se vuelve a pedir en la próxima (también si esta sale con error).
        defer { for i in lanes.indices { lanes[i].failed = false } }
        let needsCount = count == nil && filter.ratedRows
        // Las filas van primero (los pósters no esperan al número): el tope sabe cuántas vienen y el número entra después.
        if needsCount {
            await gate.expect(lanes.indices.filter { lanes[$0].rows.isEmpty && !lanes[$0].done }.count)
            startCount()
        }
        var out: [FilterRow] = [], rounds = 0
        do {
            while out.count < size {
                let empty = lanes.indices.filter { lanes[$0].rows.isEmpty && !lanes[$0].done && !lanes[$0].failed }
                if !empty.isEmpty {
                    if !out.isEmpty, !fill { break }
                    rounds += 1
                    if rounds > Self.maxRounds { break }
                    do { try await fetch(empty) } catch { if out.isEmpty { throw error }; break }
                }
                guard let row = pick() else { break }
                if seen.insert(row.key).inserted {
                    out.append(row)
                    if row.row.kind == "movie" { delivered.movies += 1 } else { delivered.series += 1 }
                }
            }
        } catch {
            await gate.settle()
            throw error
        }
        await gate.settle()
        return out
    }

    /// Solo el número (el cajón cerrado: no hace falta la página). Si una búsqueda no contesta, no hay número (no se guarda
    /// uno a medias).
    public func countOnly() async throws -> FilterCount {
        if let count { return count }
        guard let c = await startCount().value else { throw TmdbError.network("sin número") }
        return c
    }

    /// Ya no se usa este cursor: lo que se contaba aparte se suelta (no avisa ni sigue pidiendo).
    /// También si aún no empezaba: `cancelled` hace que ya no arranque (cancelar justo tras crear la tarea que lo usa corría
    /// antes de que existiera `countTask`, y luego se contaba entero sin que nadie lo esperara; revisión 5).
    public func cancel() { lock.withLock { cancelled = true; countTask?.cancel(); _onCount = nil } }
    private var cancelled = false
    var isCancelled: Bool { lock.withLock { cancelled } }

    /// El número, cuando termine de contarse (si se está contando); si no, el que hay.
    public func settledCount() async -> FilterCount? {
        let running = lock.withLock { countTask }
        if let running { _ = await running.value }
        return count
    }

    /// Empieza a contar aparte (o da la cuenta que ya va en camino). Al llegar, pone `count` y avisa.
    @discardableResult
    private func startCount() -> Task<FilterCount?, Never> {
        lock.withLock {
            if let countTask { return countTask }
            if cancelled { return Task { nil } }   // ya soltado: no se pide nada
            let task = Task { [self] () -> FilterCount? in
                let c = await firstCount()
                let fresh: Bool = lock.withLock {
                    countTask = nil
                    guard let c, _count == nil else { return false }
                    _count = c; return true
                }
                if fresh, let c, !Task.isCancelled { onCount?(c) }
                return c
            }
            countTask = task
            return task
        }
    }

    /// El número: de las búsquedas de siempre, sin el piso de «Mejor calificadas» (ordenar no lo cambia). nil si alguna no
    /// contestó: un número a medias quedaba guardado (revisión 3 del 14 dic 2026).
    private func firstCount() async -> FilterCount? {
        let filter = filter, asks = filter.asks
        let missing = asks.indices.filter { countParts[$0] == nil }
        let found = await requests(missing.map { i in (asks[i], filter.params(asks[i]) + [("page", "1")]) }, rows: false)
        for (j, i) in missing.enumerated() { if case .success(let v)? = found[j] { countParts[i] = v.total } }
        var c = FilterCount()
        for (i, ask) in asks.enumerated() {
            guard let total = countParts[i] else { return nil }
            if ask.kind == "movie" { c.movies += total } else { c.series += total }
        }
        return c
    }
    /// Lo que dijo la primera página de cada búsqueda (el número cuando las filas usan los mismos parámetros).
    private var totals = FilterCount()
    /// Un solo tope para todo lo de este cursor: el número y las filas juntos no pasan de `maxConcurrent`.
    private let gate: RequestGate

    private typealias Answer = Result<(rows: [FilterRow], total: Int, pages: Int), Error>
    /// Esas consultas, siempre con `maxConcurrent` en vuelo como mucho (en cuanto una contesta, sale la que sigue) y con
    /// reintento en 429. Cada una con su respuesta: una que falla no tira a las demás.
    private func requests(_ wanted: [(ask: FilterAsk, params: [(String, String)])], rows: Bool = true) async -> [Int: Answer] {
        let tmdb = tmdb, gate = gate
        return await withTaskGroup(of: (Int, Answer).self) { group in
            for (i, w) in wanted.enumerated() {
                group.addTask {
                    await gate.enter(rows: rows)
                    // Cancelado mientras esperaba lugar (otro filtro, la salida soltada): ya no se pide.
                    if Task.isCancelled { await gate.leave(); return (i, .failure(CancellationError())) }
                    let r = await Self.ask(tmdb, w.ask, w.params)
                    await gate.leave()
                    return (i, r)
                }
            }
            var out: [Int: Answer] = [:]
            for await (i, r) in group { out[i] = r }
            return out
        }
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
                // Cancelado mientras esperaba: no se vuelve a pedir.
                guard await Task.nap(nanoseconds: retryDelay * UInt64(attempt)) else { return .failure(CancellationError()) }
            } catch { return .failure(error) }
        }
    }

    /// La página siguiente de esas búsquedas (con tope a la vez). La que falla queda marcada y se salta en esta vuelta.
    private func fetch(_ which: [Int]) async throws {
        let filter = filter
        let wanted = which.map { (ask: lanes[$0].ask, params: filter.params(lanes[$0].ask, rated: filter.ratedRows) + [("page", String(lanes[$0].next))]) }
        let results = await requests(wanted)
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
        // El número, cuando todas contestaron su primera página (si una falló, se espera a que conteste: antes quedaba un
        // número a medias).
        if count == nil, !filter.ratedRows, lanes.allSatisfy({ $0.next > 1 }) { count = totals }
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
        return FilterResultsPage(rows: rows, count: await cursor.settledCount() ?? FilterCount())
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

/// Un tope de peticiones a la vez: entra una en cuanto sale otra (ventana deslizante, no tandas). Las filas tienen prioridad
/// sobre el número: los pósters no esperan a que se cuente (revisión 4 del 14 dic 2026). Varios cursores pueden compartir uno
/// (las cuentas de la salida con cero: entre todas, `maxConcurrent`).
package actor RequestGate {
    private let limit: Int
    private var inside = 0
    /// Filas que ya se sabe que vienen (aún no llegan al tope): el número espera a que entren.
    private var expected = 0
    private var rowsWaiting: [CheckedContinuation<Void, Never>] = []
    private var countWaiting: [CheckedContinuation<Void, Never>] = []
    package init() { self.limit = FilterCursor.maxConcurrent }
    init(_ limit: Int) { self.limit = limit }

    func expect(_ n: Int) { expected += n }
    /// Ya no vienen más filas de las esperadas.
    func settle() { expected = 0; wakeCount() }

    func enter(rows: Bool) async {
        if rows {
            if expected > 0 { expected -= 1 }
            if inside < limit { inside += 1; wakeCount(); return }
            await withCheckedContinuation { rowsWaiting.append($0) }
            return
        }
        if inside < limit, expected == 0, rowsWaiting.isEmpty { inside += 1; return }
        await withCheckedContinuation { countWaiting.append($0) }
    }

    func leave() {
        if !rowsWaiting.isEmpty { rowsWaiting.removeFirst().resume(); return }   // primero las filas
        if expected == 0, !countWaiting.isEmpty { countWaiting.removeFirst().resume(); return }
        inside -= 1
    }

    /// Lugares libres y ninguna fila por venir: entra el número.
    private func wakeCount() {
        while expected == 0, rowsWaiting.isEmpty, inside < limit, !countWaiting.isEmpty { inside += 1; countWaiting.removeFirst().resume() }
    }
}
