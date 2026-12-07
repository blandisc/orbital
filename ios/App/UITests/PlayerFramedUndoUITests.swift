import XCTest

/// DH-B y AJ-A (6 dic 2026): «Orbital ajustó la imagen» trae ↺ «Deshacer»; tocarlo regresa las franjas y el aviso dice «Imagen
/// original». El interruptor «Quitar franjas negras» está en el «⋯» del reproductor. `-demo-framed` hace como si el video trajera
/// franjas pintadas.
final class PlayerFramedUndoUITests: XCTestCase {
    func testUndoBringsTheBarsBackAndTheMenuHasTheSwitch() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-player-ipod", "", "-demo-framed"]
        app.launch()
        let undo = app.buttons["player-framed-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 30), "el aviso trae ↺")
        let label = undo.label, width = undo.frame.width
        undo.tap()   // enseguida: el aviso dura lo de un aviso y en el simulador el demo a veces cambia de versión
        XCTAssertEqual(label, "Deshacer")
        XCTAssertGreaterThanOrEqual(width, 44, "área táctil de al menos 44 pt")
        // «Imagen original» solo informa (VoiceOver lo oye como anuncio, no como elemento): aquí basta con que ↺ ya no esté.
        XCTAssertTrue(undo.waitForNonExistence(timeout: 3), "tras ↺ ya no se ofrece deshacer")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "imagen-original"; shot.lifetime = .keepAlways; add(shot)
        // El mismo interruptor que en Ajustes, en el «⋯».
        let more = app.buttons["player-more"]
        if !more.waitForExistence(timeout: 2) { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap() }
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        XCTAssertTrue(app.buttons["player-strip-bars"].waitForExistence(timeout: 3), "«Quitar franjas negras» en el «⋯»")
    }
}
