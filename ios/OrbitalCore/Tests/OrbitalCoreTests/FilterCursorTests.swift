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
        init(_ catalog: [String: [Title]]) { self.catalog = catalog }
        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            lock.withLock { _calls.append(request.url.absoluteString) }
            let c = URLComponents(url: request.url, resolvingAgainstBaseURL: false)!
            let q = Dictionary((c.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 })
            let kind = c.path.hasSuffix("/tv") ? "series" : "movie"
            let field = kind == "series" ? "first_air_date" : "primary_release_date"
            var rows = (catalog[kind] ?? []).filter { t in
                (q["\(field).gte"].map { t.date >= $0 } ?? true) && (q["\(field).lte"].map { t.date <= $0 } ?? true)
                    && (q["vote_count.gte"].flatMap(Int.init).map { t.votes >= $0 } ?? true)
                    && (q["vote_count.lte"].flatMap(Int.init).map { t.votes <= $0 } ?? true)
                    && (q["with_origin_country"].map { $0.split(separator: "|").map(String.init).contains(t.country) } ?? true)
            }
            switch q["sort_by"] ?? "" {
            case let s where s.hasPrefix("vote_average"): rows.sort { $0.rating > $1.rating }
            case let s where s.hasPrefix("vote_count"): rows.sort { $0.votes > $1.votes }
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
}
