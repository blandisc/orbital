import XCTest

/// El reproductor gira con el teléfono y «Bloquear» congela el giro hasta desbloquear.
final class PlayerRotationUITests: XCTestCase {
    private func isLandscape(_ app: XCUIApplication) -> Bool {
        let frame = app.windows.firstMatch.frame
        return frame.width > frame.height
    }

    private func wait(_ app: XCUIApplication, landscape: Bool, timeout: TimeInterval = 6) -> Bool {
        waitUntil(timeout) { isLandscape(app) == landscape }
    }

    func testThePlayerFollowsTheDeviceAndTheLockFreezesIt() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        waitUntil(30) { !app.descendants(matching: .any)["player-loading"].exists && !app.buttons["Cargando"].exists }   // ya suena
        XCTAssertTrue(wait(app, landscape: false), "abre como está el teléfono (vertical)")

        XCUIDevice.shared.orientation = .landscapeLeft
        _ = wait(app, landscape: true, timeout: 3)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(wait(app, landscape: false), "al poner el teléfono vertical, el video se pone vertical")

        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(wait(app, landscape: true), "y vuelve a horizontal")

        if !app.buttons["player-more"].waitForExistence(timeout: 2) { app.tap() }
        XCTAssertTrue(app.buttons["player-more"].waitForExistence(timeout: 5))
        app.buttons["player-more"].tap()   // en horizontal, Bloquear va en el «⋯»
        let lock = app.buttons["player-lock"]
        XCTAssertTrue(lock.waitForExistence(timeout: 5))
        lock.tap()
        lock.waitForDisappearance(timeout: 3)
        XCUIDevice.shared.orientation = .portrait
        sleep(3)   // espera-fija: se mira 3 s que NO gire (bloqueado)
        XCTAssertTrue(isLandscape(app), "bloqueado no gira")

        app.tap()   // la cápsula de arriba vuelve, ahora con «Desbloquear»
        let unlock = app.buttons["player-unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        unlock.tap()
        XCTAssertTrue(wait(app, landscape: false), "al desbloquear sigue al teléfono")
    }
}
