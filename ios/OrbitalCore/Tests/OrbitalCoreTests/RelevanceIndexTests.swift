import XCTest
@testable import OrbitalCore

/// RS-A: el Índice de relevancia (0 a 100) mide si lo que Orbital recomienda es lo que terminas viendo.
final class RelevanceIndexTests: XCTestCase {
    func testWeightsAndMissingParts() {
        XCTAssertNil(RelevanceIndex().score, "sin nada medido no hay número")
        XCTAssertEqual(RelevanceIndex(backtest: 1, use: 0, keep: 1).score, 70)
        XCTAssertEqual(RelevanceIndex(backtest: 0.6).score, 60, "lo que falta no cuenta; los pesos se reparten")
        XCTAssertEqual(RelevanceIndex(use: 0.5, keep: 1).score, 70)
    }

    func testBacktestCountsListsThatHit() {
        let lists = [["a", "b"], ["c"], ["d", "e"], []]
        XCTAssertEqual(RelevanceIndex.backtest(recommendations: lists, hits: ["b", "e"])!, 2.0 / 3, accuracy: 0.001)
        XCTAssertNil(RelevanceIndex.backtest(recommendations: lists, hits: []))
        XCTAssertEqual(RelevanceIndex.backtest(recommendations: [Array(repeating: "x", count: 10) + ["hit"]], hits: ["hit"]), 0, "solo cuentan los 10 primeros")
    }

    func testLogUseKeepAndFreshness() {
        var log = RelevanceLog()
        log.show((0..<20).map { "t\($0)" })
        XCTAssertNil(log.use, "con poco mostrado, el uso no dice nada")
        log.show((10..<30).map { "t\($0)" })
        XCTAssertEqual(log.freshness!, 30.0 / 40, accuracy: 0.001)
        log.tap(); log.tap(); log.play(); log.dismiss()
        XCTAssertEqual(log.use!, (min(2.0 / 40 / 0.1, 1) + min(1.0 / 40 / 0.1, 1)) / 2, accuracy: 0.001)
        XCTAssertEqual(log.keep!, 2.0 / 3, accuracy: 0.001)
    }
}
