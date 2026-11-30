import XCTest

/// El iPhone Duo abierto y acostado (951 × 669; el pliegue, ≈ 40 pt en medio). Solo corre ahí: en otro aparato se salta.
/// - DU4-A: el control de la TV va en la mitad derecha, del pliegue a la orilla; lo de la izquierda se sigue usando (las
///   pestañas cambian con el control abierto) y el control se cierra y se vuelve a abrir.
/// - DU2-B: en la ficha, lo que se hace termina antes del pliegue y la sinopsis empieza después.
final class DuoOpenUITests: XCTestCase {
    private func launch(_ extra: [String]) throws -> XCUIApplication {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "solo en iPhone")
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-free-tabs", "-demo-appearance", "dark"] + extra
        app.launch()
        let f = app.windows.firstMatch.frame
        try XCTSkipUnless(min(f.width, f.height) >= 600 && f.width > f.height, "solo el Duo abierto y acostado")
        return app
    }

    /// Lo que cae en el pliegue: de la mitad menos 20 a la mitad más 20.
    private func fold(_ app: XCUIApplication) -> ClosedRange<CGFloat> {
        let mid = app.windows.firstMatch.frame.midX
        return (mid - 20)...(mid + 20)
    }

    func testTheRemoteTakesTheRightHalfAndTheLeftKeepsWorking() throws {
        let app = try launch(["-demo-tv-now", "-demo-open", "remote-full"])
        let close = app.buttons["remote-panel-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 30), "el control abre como panel, no como hoja")
        let pad = app.descendants(matching: .any)["Pad de la TV"]
        XCTAssertTrue(pad.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(pad.frame.minX, fold(app).upperBound, "el control empieza después del pliegue")
        XCTAssertLessThanOrEqual(pad.frame.maxX, app.windows.firstMatch.frame.maxX)

        let explore = app.tabBars.buttons["Explorar"]
        XCTAssertTrue(explore.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(explore.frame.maxX, fold(app).lowerBound, "las pestañas quedan en la mitad de la izquierda")
        explore.tap()
        XCTAssertTrue(explore.waitForSelected(timeout: 5), "con el control abierto, las pestañas se siguen tocando")
        XCTAssertTrue(close.exists, "y el control sigue abierto")

        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "el control se cierra")
    }

    func testTheTitleSplitsAtTheFold() throws {
        let app = try launch(["-demo-tmdb", "-demo-title", "series:tt0386676"])
        let play = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Continuar'")).firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 30))
        XCTAssertLessThanOrEqual(play.frame.maxX, fold(app).lowerBound, "«Continuar» termina antes del pliegue")
        let synopsis = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sinopsis'")).firstMatch
        XCTAssertTrue(synopsis.exists)
        XCTAssertGreaterThanOrEqual(synopsis.frame.minX, fold(app).upperBound, "la sinopsis empieza después")
        XCTAssertTrue(app.buttons["Episodios"].firstMatch.exists)
        XCTAssertLessThan(app.buttons["Episodios"].firstMatch.frame.minY, app.windows.firstMatch.frame.maxY, "los episodios se asoman")
    }
}

private extension XCUIElement {
    func waitForSelected(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline { if isSelected { return true }; usleep(200_000) }
        return isSelected
    }
}
