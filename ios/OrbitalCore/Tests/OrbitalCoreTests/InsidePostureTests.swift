import XCTest
@testable import OrbitalCore

/// Revisión del 14 dic 2026: con el iPhone boca arriba (o sin saber cómo está), el juego abre como lo tenías la última vez que se supo.
final class InsidePostureTests: XCTestCase {
    func testFlatOrUnknownUsesTheLastSide() {
        XCTAssertEqual(InsidePosture.opening(screen: .portrait, device: nil, lastKnown: .landscapeLeft), .landscapeLeft)
        XCTAssertEqual(InsidePosture.opening(screen: nil, device: nil, lastKnown: .landscapeRight), .landscapeRight)
        XCTAssertEqual(InsidePosture.opening(screen: nil, device: nil, lastKnown: nil), .portrait)
    }

    func testTheScreenThenTheHandDecide() {
        XCTAssertEqual(InsidePosture.opening(screen: .landscapeRight, device: .portrait, lastKnown: .landscapeLeft), .landscapeRight)
        XCTAssertEqual(InsidePosture.opening(screen: .portrait, device: .portrait, lastKnown: .landscapeLeft), .portrait)
        XCTAssertEqual(InsidePosture.opening(screen: .portrait, device: .landscapeLeft, lastKnown: nil), .landscapeLeft)
    }

    func testTheLastPostureSurvivesAColdStart() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "postura-\(UUID().uuidString)"))
        XCTAssertNil(InsidePosture.remembered(defaults: defaults))
        InsidePosture.remember(.landscapeRight, defaults: defaults)
        XCTAssertEqual(InsidePosture.remembered(defaults: defaults), .landscapeRight, "la app se cerró y lo sigue sabiendo")
    }
}
