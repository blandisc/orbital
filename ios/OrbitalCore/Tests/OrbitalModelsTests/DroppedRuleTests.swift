import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

final class DroppedRuleTests: XCTestCase {
    private let now = 1_800_000_000.0
    private func show(_ id: String, seen: Int, daysAgo: Double, next: String, type: String = "series") -> Watchable {
        var w = Watchable(id: id, type: type, name: id, poster: nil, videoID: "\(id):1:\(next)", timeOffset: 1, duration: 0,
                          lastWatched: now - daysAgo * 86_400, inContinue: true, inLibrary: false)
        w.seen = Set((1...max(seen, 1)).prefix(seen).map { "\(id):1:\($0)" })
        return w
    }

    func testOnlySeriesLeftHalfWayForTwoMonths() {
        let lib = [show("tt1", seen: 5, daysAgo: 240, next: "6"),     // sí
                   show("tt2", seen: 5, daysAgo: 10, next: "6"),      // muy reciente
                   show("tt3", seen: 2, daysAgo: 240, next: "3"),     // solo 2 capítulos
                   show("tt4", seen: 5, daysAgo: 240, next: "5"),     // ibas al día
                   show("tt5", seen: 5, daysAgo: 240, next: "6", type: "movie"),
                   show("tt6", seen: 4, daysAgo: 90, next: "5")]      // sí, más reciente
        let picked = DroppedRule.pick(lib, dismissed: [], now: now)
        XCTAssertEqual(picked.map(\.id), ["tt6", "tt1"])
        XCTAssertEqual(picked.last?.episode, 6)
    }

    func testDismissedNeverComesBack() {
        XCTAssertTrue(DroppedRule.pick([show("tt1", seen: 5, daysAgo: 240, next: "6")], dismissed: ["tt1"], now: now).isEmpty)
    }
}
