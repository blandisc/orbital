import XCTest
@testable import OrbitalCore

/// SD-A: el emparejamiento con PIN dentro de Orbital. Solo lo que se decide sin el iPhone.
final class PinPairingTests: XCTestCase {
    private var goodFile: Data {
        get throws { try PropertyListSerialization.data(fromPropertyList: ["HostID": "x"], format: .xml, options: 0) }
    }

    func testPinOnlyWhenSixDigits() {
        XCTAssertTrue(PinPairing.isPin("123456"))
        XCTAssertFalse(PinPairing.isPin("12345"))
        XCTAssertFalse(PinPairing.isPin("12345a"))
        XCTAssertFalse(PinPairing.isPin("?"))
        XCTAssertEqual(PinPairing.spaced("123456"), "123 456")
        XCTAssertEqual(PinPairing.spaced("?"), "?")
    }

    func testPinShownOnlyWhileRunning() {
        XCTAssertEqual(PinPairing.step(afterPin: "123456", from: .waitingForSettings), .pin("123456"))
        XCTAssertEqual(PinPairing.step(afterPin: "123456", from: .idle), .idle)
        XCTAssertEqual(PinPairing.step(afterPin: "123456", from: .failed(.cancelled)), .failed(.cancelled))
        XCTAssertEqual(PinPairing.step(afterPin: "nope", from: .waitingForSettings), .waitingForSettings)
    }

    func testFinishWithValidFileSaves() throws {
        XCTAssertEqual(PinPairing.step(afterFinish: try goodFile, error: nil, cancelledByUser: false), .saving)
    }

    func testFinishWithoutValidFileFails() {
        XCTAssertEqual(PinPairing.step(afterFinish: nil, error: nil, cancelledByUser: false), .failed(.notSaved))
        XCTAssertEqual(PinPairing.step(afterFinish: Data("hola".utf8), error: nil, cancelledByUser: false), .failed(.notSaved))
    }

    func testEngineErrorsBecomeFailures() {
        XCTAssertEqual(PinPairing.step(afterFinish: nil, error: "tiempo", cancelledByUser: false), .failed(.timedOut))
        XCTAssertEqual(PinPairing.step(afterFinish: nil, error: "red", cancelledByUser: false), .failed(.network))
        XCTAssertEqual(PinPairing.step(afterFinish: nil, error: "fallo: x", cancelledByUser: false), .failed(.other("fallo: x")))
    }

    /// Si Fer canceló, nada de lo que conteste el motor después cambia el resultado (ni siquiera un archivo bueno).
    func testCancelWins() throws {
        XCTAssertEqual(PinPairing.step(afterFinish: try goodFile, error: nil, cancelledByUser: true), .failed(.cancelled))
        XCTAssertEqual(PinPairing.step(afterFinish: nil, error: "tiempo", cancelledByUser: true), .failed(.cancelled))
    }

    func testRunningSteps() {
        for step in [PinPairing.Step.starting, .waitingForSettings, .pin("123456"), .saving] { XCTAssertTrue(step.isRunning) }
        for step in [PinPairing.Step.idle, .done, .failed(.timedOut)] { XCTAssertFalse(step.isRunning) }
    }

    func testTaskTitleCarriesThePin() {
        XCTAssertEqual(PinPairing.taskText(for: .pin("123456")).pin, "123 456")
        XCTAssertEqual(PinPairing.taskText(for: .pin("123456")).titleKey, "PIN %@")
        XCTAssertNil(PinPairing.taskText(for: .waitingForSettings).pin)
    }
}
