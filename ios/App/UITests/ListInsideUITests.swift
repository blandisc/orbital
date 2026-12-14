import XCTest

/// BA-G y LI-A (Fer, 14 dic 2026, como en la TV), con toques:
/// - En Género se eligen varios y «Todos · Cualquiera» cambia lo que dice debajo (y lo que se pide a TMDB).
/// - Una lista abierta (Navidad) enseña su nombre grande arriba, a la orilla de los pósters, y lo pasa a la barra al bajar.
final class ListInsideUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func testVariosGenerosConTodosOCualquiera() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-appearance", "dark", "-demo-tab", "2", "-demo-open", "filter-genre"]
        app.launch()
        let comedy = app.buttons["filter-genre-comedia"]
        XCTAssertTrue(comedy.waitForExistence(timeout: 25), "el cajón abre en Género")
        // Con uno solo no hay «Todos · Cualquiera»: aparece debajo de los géneros cuando hay dos o más marcados (como la TV).
        comedy.tap()
        XCTAssertFalse(app.buttons["Cualquiera"].waitForExistence(timeout: 2), "con un género, sin selector")
        let drama = app.buttons["filter-genre-drama"]
        XCTAssertTrue(drama.waitForExistence(timeout: 5))
        drama.tap()
        let all = app.staticTexts["Que tenga todos a la vez"]
        XCTAssertTrue(all.waitForExistence(timeout: 5), "de entrada, «Todos»")
        let any = app.buttons["Cualquiera"]
        XCTAssertTrue(any.waitForExistence(timeout: 5), "el selector «Todos · Cualquiera» bajo los géneros")
        XCTAssertGreaterThan(any.frame.minY, drama.frame.maxY, "debajo de los géneros, no arriba")
        any.tap()
        XCTAssertTrue(app.staticTexts["Que tenga al menos uno"].waitForExistence(timeout: 5), "con «Cualquiera» basta uno")
        shot(app, "genero-cualquiera")
        app.buttons["Todos"].tap()
        XCTAssertTrue(all.waitForExistence(timeout: 5), "y de regreso a «Todos»")
        // «No quiero» no tiene «Todos · Cualquiera» (lo que quitas, se quita siempre).
        app.buttons["No quiero"].tap()
        XCTAssertFalse(app.buttons["Cualquiera"].waitForExistence(timeout: 2))
        app.buttons["Quiero"].tap()
        XCTAssertTrue(app.buttons["Cualquiera"].waitForExistence(timeout: 5))
        // Quitar uno de los dos: el selector se va.
        drama.tap()
        XCTAssertFalse(app.buttons["Cualquiera"].waitForExistence(timeout: 2), "con uno solo otra vez, sin selector")
    }

    func testUnaListaPorDentro() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-appearance", "dark", "-demo-list", "season:navidad"]
        app.launch()
        let title = app.staticTexts["list-inside-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 25), "el nombre grande de la lista")
        XCTAssertEqual(title.label, "Navidad")
        // Letra de título: más alta que la del renglón de la barra (cardTitle), y en el margen de la pantalla.
        XCTAssertGreaterThan(title.frame.height, 30, "el nombre va en letra de título, no chico")
        XCTAssertEqual(title.frame.minX, 16, accuracy: 8, "en el margen, como los pósters")
        shot(app, "lista-navidad")
        // Al bajar, el nombre sale de la pantalla y pasa a la barra de arriba.
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -400)))
        sleep(1)
        XCTAssertTrue(app.navigationBars.staticTexts["Navidad"].waitForExistence(timeout: 5), "el nombre en la barra al bajar")
        shot(app, "lista-navidad-abajo")
    }
}
