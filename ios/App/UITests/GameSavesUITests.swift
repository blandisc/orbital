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
        XCTAssertTrue(text(app, "queda guardada aparte").exists, "la otra no se pierde, antes de tocar")
        let phone = app.buttons["save-choice-phone"], tv = app.buttons["save-choice-tv"]
        XCTAssertTrue(phone.exists && tv.exists, "las dos, cada una con su botón")
        XCTAssertTrue(phone.label.contains("Seguir con la del iPhone") && tv.label.contains("Seguir con la de la TV"), "cada «Seguir» dice su lugar")
        XCTAssertTrue(phone.label.contains("la más nueva") && !tv.label.contains("la más nueva"), "sugiere la más nueva, en su renglón")
        let pick = app.buttons["Seguir con la de la TV"]
        XCTAssertGreaterThanOrEqual(pick.frame.height, 44, "objetivo táctil")
        pick.tap()
        XCTAssertTrue(app.buttons["Jugar"].waitForExistence(timeout: 10), "eligió, abrió el juego y regresó a la ficha")
        XCTAssertFalse(app.staticTexts["¿Con cuál sigues?"].exists)
    }

    func testSavesShowWhereYouLeftAndTheTVsEarlierOnes() {
        let app = launch(["-demo-partida", "juntas"])
        let door = app.buttons["game-saves-door"]
        XCTAssertTrue(door.waitForExistence(timeout: 20))
        XCTAssertGreaterThanOrEqual(door.frame.height, 44, "toda la tarjeta se toca")
        XCTAssertTrue(door.label.contains("al día con la TV"), "dice cómo va: \(door.label)")
        XCTAssertFalse(app.buttons["game-saves-tile"].exists, "una sola puerta a tus partidas")
        door.tap()
        XCTAssertTrue(text(app, "La que usas ahora").waitForExistence(timeout: 5))
        XCTAssertTrue(app.images.containing(NSPredicate(format: "label CONTAINS %@", "Dónde te quedaste en")).firstMatch.exists, "la foto")
        XCTAssertTrue(text(app, "En este iPhone ·").exists, "con su fecha")
        XCTAssertTrue(text(app, "Anteriores en la TV").waitForExistence(timeout: 5))
        for origin in ["Jugada en la TV", "Llegó de tu iPhone", "La regresaste", "Anterior"] {
            XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", origin)).firstMatch.exists, "de dónde vino: \(origin)")
        }
        let earlier = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Jugada en la TV")).firstMatch
        XCTAssertGreaterThanOrEqual(earlier.frame.height, 44)
        XCTAssertFalse(text(app, "Rápidos").exists, "nada inventado: los rápidos viven en cada app")
        earlier.tap()
        XCTAssertTrue(app.staticTexts["¿Regresar a esta partida?"].waitForExistence(timeout: 5))
        app.buttons["Regresar a esta"].tap()
        XCTAssertTrue(text(app, "La que usas ahora").waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["¿Regresar a esta partida?"].exists, "se cerró")
    }

    func testWhenBothChangedTheSavesScreenAsksToChoose() {
        let app = launch(["-demo-partida", "elegir"])
        let door = app.buttons["game-saves-door"]
        XCTAssertTrue(door.waitForExistence(timeout: 20))
        door.tap()
        let choose = app.buttons["Elegir con cuál sigues"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        let mine = app.buttons["Seguir con la del iPhone"]
        XCTAssertTrue(mine.waitForExistence(timeout: 5))
        mine.tap()
        XCTAssertTrue(text(app, "Elegiste la de tu iPhone").waitForExistence(timeout: 5), "dice qué pasará al abrir")
        XCTAssertFalse(choose.exists)
    }

    func testWithoutTheTVItSaysSoInsteadOfAList() {
        let app = launch(["-demo-partida", "juntas", "-demo-partida-quiet"])
        let door = app.buttons["game-saves-door"]
        XCTAssertTrue(door.waitForExistence(timeout: 20))
        door.tap()
        XCTAssertTrue(text(app, "La TV no responde").waitForExistence(timeout: 8))
        XCTAssertTrue(text(app, "La de aquí está a salvo").exists)
        XCTAssertFalse(text(app, "Jugada en la TV").exists)
    }

    /// JL-B: un juego que sigue en la TV también tiene puerta a sus partidas (abre sus anteriores); «Más» sale siempre, con
    /// «Ajustes para jugar» como tarjeta.
    func testAGameStillOnTheTVOpensItsSaves() {
        let app = launch(["-demo-partida", "tv", "-demo-game-on-tv"], game: "emerald")
        let door = app.buttons["game-saves-door"]
        XCTAssertTrue(door.waitForExistence(timeout: 20))
        XCTAssertTrue(door.label.contains("Tu partida en la TV"), door.label)
        XCTAssertTrue(app.buttons["game-more"].exists && app.buttons["game-play-settings"].exists && app.buttons["game-download"].exists)
        door.tap()
        XCTAssertTrue(text(app, "Anteriores en la TV").waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, "Lo último lo jugaste en la TV").exists)
    }
}
