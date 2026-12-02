import XCTest

/// El pulido de Juegos (1 dic 2026; Fernando, en su Duo: «están sin metadata, están feas, los espacios» y «la página que te
/// aparece justo antes de lanzar Delta está muy fea»), medido y tocado en la muestra (`-demo-games`).
final class GamesPolishUITests: XCTestCase {
    private func launch(_ extra: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-games", "-demo-tab", "4"] + extra
        app.launch()
        return app
    }

    private func text(_ app: XCUIApplication, _ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    /// La página de una consola: su nombre junto a «‹», a la misma altura y sin «N juegos» debajo en otra letra.
    func testConsoleTitleSitsBesideBack() {
        let app = launch(["-demo-games-console", "portables"])
        let bar = app.navigationBars.firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 60))   // la primera apertura en frío del SE tarda
        let title = bar.staticTexts["Portátiles"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "el nombre de la consola en la barra")
        let back = bar.buttons.firstMatch
        XCTAssertLessThanOrEqual(abs(title.frame.midY - back.frame.midY), 2, "el título y «‹» en el mismo renglón")
        XCTAssertLessThan(title.frame.minX, app.windows.firstMatch.frame.midX, "a la izquierda, junto a «‹»")
        XCTAssertFalse(bar.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "juegos")).firstMatch.exists, "sin subtítulo")
        // Tocar un juego abre su ficha y «‹» regresa.
        let game = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Pokémon Esmeralda")).firstMatch
        XCTAssertTrue(game.waitForExistence(timeout: 5))
        game.tap()
        XCTAssertTrue(app.staticTexts["Detalles"].waitForExistence(timeout: 5), "abrió la ficha")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5), "regresó a la consola")
    }

    /// La ficha trae lo que la TV sabe del juego, con los márgenes parejos.
    func testGameCardShowsWhatTheTVKnows() {
        let app = launch(["-demo-game", "emerald"])
        let about = text(app, "Recorre Hoenn")
        XCTAssertTrue(about.waitForExistence(timeout: 20), "de qué trata")
        XCTAssertTrue(text(app, "Portátiles · 2004 · Rol").exists, "la línea de datos con el año y el género")
        let details = app.staticTexts["Detalles"]
        XCTAssertTrue(details.exists)
        XCTAssertTrue(text(app, "Game Freak").exists, "el estudio")
        let window = app.windows.firstMatch.frame
        let play = app.buttons["Jugar"]
        XCTAssertTrue(play.exists)
        let left = play.frame.minX
        XCTAssertEqual(about.frame.minX, left, accuracy: 1, "de qué trata alinea con «Jugar»")
        XCTAssertEqual(details.frame.minX, left, accuracy: 1, "«Detalles» alinea con «Jugar»")
        // El botón y el corazón llenan el renglón: lo que sobra a la derecha es el mismo margen de la izquierda.
        let more = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Más")).allElementsBoundByIndex
            .map(\.frame).filter { abs($0.midY - play.frame.midY) < 4 }.map(\.maxX).max() ?? play.frame.maxX
        XCTAssertEqual(window.maxX - more, left - window.minX, accuracy: 1, "márgenes iguales a los lados")
        let fold = app.buttons["game-about-more"]
        if fold.exists {   // «más» solo si de verdad se corta
            fold.tap()
            XCTAssertTrue(app.buttons["game-about-more"].waitForExistence(timeout: 3))
        }
    }

    /// Un juego sin ficha en la TV (una TV de antes): sin huecos ni «Detalles» vacío.
    func testGameWithoutFactsHasNoHoles() {
        let app = launch(["-demo-game", "mkds"])
        XCTAssertTrue(app.staticTexts["Detalles"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["game-about-more"].exists)
        XCTAssertTrue(text(app, "Dónde").exists, "Detalles trae lo que sí se sabe")
    }

    /// El telón antes de abrir la app de consola: la caja al centro, el nombre y «Abriendo Delta…»; «Cerrar» regresa.
    func testCurtainSaysWhatHappens() {
        let app = launch(["-demo-game", "emerald", "-demo-game-launch", "-demo-game-hold", "-demo-engines"])
        let opening = text(app, "Abriendo Delta")
        XCTAssertTrue(opening.waitForExistence(timeout: 20), "dice qué pasa ahora")
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(opening.frame.midX, window.midX, accuracy: 2, "al centro")
        XCTAssertTrue(text(app, "con Delta").exists, "con qué app se abre")
        let close = app.buttons["Cerrar"]
        XCTAssertGreaterThanOrEqual(close.frame.height, 44)
        close.tap()
        XCTAssertTrue(app.staticTexts["Detalles"].waitForExistence(timeout: 5), "regresó a la ficha")
    }
}
