import XCTest

/// Fer, 13 dic 2026: «por qué me pones español con subtítulos en español como default». Con audio latino arranca solo con los
/// carteles; si tú pones los subtítulos completos en español, sales y das «Continuar», siguen ahí.
/// Necesita el video de prueba (audio latino e inglés; subtítulos completos y carteles en español) copiado a
/// `tmp/demo-downloads/tt1160419/tt1160419.mkv` del simulador, y `TEST_RUNNER_ORBITAL_TEST_VIDEO=1`; sin eso, se salta.
final class SubtitleContinueUITests: XCTestCase {
    private let args = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-downloads", "-demo-play-download", "tt1160419", "-demo-subs", "es"]

    /// Abre «Audio y subtítulos». Si no abre, la prueba falla con una captura adjunta (antes se saltaba y escondía el fallo, como
    /// en el Duo abierto). Solo se salta si el runner no copió el video de prueba (`TEST_RUNNER_ORBITAL_TEST_VIDEO=1` al copiarlo).
    private func openDock(_ app: XCUIApplication) throws -> XCUIElement {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ORBITAL_TEST_VIDEO"] != nil,
                          "sin el video de prueba: cópialo al simulador y corre con TEST_RUNNER_ORBITAL_TEST_VIDEO=1")
        let subtitles = app.buttons["player-next-subtitle"]
        _ = subtitles.waitForExistence(timeout: 15)   // en el Duo abierto el video tarda más en salir
        for _ in 0..<5 where !app.buttons["subtitle-dock-done"].exists {
            if !(subtitles.exists && subtitles.isHittable) { app.tap(); _ = subtitles.waitForExistence(timeout: 3) }
            if subtitles.exists && subtitles.isHittable { subtitles.tap() }
            _ = app.buttons["subtitle-dock-done"].waitForExistence(timeout: 3)
        }
        let read = app.buttons["subtitle-dock-read"]
        if !read.waitForExistence(timeout: 8) {
            let a = XCTAttachment(screenshot: app.screenshot()); a.name = "no-abrio"; a.lifetime = .keepAlways; add(a)
            XCTFail("«Audio y subtítulos» no abrió (captura «no-abrio» adjunta)")
        }
        return read
    }

    /// Una captura para el informe (con `TEST_RUNNER_ORBITAL_SHOTS=<carpeta>`) y como adjunto.
    private func shot(_ app: XCUIApplication, _ name: String) {
        let screenshot = app.screenshot()
        let a = XCTAttachment(screenshot: screenshot); a.name = name; a.lifetime = .keepAlways; add(a)
        if let dir = ProcessInfo.processInfo.environment["ORBITAL_SHOTS"] {
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }

    private func value(_ element: XCUIElement) -> String { (element.value as? String) ?? "" }

    func testYourFullSpanishSubtitlesStayAfterContinue() throws {
        let app = XCUIApplication()
        app.launchArguments = args + ["-demo-persist-fresh"]   // de cero: nada guardado de otra corrida
        app.launch()
        sleep(5)
        let read = try openDock(app)
        XCTAssertTrue(app.buttons["subtitle-dock-signs"].waitForExistence(timeout: 8), "el video de prueba trae carteles en español")
        // Con audio latino y nada guardado, la regla pone solo los carteles (la queja de Fer), y la tarjeta lo dice con su nombre.
        XCTAssertTrue(value(read).contains("Solo carteles"), "arranca solo con los carteles: \(value(read))")
        app.buttons["subtitle-dock-es"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'subtitle-dock-versions'")).firstMatch
            .waitForExistence(timeout: 5), "tocar «Español» pone los completos")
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

    /// SI-A con OL-A (Fer, 14 dic 2026): arriba las pestañas «Audio» y «Subtítulos» con lo que tienes puesto; tocar una cambia
    /// la lista; se cambia el audio, los subtítulos, solo carteles y apagados sin salir de la tarjeta; Tiempo y Tamaño abren sus
    /// «−» «+».
    func testHearAndReadCard() throws {
        // `TEST_RUNNER_ORBITAL_LANDSCAPE=1`: la misma prueba acostado (la tarjeta va a la derecha del video).
        let landscape = ProcessInfo.processInfo.environment["ORBITAL_LANDSCAPE"] != nil
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        let tag = landscape ? "h-" : ""
        let app = XCUIApplication()
        app.launchArguments = args + ["-demo-persist-fresh"]
        app.launch()
        sleep(5)
        let read = try openDock(app), heard = app.buttons["subtitle-dock-heard"]
        XCTAssertTrue(app.buttons["subtitle-dock-signs"].waitForExistence(timeout: 8), "el video de prueba trae carteles en español")
        XCTAssertTrue(value(heard).contains("Latino"), "Audio: latino (\(value(heard)))")
        XCTAssertTrue(value(read).contains("Solo carteles"), "Subtítulos: solo carteles (\(value(read)))")
        // El porqué, en gris al final de la lista (de pie y completa; compacta o acostado no se ve).
        let screen = app.windows.firstMatch.frame.size
        if !landscape, screen.height >= 700 {
            XCTAssertTrue(app.staticTexts["Tu audio ya va en español"].exists, "el porqué al final de la lista")
        }
        shot(app, tag + "1-abrir")
        // Al menos un renglón entero a la vista, aunque el pie esté fijo (revisión de 943617024, punto 2).
        let off = app.buttons["subtitle-dock-off"].frame, card = app.descendants(matching: .any)["subtitle-dock-card"].frame
        XCTAssertTrue(card.insetBy(dx: -1, dy: -1).contains(off), "«Apagados» entero dentro de la tarjeta (\(off) en \(card))")
        // `TEST_RUNNER_ORBITAL_BIG_TYPE=1` (letra de accesibilidad puesta en el simulador): si el pie fijo no deja sitio a la
        // lista, se desliza con ella y no se exige entero.
        let bigType = ProcessInfo.processInfo.environment["ORBITAL_BIG_TYPE"] != nil
        if !bigType { assertToolsWhole(app, "al abrir") }
        // SI-D1 + SI-D3: de pie en una pantalla bajita (el Duo cerrado, el SE), compacta: sin título, y los idiomas se tocan sin
        // deslizar (revisión de f4d32c4c7, punto 8).
        if !landscape, screen.height < 700 {
            XCTAssertFalse(app.staticTexts["Tu audio ya va en español"].exists, "compacta: sin el porqué")
            XCTAssertTrue(app.buttons["subtitle-dock-es"].isHittable && app.buttons["subtitle-dock-en"].isHittable,
                          "compacta: «Español» e «Inglés» se tocan sin deslizar")
        }
        // El audio, ahí mismo: tocar «Audio» enseña las pistas.
        heard.tap()
        let english = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'subtitle-dock-audio-' AND label CONTAINS 'Inglés'")).firstMatch
        XCTAssertTrue(english.waitForExistence(timeout: 5), "las pistas de audio en la misma tarjeta")
        shot(app, tag + "2-audio")
        english.tap()
        XCTAssertTrue(heard.waitForValue(containing: "Inglés"), "Audio: inglés (\(value(heard)))")
        shot(app, tag + "3-audio-ingles")
        let latino = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'subtitle-dock-audio-' AND label CONTAINS 'Latino'")).firstMatch
        latino.tap()
        XCTAssertTrue(heard.waitForValue(containing: "Latino"), "de vuelta al latino")
        // Lo que lees: completos, solo carteles y apagados.
        read.tap()
        app.buttons["subtitle-dock-es"].tap()
        XCTAssertTrue(read.waitForValue(containing: "Español"), "Subtítulos: español completos (\(value(read)))")
        shot(app, tag + "4-espanol-completos")
        app.buttons["subtitle-dock-signs"].tap()
        XCTAssertTrue(read.waitForValue(containing: "Solo carteles"), "Subtítulos: solo carteles")
        shot(app, tag + "5-solo-carteles")
        app.buttons["subtitle-dock-time"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["subtitle-dock-time-steps"].waitForExistence(timeout: 3), "Tiempo abre sus «−» «+»")
        // Lo que abriste, a la vista sin deslizar: tocable y dentro de la tarjeta (revisión de 46de5e73c, punto 2: en el SE
        // acostado el pie pasaba a la lista y quedaba abajo, fuera de la vista).
        sleep(1)
        let timeSteps = app.descendants(matching: .any)["subtitle-dock-time-steps"]
        XCTAssertTrue(timeSteps.isHittable, "los «−» «+» de Tiempo, tocables")
        XCTAssertTrue(app.descendants(matching: .any)["subtitle-dock-card"].frame.insetBy(dx: -1, dy: -1).contains(timeSteps.frame),
                      "los «−» «+» de Tiempo, enteros dentro de la tarjeta (\(timeSteps.frame))")
        app.buttons["subtitle-dock-size"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["subtitle-dock-size-steps"].waitForExistence(timeout: 3), "Tamaño abre sus «−» «+»")
        shot(app, tag + "6-tamano")
        if !bigType {
            assertToolsWhole(app, "con «Tamaño» abierto")
            let steps = app.descendants(matching: .any)["subtitle-dock-size-steps"].frame
            XCTAssertTrue(app.descendants(matching: .any)["subtitle-dock-card"].frame.insetBy(dx: -1, dy: -1).contains(steps),
                          "los «−» «+» de Tamaño, enteros a la vista (\(steps))")
        }
        assertSomeRowWhole(app, "con «Tiempo» y «Tamaño» abiertos")
        app.buttons["subtitle-dock-off"].tap()
        XCTAssertTrue(read.waitForValue(containing: "Apagados"), "Subtítulos: apagados")
        sleep(1)
        // Lo que tocaste se queda a la vista: el pie que sale y vuelve no baja la lista (revisión de 105580d57, punto 2).
        XCTAssertTrue(app.descendants(matching: .any)["subtitle-dock-card"].frame.insetBy(dx: -1, dy: -1).contains(app.buttons["subtitle-dock-off"].frame),
                      "«Apagados» sigue entero a la vista tras tocarlo")
        shot(app, tag + "7-apagados")
        app.buttons["subtitle-dock-done"].tap()
        XCTAssertTrue(app.buttons["subtitle-dock-done"].waitForNonExistence(timeout: 5), "«Listo» la cierra")
    }
}

/// Los círculos del pie, enteros dentro de la tarjeta (acostado se iban con la lista y quedaban cortados en la orilla).
private func assertToolsWhole(_ app: XCUIApplication, _ when: String, file: StaticString = #filePath, line: UInt = #line) {
    let card = app.descendants(matching: .any)["subtitle-dock-card"].frame
    for id in ["subtitle-dock-time", "subtitle-dock-size"] {
        let circle = app.buttons[id].frame
        XCTAssertTrue(card.insetBy(dx: -1, dy: -1).contains(circle), "\(id) entero dentro de la tarjeta \(when) (\(circle) en \(card))",
                      file: file, line: line)
    }
}

/// Con el pie fijo, la lista conserva al menos un renglón entero a la vista (revisión de 943617024, punto 2: el SE acostado
/// con «Tiempo» abierto dejaba ~45 pt a la lista).
private func assertSomeRowWhole(_ app: XCUIApplication, _ when: String, file: StaticString = #filePath, line: UInt = #line) {
    let card = app.descendants(matching: .any)["subtitle-dock-card"].frame.insetBy(dx: -1, dy: -1)
    let rows = ["subtitle-dock-off", "subtitle-dock-signs", "subtitle-dock-es", "subtitle-dock-en", "subtitle-dock-other"]
    let whole = rows.filter { app.buttons[$0].exists && card.contains(app.buttons[$0].frame) }
    XCTAssertFalse(whole.isEmpty, "al menos un renglón entero dentro de la tarjeta \(when)", file: file, line: line)
}

private extension XCUIElement {
    /// Espera a que el valor de VoiceOver diga eso (las pestañas cambian al poner lo que tocaste).
    func waitForValue(containing text: String, timeout: TimeInterval = 6) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", text), object: self)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }
}
