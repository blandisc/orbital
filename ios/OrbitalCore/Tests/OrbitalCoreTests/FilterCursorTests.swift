import XCTest
@testable import OrbitalCore

/// La unión de las búsquedas del filtro, página tras página (revisión del 14 dic 2026): el orden no se rompe entre páginas,
/// ordenar por calificación no pone arriba lo que calificaron treinta personas, y el número no cambia al ordenar.
final class FilterCursorTests: XCTestCase {
    /// Un TMDB de juguete: un catálogo por tipo, que /discover filtra por fechas, votos y país, ordena y pagina de a 20.
    final class FakeDiscover: HTTPClient, @unchecked Sendable {
        struct Title { var id: Int; var date: String; var popularity: Double; var rating: Double; var votes: Int; var country: String }
        let catalog: [String: [Title]]
        private let lock = NSLock()
        private var _calls: [String] = []
        var calls: [String] { lock.withLock { _calls } }
        /// «tipo|página» → cuántas veces más contesta 429; «tipo» → siempre ese error.
        private var _tooMany: [String: Int] = [:], _broken: [String: Int] = [:]
        var tooMany: [String: Int] { get { lock.withLock { _tooMany } } set { lock.withLock { _tooMany = newValue } } }
        var broken: [String: Int] { get { lock.withLock { _broken } } set { lock.withLock { _broken = newValue } } }
        /// Cuántas peticiones hubo a la vez, como mucho.
        private var inFlight = 0, _peak = 0
        var peak: Int { lock.withLock { _peak } }
        init(_ catalog: [String: [Title]]) { self.catalog = catalog }
        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            lock.withLock { _calls.append(request.url.absoluteString); inFlight += 1; _peak = max(_peak, inFlight) }
            try? await Task.sleep(nanoseconds: 3_000_000)
            lock.withLock { inFlight -= 1 }
            let c = URLComponents(url: request.url, resolvingAgainstBaseURL: false)!
            let q = Dictionary((c.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 })
            let kind = c.path.hasSuffix("/tv") ? "series" : "movie"
            if let status = broken[kind] { return HTTPResponse(status: status, data: Data()) }
            let refusal: Bool = lock.withLock {
                let k = "\(kind)|\(q["page"] ?? "1")"
                guard let left = _tooMany[k], left > 0 else { return false }
                _tooMany[k] = left - 1
                return true
            }
            if refusal { return HTTPResponse(status: 429, data: Data()) }
            let field = kind == "series" ? "first_air_date" : "primary_release_date"
            var rows = (catalog[kind] ?? []).filter { t in
                (q["\(field).gte"].map { t.date >= $0 } ?? true) && (q["\(field).lte"].map { t.date <= $0 } ?? true)
                    && (q["vote_count.gte"].flatMap(Int.init).map { t.votes >= $0 } ?? true)
                    && (q["vote_count.lte"].flatMap(Int.init).map { t.votes <= $0 } ?? true)
                    && (q["with_origin_country"].map { $0.split(separator: "|").map(String.init).contains(t.country) } ?? true)
            }
            switch q["sort_by"] ?? "" {
            case let s where s.hasPrefix("vote_average"): rows.sort { $0.rating > $1.rating }
            case let s where s.hasPrefix("vote_count") || s.hasPrefix("revenue"): rows.sort { $0.votes > $1.votes }   // taquilla ≈ votos
            case let s where s.hasSuffix(".desc") && s.contains("date"): rows.sort { $0.date > $1.date }
            case let s where s.hasSuffix(".asc") && s.contains("date"): rows.sort { $0.date < $1.date }
            default: rows.sort { $0.popularity > $1.popularity }
            }
            let page = Int(q["page"] ?? "1") ?? 1
            let slice = rows.dropFirst((page - 1) * 20).prefix(20)
            let body: JSON = ["total_results": .int(rows.count), "total_pages": .int(max(1, (rows.count + 19) / 20)),
                              "results": .array(slice.map { t in
                                  ["id": .int(t.id), "title": .string("T\(t.id)"), "popularity": .double(t.popularity), "vote_average": .double(t.rating),
                                   "vote_count": .int(t.votes), (kind == "series" ? "first_air_date" : "release_date"): .string(t.date)]
                              })]
            return HTTPResponse(status: 200, data: body.serialized())
        }
    }

    /// 120 películas y 80 series repartidas entre 1960 y 2026, con votos de 0 a 5 000.
    func catalog() -> FakeDiscover {
        func titles(_ n: Int, base: Int) -> [FakeDiscover.Title] {
            (0..<n).map { i in
                let year = 1960 + (i * 37 + base) % 67, month = 1 + (i * 5) % 12
                return .init(id: base + i, date: String(format: "%04d-%02d-15", year, month), popularity: Double((i * 53 + base) % 997) / 3,
                             rating: Double((i * 29 + base) % 50) / 5 + 0.1, votes: (i * 211 + base) % 5000, country: i % 7 == 0 ? "MX" : "US")
            }
        }
        return FakeDiscover(["movie": titles(120, base: 1000), "series": titles(80, base: 5000)])
    }

    func filter(_ sort: AdvancedFilter.Sort) -> AdvancedFilter {
        var f = AdvancedFilter(); f.currentYear = 2026; f.today = "2026-12-14"; f.sort = sort
        return f
    }

    func pages(_ f: AdvancedFilter, _ http: FakeDiscover, _ n: Int) async throws -> [FilterRow] {
        let cursor = FilterCursor(f, tmdb: Tmdb(http: http, key: "K"))
        var out: [FilterRow] = []
        while out.count < n * 20, !cursor.exhausted { out += try await cursor.next() }
        return out
    }

    /// Tres páginas seguidas, en el orden del filtro de punta a punta (antes la página 2 podía traer una más nueva que la
    /// última de la 1).
    func testElOrdenNoSeRompeEntrePaginas() async throws {
        let http = catalog()
        for sort in [AdvancedFilter.Sort.newest, .oldest, .popular, .votes] {
            let rows = try await pages(filter(sort), http, 3)
            XCTAssertGreaterThanOrEqual(rows.count, 60, "\(sort)")
            XCTAssertEqual(Set(rows.map(\.key)).count, rows.count, "sin repetidos (\(sort))")
            for (a, b) in zip(rows, rows.dropFirst()) {
                switch sort {
                case .newest: XCTAssertGreaterThanOrEqual(a.date, b.date, "más nuevas")
                case .oldest: XCTAssertLessThanOrEqual(a.date, b.date, "más viejas")
                case .popular: XCTAssertGreaterThanOrEqual(a.row.popularity, b.row.popularity, "populares")
                default: XCTAssertGreaterThanOrEqual(a.votes, b.votes, "más votadas")
                }
            }
        }
    }

    /// «Mejor calificadas»: arriba, solo lo que muchos calificaron; el número, el mismo que con cualquier otro orden.
    func testMejorCalificadasConMuchosVotosYElMismoNumero() async throws {
        let http = catalog()
        let rated = FilterCursor(filter(.rating), tmdb: Tmdb(http: http, key: "K"))
        let rows = try await rated.next()
        XCTAssertFalse(rows.isEmpty)
        for r in rows { XCTAssertGreaterThanOrEqual(r.votes, r.row.kind == "series" ? 200 : 300, "\(r.title) con \(r.votes) votos") }
        let popular = FilterCursor(filter(.popular), tmdb: Tmdb(http: http, key: "K"))
        _ = try await popular.next()
        XCTAssertEqual(rated.count, popular.count, "ordenar no cambia el número")
    }

    /// «Repartido»: una cuota por década, y cada década en su orden.
    func testRepartidoTurnaLasDecadas() async throws {
        var f = filter(.popular); f.spread = true; f.years = 1990...2019
        let rows = try await pages(f, catalog(), 1)
        let decades = rows.prefix(3).map { Int($0.date.prefix(3))! }
        XCTAssertEqual(Set(decades).count, 3, "las tres primeras, de tres décadas: \(decades)")
    }

    /// Cada página pide solo lo que hace falta: después de la primera, no todas las búsquedas otra vez.
    func testLaPaginaSiguienteNoPideTodo() async throws {
        let http = catalog()
        let cursor = FilterCursor(filter(.newest), tmdb: Tmdb(http: http, key: "K"))
        _ = try await cursor.next()
        let first = http.calls.count
        _ = try await cursor.next()
        XCTAssertLessThan(http.calls.count - first, first, "la segunda página pide menos que la primera")
    }

    // MARK: - Segunda revisión (14 dic 2026)

    override func setUp() { FilterCursor.retryDelay = 1_000_000 }
    override func tearDown() { FilterCursor.retryDelay = 800_000_000 }

    /// TMDB pide calma (429) a la mitad: se espera y se vuelve a pedir; la página sale completa y en orden.
    func testUnRechazoPorPrisaALaMitadSeReintenta() async throws {
        let http = catalog()
        http.tooMany = ["movie|2": 1]
        let rows = try await pages(filter(.newest), http, 3)
        XCTAssertGreaterThanOrEqual(rows.count, 60)
        for (a, b) in zip(rows, rows.dropFirst()) { XCTAssertGreaterThanOrEqual(a.date, b.date) }
        XCTAssertEqual(http.calls.filter { $0.contains("/movie?") && $0.contains("page=2") }.count, 2, "la página 2 se pidió otra vez")
    }

    /// Una búsqueda que falla no tira a las demás: las series salen aunque las películas no contesten.
    func testUnaBusquedaQueFallaNoTiraALasDemas() async throws {
        let http = catalog()
        http.broken = ["movie": 500]
        let cursor = FilterCursor(filter(.popular), tmdb: Tmdb(http: http, key: "K"))
        let rows = try await cursor.next()
        XCTAssertFalse(rows.isEmpty, "las series sí")
        XCTAssertTrue(rows.allSatisfy { $0.row.kind == "series" })
    }

    /// Si fallan todas, sí se avisa (no se queda en blanco sin decir nada).
    func testSiFallanTodasSeAvisa() async throws {
        let http = catalog()
        http.broken = ["movie": 500, "series": 500]
        let cursor = FilterCursor(filter(.popular), tmdb: Tmdb(http: http, key: "K"))
        do { _ = try await cursor.next(); XCTFail("debió avisar") } catch {}
    }

    /// «Repartido» con países pedía todo a la vez y TMDB contestaba 429: ahora, unas 8 a la vez como mucho.
    func testNoMasDeOchoALaVez() async throws {
        let http = catalog()
        var f = filter(.popular); f.spread = true; f.countries = ["US", "MX"]
        XCTAssertGreaterThan(f.asks.count, FilterCursor.maxConcurrent, "la prueba necesita más búsquedas que el tope")
        _ = try await FilterCursor(f, tmdb: Tmdb(http: http, key: "K")).next()
        XCTAssertLessThanOrEqual(http.peak, FilterCursor.maxConcurrent)
    }

    /// Los estantes («Hoy») piden 30 y reciben 30, no los 20 de la primera vuelta.
    func testLosEstantesLlenanLoQuePiden() async throws {
        let rows = try await Tmdb(http: catalog(), key: "K").discover(filter(.newest), count: 30)
        XCTAssertEqual(rows.count, 30)
    }

    /// «Taquilleras»: TMDB no dice cuánto ganó cada una, así que lo de antes y lo reciente se turnan (antes se unían por
    /// popularidad y lo reciente, más popular, tapaba todo).
    func testTaquillerasSeTurnan() async throws {
        let old = (0..<30).map { FakeDiscover.Title(id: $0, date: "2010-05-01", popularity: 10, rating: 7, votes: 9000 - $0, country: "US") }
        let new = (0..<10).map { FakeDiscover.Title(id: 100 + $0, date: "2026-03-01", popularity: 90, rating: 7, votes: 6000 - $0, country: "US") }
        var f = filter(.popular); f.fame = .blockbusters
        let rows = try await FilterCursor(f, tmdb: Tmdb(http: FakeDiscover(["movie": old + new]), key: "K")).next(6)
        XCTAssertEqual(rows.map { $0.date.hasPrefix("2026") }, [false, true, false, true, false, true], "se turnan")
    }

    /// «De nicho» con México y «Mejor calificadas»: el piso de votos no pasa el techo de nicho (antes salían solo las de
    /// exactamente 100 votos, o ninguna).
    func testDeNichoConMejorCalificadas() async throws {
        let titles = (0..<60).map { i in FakeDiscover.Title(id: i, date: "2015-01-01", popularity: Double(i), rating: 6.6 + Double(i % 30) / 10, votes: 40 + i * 2, country: "MX") }
        var f = filter(.rating); f.fame = .niche; f.countries = ["MX"]; f.format = .movie
        let lte = f.params(f.asks[0], rated: true).first { $0.0 == "vote_count.lte" }.flatMap { Int($0.1) }
        let gte = f.params(f.asks[0], rated: true).first { $0.0 == "vote_count.gte" }.flatMap { Int($0.1) }
        XCTAssertNotNil(lte)
        XCTAssertLessThan(gte ?? 0, lte ?? 0, "hay lugar entre el piso y el techo")
        let rows = try await FilterCursor(f, tmdb: Tmdb(http: FakeDiscover(["movie": titles]), key: "K")).next()
        XCTAssertGreaterThan(Set(rows.map(\.votes)).count, 3, "no solo las de un número de votos")
        for (a, b) in zip(rows, rows.dropFirst()) { XCTAssertGreaterThanOrEqual(a.row.voteAverage, b.row.voteAverage, "por calificación") }
    }

    /// «Mejor calificadas» dice «hasta»: al acabarse, lo entregado es menos que el número de siempre.
    func testMejorCalificadasEntregaMenosQueElNumero() async throws {
        let cursor = FilterCursor(filter(.rating), tmdb: Tmdb(http: catalog(), key: "K"))
        while !cursor.exhausted { if try await cursor.next().isEmpty { break } }
        XCTAssertLessThan(cursor.delivered.total, cursor.count?.total ?? 0, "por eso dice «hasta»")
    }
}
