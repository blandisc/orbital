import XCTest

/// Fase 6, «Tu partida te sigue» (1 dic 2026), en la muestra (`-demo-games`, `-demo-game-saves`): si jugaste aquí y en la
/// TV, antes de abrir eliges con cuál sigues viendo las dos; «Partidas» enseña dónde te quedaste y las anteriores de la TV,
/// y se puede regresar a una; sin TV lo dice en lugar de inventar la lista.
final class GameSavesUITests: XCTestCase {
    private func launch(_ extra: [String], game: String = "lm3") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-games", "-demo-tab", "4", "-demo-game", game] + extra
        app.launch()
        return app
    }

    private func text(_ app: XCUIApplication, _ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    func testPlayingAfterPlayingOnBothSidesAsksWhichOneFirst() {
        let app = launch(["-demo-partida", "elegir", "-demo-game-launch", "-demo-engines"])
        XCTAssertTrue(app.staticTexts["¿Con cuál sigues?"].waitForExistence(timeout: 20), "pregunta antes de abrir")
        let phone = text(app, "En tu iPhone"), tv = text(app, "En la TV")
        XCTAssertTrue(phone.exists && tv.exists, "las dos, lado a lado")
        XCTAssertTrue(text(app, "La más reciente").exists, "sugiere la más reciente")
        XCTAssertTrue(text(app, "queda guardada aparte").exists, "la otra no se pierde")
        let pick = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "En la TV")).firstMatch
        XCTAssertGreaterThanOrEqual(pick.frame.height, 44, "objetivo táctil")
        pick.tap()
        XCTAssertTrue(app.buttons["Jugar"].waitForExistence(timeout: 10), "eligió, abrió el juego y regresó a la ficha")
        XCTAssertFalse(app.staticTexts["¿Con cuál sigues?"].exists)
    }

    func testSavesShowWhereYouLeftAndTheTVsEarlierOnes() {
        let app = launch(["-demo-partida", "juntas"])
        let row = app.buttons["game-saves-row"]
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertGreaterThanOrEqual(row.frame.height, 44, "toda la fila se toca")
        row.tap()
        XCTAssertTrue(text(app, "Dónde te quedaste").waitForExistence(timeout: 5))
        XCTAssertTrue(app.images.containing(NSPredicate(format: "label CONTAINS %@", "Dónde te quedaste en")).firstMatch.exists, "la foto")
        XCTAssertTrue(text(app, "En tu iPhone ·").exists, "con su fecha")
        XCTAssertTrue(text(app, "La de ahora").waitForExistence(timeout: 5))
        let earlier = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Anterior")).firstMatch
        XCTAssertTrue(earlier.exists, "las anteriores de la TV")
        XCTAssertGreaterThanOrEqual(earlier.frame.height, 44)
        XCTAssertFalse(text(app, "Rápidos").exists, "nada inventado: los rápidos viven en cada app")
        earlier.tap()
        XCTAssertTrue(app.staticTexts["¿Regresar a esta partida?"].waitForExistence(timeout: 5))
        app.buttons["Regresar a esta"].tap()
        XCTAssertTrue(text(app, "La de ahora").waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["¿Regresar a esta partida?"].exists, "se cerró")
    }

    func testWhenBothChangedTheSavesScreenAsksToChoose() {
        let app = launch(["-demo-partida", "elegir"])
        let row = app.buttons["game-saves-row"]
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let choose = app.buttons["Elegir con cuál sigues"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        let mine = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "En tu iPhone")).firstMatch
        XCTAssertTrue(mine.waitForExistence(timeout: 5))
        mine.tap()
        XCTAssertTrue(text(app, "Elegiste la de tu iPhone").waitForExistence(timeout: 5), "dice qué pasará al abrir")
        XCTAssertFalse(choose.exists)
    }

    func testWithoutTheTVItSaysSoInsteadOfAList() {
        let app = launch(["-demo-partida", "juntas", "-demo-partida-quiet"])
        let row = app.buttons["game-saves-row"]
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssertTrue(text(app, "La TV no responde").waitForExistence(timeout: 8))
        XCTAssertFalse(text(app, "Anterior").exists)
    }
}
