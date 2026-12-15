import XCTest

/// El ×2 con toques reales (Fernando, 5 dic 2026): mantener lo pone, soltar lo quita, mantener y deslizar lo fija y el aviso
/// pasa a «fijo». Con `ORBITAL_SPEED_SHOTS=<carpeta>` deja capturas para revisarlas a ojo.
final class PlayerSpeedPillUITests: XCTestCase {
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-player-ipod", ""]
        app.launch()
        waitForPlaying(app)
        return app
    }

    /// Ya suena: se fue la carga y los controles se escondieron solos (a los 4 s de sonar), así el dedo cae sobre el video.
    private func waitForPlaying(_ app: XCUIApplication) {
        waitUntil(30) { !app.descendants(matching: .any)["player-loading"].exists && !app.buttons["Cargando"].exists }
        app.buttons["player-close"].waitForDisappearance(timeout: 10)
    }

    /// Espera a que la bitácora apunte que el ×2 terminó.
    private func waitForEnd(_ log: URL) {
        waitUntil(5) { self.events(log).contains { $0.what == "end" } }
    }

    private func shot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["ORBITAL_SPEED_SHOTS"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }

    private func launchLogging() -> (XCUIApplication, URL) {
        let log = URL(fileURLWithPath: "/tmp/orbital-speed-\(UUID().uuidString).log")
        let app = XCUIApplication()
        app.launchEnvironment["ORBITAL_SPEED_LOG"] = log.path
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-player-ipod", ""]
        app.launch()
        waitForPlaying(app)
        return (app, log)
    }

    /// Cuándo (segundos desde el primer renglón) pasó cada cosa del ×2, según la bitácora de la app.
    private func events(_ log: URL) -> [(t: Double, what: String)] {
        let rows = ((try? String(contentsOf: log, encoding: .utf8)) ?? "").split(separator: "\n").compactMap { row -> (Double, String)? in
            let parts = row.split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let t = Double(parts[0]) else { return nil }
            return (t, String(parts[1]))
        }
        let origin = rows.first?.0 ?? 0
        return rows.map { ($0.0 - origin, $0.1) }
    }

    /// Fer, 3202: «cuando dejas picado la mitad de un segundo se quita». El ×2 dura lo que el dedo siga puesto: con el dedo
    /// puesto 4 s, empieza una vez y no termina hasta que se levanta (no antes de ~3 s después de empezar).
    func testHoldKeepsTheSpeedUntilTheFingerLifts() throws {
        let (app, log) = launchLogging()
        defer { try? FileManager.default.removeItem(at: log) }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).press(forDuration: 4.0)
        waitForEnd(log)
        let e = events(log)
        XCTAssertEqual(e.first?.what, "start", "mantener pone el ×2: \(e)")
        let endAt = try XCTUnwrap(e.first { $0.what == "end" }?.t, "al levantar el dedo, el ×2 termina: \(e)")
        XCTAssertGreaterThan(endAt, 3.0, "el ×2 dura lo que el dedo siga puesto (no termina a la mitad de un segundo): \(e)")
        XCTAssertFalse(e.contains { $0.what.hasPrefix("release") && $0.t < 3.0 }, "nada lo suelta antes de levantar el dedo: \(e)")
    }

    /// Un dedo de verdad no está quieto: se mueve unos puntos (menos que lo que fija el ×2) y el ×2 sigue.
    func testHoldWithAShakyFingerKeepsTheSpeed() throws {
        let (app, log) = launchLogging()
        defer { try? FileManager.default.removeItem(at: log) }
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.575))
        from.press(forDuration: 0.45, thenDragTo: to, withVelocity: 20, thenHoldForDuration: 3.5)
        waitForEnd(log)
        let e = events(log)
        let start = try XCTUnwrap(e.first { $0.what == "start" }?.t, "\(e)")
        let endAt = try XCTUnwrap(e.first { $0.what == "end" }?.t, "\(e)")
        XCTAssertGreaterThan(endAt - start, 3.0, "con el dedo temblando, el ×2 sigue hasta que lo levantas: \(e)")
    }

    func testHoldAndSlideLocksIt() {
        let app = launch()   // `launch` ya esperó a que suene: el giro a horizontal ya terminó
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        // Con el dedo puesto el aviso ya está fijo (soltar lo deja 1 s y cada consulta tarda): se mira en medio del toque.
        // El toque empieza ~1,5 s después de la llamada (XCUITest busca y espera): se muestrea cada 0,25 s durante unos 3 s.
        var sawLocked = false, sawPill = false
        let probe = expectation(description: "muestreo del aviso")
        DispatchQueue.global().async {
            for i in 0..<24 {
                usleep(150_000)   // espera-fija: ritmo del muestreo mientras el dedo sigue puesto (lo de en medio del toque no se puede esperar)
                if app.descendants(matching: .any)["speed-pill-locked"].exists { sawLocked = true; self.shot("locked-\(i)") }
                else if app.descendants(matching: .any)["speed-pill"].exists { sawPill = true; self.shot("holding-\(i)") }
            }
            probe.fulfill()
        }
        from.press(forDuration: 0.6, thenDragTo: to, withVelocity: 1500, thenHoldForDuration: 0.5)
        wait(for: [probe], timeout: 10)
        XCTAssertTrue(sawPill || sawLocked, "mantener pone el aviso")
        XCTAssertTrue(sawLocked, "mantener y deslizar fija el ×2")
        XCTAssertTrue(app.descendants(matching: .any)["speed-pill-locked"].waitForDisappearance(timeout: 5), "fijo y suelto, el aviso se va solo")
    }

    /// El candado que se abre (Fer, 8 dic 2026): con el ×2 fijo, poner el dedo abre el candado; un toque cortado a medias no
    /// lo quita ni lo deja trabado (sigue fijo y el candado vuelve a cerrarse). `ORBITAL_SPEED_SHOTS` deja capturas.
    func testLockOpensOnHoldAndAHalfHoldKeepsItLocked() {
        let app = launch()
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        from.press(forDuration: 0.6, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)), withVelocity: 1500, thenHoldForDuration: 0.3)
        // Fijo y suelto, el aviso se va solo: se espera a que se vaya para que el muestreo vea solo el del toque a medias.
        app.descendants(matching: .any)["speed-pill-locked"].waitForDisappearance(timeout: 5)
        let empty = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.62))   // lejos de play y de los botones
        var sawOpen = false
        let probe = expectation(description: "muestreo")
        DispatchQueue.global().async {
            for i in 0..<10 {
                usleep(120_000)   // espera-fija: ritmo del muestreo mientras el dedo sigue puesto (lo de en medio del toque no se puede esperar)
                if app.descendants(matching: .any)["speed-pill-locked"].exists { sawOpen = true; self.shot("open-\(i)") }
            }
            probe.fulfill()
        }
        empty.press(forDuration: 0.5)   // a medias: menos de lo que tarda en quitarse (`fastForwardUnlockAfter`)
        XCTAssertTrue(app.descendants(matching: .any)["speed-pill-locked"].waitForExistence(timeout: 2), "tras soltar a medias sigue fijo en ×2")
        wait(for: [probe], timeout: 10)
        XCTAssertTrue(sawOpen, "con el dedo puesto se ve el aviso fijo con el candado")
        shot("after-half")
    }

    /// PO-B (6 dic 2026): el aviso va centrado sobre el video, a `speedPillInset` de su borde de arriba, sin tocar un botón,
    /// en cualquier pantalla y postura. Corre de pie y acostado en cada simulador (iPhone, SE, Duo, iPad); apunta las medidas
    /// (`MEDIDA`) para el informe.
    func testPlacementPortrait() throws { try placement(.portrait) }
    func testPlacementLandscape() throws { try placement(.landscapeLeft) }

    private func placement(_ orientation: UIDeviceOrientation) throws {
        XCUIDevice.shared.orientation = orientation
        let (app, log) = launchLogging()
        defer { try? FileManager.default.removeItem(at: log); XCUIDevice.shared.orientation = .portrait }
        // Los controles a la vista (un toque) para medir también contra los botones de arriba.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        _ = app.buttons["player-close"].waitForExistence(timeout: 3)
        let close = app.buttons["player-close"], more = app.buttons["player-more"]
        let buttons = [close, more].filter { $0.exists }.map(\.frame)
        var pillFrame: CGRect?
        let probe = expectation(description: "aviso")
        DispatchQueue.global().async {
            for _ in 0..<16 {
                usleep(200_000)   // espera-fija: ritmo del muestreo mientras el dedo sigue puesto (lo de en medio del toque no se puede esperar)
                let pill = app.descendants(matching: .any)["speed-pill"]
                if pill.exists { pillFrame = pill.frame; self.shot("place-\(orientation.rawValue)"); break }
            }
            probe.fulfill()
        }
        // Acostado, por arriba del botón grande (en el SE, al 60 % caía sobre él y no era «mantener sobre el video»).
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: orientation == .portrait ? 0.6 : 0.3)).press(forDuration: 4)
        wait(for: [probe], timeout: 10)
        let frame = try XCTUnwrap(pillFrame, "mantener pone el aviso")
        let rows = ((try? String(contentsOf: log, encoding: .utf8)) ?? "").split(separator: "\n").filter { $0.contains("pill=") }
        let window = app.windows.firstMatch.frame.isEmpty ? app.frame : app.windows.firstMatch.frame   // en el iPad la ventana mide 0 para XCUITest
        print("MEDIDA \(orientation == .portrait ? "de-pie" : "acostado") ventana=\(window) aviso=\(frame) botones=\(buttons) \(rows.last ?? "")")
        for button in buttons { XCTAssertFalse(button.intersects(frame), "el aviso no toca un botón de arriba: \(button) \(frame)") }
        XCTAssertTrue(window.contains(frame), "el aviso se ve entero")
    }

    /// Un solo play/pausa (6 dic 2026): pausar con dos dedos sin controles y luego abrir los controles: siempre un solo botón
    /// de play/pausa a la vista.
    func testOnePlayPauseAfterTwoFingerTap() {
        let app = launch()
        let query = app.buttons.matching(NSPredicate(format: "label == 'Pausa' OR label == 'Continuar'"))
        // En el iPad la ventana mide 0 para XCUITest: ahí, dos dedos sobre la app.
        if app.windows.firstMatch.frame.isEmpty { app.twoFingerTap() } else { app.windows.firstMatch.twoFingerTap() }
        _ = query.firstMatch.waitForExistence(timeout: 1)
        shot("dos-dedos")
        let flash = query.allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertLessThanOrEqual(flash.count, 1, "tras dos dedos, un solo play/pausa")
        // Abrir los controles tocando el video (donde salió el botón; en el iPad de pie el video no está al centro de la pantalla).
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let videoPoint = flash.first.map { origin.withOffset(CGVector(dx: $0.frame.midX, dy: $0.frame.minY - 40)) }
            ?? app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        waitUntil(3) { query.allElementsBoundByIndex.filter(\.isHittable).isEmpty }   // que se vaya el destello
        videoPoint.tap()
        _ = app.buttons["player-close"].waitForExistence(timeout: 3)
        shot("controles")
        let playPause = query.allElementsBoundByIndex.filter(\.isHittable)
        // En el iPad de pie, dos dedos al centro de la pantalla caen en el panel de audio; el toque lo cierra en vez de abrir los
        // controles. La regla es «nunca dos»: en el iPhone siempre hay exactamente uno.
        if UIDevice.current.userInterfaceIdiom == .pad { XCTAssertLessThanOrEqual(playPause.count, 1, "nunca dos play/pausa") }
        else { XCTAssertEqual(playPause.count, 1, "un solo play/pausa a la vista") }
    }

    /// Solo para grabar el antes y después (`simctl io recordVideo`): mantener, soltar, mantener y deslizar para fijar, y
    /// mantener para quitarlo. No comprueba nada; corre solo con `ORBITAL_SPEED_DEMO=1`.
    func testRecordSpeedPillDemo() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ORBITAL_SPEED_DEMO"] != nil || FileManager.default.fileExists(atPath: "/tmp/orbital-speed-demo"))
        let app = launch()
        sleep(2)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
        let at = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        FileManager.default.createFile(atPath: "/tmp/orbital-speed-demo-go", contents: nil)
        sleep(1)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
        at.press(forDuration: 2.5)
        sleep(2)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
        at.press(forDuration: 0.6, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)), withVelocity: 300, thenHoldForDuration: 0.6)
        sleep(3)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
        at.press(forDuration: 1.4)
        sleep(2)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
    }

    /// Solo para grabar el antes y después de brillo y volumen: subir y bajar el brillo (hasta debajo del mínimo del iPhone) a
    /// la izquierda, y el volumen a la derecha. No comprueba nada; corre solo con `/tmp/orbital-speed-demo`.
    func testRecordBrightnessVolumeDemo() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "/tmp/orbital-speed-demo"))
        let app = launch()
        sleep(2)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
        func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        FileManager.default.createFile(atPath: "/tmp/orbital-speed-demo-go", contents: nil)
        sleep(1)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
        at(0.22, 0.5).press(forDuration: 0.05, thenDragTo: at(0.22, 0.2), withVelocity: 120, thenHoldForDuration: 0.5)
        sleep(1)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
        at(0.22, 0.2).press(forDuration: 0.05, thenDragTo: at(0.22, 0.95), withVelocity: 90, thenHoldForDuration: 1.2)
        sleep(1)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
        at(0.22, 0.8).press(forDuration: 0.05, thenDragTo: at(0.22, 0.55), withVelocity: 90, thenHoldForDuration: 0.6)
        sleep(2)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
        at(0.78, 0.6).press(forDuration: 0.05, thenDragTo: at(0.78, 0.25), withVelocity: 120, thenHoldForDuration: 0.6)
        sleep(1)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
        at(0.78, 0.25).press(forDuration: 0.05, thenDragTo: at(0.78, 0.9), withVelocity: 120, thenHoldForDuration: 0.8)
        sleep(2)   // espera-fija: grabación de video (solo con /tmp/orbital-speed-demo), el ritmo es para que se vea
    }
}
