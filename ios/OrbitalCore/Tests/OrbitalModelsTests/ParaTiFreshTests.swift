import XCTest
@testable import OrbitalModels
import OrbitalCore

/// Cada estante abre con algo nuevo (`ParaTiModel.fresh`): lo que ya abrió uno de arriba baja al final; los rankings no se tocan.
final class ParaTiFreshTests: XCTestCase {
    private func s(_ id: String) -> Suggestion { Suggestion(kind: "movie", imdb: id, title: id, poster: "", wide: "", reason: .trending) }

    func testWhatAlreadyLedAShelfMovesToTheEnd() {
        let row = ["a", "b", "c", "d"].map(s)
        let out = ParaTiModel.fresh(row, shown: ["a", "c"], ranked: false).map(\.imdb)
        XCTAssertEqual(out, ["b", "d", "a", "c"])   // nada se pierde; el orden de cada grupo se respeta
    }

    func testRankingsKeepTheirOrder() {
        let row = ["a", "b", "c"].map(s)
        XCTAssertEqual(ParaTiModel.fresh(row, shown: ["a"], ranked: true).map(\.imdb), ["a", "b", "c"])
    }
}
