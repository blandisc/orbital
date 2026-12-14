import XCTest

/// Fer, 13 dic 2026: «por qué me pones español con subtítulos en español como default». Con audio latino arranca solo con los
/// carteles; si tú pones los subtítulos completos en español, sales y das «Continuar», siguen ahí.
/// Necesita el video de prueba (audio latino e inglés; subtítulos completos y carteles en español) copiado a
/// `tmp/demo-downloads/tt1160419/tt1160419.mkv` del simulador; sin él, se salta.
final class SubtitleContinueUITests: XCTestCase {
    private let args = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-downloads", "-demo-play-download", "tt1160419", "-demo-subs", "es"]

    private func openDock(_ app: XCUIApplication) -> XCUIElement {
        let subtitles = app.buttons["player-next-subtitle"]
        for _ in 0..<3 where !app.buttons["subtitle-dock-done"].exists {
            if !(subtitles.exists && subtitles.isHittable) { app.tap(); _ = subtitles.waitForExistence(timeout: 3) }
            if subtitles.exists && subtitles.isHittable { subtitles.tap() }
            _ = app.buttons["subtitle-dock-done"].waitForExistence(timeout: 3)
        }
        return app.buttons["subtitle-dock-versions"]
    }

    func testYourFullSpanishSubtitlesStayAfterContinue() throws {
        let app = XCUIApplication()
        app.launchArguments = args + ["-demo-persist-fresh"]   // de cero: nada guardado de otra corrida
        app.launch()
        sleep(5)
        let spanish = openDock(app)
        try XCTSkipUnless(spanish.waitForExistence(timeout: 8), "sin el video de prueba en el simulador")
        // Con audio latino y nada guardado, la regla pone solo los carteles (la queja de Fer).
        XCTAssertTrue(spanish.label.contains("forzados"), "arranca solo con los carteles: \(spanish.label)")
        app.buttons["subtitle-dock-previous"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'subtitle-dock-versions' AND NOT (label CONTAINS 'forzados')")).firstMatch
            .waitForExistence(timeout: 5), "tocar «Subtítulo anterior» pone los completos")
        app.buttons["subtitle-dock-done"].tap()
        let full = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Subtítulo completo en español'")).firstMatch
        XCTAssertTrue(full.waitForExistence(timeout: 8), "se ven los completos")
        // Los controles siguen respondiendo después de la tarjeta.
        let close = app.buttons["player-close"]
        if !(close.exists && close.isHittable) { app.tap() }
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable, "un toque trae los controles")
        close.tap()
        sleep(2)
        app.terminate()
        // «Continuar»: el mismo título otra vez, con lo guardado.
        app.launchArguments = args + ["-demo-persist"]
        app.launch()
        XCTAssertTrue(full.waitForExistence(timeout: 20), "al volver siguen los completos que pusiste")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'CARTEL'")).firstMatch.exists, "no los carteles")
    }
}
