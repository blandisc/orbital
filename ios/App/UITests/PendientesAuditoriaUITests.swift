import XCTest

/// Lo que la auditoría del 9 dic 2026 dejó sin tocar: la Biblioteca sin Trakt, «Decide por mí» sin red y la repisa de una
/// colección, cada una con su salida.
final class PendientesAuditoriaUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle"] + extra
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    /// Sin Trakt la Biblioteca sigue siendo filas: lo de este iPhone a la vista y nada cortado.
    func testBibliotecaSinTrakt() {
        let app = launch(["-demo-tab", "3"])
        XCTAssertTrue(app.navigationBars.staticTexts["Biblioteca"].firstMatch.waitForExistence(timeout: 25), "abre la Biblioteca, no la bienvenida")
        XCTAssertTrue(app.buttons["library-place-downloads"].waitForExistence(timeout: 10), "«En este iPhone» a la vista")
        shot(app, "biblioteca-sin-trakt")
    }

    /// Sin red, «Decide por mí» sigue arriba de Explorar y al tocarlo dice qué pasa y cómo reintentar.
    func testDecideSinRed() {
        let app = launch(["-demo-trakt", "-demo-offline", "-demo-tab", "1"])
        let door = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Decide por mí'")).firstMatch
        XCTAssertTrue(door.waitForExistence(timeout: 25), "la puerta sigue sin red")
        door.tap()
        XCTAssertTrue(app.buttons["Reintentar"].waitForExistence(timeout: 15), "sin red: «Reintentar»")
        shot(app, "decide-sin-red")
        app.descendants(matching: .any).matching(identifier: "decide-close").firstMatch.tap()
        XCTAssertTrue(door.waitForExistence(timeout: 5), "al cerrar, de vuelta en Explorar")
    }
}
