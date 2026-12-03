import XCTest

/// Un juego nunca deja la pantalla negra esperando (3 dic 2026). Con el modo rápido fingido (`-demo-jit`): si no llega (el
/// vigilante cerró la app, sin VPN, tiempo), el telón dice «No se pudo activar el modo rápido; abriendo como antes» y abre
/// como siempre; nunca se queda esperando ni termina sin abrir. Si llega, abre directo.
final class RapidFallbackUITests: XCTestCase {
    private func launch(_ jit: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-games", "-demo-tab", "4", "-demo-game", "lm3",
                               "-demo-game-launch", "-demo-engines", "-demo-jit", jit]
        app.launch()
        return app
    }

    private func text(_ app: XCUIApplication, _ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    /// Se fuerza el fallo: el vigilante cerró la app porque el depurador no contestó en 5 s.
    func testWhenFastModeDoesNotArriveItSaysSoAndOpensAsBefore() {
        for falla in ["vigilante", "sin-vpn", "tiempo"] {
            let app = launch(falla)
            XCTAssertTrue(text(app, "Preparando el modo rápido").waitForExistence(timeout: 20), "\(falla): primero lo intenta")
            XCTAssertTrue(text(app, "No se pudo activar el modo rápido; abriendo como antes").waitForExistence(timeout: 10),
                          "\(falla): dice que no llegó y que abre como antes")
            XCTAssertTrue(app.buttons["Jugar"].waitForExistence(timeout: 10), "\(falla): abrió como antes y regresó a la ficha")
            XCTAssertFalse(text(app, "abrió lento").exists, "\(falla): no termina en un aviso sin abrir")
            app.terminate()
        }
    }

    func testWhenFastModeArrivesItOpensDirectly() {
        let app = launch("ok")
        XCTAssertTrue(text(app, "Preparando el modo rápido").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Jugar"].waitForExistence(timeout: 10), "abrió y regresó a la ficha")
        XCTAssertFalse(text(app, "No se pudo activar el modo rápido").exists)
    }
}
