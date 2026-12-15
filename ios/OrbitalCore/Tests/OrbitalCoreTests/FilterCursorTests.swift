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
        /// «tipo|página» que siempre falla (500).
        private var _brokenPages: Set<String> = []
        var brokenPages: Set<String> { get { lock.withLock { _brokenPages } } set { lock.withLock { _brokenPages = newValue } } }
        /// Una petición lenta (la primera cuya dirección contiene esto) y cuántas empezaron mientras tanto.
        private var _slow: String?, slowTaken = false, slowRunning = false, _startedDuringSlow = 0
        var slow: String? { get { lock.withLock { _slow } } set { lock.withLock { _slow = newValue } } }
        var startedDuringSlow: Int { lock.withLock { _startedDuringSlow } }
        /// Cuántas peticiones hubo a la vez, como mucho.
        private var inFlight = 0, _peak = 0
        var peak: Int { lock.withLock { _peak } }
        /// Por dirección: cuánto tarda de más (ms) y, si falla, con qué.
        nonisolated(unsafe) var holdFor: (@Sendable (String) async -> Void)?
        nonisolated(unsafe) var statusFor: (@Sendable (String) -> Int?)?
        init(_ catalog: [String: [Title]]) { self.catalog = catalog }
        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            let url = request.url.absoluteString
            let isSlow: Bool = lock.withLock {
                _calls.append(url); inFlight += 1; _peak = max(_peak, inFlight)
                if slowRunning { _startedDuringSlow += 1 }
                guard let s = _slow, !slowTaken, url.contains(s) else { return false }
                slowTaken = true; slowRunning = true
                return true
            }
            try? await Task.sleep(nanoseconds: isSlow ? 300_000_000 : 3_000_000)
            if isSlow { lock.withLock { slowRunning = false } }
            await holdFor?(url)
            lock.withLock { inFlight -= 1 }
            if let status = statusFor?(url) { return HTTPResponse(status: status, data: Data()) }
            let c = URLComponents(url: request.url, resolvingAgainstBaseURL: false)!
            let q = Dictionary((c.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 })
            let kind = c.path.hasSuffix("/tv") ? "series" : "movie"
            if let status = broken[kind] { return HTTPResponse(status: status, data: Data()) }
            if brokenPages.contains("\(kind)|\(q["page"] ?? "1")") { return HTTPResponse(status: 500, data: Data()) }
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
        let counted = await cursor.settledCount()
        XCTAssertLessThan(cursor.delivered.total, counted?.total ?? 0, "por eso dice «hasta»")
    }

    // MARK: - Revisión 3 (14 dic 2026)

    /// Si una búsqueda no contesta su primera página, no hay número (antes quedaba uno a medias, guardado); al contestar, sí.
    func testSinTodasLasRespuestasNoHayNumero() async throws {
        for sort in [AdvancedFilter.Sort.popular, .rating] {
            let http = catalog()
            http.broken = ["movie": 500]
            let cursor = FilterCursor(filter(sort), tmdb: Tmdb(http: http, key: "K"))
            _ = try await cursor.next()
            let half = await cursor.settledCount()
            XCTAssertNil(half, "a medias no hay número (\(sort))")
            http.broken = [:]
            _ = try await cursor.next()
            let full = FilterCursor(filter(.popular), tmdb: Tmdb(http: catalog(), key: "K"))
            _ = try await full.next()
            let mine = await cursor.settledCount(), whole = await full.settledCount()
            XCTAssertEqual(mine, whole, "al contestar todas, el número completo (\(sort))")
        }
    }

    /// El número y las filas comparten el tope: con «Mejor calificadas» tampoco pasan de 8 a la vez.
    func testElTopeCuentaElNumeroYLasFilas() async throws {
        let http = catalog()
        var f = filter(.rating); f.spread = true; f.countries = ["US", "MX"]
        _ = try await FilterCursor(f, tmdb: Tmdb(http: http, key: "K")).next()
        XCTAssertLessThanOrEqual(http.peak, FilterCursor.maxConcurrent)
        XCTAssertGreaterThan(http.calls.count, FilterCursor.maxConcurrent)
    }

    /// Los pósters no esperan al número: con «Mejor calificadas» repartido, las primeras 8 peticiones son de filas (las del
    /// número no traen el piso de votos) y el número entra después (revisión 4 del 14 dic 2026).
    func testLasFilasVanAntesQueElNumero() async throws {
        let http = catalog()
        var f = filter(.rating); f.spread = true; f.countries = ["US", "MX"]
        let cursor = FilterCursor(f, tmdb: Tmdb(http: http, key: "K"))
        _ = try await cursor.next()
        // Las del número son exactamente la búsqueda de siempre de una de las preguntas (página 1, sin el piso de las filas).
        func items(_ p: [(String, String)]) -> Set<String> { Set(p.map { "\($0.0)=\($0.1)" }) }
        let counts = f.asks.map { items(f.params($0) + [("page", "1")]) }
        func isRow(_ url: String) -> Bool {
            let got = Set((URLComponents(string: url)?.queryItems ?? []).filter { $0.name != "api_key" && $0.name != "language" }.map { "\($0.name)=\($0.value ?? "")" })
            return !counts.contains { got.isSuperset(of: $0) && got.count == $0.count }
        }
        let first = http.calls.prefix(FilterCursor.maxConcurrent)
        XCTAssertEqual(first.filter(isRow).count, FilterCursor.maxConcurrent, "primero las filas: \(first)")
        XCTAssertFalse(http.calls.allSatisfy(isRow), "el número también se pidió")
        let counted = await cursor.settledCount()
        XCTAssertNotNil(counted, "y el número también llegó")
    }

    /// Las del número: exactamente la búsqueda de siempre de una de las preguntas (página 1, sin el piso de las filas).
    static func countURLs(_ f: AdvancedFilter) -> @Sendable (String) -> Bool {
        func items(_ p: [(String, String)]) -> Set<String> { Set(p.map { "\($0.0)=\($0.1)" }) }
        let counts = f.asks.map { items(f.params($0) + [("page", "1")]) }
        return { url in
            let got = Set((URLComponents(string: url)?.queryItems ?? []).filter { $0.name != "api_key" && $0.name != "language" }.map { "\($0.name)=\($0.value ?? "")" })
            return counts.contains { got == $0 }
        }
    }

    /// `next()` no espera al número: con el número muy lento, las filas vuelven ya y el número llega después y avisa
    /// (revisión 5 del 14 dic 2026).
    func testLasFilasNoEsperanAlNumero() async throws {
        let http = catalog()
        let f = filter(.rating)
        let isCount = Self.countURLs(f)
        let latch = Latch()
        http.holdFor = { if isCount($0) { await latch.wait() } }   // el número no contesta hasta que la prueba lo suelte
        let cursor = FilterCursor(f, tmdb: Tmdb(http: http, key: "K"))
        let told = Told()
        cursor.onCount = { told.set($0) }
        let back = expectation(description: "las filas volvieron sin el número")
        let going = Task { let rows = try await cursor.next(); back.fulfill(); return rows }
        await fulfillment(of: [back], timeout: 10)
        XCTAssertNil(cursor.count, "aún no llega")
        await latch.open()
        let rows = try await going.value
        XCTAssertFalse(rows.isEmpty)
        let counted = await cursor.settledCount()
        XCTAssertNotNil(counted, "llegó después")
        XCTAssertEqual(told.value, counted, "y avisó")
    }

    /// Un cursor que ya no se usa suelta su número: no avisa (antes el número de una búsqueda vieja llegaba tarde).
    func testCancelarSueltaElNumero() async throws {
        let http = catalog()
        let f = filter(.rating)
        let isCount = Self.countURLs(f)
        let latch = Latch()
        http.holdFor = { if isCount($0) { await latch.wait() } }
        let cursor = FilterCursor(f, tmdb: Tmdb(http: http, key: "K"))
        let told = Told()
        cursor.onCount = { told.set($0) }
        let back = expectation(description: "las filas y la cuenta cancelada terminan")
        let going = Task {
            _ = try await cursor.next()
            cursor.cancel()
            await latch.open()
            _ = await cursor.settledCount()
            back.fulfill()
        }
        await waitOrOpen(back, latch)
        _ = try await going.value
        XCTAssertNil(told.value, "no avisó")
    }

    /// Si una búsqueda del número falla, al reintentar solo se pide esa (las que contestaron ya se saben); y si las filas
    /// fallan pero el número llegó completo, el número se queda.
    func testElNumeroSoloPideLoQueFalta() async throws {
        let http = catalog()
        let f = filter(.rating)
        let isCount = Self.countURLs(f)
        http.statusFor = { !isCount($0) || $0.contains("/discover/tv") ? 500 : nil }   // fallan las filas y las series del número
        let cursor = FilterCursor(f, tmdb: Tmdb(http: http, key: "K"))
        do { _ = try await cursor.next(); XCTFail("las filas fallaron") } catch {}
        let half = await cursor.settledCount()
        XCTAssertNil(half)
        let moviesAsked = http.calls.filter { isCount($0) && $0.contains("/discover/movie") }.count
        XCTAssertGreaterThan(moviesAsked, 0)
        http.statusFor = { isCount($0) ? nil : 500 }   // las filas siguen fallando; el número ya contesta
        do { _ = try await cursor.next(); XCTFail("las filas fallaron") } catch {}
        let counted = await cursor.settledCount()
        XCTAssertNotNil(counted, "el número completo se queda aunque las filas fallen")
        XCTAssertEqual(http.calls.filter { isCount($0) && $0.contains("/discover/movie") }.count, moviesAsked, "las películas ya se sabían")
    }

    /// Si una página sale con error, lo que falló se vuelve a pedir en la siguiente (antes se quedaba marcado y no volvía).
    func testLaQueFallaConErrorSeVuelveAPedir() async throws {
        let http = catalog()
        http.broken = ["movie": 500, "series": 500]
        let cursor = FilterCursor(filter(.popular), tmdb: Tmdb(http: http, key: "K"))
        do { _ = try await cursor.next(); XCTFail("sin respuesta, se avisa") } catch {}
        http.broken = [:]
        let rows = try await cursor.next()
        XCTAssertFalse(rows.isEmpty, "se volvió a pedir")
    }

    /// Ventana deslizante: una petición lenta no detiene a las que siguen (antes, en tandas de 8, la siguiente tanda esperaba).
    func testUnaLentaNoDetieneLaTanda() async throws {
        let http = catalog()
        var f = filter(.popular); f.spread = true; f.countries = ["US", "MX"]
        http.slow = "/discover/"
        _ = try await FilterCursor(f, tmdb: Tmdb(http: http, key: "K")).next()
        XCTAssertGreaterThan(http.startedDuringSlow, FilterCursor.maxConcurrent - 1, "las demás siguieron mientras la lenta tardaba")
    }

    /// Cancelado mientras espera el reintento de un 429: termina ya, sin volver a pedir.
    func testCanceladoDuranteLaEsperaDelReintento() async throws {
        FilterCursor.retryDelay = 5_000_000_000
        let http = catalog()
        http.tooMany = ["movie|1": 50, "series|1": 50]
        let f = filter(.popular)
        let cursor = FilterCursor(f, tmdb: Tmdb(http: http, key: "K"))
        let start = Date()
        let task = Task { try await cursor.next() }
        while http.calls.count < f.asks.count { await Task.yield() }   // todas pidieron y esperan el reintento
        task.cancel()
        _ = try? await task.value
        XCTAssertLessThan(Date().timeIntervalSince(start), 2, "no esperó los 5 s")
        XCTAssertEqual(http.calls.count, f.asks.count, "sin volver a pedir")
    }

    /// Con `fill`, una segunda vuelta que falla entrega lo que ya se juntó (antes lo perdía todo).
    func testLlenarEntregaLoJuntadoSiFallaLaSegunda() async throws {
        let http = catalog()
        http.brokenPages = ["movie|2"]
        var f = filter(.newest); f.format = .movie
        let rows = try await FilterCursor(f, tmdb: Tmdb(http: http, key: "K")).next(30, fill: true)
        XCTAssertGreaterThanOrEqual(rows.count, 20, "la primera vuelta sí")
        XCTAssertLessThan(rows.count, 30)
    }

    /// «Hoy»: la primera vuelta sale sola (se enseña ya) y lo que falta se completa después, sin repetidos.
    func testHoyPrimeroLaPrimeraVueltaYDespuesElResto() async throws {
        var f = filter(.newest); f.format = .movie
        let cursor = FilterCursor(f, tmdb: Tmdb(http: catalog(), key: "K"))
        let first = try await cursor.next(30)
        XCTAssertLessThan(first.count, 30, "sin esperar la segunda página")
        let rest = try await cursor.next(30 - first.count, fill: true)
        XCTAssertEqual(rest.count, 30 - first.count)
        XCTAssertTrue(Set(first.map(\.key)).isDisjoint(with: rest.map(\.key)))
    }

    /// Soltado antes de empezar a contar (cancelar justo tras crear la tarea que lo usa): ya no pide nada (antes la cuenta
    /// arrancaba después, sin dueño, y hacía todas sus búsquedas; revisión 5 del 14 dic 2026).
    func testUnCursorSoltadoAntesDeContarNoPideNada() async throws {
        let http = catalog()
        var f = filter(.popular); f.years = 1900...2019; f.spread = true
        let cursor = FilterCursor(f, tmdb: Tmdb(http: http, key: "K"))
        cursor.cancel()
        _ = try? await cursor.countOnly()
        XCTAssertEqual(http.calls, [], "ni una búsqueda")
        let settled = await cursor.settledCount()
        XCTAssertNil(settled)
    }
}

/// Lo que avisó `onCount` (desde otra tarea).
final class Told: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: FilterCount?
    var value: FilterCount? { lock.withLock { _value } }
    func set(_ v: FilterCount) { lock.withLock { _value = v } }
}

/// Un cerrojo: lo que lo espera sigue hasta que la prueba lo suelta (en lugar de demoras fijas).
actor Latch {
    private var opened = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func wait() async { if opened { return }; await withCheckedContinuation { waiting.append($0) } }
    func open() { opened = true; waiting.forEach { $0.resume() }; waiting = [] }
}

/// Espera con tope; si vence, suelta el cerrojo para que la prueba falle en lugar de colgarse.
func waitOrOpen(_ exp: XCTestExpectation, _ latch: Latch) async {
    let result = await XCTWaiter.fulfillment(of: [exp], timeout: 10)
    if result != .completed { XCTFail("se quedó esperando al número"); await latch.open() }
}
