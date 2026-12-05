import XCTest
@testable import OrbitalCore

final class FastForwardRingTests: XCTestCase {
    /// Mantener, bajar hasta el candado y seguir bajando: se queda fijo (en 3181 se reiniciaba).
    func testTheTouchThatLocksNeverUnlocks() {
        XCTAssertEqual(FastForwardRing.step(locked: false, drains: false, moved: 40, distance: 80), .fill(0.5))
        XCTAssertEqual(FastForwardRing.step(locked: false, drains: false, moved: 80, distance: 80), .lock)
        XCTAssertNil(FastForwardRing.step(locked: true, drains: false, moved: 200, distance: 80))
    }

    /// Un toque nuevo con el ×2 fijo: moverlo lo vacía y, vacío, lo suelta.
    func testANewTouchDrainsALockedRing() {
        XCTAssertEqual(FastForwardRing.step(locked: true, drains: true, moved: -20, distance: 80), .drain(0.75))
        XCTAssertEqual(FastForwardRing.step(locked: true, drains: true, moved: 80, distance: 80), .unlock)
    }
}
