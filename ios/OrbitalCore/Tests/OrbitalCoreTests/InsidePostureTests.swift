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
        let suite = "postura-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        // Lo tenías de lado al abrir otro juego…
        XCTAssertEqual(InsidePosture.holding(screen: .portrait, device: .landscapeRight, defaults: defaults), .landscapeRight)
        // …la app se cerró y ahora abre en frío, boca arriba: sigue de lado.
        let cold = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertEqual(InsidePosture.holding(screen: .portrait, device: nil, defaults: cold), .landscapeRight)
        // Boca arriba no borra lo que se sabía; de pie sí lo cambia.
        XCTAssertEqual(InsidePosture.holding(screen: .portrait, device: .portrait, defaults: cold), .portrait)
        XCTAssertEqual(InsidePosture.holding(screen: .portrait, device: nil, defaults: cold), .portrait)
    }
}
