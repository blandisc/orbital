import XCTest

/// BA-G y LI-A (Fer, 14 dic 2026, como en la TV), con toques:
/// - En Género se eligen varios y «Todos · Cualquiera» cambia lo que dice debajo (y lo que se pide a TMDB).
/// - Una lista abierta (Navidad) enseña su nombre grande arriba, a la orilla de los pósters, y lo pasa a la barra al bajar.
final class ListInsideUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// Una opción de un selector por su nombre. `app.buttons["Cualquiera"]` también encuentra los mosaicos cuyo valor es
    /// «Cualquiera» (Época, Tiempo…) y tocaba otro.
    private func option(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    /// Marca un género con un solo toque, ya con el cajón quieto (un toque mientras la hoja aún sube se perdía: en el 17 Pro,
    /// 14 dic 2026, solo quedaba Drama y no salía el selector), y comprueba que quedó marcado.
    private func mark(_ tile: XCUIElement) -> Bool {
        final class Last { var frame = CGRect.null }
        let last = Last()
        let still = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let now = tile.frame
            defer { last.frame = now }
            return tile.isHittable && now == last.frame   // el mismo lugar en dos lecturas seguidas
        }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [still], timeout: 10), .completed, "el cajón se quedó quieto")
        tile.tap()
        let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: tile)
        return XCTWaiter().wait(for: [on], timeout: 3) == .completed
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func testVariosGenerosConTodosOCualquiera() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-appearance", "dark", "-demo-tmdb", "-demo-tab", "2", "-demo-open", "filter-genre"]
        app.launch()
        let comedy = app.buttons["filter-genre-comedia"]
        XCTAssertTrue(comedy.waitForExistence(timeout: 25), "el cajón abre en Género")
        // Con uno solo no hay «Todos · Cualquiera»: aparece debajo de los géneros cuando hay dos o más marcados (como la TV).
        XCTAssertTrue(mark(comedy), "Comedia marcada")
        XCTAssertFalse(option(app, "Cualquiera").waitForExistence(timeout: 2), "con un género, sin selector")
        let drama = app.buttons["filter-genre-drama"]
        XCTAssertTrue(drama.waitForExistence(timeout: 5))
        XCTAssertTrue(mark(drama), "Drama marcado")
        let all = app.staticTexts["Que tenga todos a la vez"]
        XCTAssertTrue(all.waitForExistence(timeout: 5), "de entrada, «Todos»")
        let any = option(app, "Cualquiera")
        XCTAssertTrue(any.waitForExistence(timeout: 5), "el selector «Todos · Cualquiera» bajo los géneros")
        XCTAssertGreaterThan(any.frame.minY, drama.frame.maxY, "debajo de los géneros, no arriba")
        // Va al pie de los géneros: se sube la hoja para que no quede bajo «Ver resultados».
        let middle = app.windows.firstMatch.frame.midY
        if any.frame.midY > middle {
            let from = drama.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: middle - any.frame.midY)))
        }
        app.waitForSettled(timeout: 5)
        shot(app, "genero-todos")
        let results = app.buttons["filter-results"]
        // Primero que llegue la cuenta de «Todos» (antes de eso el botón dice «Ver resultados» y comparar no probaba nada).
        let counted = expectation(for: NSPredicate(format: "label MATCHES %@", ".*[0-9].*"), evaluatedWith: results)
        wait(for: [counted], timeout: 10)
        XCTAssertNotEqual(results.label, "Ver 9,600 resultados", "con «Todos» no es lo de «Cualquiera»")
        any.tap()
        XCTAssertTrue(app.staticTexts["Que tenga al menos uno"].waitForExistence(timeout: 5), "con «Cualquiera» basta uno")
        // Lo que se pide cambia: la demo contesta 2,400 por búsqueda cuando los géneros van con «|» (películas y series, cada
        // una en lo de antes y lo reciente: cuatro búsquedas).
        XCTAssertTrue(results.wait(for: \.label, toEqual: "Ver 9,600 resultados", timeout: 10), "«Cualquiera» pide con «|»: \(results.label)")
        shot(app, "genero-cualquiera")
        option(app, "Todos").tap()
        XCTAssertTrue(all.waitForExistence(timeout: 5), "y de regreso a «Todos»")
        // «No quiero» no tiene «Todos · Cualquiera» (lo que quitas, se quita siempre).
        option(app, "No quiero").tap()
        XCTAssertFalse(option(app, "Cualquiera").waitForExistence(timeout: 2))
        option(app, "Quiero").tap()
        XCTAssertTrue(option(app, "Cualquiera").waitForExistence(timeout: 5))
        // Quitar uno de los dos: el selector se va.
        drama.tap()
        XCTAssertFalse(option(app, "Cualquiera").waitForExistence(timeout: 2), "con uno solo otra vez, sin selector")
    }

    func testUnaListaPorDentro() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-appearance", "dark", "-demo-tab", "1", "-demo-list", "season:navidad"]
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
        XCTAssertTrue(app.navigationBars.staticTexts["Navidad"].waitForExistence(timeout: 5), "el nombre en la barra al bajar")
        shot(app, "lista-navidad-abajo")
    }
}
