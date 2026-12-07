import XCTest
@testable import OrbitalModels
@testable import OrbitalCore

/// T10-1 B: la fila del Top 10 enseña el hueco en su puesto oficial, entre los títulos, sin renumerar.
final class TopSlotsTests: XCTestCase {
    func s(_ imdb: String, _ rank: Int) -> Suggestion {
        Suggestion(kind: "series", imdb: imdb, title: imdb, year: nil, runtime: nil, overview: "", poster: "", wide: "", logo: nil,
                   reason: .popular, next: nil, rank: rank)
    }

    func testGapsKeepTheirOfficialPlace() {
        let slots = HomeModel.topSlots([s("tt1", 1), s("tt3", 3)], gaps: [ChartGap(rank: 2, title: "Falta", kind: "series")], perKind: false)
        XCTAssertEqual(slots.map(\.rank), [1, 2, 3])
        XCTAssertEqual(slots[1], .gap(ChartGap(rank: 2, title: "Falta", kind: "series")))
    }

    func testWithoutGapsAMixedRankingStillCountsWhatYouSee() {
        XCTAssertEqual(HomeModel.topSlots([s("tt1", 2), s("tt3", 5)], gaps: [], perKind: false).map(\.rank), [1, 2])
    }
}
