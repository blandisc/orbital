import XCTest

/// Lo que se rompió el 28 oct en el reproductor, probado con la app de verdad: un pellizco leve no recorta el video y volver de
/// segundo plano deja el reproductor vivo (con su botón, no una pantalla negra).
final class PlayerHardeningUITests: XCTestCase {
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-demo-player-portrait", "-player-ipod", ""]   // sin el modo iPod que haya quedado de otra prueba
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        // Ya suena: se fue la carga y los controles se escondieron solos.
        waitUntil(30) { !app.descendants(matching: .any)["player-loading"].exists && !app.buttons["Cargando"].exists }
        app.buttons["player-close"].waitForDisappearance(timeout: 10)
        return app
    }

    /// Parado no hay zoom (Fernando, 21 nov 2026: «hacia arriba no tiene mucho sentido porque hace como un zoom raro»): abrir los
    /// dedos no recorta y el «⋯» no ofrece «Imagen».
    func testPinchInPortraitDoesNotCrop() {
        let app = launch()
        app.buttons["player-close"].waitForDisappearance(timeout: 6)   // que se escondan los controles
        app.pinch(withScale: 2, velocity: 1)
        if !app.buttons["player-more"].waitForExistence(timeout: 2) { app.tap() }
        app.buttons["player-more"].tap()
        XCTAssertTrue(app.buttons["player-speed"].waitForExistence(timeout: 5), "el «⋯» abierto")
        XCTAssertFalse(app.buttons["player-zoom"].exists, "parado no hay «Imagen»")
    }

    func testBackFromBackgroundThePlayerIsStillThere() {
        let app = launch()
        XCUIDevice.shared.press(.home)
        sleep(3)   // espera-fija: un rato fuera de la app (lo que se prueba es volver)
        app.activate()
        app.waitForSettled(timeout: 10)
        if !app.buttons["player-close"].exists { app.tap() }   // trae los controles
        XCTAssertTrue(app.buttons["player-close"].waitForExistence(timeout: 5), "el reproductor sigue abierto")
        let bigButton = app.buttons["Pausa"].exists || app.buttons["Seguir viendo"].exists || app.buttons["Cargando"].exists
        XCTAssertTrue(bigButton, "el botón grande está (play, pausa o carga), no una pantalla vacía")
    }
}
