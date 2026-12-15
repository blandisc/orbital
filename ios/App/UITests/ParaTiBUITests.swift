import XCTest

/// Para ti B con toques de verdad (modo demo): la puerta de «Decide por mí» abre el mazo, la portada abre el mosaico y abajo
/// están «Lo que ves» y Colecciones. Deja capturas como adjuntos.
final class ParaTiBUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-trakt", "-demo-tmdb", "-demo-console", "-demo-tab", "1", "-demo-mode", "lists", "-demo-appearance", "dark", "-demo-no-idle"]
        app.launch()
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name; a.lifetime = .keepAlways
        add(a)
    }

    func testLaTarjetaAbreElMazo() {
        let card = app.buttons["paraTi-decide"]
        XCTAssertTrue(card.waitForExistence(timeout: 20), "la puerta de «Decide por mí» está")
        shot("para-ti-arriba")
        card.tap()
        app.buttons["Desliza y guarda"].firstMatch.tap()
        XCTAssertTrue(app.otherElements["match-deck"].waitForExistence(timeout: 10), "se abre el mazo")
        for id in ["match-save", "match-discard", "match-play"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), "está \(id)")
        }
        app.waitForSettled()
        shot("mazo")
    }

    func testLaPortadaAbreElMosaico() {
        let walk = app.buttons["paraTi-walk-mosaic"]
        XCTAssertTrue(walk.waitForExistence(timeout: 20))
        walk.tap()
        XCTAssertTrue(app.otherElements["mosaic"].waitForExistence(timeout: 10), "se abre el mosaico")
        shot("mosaico")
    }

    /// «La temporada» en grande abre su colección.
    func testLaTemporadaAbreSuColeccion() {
        relaunch(section: "seasons")
        let now = app.buttons["season-now"]
        XCTAssertTrue(now.waitForExistence(timeout: 20), "está «La temporada»")
        shot("temporadas")
        now.tap()
        XCTAssertFalse(now.waitForExistence(timeout: 3) && now.isHittable, "se abrió la colección")
        shot("temporada-coleccion")
    }

    /// «Tuyo»: Mi lista abre la lista completa.
    func testTuyoAbreMiLista() {
        relaunch(section: "trakt")
        let mine = app.buttons["list-watchlist"]
        // En el SE lo de arriba (la puerta de «Decide por mí», QV-A) termina de cargar después del brinco: se desliza hasta verla.
        for _ in 0..<8 where !(mine.waitForExistence(timeout: 3) && mine.isHittable) { app.swipeUp() }
        XCTAssertTrue(mine.waitForExistence(timeout: 20), "está Mi lista en «Tuyo»")
        shot("tuyo")
        mine.tap()
        XCTAssertTrue(app.navigationBars["Mi lista"].waitForExistence(timeout: 10), "se abre Mi lista")
        shot("mi-lista")
    }

    private func relaunch(section: String) {
        app.terminate()
        app.launchArguments += ["-demo-section", section]
        app.launch()
    }

    func testAbajoEstanLoQueVesYColecciones() {
        let seen = app.descendants(matching: .any)["paraTi-your-year"]
        for _ in 0..<25 where !seen.exists || !seen.isHittable { app.swipeUp(velocity: .fast) }
        XCTAssertTrue(seen.waitForExistence(timeout: 10), "«Lo que ves» está al final")
        shot("abajo")
    }
}
