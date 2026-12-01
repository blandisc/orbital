import XCTest

/// Fase 7 (1 dic 2026): la ficha de un juego de Switch dice lo que viaja con él, con las palabras de la TV
/// (Ajustes › Jugar › Juegos en tu iPhone): «Con su actualización» y «1 extra». En la muestra, MK8 trae su 4.0.1 y el pase
/// de pistas; Luigi's Mansion, solo su actualización; un juego sin extras no dice nada.
final class GameExtrasUITests: XCTestCase {
    private func open(_ game: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-games", "-demo-tab", "4", "-demo-game", game]
        app.launch()
        XCTAssertTrue(app.buttons["Jugar"].waitForExistence(timeout: 20), "la ficha abrió")
        return app
    }

    private func fact(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
    }

    func testMarioKartSaysItsUpdateAndItsExtra() {
        let app = open("mk8")
        let row = fact(app, "Con su actualización · 1 extra")
        scrollTo(row, in: app)
        XCTAssertTrue(row.exists, "MK8 viaja con su actualización y el pase")
        XCTAssertTrue(fact(app, "Incluye").exists, "con su etiqueta, como los demás renglones")
        XCTAssertTrue(row.isHittable, "se ve en la pantalla, no cortado")
    }

    func testLuigisMansionSaysOnlyItsUpdate() {
        let app = open("lm3")
        let row = fact(app, "Con su actualización")
        scrollTo(row, in: app)
        XCTAssertTrue(row.exists)
        XCTAssertFalse(fact(app, "extra").exists, "sin extras no se dice nada de extras")
    }

    func testAGameWithoutExtrasSaysNothing() {
        let app = open("smo")
        for _ in 0..<3 { app.swipeUp() }
        XCTAssertFalse(fact(app, "Incluye").exists)
    }
}
