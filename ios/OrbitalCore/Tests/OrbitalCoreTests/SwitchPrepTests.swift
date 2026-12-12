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

    /// Cada juego de Switch abre la app que le armó tu Mac (11 dic 2026: Super Mario Party Jamboree armado igual «no estaba»,
    /// porque Orbital abría `mx.iracheta.orbital.nx`). Mismos casos que `tests/test_switch_prep.py`.
    func testEachSwitchGameOpensTheAppYourMacBuilt() {
        let cases = [("Super Mario Party Jamboree", "mx.iracheta.orbital.super-mario-party-jamboree"),
                     ("Pokémon Escarlata (USA) [v0]", "mx.iracheta.orbital.pokemon-escarlata"),
                     ("Luigi's Mansion 3", "mx.iracheta.orbital.luigi-s-mansion-3"),
                     ("The Legend of Zelda: Tears of the Kingdom", "mx.iracheta.orbital.the-legend-of-zelda-tears-of-t")]
        for (title, scheme) in cases { XCTAssertEqual(GameEngine.switchScheme(title: title, phone: nil), scheme, title) }
        XCTAssertEqual(GameEngine.switchScheme(title: "Mario Party Superstars", phone: "mps"), "mx.iracheta.orbital.mps")
        let jamboree = PhoneGame.forTV(id: "emu:switch:bc5653b41981", title: "Super Mario Party Jamboree", system: "switch", engine: "nx")
        XCTAssertEqual(jamboree?.launch.absoluteString, "mx.iracheta.orbital.super-mario-party-jamboree://")
        let superstars = PhoneGame.forTV(id: "emu:switch:390167ffdf18", title: "Mario Party Superstars", system: "switch", engine: "nx-mps")
        XCTAssertEqual(superstars?.engine.id, "nx-mps", "Superstars es un Switch más: lo arma tu Mac")
        XCTAssertEqual(superstars?.launch.absoluteString, "mx.iracheta.orbital.mps://")
        XCTAssertTrue(superstars?.engine.isSwitchApp ?? false)
    }
}
