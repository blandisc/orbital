import XCTest

/// CT-C «Según la tele» (Fer, 14 dic 2026): el control cambia solo según la pantalla de la TV y arriba dice qué cree que hay y
/// qué tan al día está. Toques de verdad contra la TV de mentira (`DemoTVLink`, `DemoTVWatch`).
final class RemoteSegunLaTeleUITests: XCTestCase {
    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-appearance", "dark"] + extra
        app.launch()
        // Con `-demo` la guía de la primera vez no sale. Si un día sale, la prueba falla y lo dice: no la salta callada ni
        // termina probando el control detrás de ella.
        if app.descendants(matching: .any)["guide-next"].waitForExistence(timeout: 2) {
            XCTFail("Salió la guía de la primera vez encima del control: con -demo no debe salir (revisa el arranque del modo demo).")
        }
        return app
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

    private func line(_ app: XCUIApplication, contains text: String, timeout: TimeInterval = 20) -> Bool {
        let found = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        return found.waitForExistence(timeout: timeout)
    }

    /// La misma descarga dos veces y luego TV desde segundo plano. Un regreso implícito no debe cerrar el control.
    func testActivitiesKeepTheirOwnDestinations() throws {
        let app = launch(["-demo-tv-horror", "-demo-downloads", "-demo-free-tabs", "-demo-tab", "3"])
        let downloads = app.navigationBars["En este iPhone"]
        let remote = any(app, "remote-sheet")
        func open(_ path: String) throws {
            app.open(try XCTUnwrap(URL(string: "orbital-ios://" + path)))
            let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
            if ask.waitForExistence(timeout: 2) { ask.tap() }
        }
        XCTAssertTrue(downloads.waitForExistence(timeout: 20))
        try open("downloads")
        XCTAssertTrue(downloads.waitForExistence(timeout: 8))
        XCUIDevice.shared.press(.home)
        try open("remote")
        XCTAssertTrue(remote.waitForExistence(timeout: 15))
        let firstTop = remote.frame.minY
        app.waitForSettled(timeout: 5)
        XCTAssertEqual(remote.frame.minY, firstTop, accuracy: 2,
                       "La hoja no cambia de altura después de su primera aparición")
        let volume = app.buttons["Subir volumen"].firstMatch
        XCTAssertTrue(volume.waitForExistence(timeout: 8))
        let bottomGap = remote.frame.maxY - volume.frame.maxY
        let sideGap = remote.frame.maxX - volume.frame.maxX
        XCTAssertLessThanOrEqual(bottomGap, sideGap + Self.sheetFloatFoot + 12,
                                 "La actividad debe abrir el control a la altura de sus botones")
        XCTAssertTrue(line(app, contains: "Reproduciendo en la TV"))
        XCTAssertFalse(app.staticTexts["En la TV"].exists, "El encabezado dice el estado una sola vez")
        let top = remote.frame.minY
        try open("remote")
        app.waitForSettled(timeout: 5)
        XCTAssertEqual(remote.frame.minY, top, accuracy: 2, "Otro toque conserva el control abierto a su altura")
        XCTAssertTrue(remote.exists)
        try open("downloads")
        XCTAssertTrue(remote.waitForNonExistence(timeout: 10))
        XCTAssertTrue(downloads.waitForExistence(timeout: 10))
    }

    /// Viendo algo: el control de video y la línea «Reproduciendo en la TV · al día»; la pausa responde.
    func testWatchingShowsTheVideoControl() {
        let app = launch(["-demo-tv-horror", "-demo-open", "remote-full"])
        XCTAssertTrue(any(app, "remote-link").waitForExistence(timeout: 20), "la línea de arriba")
        XCTAssertTrue(line(app, contains: "Reproduciendo en la TV"), "lo que hay en la TV, sin «Al día»")
        let pause = app.buttons["Pausa"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 5), "la pausa grande")
        pause.tap()
        XCTAssertTrue(app.buttons["Seguir viendo"].firstMatch.waitForExistence(timeout: 5), "y responde")
        XCTAssertFalse(any(app, "remote-basic-keys").exists, "al día: sin pad básico")
    }

    /// Nada sonando y la TV en Inicio: el pad, sin «Seguir viendo» (Fer, 14 dic 2026: «quítalo del control, ya está en Inicio»); al
    /// moverte, el eco dice lo que quedó elegido.
    func testIdleSendsAndThePadEchoesWhatGotSelected() {
        let app = launch(["-demo-tv-focus", "-demo-open", "remote-idle"])
        XCTAssertTrue(line(app, contains: "Nada sonando en la TV"), "la línea dice que no suena nada")
        let pad = any(app, "Pad de la TV")
        XCTAssertTrue(pad.waitForExistence(timeout: 10), "el pad")
        XCTAssertFalse(any(app, "remote-echo").exists, "en reposo no repite lo enfocado (8b755afc)")
        sleep(2)   // espera-fija: «Seguir viendo» cargaba tarde; se observa un rato que NO aparece
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "remote-send-")).firstMatch.exists,
                       "«Seguir viendo» ya no va en el control: está en Inicio")
        let start = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.02, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssertTrue(any(app, "remote-echo").waitForExistence(timeout: 5), "tras deslizar, el eco de lo enfocado en la TV")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Quedó elegido")).firstMatch.exists,
                       "dice que es lo de la TV («En la TV:»), no algo elegido")
        XCTAssertEqual(app.keyboards.count, 0, "en reposo el teclado no sale solo")
    }

    /// El ícono del teclado lo muestra y lo oculta, y dice cuál hará (Fer, 14 dic 2026: «cuando le piques el iconito del teclado,
    /// oculte el teclado o lo muestre»): abrir, cerrar, abrir.
    func testTheKeyboardIconShowsAndHidesTheKeyboard() {
        let app = launch(["-demo-open", "remote-idle"])
        let toggle = app.buttons["remote-keyboard-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "el ícono del teclado en «Escribir en la TV»")
        XCTAssertEqual(toggle.label, "Mostrar teclado")
        toggle.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "un toque lo muestra")
        XCTAssertEqual(toggle.label, "Ocultar teclado")
        toggle.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "otro toque lo oculta")
        XCTAssertEqual(toggle.label, "Mostrar teclado")
        toggle.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "y lo vuelve a mostrar")
        let keyboardButtons = app.buttons.matching(NSPredicate(format: "label IN %@", ["Mostrar teclado", "Ocultar teclado", "Bajar el teclado"]))
        XCTAssertEqual(keyboardButtons.count, 1, "un solo botón para el teclado")
    }

    /// La hoja del control termina con el aire normal debajo de lo último (el campo o la fila de teclas), no con una franja
    /// muerta (Fer, 11 dic 2026: «el espacio abajo»; 14 dic: ~68 pt abajo contra 16 a los lados). Teclado cerrado y, tras
    /// abrirlo y cerrarlo, otra vez.
    func testTheSheetEndsWithoutDeadSpaceBelow() throws {
        let app = launch(["-demo-open", "remote-idle"])
        let sheet = any(app, "remote-sheet")
        if !sheet.waitForExistence(timeout: 10), app.windows.firstMatch.frame.width > 700 {
            throw XCTSkip("Duo abierto: el control es el panel de la mitad derecha (lo mide DuoOpenUITests con EvenAir)")
        }
        XCTAssertTrue(sheet.exists, "la hoja del control")
        XCTAssertTrue(line(app, contains: "Nada sonando en la TV"))
        app.waitForSettled(timeout: 5)   // que asiente el alto
        assertEvenBottom(app, sheet)
        let toggle = app.buttons["remote-keyboard-toggle"]
        guard toggle.exists else {
            // En el iPhone de Fer (17 Pro) el campo con su tecla siempre está: que falte es un error, no un salto.
            XCTAssertFalse(Self.isFersPhone, "el 17 Pro perdió la tecla del teclado")
            throw XCTSkip("sin la tecla del teclado en este tamaño: no se mide con el teclado")
        }
        toggle.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        app.waitForSettled(timeout: 5)
        // Con el teclado arriba: lo último del control queda arriba del teclado, no debajo.
        let field = any(app, "remote-type-field").frame
        print("AIRE-CONTROL teclado: campo \(field) teclado \(keyboard.frame)")
        XCTAssertLessThanOrEqual(field.maxY, keyboard.frame.minY + 1, "el campo quedó debajo del teclado")
        toggle.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        app.waitForSettled(timeout: 5)
        assertEvenBottom(app, sheet)
    }

    /// Con letra grande (AX-L) la hoja completa no cabe y se desliza: al final, lo último queda arriba de la barrita de inicio
    /// y con su pie, no debajo de ella (ronda 2 de revisión, 14 dic 2026).
    func testTheSlidingSheetEndsAboveTheHomeBar() throws {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL", "-demo-open", "remote-idle"])
        let sheet = any(app, "remote-sheet")
        if !sheet.waitForExistence(timeout: 10), app.windows.firstMatch.frame.width > 700 {
            throw XCTSkip("Duo abierto: el control es el panel de la mitad derecha")
        }
        XCTAssertTrue(sheet.exists, "la hoja del control")
        app.waitForSettled(timeout: 5)
        // Que de verdad se deslice: antes de arrastrar, lo último queda debajo de la orilla de la hoja.
        let hidden = ["remote-type-field", "remote-pageright"].map { any(app, $0) }.filter(\.exists).map(\.frame.maxY).max() ?? 0
        guard hidden > sheet.frame.maxY else {
            throw XCTSkip("con AX-L la hoja cabe entera en esta pantalla (\(Int(hidden)) ≤ \(Int(sheet.frame.maxY))): no hay nada que deslizar")
        }
        // Hasta el final, arrastrando arriba del pad (el pad toma los arrastres como flechas de la TV).
        for _ in 0..<3 {
            sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
                .press(forDuration: 0.05, thenDragTo: sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)))
        }
        app.waitForSettled(timeout: 5)
        let last = ["remote-type-field", "remote-pageright"].map { any(app, $0) }.filter(\.exists).map(\.frame)
        let lowest = try XCTUnwrap(last.max(by: { $0.maxY < $1.maxY }), "nada al pie del control")
        let window = app.windows.firstMatch.frame
        let side = sheet.frame.maxX - lowest.maxX, bottom = sheet.frame.maxY - lowest.maxY, toEdge = window.maxY - lowest.maxY
        print("AIRE-CONTROL AX-L: abajo \(bottom) a la orilla \(toEdge) lados \(side) hoja \(sheet.frame) ventana \(window)")
        XCTAssertGreaterThanOrEqual(toEdge, Self.homeBar + Self.sheetFloatFoot, "lo último quedó debajo de la barrita de inicio: \(Int(toEdge)) pt")
        XCTAssertGreaterThanOrEqual(bottom, side - 2, "lo último quedó pegado a la orilla: \(Int(bottom)) pt")
        XCTAssertLessThanOrEqual(bottom, side + Self.sheetFloatFoot + 2, "hueco abajo al final: \(Int(bottom)) pt contra \(Int(side)) a los lados")
    }

    /// `DS.Remote.sheetFloatFoot` (DS.Space.s2): las pruebas de interfaz no ven los tokens de la app.
    private static let sheetFloatFoot: CGFloat = 8
    /// La barrita de inicio: la tienen los iPhone con Face ID (y el Duo cerrado); el SE, con botón de inicio, no.
    private static var homeBar: CGFloat {
        let env = ProcessInfo.processInfo.environment
        let homeButton = ["iPhone12,8", "iPhone14,6"].contains(env["SIMULATOR_MODEL_IDENTIFIER"] ?? "")
            || env["SIMULATOR_DEVICE_NAME"]?.contains(" SE") == true
        return homeButton ? 0 : 21
    }
    private static var isFersPhone: Bool { ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.contains("iPhone 17 Pro") == true }

    private func assertEvenBottom(_ app: XCUIApplication, _ sheet: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let last = ["remote-type-field", "remote-pageright"].map { any(app, $0) }.filter(\.exists).map(\.frame)
        guard let lowest = last.max(by: { $0.maxY < $1.maxY }) else { return XCTFail("nada al pie del control", file: file, line: line) }
        let bottom = sheet.frame.maxY - lowest.maxY, side = sheet.frame.maxX - lowest.maxX   // el campo y la última tecla llegan a la orilla derecha
        print("AIRE-CONTROL abajo \(bottom) lados \(side) hoja \(sheet.frame) ventana \(app.windows.firstMatch.frame)")
        XCTAssertGreaterThanOrEqual(bottom, side - 2, "lo último quedó pegado a la orilla: \(Int(bottom)) pt", file: file, line: line)
        XCTAssertLessThanOrEqual(bottom, side + Self.sheetFloatFoot + 2, "hueco abajo del control: \(Int(bottom)) pt contra \(Int(side)) a los lados", file: file, line: line)
    }

    /// La TV pide escribir: el campo con el teclado arriba.
    func testTypingBringsTheKeyboard() {
        let app = launch(["-demo-tv-screen", "typing", "-demo-open", "remote-idle"])
        XCTAssertTrue(line(app, contains: "La TV pide escribir"))
        XCTAssertTrue(app.textFields["Escribir en la TV"].waitForExistence(timeout: 5), "el campo")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "y el teclado, solo")
    }

    /// En un menú (Ajustes de la TV): el pad y sus teclas.
    func testAMenuShowsThePad() {
        let app = launch(["-demo-tv-screen", "menu", "-demo-open", "remote-idle"])
        XCTAssertTrue(line(app, contains: "Un menú de la TV"))
        XCTAssertTrue(any(app, "Pad de la TV").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["remote-back"].exists, "Atrás")
        XCTAssertEqual(app.keyboards.count, 0, "en un menú el teclado no sale solo")
    }

    /// Un juego: «Cerrar» y los controles con su pila.
    func testAGameShowsCloseAndTheControllers() {
        let app = launch(["-demo-game", "-demo-open", "remote-idle"])
        XCTAssertTrue(line(app, contains: "Jugando en la TV"))
        let close = app.buttons["remote-close-game"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "«Cerrar el juego»")
        XCTAssertTrue(any(app, "remote-controllers").waitForExistence(timeout: 10), "los controles")
        close.tap()
        XCTAssertTrue(app.staticTexts["¿Cerrar el juego?"].waitForExistence(timeout: 5) || app.buttons["¿Cerrar el juego?"].exists, "pregunta antes")
    }

    /// El juego en pausa con Orbital al frente: «Cerrar» sigue, «Volver al juego» aparece y el pad debajo.
    func testAPausedGameKeepsCloseAndBringsThePad() {
        let app = launch(["-demo-game", "-demo-game-paused", "-demo-open", "remote-idle"])
        XCTAssertTrue(line(app, contains: "Juego en pausa en la TV"))
        XCTAssertTrue(app.buttons["remote-close-game"].waitForExistence(timeout: 5), "«Cerrar» no desaparece en pausa")
        XCTAssertTrue(app.buttons["remote-resume-game"].exists, "«Volver al juego»")
        XCTAssertTrue(any(app, "Pad de la TV").exists, "el pad para Orbital")
    }

    /// La TV ya abre el reproductor y lo que suena no llega: «Abriendo en la TV…», nunca «Nada sonando».
    func testOpeningThePlayerIsNotNothingPlaying() {
        let app = launch(["-demo-tv-screen", "opening", "-demo-open", "remote-idle"])
        XCTAssertTrue(line(app, contains: "Abriendo en la TV"))
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Nada sonando")).firstMatch.exists)
    }

    /// Sin noticias de la TV: lo de abajo se queda, la línea cuenta los segundos y sale el pad básico.
    func testWithoutNewsTheBasicPadAppears() {
        let app = launch(["-demo-tv-horror", "-demo-tv-link", "stale", "-demo-open", "remote-full"])
        XCTAssertTrue(any(app, "remote-basic-keys").waitForExistence(timeout: 20), "el pad básico")
        XCTAssertTrue(line(app, contains: "Sin noticias de la TV hace", timeout: 2))
        XCTAssertTrue(app.buttons["Pausa"].firstMatch.exists || app.buttons["Seguir viendo"].firstMatch.exists, "lo de abajo se queda")
    }

    /// Se cayó: dice qué tramo falló con «Intentar ya», que se puede tocar.
    func testWhenTheTVIsDownItSaysWhatFailed() {
        let app = launch(["-demo-tv-link", "down", "-demo-open", "remote-idle"])
        let retry = app.buttons["remote-link-retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 30), "«Intentar ya»")
        XCTAssertTrue(line(app, contains: "La TV no contesta", timeout: 10), "qué tramo")
        retry.tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 30), "sigue diciéndolo mientras no vuelva")
    }
}
