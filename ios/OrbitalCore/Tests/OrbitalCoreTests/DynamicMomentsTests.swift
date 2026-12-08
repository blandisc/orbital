import XCTest
@testable import OrbitalCore

/// MO-A dinámico (7 dic 2026, 2A): el iPhone sin TV arma los momentos de `orbital/foryou/moments.py`.
final class DynamicMomentsTests: XCTestCase {
    struct Fake: MomentSources {
        var configured = true
        var history: [MomentWatched] = []
        func watched() async throws -> [MomentWatched] { history }
        func company(_ id: Int) async throws -> [MomentRow] {
            id == 10342 ? (0..<9).map { MomentRow(tmdbID: 500 + $0, title: "Ghibli \($0)", year: 1984 + $0, poster: "p", backdrop: "b", votes: 100 - $0) } : []
        }
        func links(_ id: Int) async throws -> (directors: [(id: Int, name: String)], collection: (id: Int, name: String)?) { ([], (10, "Toy Story: colección")) }
        func director(_ id: Int) async throws -> [MomentRow] { [] }
        func collection(_ id: Int) async throws -> [MomentRow] {
            (0..<6).map { MomentRow(tmdbID: 700 + $0, title: "Toy \($0)", year: 1995 + $0, poster: "p", backdrop: "b", votes: 10) }
        }
        func genre(_ id: Int, from: Int, to: Int) async throws -> [MomentRow] { [] }
        func recommended(_ id: Int) async throws -> [MomentRow] { [] }
        func imdb(_ id: Int) async throws -> String? { "tt\(id)" }
    }

    func testNames() {
        XCTAssertEqual(DynamicMoments.collectionName("James Bond - Colección"), "James Bond")
        XCTAssertEqual(DynamicMoments.collectionName("Colección Harry Potter"), "Harry Potter")
        XCTAssertEqual(DynamicMoments.collectionName("Toy Story: colección"), "Toy Story")
        XCTAssertEqual(DynamicMoments.collectionName("Road House (Remake) Collection"), "Road House (Remake)")
        XCTAssertEqual(DynamicMoments.studioNames("Pixar", decade: 1990, thisYear: 2026).title, "Los clásicos de Pixar")
        XCTAssertEqual(DynamicMoments.studioNames("A24", decade: 2010, thisYear: 2026).title, "Lo mejor de A24")
    }

    func testBuildAndCache() async {
        let store = InMemoryKeyValueStore()
        var fake = Fake()
        fake.history = [MomentWatched(imdb: "tt1", tmdb: 1, title: "Toy Story", year: 1995, genres: ["animation"], last: 0)]
        let now = Date(timeIntervalSince1970: 1_796_580_000)
        let built = await DynamicMoments.load(fake, store: store, now: now)
        XCTAssertEqual(Set(built.map(\.id)), ["studio-10342-1980", "collection-10"])
        XCTAssertEqual(built.first { $0.id == "collection-10" }?.title, "La colección de Toy Story")
        XCTAssertEqual(built.first { $0.id == "collection-10" }?.eyebrow, "Viste 0 de 6")
        // Guardado 24 h: sin TMDB sigue saliendo lo de antes.
        let again = await DynamicMoments.load(Fake(configured: false), store: store, now: now.addingTimeInterval(3600))
        XCTAssertEqual(again, built)
        let turn = DynamicMoments.turnMoments(built, watched: [], turn: 1, fatigue: [:])
        XCTAssertEqual(turn.first { $0.id == "studio-10342-1980" }?.titles.map(\.year), (1984...1989).map { $0 })
    }

    func testConsoleMoment() {
        let j = JSON.parse(Data(#"{"id":"studio-3-1990","eyebrow":"Una década","heading":"Los clásicos de Pixar","titles":[["tt0114709","Toy Story",1995],["x","",0]],"turn":{"number":1}}"#.utf8))
        let m = ConsoleMoment(j)
        XCTAssertEqual(m?.heading, "Los clásicos de Pixar")
        XCTAssertEqual(m?.titles.map(\.imdb), ["tt0114709"])
        XCTAssertEqual(ConsoleMoment(JSON.parse(Data(#"{"moment":{"id":"disney-childhood","turn":{"number":1}}}"#.utf8)))?.id, "disney-childhood")
        XCTAssertNil(ConsoleMoment(JSON.parse(Data("{}".utf8))))
    }
}
