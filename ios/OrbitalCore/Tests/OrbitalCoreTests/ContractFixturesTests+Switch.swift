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
