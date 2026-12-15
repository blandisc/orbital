import XCTest

/// Tocar un título sugerido (saga, «Más como esto») abre SU ficha, y «Atrás» regresa a la de donde se salió. En cualquier
/// ancho: iPhone, Duo abierto o cerrado, iPad y Mac (Fernando, 4 dic 2026: «intentas abrir cualquier sugerencia y te regresa
/// a la película o serie de la que salió»).
final class RelatedTitlesUITests: XCTestCase {
    private func launch(_ extra: [String] = ["-demo-title", "series:tt0386676"]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-free-tabs", "-demo-appearance", "dark", "-demo-tmdb", "-net-latency", "-net-latency-ms", "1500"] + extra
        app.launch()
        return app
    }

    /// El póster sugerido con ese nombre, deslizando la ficha hasta que se vea.
    private func poster(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        let element = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        for _ in 0..<12 where !(element.exists && element.isHittable) {
            let tab = app.buttons["Más como esto"].firstMatch
            if tab.exists && tab.isHittable && !element.exists { tab.tap() }
            app.swipeUp()
        }
        return element
    }

    /// Después de tocar la sugerencia, su póster deja de estar a la vista (la ficha de donde se salió queda debajo) y sigue sin
    /// estarlo unos segundos después: ni se quedó donde estaba ni empujó la ficha nueva y la sacó de inmediato.
    private func assertOpened(_ app: XCUIApplication, _ tapped: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let gone = NSPredicate { _, _ in !tapped.exists || !tapped.isHittable }
        let wait = XCTNSPredicateExpectation(predicate: gone, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [wait], timeout: 25), .completed, "la sugerencia abre su propia ficha", file: file, line: line)
        for _ in 0..<6 {
            usleep(500_000)   // espera-fija: se mira 3 s que la ficha nueva se quede (que NO regrese)
            XCTAssertFalse(tapped.exists && tapped.isHittable, "y se queda ahí (no regresa a la ficha de donde salió)", file: file, line: line)
        }
    }

    func testASuggestionOpensItsOwnFichaAndBackReturns() throws {
        let app = launch()
        XCTAssertTrue(app.staticTexts["La Oficina"].firstMatch.waitForExistence(timeout: 30) || app.navigationBars.firstMatch.waitForExistence(timeout: 5))
        let suggestion = poster(app, "Succession")
        XCTAssertTrue(suggestion.exists, "la ficha trae «Succession» entre lo sugerido")
        suggestion.tap()
        // Su ficha: un título nuevo (en el iPhone, también la flecha de «Atrás»); nunca la misma de antes.
        assertOpened(app, suggestion)
        let title = app.staticTexts["Succession"].firstMatch
        let back = app.navigationBars.buttons.firstMatch
        if back.exists && back.isHittable && !app.buttons["title-panel-close"].exists {
            back.tap()
            XCTAssertTrue(app.staticTexts["La Oficina"].firstMatch.waitForExistence(timeout: 10), "«Atrás» vuelve a la ficha original")
        }
    }

    /// Lo mismo, pero llegando a la ficha como se llega de verdad: tocando un póster de Inicio (con el zoom).
    func testASuggestionOpensFromAFichaOpenedByTappingAPoster() throws {
        let app = launch([])
        let first = app.buttons["title-link"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 30), "Inicio trae pósters")
        first.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Continuar' OR label BEGINSWITH 'Ver'")).firstMatch.waitForExistence(timeout: 20), "abre la primera ficha")
        let heading = app.staticTexts.matching(NSPredicate(format: "label == 'La saga'")).firstMatch
        for _ in 0..<10 where !heading.exists { app.swipeUp() }
        let suggestion = poster(app, "Succession")
        XCTAssertTrue(suggestion.exists, "la ficha trae «Succession» entre lo sugerido")
        suggestion.tap()
        assertOpened(app, suggestion)
    }
}
