import XCTest

/// Plan de juegos integrados, fases 4 y 2 (1 dic 2026), en la muestra (`-demo-games`): con datos Orbital pregunta antes de
/// bajar (`-demo-red datos`), «Bajar con wifi» espera sola y «Bajar con datos» la empieza; y la ficha avisa días antes de
/// que la app de consola deje de abrir (`-demo-motor-vence`).
final class GameDownloadsWifiUITests: XCTestCase {
    private func launch(_ extra: [String], game: String = "mp") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-games", "-demo-tab", "4", "-demo-game", game] + extra
        app.launch()
        return app
    }

    func testOnCellularItAsksAndCanWaitForWifi() {
        let app = launch(["-demo-red", "datos"])
        XCTAssertTrue(app.buttons["Bajar de la TV"].waitForExistence(timeout: 20))
        app.buttons["Bajar de la TV"].tap()
        XCTAssertTrue(app.staticTexts["Estás con datos"].waitForExistence(timeout: 5), "pregunta antes de gastar tu plan")
        let wifi = app.buttons["Bajar con wifi"]
        XCTAssertGreaterThanOrEqual(wifi.frame.height, 44, "objetivo táctil")
        XCTAssertTrue(app.buttons["Bajar con datos"].exists)
        wifi.tap()
        let waiting = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "sigue al tener wifi")).firstMatch
        XCTAssertTrue(waiting.waitForExistence(timeout: 5), "dice que espera la wifi")
        let now = app.buttons["Bajar con datos"]
        XCTAssertTrue(now.exists, "y se puede empezar ya con datos")
        now.tap()
        XCTAssertTrue(app.buttons["Pausar"].waitForExistence(timeout: 5) || app.buttons["Cancelar la bajada"].exists)
        XCTAssertFalse(waiting.exists, "ya no espera")
    }

    func testOnCellularItCanStartRightAway() {
        let app = launch(["-demo-red", "datos"])
        XCTAssertTrue(app.buttons["Bajar de la TV"].waitForExistence(timeout: 20))
        app.buttons["Bajar de la TV"].tap()
        XCTAssertTrue(app.buttons["Bajar con datos"].waitForExistence(timeout: 5))
        app.buttons["Bajar con datos"].tap()
        XCTAssertTrue(app.buttons["Cancelar la bajada"].waitForExistence(timeout: 5), "empezó a bajar")
    }

    func testOnWifiItDoesNotAsk() {
        let app = launch([])
        XCTAssertTrue(app.buttons["Bajar de la TV"].waitForExistence(timeout: 20))
        app.buttons["Bajar de la TV"].tap()
        XCTAssertTrue(app.buttons["Cancelar la bajada"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Estás con datos"].exists)
    }

    func testTheCardWarnsBeforeItsAppStopsOpening() {
        let app = launch(["-demo-motor-vence", "3"], game: "lm3")   // un juego con su app (MeloNX) en la muestra
        XCTAssertTrue(app.buttons["Jugar"].waitForExistence(timeout: 20))
        let line = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "deja de abrir en 3 días")).firstMatch
        for _ in 0..<4 where !line.exists { app.swipeUp() }
        XCTAssertTrue(line.waitForExistence(timeout: 5), "avisa días antes")
    }

    /// Fase 5: si la última vez su app abrió sin el modo rápido, el telón lo dice antes de abrir; «Jugar así» abre igual.
    func testSlowLastTimeWarnsBeforeOpening() {
        let app = launch(["-demo-game-launch", "-demo-game-missing", "slow", "-demo-engines"], game: "lm3")
        let warning = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "abrió lento")).firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Abrir StikDebug"].exists)
        let anyway = app.buttons["Jugar así"]
        XCTAssertGreaterThanOrEqual(anyway.frame.height, 44, "objetivo táctil")
        anyway.tap()
        XCTAssertTrue(app.buttons["Jugar"].waitForExistence(timeout: 8), "abrió el juego y regresó a la ficha")
        XCTAssertFalse(warning.exists, "ya no avisa")
    }
}
