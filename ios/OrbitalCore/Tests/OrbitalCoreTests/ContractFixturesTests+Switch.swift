import XCTest
@testable import OrbitalCore

/// Switch sin emulador (14 dic 2026) · los dos ejemplos de la TV de la lista que tu Mac prepara: quién lo pidió (`asked_by`)
/// y el estado final «no-convertible», que el iPhone dice «No se puede convertir» y no como un fallo de esta vez.
extension ContractFixturesTests {
    func testSwitchPrepListSaysWhoAskedForIt() async throws {
        let got = try await remote(try FixtureTV("companion_switch_prep")).switchPreps()
        let prep = try XCTUnwrap(got?.first)
        XCTAssertEqual(prep.askedBy, "tv")
        XCTAssertEqual(prep.step, .waitsMac)
        XCTAssertEqual(prep.title, "Luigi's Mansion 3")
        XCTAssertEqual(prep.phone, "lm3")
        XCTAssertTrue(prep.clockFromTV, "la lista trae la hora de la TV (`now`): «Tu Mac no contesta» se mide con ella")
    }

    /// Lo que la Mac le dice a la TV (`preparar.py`) y lo que la TV contesta: la entrada se lee igual que en la lista; un
    /// aviso de un pedido que ya es otro es 409 (la Mac deja ese trabajo).
    func testWhatYourMacReportsReadsLikeTheList() throws {
        let state = try Fixtures.json("contract/companion_switch_prep_state.json")
        let prep = try XCTUnwrap(SwitchPrep.parse(.object(["games": .array([try XCTUnwrap(state["response"])])])).first)
        XCTAssertEqual(prep.step, .mac)
        XCTAssertEqual(prep.progress, 0.4)
        XCTAssertNotNil(state["request"]?["body"]?["asked"], "la Mac manda el `asked` de su pedido")
        let stale = try Fixtures.json("contract/companion_switch_prep_stale.json")
        XCTAssertEqual(stale["status"]?.intValue, 409)
        XCTAssertNotNil(stale["response"]?["detail"]?.string)
    }

    /// 12b: lo que la TV dio por perdido dice «Tu Mac no contestó», no «No se pudo preparar · …».
    func testWhatTheTVGaveUpOnSaysYourMacDidNotAnswer() {
        let prep = SwitchPrep(id: "x", title: "", state: "error", detail: "Tu Mac no contestó", motivo: "sin-respuesta")
        XCTAssertTrue(prep.macGaveUp)
        XCTAssertFalse(prep.unsupported, "se puede pedir otra vez")
    }

    func testWhatYourMacCannotConvertIsNotAFailure() throws {
        // Lo manda la Mac (`preparar.py`) y la TV lo devuelve igual en su lista; el iPhone lee esa forma.
        let fixture = try Fixtures.json("contract/companion_switch_prep_no_convertible.json")
        let entry = try XCTUnwrap(fixture["response"])
        let prep = try XCTUnwrap(SwitchPrep.parse(.object(["games": .array([entry])])).first)
        XCTAssertEqual(prep.step, .unconvertible)
        XCTAssertTrue(prep.unsupported, "sin «Pedirlo otra vez»")
        XCTAssertFalse(prep.active)
        XCTAssertEqual(prep.detail, fixture["request"]?["body"]?["detail"]?.string, "el porqué de la Mac llega tal cual")
    }
}
