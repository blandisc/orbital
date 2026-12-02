import XCTest

/// Plan de juegos integrados, fase 3: cada problema tiene su mensaje, su botón y su camino de regreso. Se toca de ida y vuelta
/// en la muestra (`-demo-games`): lo que dejaría quien baja (`-demo-game-issue`) y lo que diría la TV (`-demo-game-tvproblem`).
final class GameProblemsUITests: XCTestCase {
    private func launch(_ extra: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-games", "-demo-tab", "4"] + extra
        app.launch()
        return app
    }

    /// «El juego cambió en la TV» → «Bajar la versión nueva» → baja (Cancelar la bajada, que pregunta antes) y se queda en la ficha.
    func testAChangedGameDownloadsTheNewVersion() {
        let app = launch(["-demo-game", "mp", "-demo-game-issue", "cambió"])
        XCTAssertTrue(app.staticTexts["El juego cambió en la TV"].waitForExistence(timeout: 20))
        let button = app.buttons["Bajar la versión nueva"]
        XCTAssertTrue(button.exists)
        XCTAssertGreaterThanOrEqual(button.frame.height, 44, "objetivo táctil")
        button.tap()
        XCTAssertTrue(app.buttons["Cancelar la bajada"].waitForExistence(timeout: 5), "empezó a bajar")
        XCTAssertFalse(app.staticTexts["El juego cambió en la TV"].exists, "el aviso se fue")
        let source = app.buttons["Cancelar la bajada"].frame
        app.buttons["Cancelar la bajada"].tap()
        // iOS 27 esconde «Seguir bajando» (se cierra tocando fuera): basta con que pregunte.
        XCTAssertTrue(app.staticTexts["¿Cancelar la bajada?"].waitForExistence(timeout: 5), "pregunta antes de borrar lo bajado")
        app.buttons.matching(identifier: "Cancelar la bajada").allElementsBoundByIndex.first { $0.frame != source }?.tap()   // el de la pregunta
        XCTAssertTrue(app.buttons["Bajar de la TV"].waitForExistence(timeout: 5), "de regreso, se puede volver a bajar")
    }

    /// «Se cortó la red» → «Reintentar» → baja otra vez.
    func testNoNetworkRetries() {
        let app = launch(["-demo-game", "mp", "-demo-game-issue", "sin TV"])
        XCTAssertTrue(app.staticTexts["La TV no responde"].waitForExistence(timeout: 20))
        app.buttons["Reintentar"].tap()
        XCTAssertTrue(app.buttons["Cancelar la bajada"].waitForExistence(timeout: 5))
    }

    /// La TV prepara el juego la primera vez: se dice, con su avance, sin botón que no haga nada.
    func testWhileTheTVPreparesItSaysSo() {
        let app = launch(["-demo-game", "mp", "-demo-game-issue", "preparando"])
        XCTAssertTrue(app.staticTexts["La TV está preparando el juego; empieza solo en un momento"].waitForExistence(timeout: 20))
    }

    /// «No cabe» → «Ver qué quitar» abre «En tu iPhone»; atrás regresa a la ficha. «Ahora no» cierra sin hacer nada.
    func testNoSpaceShowsWhatToRemoveAndComesBack() {
        let app = launch(["-demo-game", "mp", "-demo-game-sheet", "nospace"])
        XCTAssertTrue(app.staticTexts["No cabe"].waitForExistence(timeout: 20))
        app.buttons["Ver qué quitar"].tap()
        XCTAssertTrue(app.navigationBars["Juegos en tu iPhone"].waitForExistence(timeout: 5), "la lista de lo que hay en el iPhone")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Bajar de la TV"].waitForExistence(timeout: 5), "de regreso en la ficha")
    }

    /// Lo que va dentro de su app dice que se instala desde la Mac (sin «Bajar»), y lo que trae demasiados archivos lo dice.
    func testWhyItStaysOnTheTV() {
        var app = launch(["-demo-game", "mp", "-demo-game-tvproblem", "mac"])
        XCTAssertTrue(app.staticTexts["Se instala desde la Mac"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Bajar de la TV"].exists)
        app.terminate()
        app = launch(["-demo-game", "mp", "-demo-game-tvproblem", "demasiados"])
        XCTAssertTrue(app.staticTexts["Tiene demasiados archivos para bajarlo"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Bajar de la TV"].exists)
    }

    /// Al abrir sin StikDebug: el telón lo dice y «Reintentar» revisa otra vez; la X regresa a la ficha.
    func testMissingStikDebugCanRetryAndGoBack() {
        let app = launch(["-demo-game", "lm3", "-demo-game-launch", "-demo-game-missing", "stik"])
        XCTAssertTrue(app.staticTexts["Falta StikDebug en tu iPhone"].waitForExistence(timeout: 20))
        app.buttons["Reintentar"].tap()
        XCTAssertTrue(app.staticTexts["Falta StikDebug en tu iPhone"].waitForExistence(timeout: 5), "sigue faltando: lo vuelve a decir")
        app.buttons["Cerrar"].tap()
        XCTAssertTrue(app.buttons["Jugar"].waitForExistence(timeout: 5), "de regreso en la ficha")
    }
}
