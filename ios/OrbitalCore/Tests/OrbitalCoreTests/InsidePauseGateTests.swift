import XCTest
@testable import OrbitalCore

/// Revisión del 14 dic 2026: con un momento escribiéndose, Esc cerraba la tarjeta y otro momento se podía abrir encima.
final class InsidePauseGateTests: XCTestCase {
    func testNothingClosesTheCardOrOpensAMomentWhileOneIsWritten() {
        XCTAssertTrue(InsideGame.PauseGate().canClose)
        XCTAssertTrue(InsideGame.PauseGate().canOpenMoment)
        for gate in [InsideGame.PauseGate(writing: true), InsideGame.PauseGate(leaving: true)] {
            XCTAssertFalse(gate.canClose, "Seguir, Esc, tocar el juego o bajarla con \(gate)")
            XCTAssertFalse(gate.canOpenMoment, "otro momento con \(gate)")
        }
    }
}
