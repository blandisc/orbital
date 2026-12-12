import XCTest
@testable import OrbitalCore

final class SwipeStepperTests: XCTestCase {
    // Los mismos valores que `DS.Remote` en la app; el pad de un 17 Pro (~360 × 175 pt).
    private let config = SwipeStepper.Config(deadZone: 20, axisDominance: 1.5, stepShare: 1.0 / 3, minStep: 70,
                                             repeatCost: 1.3, maxSteps: 4, tapSlop: 16, tapDuration: 0.5)
    private func pad() -> SwipeStepper {
        SwipeStepper(padWidth: 360, padHeight: 175, startX: 180, startY: 90, startTime: 0, config: config)
    }

    /// Un pad muy ancho (el Duo abierto, de pie: ~800 pt) no pide un tercio de su ancho: una flecha cuesta lo mismo que en un
    /// iPhone (Fer, 11 dic 2026: «tienes que mover el dedo demasiado a la derecha para que registre»).
    func testAWidePadStepsLikeAPhone() {
        let capped = SwipeStepper.Config(deadZone: 20, axisDominance: 1.5, stepShare: 1.0 / 3, minStep: 70,
                                         repeatCost: 1.3, maxSteps: 4, tapSlop: 16, tapDuration: 0.5, maxStep: 120)
        var s = SwipeStepper(padWidth: 800, padHeight: 300, startX: 100, startY: 150, startTime: 0, config: capped)
        XCTAssertEqual(s.stepThreshold(.horizontal), 120)
        XCTAssertEqual(s.move(x: 225, y: 150).steps, [.right])
    }

    func testDeadZoneDecidesNothing() {
        var s = pad()
        XCTAssertEqual(s.move(x: 195, y: 90).steps, [])
        XCTAssertNil(s.axis)
    }

    func testTap() {
        var s = pad()
        _ = s.move(x: 188, y: 95)
        XCTAssertTrue(s.end(x: 188, y: 95, time: 0.2))
    }

    func testLongPressIsNotTap() {
        var s = pad()
        XCTAssertFalse(s.end(x: 181, y: 90, time: 0.8))
    }

    func testMovedOutAndBackIsNotTap() {
        var s = pad()
        _ = s.move(x: 210, y: 90)
        XCTAssertFalse(s.end(x: 180, y: 90, time: 0.2))
    }

    func testThresholdsPerAxis() {
        let s = pad()
        XCTAssertEqual(s.stepThreshold(.horizontal), 120, accuracy: 0.001)
        XCTAssertEqual(s.stepThreshold(.vertical), 70, accuracy: 0.001)   // 175 / 3 ≈ 58 → el mínimo
    }

    func testVerticalStep() {
        var s = pad()
        XCTAssertEqual(s.move(x: 180, y: 150).steps, [])        // 60 < 70
        XCTAssertEqual(s.move(x: 180, y: 161).steps, [.down])
    }

    func testHorizontalStep() {
        var s = pad()
        XCTAssertEqual(s.move(x: 80, y: 90).steps, [])          // 100 < 120
        XCTAssertEqual(s.move(x: 59, y: 90).steps, [.left])
    }

    func testDiagonalWaits() {
        var s = pad()
        XCTAssertEqual(s.move(x: 205, y: 110).steps, [])
        XCTAssertNil(s.axis)
    }

    func testAxisStaysFixedWithCrookedFinger() {
        var s = pad()
        _ = s.move(x: 180, y: 120)                               // vertical
        XCTAssertEqual(s.axis, .vertical)
        // el dedo se tuerce mucho a la derecha: sigue siendo vertical
        XCTAssertEqual(s.move(x: 330, y: 165).steps, [.down])
        XCTAssertEqual(s.axis, .vertical)
    }

    func testSecondStepCostsMore() {
        var s = pad()
        XCTAssertEqual(s.move(x: 180, y: 20).steps, [.up])       // 70
        XCTAssertEqual(s.move(x: 180, y: -70).steps, [])         // 90 más: menos que 70 × 1,3 = 91
        XCTAssertEqual(s.move(x: 180, y: -72).steps, [.up])      // 92 más
    }

    func testCapAtFour() {
        var s = pad()
        let out = s.move(x: 2000, y: 90)
        XCTAssertEqual(out.steps, [.right, .right, .right, .right])
        XCTAssertTrue(out.reachedCap)
        XCTAssertEqual(s.move(x: 4000, y: 90).steps, [])
        XCTAssertEqual(s.stepCount, 4)
    }
}
