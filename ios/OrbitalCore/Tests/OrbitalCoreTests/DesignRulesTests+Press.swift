import XCTest

/// DS-1 (Fernando, 7 dic 2026): un solo «al presionar» (`DS.Press.soft/base/firm`) y un solo «levantar» (`DS.Lift.sm/md`).
/// Antes había ocho valores sueltos (0,96 en el mazo, 0,98 en la puerta, 0,88 en el mando…): al tocar, unas cosas se
/// hundían más que otras sin razón. Regla en `docs/ios-interfaz.md` § «Al tocar».
extension DesignRulesTests {
    func testPressAndLiftComeFromOneScale() throws {
        let files = try sources()
        // Un token de presionar o levantar (una escala entre 0,8 y 2) con un número propio (en vez de `DS.Press.*` / `DS.Lift.*`).
        let token = #"\b(\w*[pP]ress(ed)?|held|lifted|\w*[hH]overScale|chosenScale)\s*(:\s*CGFloat)?\s*=\s*(0\.[89]|1\.\d)"#
        check(hits(token, in: files, unless: #"enum (Press|Lift)"#),
              "Lo que se hunde al tocar o crece al elegir sale de DS.Press / DS.Lift, no de un número suelto")
        // Y en las pantallas, nada de `scaleEffect(pressed ? 0.97 : 1)` escrito a mano.
        check(hits(#"(isPressed|pressed)[^?]*\?\s*0\.\d"#, in: files), "El hundido al tocar usa DS.Press, no un número")
        let tokens = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Design/Tokens.swift"), encoding: .utf8)
        XCTAssertTrue(tokens.contains("enum Press { static let soft: CGFloat = 0.98, base: CGFloat = 0.96, firm: CGFloat = 0.92 }"),
                      "La escala de presionar tiene tres fuerzas")
    }
}
