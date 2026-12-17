import XCTest

/// El control completo de tu Orbital: la hoja estirada, con el pad y las teclas, usado con gestos de verdad (demo).
final class RemoteUITests: XCTestCase {
    func testTheStretchedSheetHasThePadAndKeysAndTheyWork() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-tv-now", "-demo-open", "remote-full", "-demo-appearance", "dark"]
        app.launch()
        let pad = app.descendants(matching: .any)["Pad de la TV"]
        XCTAssertTrue(pad.waitForExistence(timeout: 20), "estirada, la hoja trae el pad")
        pad.swipeRight(); pad.swipeDown(); pad.tap()          // flechas y A: la demo las acepta sin error
        // Todos los botones del mando (los mismos de `input.js`): LB/RB, B, X, Y, LT/RT, Inicio, ☰ y ⧉; A es tocar el pad.
        for action in ["prevsection", "nextsection", "back", "alt", "options", "pageleft", "pageright", "home", "menu", "search"] {
            XCTAssertTrue(app.buttons["remote-\(action)"].exists, "la tecla de \(action)")
        }
        app.buttons["remote-back"].tap()
        XCTAssertTrue(app.buttons["remote-alt"].label.contains("Mi lista"), "rotulada con la leyenda de la TV")
        XCTAssertTrue(app.buttons["Dile a Orbital"].exists, "y el micrófono")
        // Junto al micrófono, lo que puedes decir: dónde hablarle y, en «Más frases, por tema», lo del iPhone y las frases
        // de la consola (la guía se rehízo en tarjetas: «Con Siri» ya no es un rótulo; la tarjeta de Siri vive en «Dónde hablarle»).
        app.buttons["remote-voice-guide"].tap()
        XCTAssertTrue(app.navigationBars["Lo que puedes decir"].waitForExistence(timeout: 5), "abre la guía de voz")
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Más frases, por tema'")).firstMatch
        for _ in 0..<4 where !(more.exists && more.isHittable) { app.swipeUp() }
        XCTAssertTrue(more.exists, "las frases por tema")
        more.tap()
        XCTAssertTrue(app.staticTexts["«descárgalo»"].waitForExistence(timeout: 5), "con lo que solo hace el iPhone")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars["Lo que puedes decir"].buttons["Listo"].tap()
        XCTAssertTrue(app.buttons["Dile a Orbital"].waitForExistence(timeout: 5), "y regresa al control")
        XCTAssertFalse(app.staticTexts["Actualiza tu Orbital para usar el control completo."].exists, "la consola (demo) sí tiene el control completo")
        XCTAssertTrue(app.textFields["Escribir en la TV"].exists, "y se puede escribir en la TV")
    }

    /// Sin nada en la TV, bajar el control lo cierra (antes se quedaba atorado en una hoja corta vacía).
    func testWithNothingOnTheTVPullingDownClosesTheRemote() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-open", "remote-idle", "-demo-appearance", "dark"]
        app.launch()
        let pad = app.descendants(matching: .any)["Pad de la TV"]
        XCTAssertTrue(pad.waitForExistence(timeout: 20), "sin nada en la TV abre el control completo")
        // Desde el título de la hoja (antes era un punto fijo de la pantalla, justo encima de la hoja: con el aire de arriba
        // de 32 de las hojas, 4 nov, la hoja subió y ese punto quedó en la orilla).
        // Desde la línea de arriba (CT-C, 14 dic 2026: «Nada sonando en la TV · al día»; antes «Tu Orbital»).
        let title = app.descendants(matching: .any)["remote-link"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let top = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        top.press(forDuration: 0.05, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        XCTAssertTrue(pad.waitForDisappearance(timeout: 5), "se cerró")
        XCTAssertFalse(app.staticTexts["Estira hacia arriba para el control completo"].exists, "y no quedó la hoja corta vacía")
    }

    /// Sin nada en la TV no hay accesorio abajo (ni doble fila): el control se abre desde el botón junto al avatar.
    func testWithNothingOnTheTVTheRemoteLivesNextToTheAvatar() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark"]
        app.launch()
        let button = app.buttons["home-remote"]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "el botón del control, en la barra de Inicio")
        XCTAssertFalse(app.staticTexts["Nada en la TV ahora"].exists, "y abajo ya no hay accesorio vacío")
        button.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Pad de la TV"].waitForExistence(timeout: 10), "abre el control completo")
    }

    /// Reproduciendo en la TV, pasar de los botones al pad (y de regreso) es la misma hoja: no cambia de alto, solo se
    /// reacomoda lo de adentro (antes uno se iba, el otro llegaba y la hoja brincaba).
    func testSwitchingToThePadKeepsTheSameSheet() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-tv-horror", "-demo-open", "remote-full", "-demo-appearance", "dark", "-demo-no-idle"]
        app.launch()
        let toggle = app.buttons["remote-pad-button"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 20), "reproduciendo, el botón para moverte por la TV")
        app.waitForSettled(timeout: 8)
        let top = toggle.frame.minY
        shot(app, "control-1-botones")
        toggle.tap()
        usleep(150_000); shot(app, "control-2-a-medias")   // espera-fija: la captura es a media animación, a propósito
        let pad = app.descendants(matching: .any)["Pad de la TV"]
        XCTAssertTrue(pad.waitForExistence(timeout: 5), "llega el pad")
        app.waitForSettled(timeout: 5); shot(app, "control-3-pad")
        XCTAssertEqual(toggle.frame.minY, top, accuracy: 2, "la hoja se queda del mismo alto con el pad")
        XCTAssertTrue(app.buttons["remote-back"].isHittable, "y sus teclas se tocan")
        toggle.tap()
        _ = pad.waitForDisappearance(timeout: 5)
        app.waitForSettled(timeout: 5)
        XCTAssertEqual(toggle.frame.minY, top, accuracy: 2, "y al volver a los botones también")
        XCTAssertFalse(pad.exists, "el pad se fue")
    }

    func testLongTitleKeepsTheDockActionsInPlace() {
        let app = XCUIApplication()
        let longTitle = "Una película muy larga: el viaje de los protagonistas a través de una ciudad que cambia de nombre cada invierno"
        app.launchArguments = ["-demo", "-demo-mute", "-demo-tv-horror", "-demo-no-idle", "-demo-tv-title", longTitle]
        app.launch()
        let dock = app.buttons["tv-dock-remote"]
        let pause = app.buttons["Pausa"].firstMatch
        XCTAssertTrue(dock.waitForHittable(timeout: 20))
        XCTAssertTrue(pause.isHittable)
        XCTAssertTrue(dock.label.contains(longTitle), "VoiceOver conserva el título completo")
        let dockFrame = dock.frame
        let pauseFrame = pause.frame
        shot(app, "dock-titulo-largo")
        // espera-fija: deja pasar la pausa inicial de la marquesina para medir mientras el texto se desliza.
        Thread.sleep(forTimeInterval: 4)
        XCTAssertEqual(dock.frame, dockFrame)
        XCTAssertEqual(pause.frame, pauseFrame)
        shot(app, "dock-titulo-desplazado")
        dock.tap()
        XCTAssertTrue(app.descendants(matching: .any)["remote-sheet"].firstMatch.waitForExistence(timeout: 10))
    }

    func testDockExpandsAndThePadSurvivesAMenu() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-tv-horror", "-demo-tv-link", "pad-menu", "-demo-no-idle"]
        app.launch()
        let dock = app.buttons["tv-dock-remote"]
        XCTAssertTrue(dock.waitForExistence(timeout: 20))
        dock.tap()
        let sheet = app.descendants(matching: .any)["remote-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        app.waitForSettled(timeout: 5)
        let compact = sheet.frame.height
        let toggle = app.buttons["remote-pad-button"]
        XCTAssertFalse(toggle.exists)
        shot(app, "dock-corto")
        let map = app.buttons["remote-scares"]
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        map.tap()
        app.waitForSettled(timeout: 5)
        XCTAssertGreaterThan(sheet.frame.height, compact)
        map.tap()
        app.waitForSettled(timeout: 5)
        XCTAssertEqual(sheet.frame.height, compact, accuracy: 2)
        sheet.swipeUp()
        XCTAssertTrue(toggle.waitForExistence(timeout: 6))
        app.waitForSettled(timeout: 5)
        XCTAssertGreaterThan(sheet.frame.height, compact)
        toggle.tap()
        let pad = app.descendants(matching: .any)["Pad de la TV"]
        XCTAssertTrue(pad.waitForExistence(timeout: 5))
        app.buttons["remote-menu"].tap()
        XCTAssertTrue(app.buttons["remote-prevsection"].waitForExistence(timeout: 10))
        app.buttons["remote-back"].tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        app.waitForSettled(timeout: 5)
        shot(app, "dock-vuelta")
        XCTAssertTrue(pad.isHittable, "El menú de la TV no pliega el pad elegido a mano")
        XCTAssertGreaterThan(sheet.frame.height, compact)
        toggle.tap()
        XCTAssertTrue(pad.waitForNonExistence(timeout: 5))
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["ORBITAL_SHOTS"] else { return }
        try? app.windows.firstMatch.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
}
