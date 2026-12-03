import XCTest
@testable import OrbitalCore

/// Switch sin emulador (ES-A, 3 dic 2026): lo que tu Mac prepara se lee en dos tramos, «en tu Mac» y «en este iPhone».
final class SwitchPrepTests: XCTestCase {
    func testTheMacFillsFirstThenThePhone() {
        func seg(_ state: String, _ p: Double?) -> (Double, Double) { let s = SwitchPrep(id: "x", title: "", state: state, progress: p).segments; return (s.mac, s.phone) }
        XCTAssertEqual(seg("pedido", nil).0, 0)
        XCTAssertEqual(seg("bajando", 0.5).0, 1.0 / 6, accuracy: 0.001)
        XCTAssertEqual(seg("convirtiendo", 0).0, 1.0 / 3, accuracy: 0.001)
        XCTAssertEqual(seg("compilando", 1).0, 1, accuracy: 0.001)
        XCTAssertEqual(seg("compilando", 1).1, 0, "el iPhone empieza cuando la Mac termina")
        XCTAssertEqual(seg("instalando", 0.6).0, 1)
        XCTAssertEqual(seg("instalando", 0.6).1, 0.6, accuracy: 0.001)
        XCTAssertEqual(seg("lista", nil).1, 1)
        XCTAssertEqual(seg("bajando", 7).0, 1.0 / 3, accuracy: 0.001, "un avance fuera de 0–1 no se pasa de su paso")
    }

    func testStepsAndWhatStaysActive() {
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "pedido").step, .waitsMac)
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "compilando").step, .mac)
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "instalando").step, .phone)
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "lista").step, .ready)
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "error").step, .failed)
        XCTAssertTrue(SwitchPrep(id: "x", title: "", state: "pedido").active, "ES-A: el pedido se queda anotado")
        XCTAssertFalse(SwitchPrep(id: "x", title: "", state: "lista").active)
    }

    func testItReadsWhatTheTVSends() {
        let json = JSON.object(["games": .array([
            .object(["id": .string("sw1"), "title": .string("Smash"), "phone": .null, "state": .string("bajando"), "progress": .double(0.25)]),
            .object(["id": .string(""), "state": .string("pedido")]),
        ])])
        XCTAssertEqual(SwitchPrep.parse(json), [SwitchPrep(id: "sw1", title: "Smash", state: "bajando", progress: 0.25)])
    }

    /// Switch ya no pasa por un emulador: su motor es su propia app, que arma la Mac (nada se baja de la TV).
    func testSwitchIsItsOwnAppFromTheMac() throws {
        let engine = try XCTUnwrap(GameEngine.forSystem("switch"))
        XCTAssertTrue(engine.fromMac)
        XCTAssertFalse(engine.needsJIT)
        XCTAssertNil(GameEngine.of("melonx"), "sin emulador de Switch")
    }
}
