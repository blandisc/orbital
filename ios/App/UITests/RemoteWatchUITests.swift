import XCTest

/// El control se acomoda a lo que ves (Fernando, 26 nov 2026: IV-A, IV-B y CT-A de docs/producto/control-iphone/), con
/// toques de verdad contra la TV de mentira (`DemoTVWatch`):
/// - SB1-A (30 nov 2026): una tecla «Audio y subtítulos» (y Versión) abre «Cómo lo ves»; ya no cambia de pista con un toque.
/// - IV-A: elegir en la hoja cambia la pista, y una versión se pone en la TV.
/// - SB2-B y SB3-A: los subtítulos de la TV (`DemoTVSubtitles`): ponerlos, la lista completa, «Este no quedó», «Ajustar tiempo».
/// - El control no repite lo enfocado en la TV (CT-A quitada, 29 nov 2026: ya se ve en la pantalla grande).
final class RemoteWatchUITests: XCTestCase {
    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-appearance", "dark"] + extra
        app.launch()
        return app
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

    /// Abre «Cómo lo ves» con la tecla «Audio y subtítulos».
    private func openSheet(_ extra: [String] = []) -> XCUIApplication {
        let app = launch(["-demo-tv-horror", "-demo-open", "remote-full"] + extra)
        let key = app.buttons["remote-subtitles"]
        XCTAssertTrue(key.waitForExistence(timeout: 20), "la tecla «Audio y subtítulos»")
        key.tap()
        XCTAssertTrue(app.staticTexts["Cómo lo ves"].waitForExistence(timeout: 5), "un toque abre la hoja")
        return app
    }

    /// Espera a que un renglón quede elegido (la ✓: VoiceOver lo dice «seleccionado»).
    private func waitSelected(_ element: XCUIElement, _ message: String) {
        expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: element)
        waitForExpectations(timeout: 8)
        XCTAssertTrue(element.isSelected, message)
    }

    /// SB1-A (30 nov 2026): una sola tecla «Audio y subtítulos», como la pausa de la TV, sin el idioma escrito.
    func testOneKeyForAudioAndSubtitles() {
        let app = launch(["-demo-tv-horror", "-demo-open", "remote-full"])
        let key = app.buttons["remote-subtitles"]
        XCTAssertTrue(key.waitForExistence(timeout: 20))
        XCTAssertEqual(key.label, "Audio y subtítulos")
        XCTAssertFalse(app.buttons["remote-audio"].exists, "ya no hay tecla de idioma aparte")
        XCTAssertTrue(app.buttons["remote-version"].exists, "y Versión")
        XCTAssertFalse(app.buttons["remote-options"].exists, "una película no lleva Episodios")
        // Las teclas de la fila, del mismo alto y alineadas (un nombre largo no la parte desigual).
        let keys = ["remote-subtitles", "remote-version"].map { app.buttons[$0].frame }
        XCTAssertLessThan(abs(keys[0].height - keys[1].height), 1, "la fila mide parejo: \(keys)")
        XCTAssertLessThan(abs(keys[0].midY - keys[1].midY), 1, "y comparte centro: \(keys)")
        key.tap()
        XCTAssertTrue(app.staticTexts["Cómo lo ves"].waitForExistence(timeout: 5), "un toque abre «Cómo lo ves»")
        XCTAssertFalse(app.staticTexts["Pad de la TV"].exists)
    }

    /// SB2-B y SB3-A: los mejores de tu idioma en la hoja; tocar uno lo pone en la TV y la hoja se queda; «Buscar más
    /// subtítulos» y «Más opciones» se abren y regresan; «Este no quedó» pone el siguiente; «Ajustar tiempo» va y vuelve.
    func testSubtitlesFromTheTV() {
        let app = openSheet()
        let best = any(app, "watch-sub-u:0ed77bd7f995")
        XCTAssertTrue(best.waitForExistence(timeout: 10), "los de internet, con su etiqueta")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Coincide con tu copia")).firstMatch.exists)
        // Márgenes iguales a los dos lados.
        let width = app.windows.firstMatch.frame.width
        XCTAssertLessThan(abs(best.frame.minX - (width - best.frame.maxX)), 2, "márgenes parejos: \(best.frame) en \(width)")
        best.tap()
        // El renglón es un solo elemento para VoiceOver: «Poniendo…» va en su letrero.
        expectation(for: NSPredicate(format: "label CONTAINS %@", "Poniendo…"), evaluatedWith: best)
        waitForExpectations(timeout: 2)
        waitSelected(best, "y luego la ✓")
        XCTAssertTrue(app.staticTexts["Cómo lo ves"].exists, "la hoja se queda abierta para probar otro (SB3-A)")

        // La lista completa y «Más opciones».
        any(app, "watch-subs-more").tap()
        XCTAssertTrue(app.staticTexts["Buscar más subtítulos"].waitForExistence(timeout: 5), "abre la lista completa")
        XCTAssertTrue(any(app, "watch-sub-u:fc50bb96c141").waitForExistence(timeout: 5), "con todos los de tu idioma (el cuarto también)")
        let options = any(app, "watch-subs-options")
        for _ in 0..<3 where !options.isHittable { app.swipeUp() }
        options.tap()
        XCTAssertTrue(app.staticTexts["Más opciones"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Para sordos")).firstMatch.exists, "los de sordos")
        XCTAssertTrue(app.staticTexts["Inglés"].exists, "y otros idiomas")
        any(app, "watch-subs-back").tap()
        XCTAssertTrue(app.staticTexts["Buscar más subtítulos"].waitForExistence(timeout: 5), "regresa a la lista")
        any(app, "watch-subs-back").tap()
        XCTAssertTrue(app.staticTexts["Cómo lo ves"].waitForExistence(timeout: 5), "y a «Cómo lo ves»")

        // «Este no quedó»: pone el siguiente.
        let reject = any(app, "watch-subs-reject")
        for _ in 0..<3 where !reject.isHittable { app.swipeUp() }
        reject.tap()
        waitSelected(any(app, "watch-sub-u:6cee1ffc7c85"), "«Este no quedó» pone el siguiente")

        // «Ajustar tiempo»: medio segundo después y de regreso.
        let later = any(app, "watch-subs-later")
        for _ in 0..<3 where !later.isHittable { app.swipeUp() }
        later.tap()
        XCTAssertTrue(app.staticTexts["0,5 s después"].waitForExistence(timeout: 5), "el tiempo, en palabras de la TV")
        any(app, "watch-subs-ontime").tap()
        XCTAssertTrue(app.staticTexts["A tiempo"].waitForExistence(timeout: 5), "«A tiempo» lo regresa")

        // «Sin subtítulos» también se pone desde aquí.
        let off = any(app, "watch-subs-no")
        for _ in 0..<3 where !off.isHittable { app.swipeDown() }
        off.tap()
        waitSelected(off, "sin subtítulos")
        XCTAssertFalse(any(app, "watch-subs-reject").exists, "sin subtítulos puestos no hay «Este no quedó»")
    }

    /// Sin nada en español, el aviso de la TV tal cual; si no pudo ponerlo, lo dice; una TV de antes enseña las pistas de siempre.
    func testWhenSomethingDoesNotComeOut() {
        var app = openSheet(["-demo-tv-subs", "none"])
        XCTAssertTrue(app.staticTexts["No hay en español; hay en inglés"].waitForExistence(timeout: 10), "el aviso de la TV")
        XCTAssertTrue(any(app, "watch-sub-u:88c8ede0238e").exists, "y lo que sí hay")
        app.terminate()

        app = openSheet(["-demo-tv-subs", "fail"])
        let one = any(app, "watch-sub-u:6cee1ffc7c85")
        XCTAssertTrue(one.waitForExistence(timeout: 10))
        one.tap()
        XCTAssertTrue(app.staticTexts["No pude bajar ese subtítulo (¿sin internet?)"].waitForExistence(timeout: 8), "lo que dijo la TV")
        XCTAssertFalse(one.isSelected, "sin ✓ falsa")
        app.terminate()

        app = openSheet(["-demo-tv-subs", "old"])
        XCTAssertTrue(any(app, "watch-subs-3").waitForExistence(timeout: 10), "una TV de antes: las pistas del video")
        XCTAssertFalse(any(app, "watch-subs-more").exists)
    }

    func testHowYouWatchStillChangesLanguageAndVersion() {
        let app = openSheet()
        XCTAssertTrue(any(app, "watch-audio-2").waitForExistence(timeout: 5), "con los idiomas")
        any(app, "watch-audio-2").tap()
        waitSelected(any(app, "watch-audio-2"), "cambia el audio")
        // Las versiones llegan de la TV: la primera es la que pondría ella.
        let first = any(app, "watch-version-0")
        for _ in 0..<5 where !(first.exists && first.isHittable) { app.swipeUp() }
        XCTAssertTrue(first.waitForExistence(timeout: 8), "las versiones de la TV")
        XCTAssertTrue(app.staticTexts["Ultra HD 4K"].exists, "con su calidad en palabras")
        // Hasta abajo, lo último se ve entero: no queda bajo la esquina redonda ni la barra de inicio (26 nov).
        for _ in 0..<3 { app.swipeUp() }
        let note = app.staticTexts["Cambia en la TV en el mismo minuto; la imagen se corta unos segundos."]
        XCTAssertTrue(note.exists, "la nota del pie")
        let bottom = app.windows.firstMatch.frame.maxY - 34
        XCTAssertLessThanOrEqual(note.frame.maxY, bottom, "lo último de la hoja no queda tapado: \(note.frame.maxY) > \(bottom)")
        any(app, "watch-version-1").tap()
        XCTAssertTrue(app.buttons["remote-subtitles"].waitForExistence(timeout: 6), "elegir una versión cierra la hoja")
        app.buttons["remote-subtitles"].tap()
        XCTAssertTrue(app.staticTexts["Cómo lo ves"].waitForExistence(timeout: 5))
        any(app, "watch-audio-1").tap()
        XCTAssertTrue(app.staticTexts["5.1 · 1080p"].waitForExistence(timeout: 6), "la TV quedó en la versión 1080p")
    }

    func testVersionKeyOpensTheSheet() {
        let app = launch(["-demo-tv-horror", "-demo-open", "remote-full"])
        let version = app.buttons["remote-version"]
        XCTAssertTrue(version.waitForExistence(timeout: 20))
        version.tap()
        XCTAssertTrue(app.staticTexts["Cómo lo ves"].waitForExistence(timeout: 5), "Versión abre la hoja, no el panel de la TV")
        XCTAssertFalse(app.descendants(matching: .any)["Pad de la TV"].isHittable, "sin el pad")
    }

    /// Fer, 29 nov 2026: con la TV en su Inicio sobre «Continuar viendo», el control repetía la misma tarjeta y no aporta.
    func testTheRemoteDoesNotRepeatWhatIsFocusedOnTheTV() {
        for focus in [["-demo-tv-focus"], ["-demo-tv-focus", "game"], []] {
            let app = launch(focus + ["-demo-open", "remote-idle"])
            XCTAssertTrue(app.descendants(matching: .any)["Pad de la TV"].waitForExistence(timeout: 30), "el pad (\(focus))")
            XCTAssertFalse(app.descendants(matching: .any)["remote-focus"].exists, "sin tarjeta de lo enfocado (\(focus))")
            XCTAssertFalse(app.staticTexts["En tu TV"].exists, "ni su «En tu TV» (\(focus))")
            app.terminate()
        }
    }
}
