import XCTest

/// El reproductor con un MKV 4:3 como los de Los Simpson, servido desde la Mac (`scripts/ios_software_path.sh`): sonar, pellizcar
/// en horizontal, girar a vertical y volver de segundo plano. Con `DEMO_SOFTWARE=1` el motor va por su ruta de software (la de los
/// MKV raros), que antes solo se podía probar en el iPhone. Sin `DEMO_VIDEO` no corre (no hay video que servir).
/// Las capturas van a `SHOTS` (o /tmp/orbital-software-path) para revisarlas.
final class PlayerSoftwarePathUITests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private var folder: String { env["SHOTS"] ?? "/tmp/orbital-software-path" }

    private func shot(_ name: String) {
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }

    /// El zoom puesto, como lo dice el renglón «Zoom» del «⋯».
    private func zoomLabel(_ app: XCUIApplication) -> String {
        if !app.buttons["player-more"].waitForExistence(timeout: 2) { app.tap() }
        guard app.buttons["player-more"].waitForExistence(timeout: 3) else { return "" }
        app.buttons["player-more"].tap()
        let row = app.buttons["player-zoom"]
        _ = row.waitForExistence(timeout: 5)
        let label = row.label
        app.buttons["player-more"].tap()
        row.waitForDisappearance(timeout: 3)
        return label
    }

    /// Que se vaya la carga (el video ya suena).
    private func waitForPlaying(_ app: XCUIApplication, timeout: TimeInterval = 30) {
        _ = app.buttons["player-close"].waitForExistence(timeout: 10)
        app.buttons["player-loading"].waitForDisappearance(timeout: timeout)
    }

    /// Trae los controles con un toque si no están, y espera la barra.
    private func showControls(_ app: XCUIApplication) {
        let scrub = app.descendants(matching: .any)["player-scrub"]
        if !scrub.exists { app.tap(); _ = scrub.waitForExistence(timeout: 2) }
    }

    func testA43MkvPlaysRotatesAndComesBack() throws {
        let video = try XCTUnwrap(env["DEMO_VIDEO"], "sin DEMO_VIDEO: corre scripts/ios_software_path.sh")
        let tag = env["DEMO_SOFTWARE"] == "1" ? "software" : "nativo"
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0096697", "-demo-open", "play",
                               "-demo-video", video] + (tag == "software" ? ["-demo-software-path"] : [])
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        waitForPlaying(app)
        shot("\(tag)-1-horizontal")
        XCTAssertFalse(app.buttons["Cargando"].exists, "ya suena (no se quedó cargando)")

        app.buttons["player-close"].waitForDisappearance(timeout: 10)   // que se escondan los controles
        app.pinch(withScale: 2, velocity: 1)   // «Recortar» en horizontal
        shot("\(tag)-2-horizontal-recortar")

        XCUIDevice.shared.orientation = .portrait
        waitUntil(5) { let f = app.windows.firstMatch.frame; return f.height > f.width }
        app.waitForSettled(timeout: 5)
        shot("\(tag)-3-vertical")
        XCTAssertFalse(zoomLabel(app).contains("Llenar"), "al girar a vertical, el cuadro completo (parado no hay zoom)")

        XCUIDevice.shared.press(.home)
        sleep(3)   // espera-fija: el rato fuera de la app es lo que se prueba
        app.activate()
        app.waitForSettled(timeout: 10)
        waitForPlaying(app, timeout: 20)
        shot("\(tag)-4-de-vuelta")
        if !app.buttons["player-close"].exists { app.tap() }
        XCTAssertTrue(app.buttons["player-close"].waitForExistence(timeout: 5), "el reproductor sigue abierto")
    }

    /// Arrastrar la barra hacia lo ya visto enseña la imagen de ese minuto sobre la burbuja (27 nov 2026). El dedo se queda
    /// puesto `HOLD` segundos para que `simctl io screenshot`, desde fuera, la capture.
    func testScrubbingBackShowsTheMinuteStill() throws {
        let video = try XCTUnwrap(env["DEMO_VIDEO"], "sin DEMO_VIDEO: corre scripts/ios_software_path.sh")
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0096697", "-demo-open", "play",
                               "-demo-versions", "-demo-video", video]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        waitForPlaying(app)
        sleep(15)   // espera-fija: que suene un tramo, para arrastrar hacia atrás sobre lo ya visto
        shot("still-0-sonando")
        showControls(app)
        let bar = app.otherElements["player-scrub"].exists ? app.otherElements["player-scrub"] : app.sliders["player-scrub"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        let at = shownTime(app)
        let frame = bar.frame, duration = 600.0
        let x = { (t: Double) in frame.minX + frame.width * CGFloat(t / duration) }
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x(at), dy: frame.midY))
        let end = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x(max(2, at - 12)), dy: frame.midY))
        start.press(forDuration: 0.2, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: Double(env["HOLD"] ?? "6") ?? 6)
    }

    /// Lo que dice la barra de avance («2:07 / 9:59»), con los controles a la vista.
    private func shownTime(_ app: XCUIApplication) -> Double {
        showControls(app)
        let element = app.otherElements["player-scrub"].exists ? app.otherElements["player-scrub"] : app.sliders["player-scrub"]
        let text = (element.value as? String) ?? ""
        let first = text.components(separatedBy: " / ").first ?? ""
        let parts = first.split(separator: ":").compactMap { Double($0) }
        return parts.reduce(0) { $0 * 60 + $1 }
    }

    /// Volver a la app sigue donde ibas (antes se volvía a cargar desde 0:00) y la pantalla queda en orden.
    func testBackFromBackgroundKeepsThePlace() throws {
        let video = try XCTUnwrap(env["DEMO_VIDEO"], "sin DEMO_VIDEO: corre scripts/ios_software_path.sh")
        let tag = env["DEMO_SOFTWARE"] == "1" ? "software" : "nativo"
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0096697", "-demo-open", "play",
                               "-demo-player-portrait", "-demo-video", video] + (tag == "software" ? ["-demo-software-path"] : [])
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        waitForPlaying(app)
        sleep(10)   // espera-fija: que el video avance unos segundos antes de salir
        let before = shownTime(app)
        shot("\(tag)-fondo-1-antes")
        XCTAssertGreaterThan(before, 5, "ya iba avanzando")
        XCUIDevice.shared.press(.home)
        sleep(5)   // espera-fija: el rato fuera de la app es lo que se prueba
        app.activate()
        app.waitForSettled(timeout: 10)
        waitForPlaying(app, timeout: 20)
        shot("\(tag)-fondo-2-vuelta")
        let after = shownTime(app)
        shot("\(tag)-fondo-3-despues")
        XCTAssertGreaterThanOrEqual(after, before - 2, "sigue donde iba (\(before) → \(after)), no desde 0:00")
        XCTAssertTrue(app.buttons["player-close"].exists, "con la barra de arriba")
    }

    /// Abre el MKV servido desde la Mac en vertical, con el video a la altura `center` (-1: donde abre).
    private func launch(_ center: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0096697", "-demo-open", "play",
                               "-demo-player-portrait", "-demo-video", env["DEMO_VIDEO"] ?? "", "-player-portrait-center", center]
            + (env["DEMO_SOFTWARE"] == "1" ? ["-demo-software-path"] : [])
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        waitForPlaying(app)
        return app
    }

    /// En pausa, salir y volver: regresa en pausa en el mismo punto, con ✕ y la barra; play sigue de ahí.
    /// Subir el video arrastrando hasta arriba: queda entero (sin cortarse bajo el reloj) y no brinca al soltarlo.
    /// (Capturas p1…p5 y r1…r5 en SHOTS.)

    func testPausedReturnThenPlay() throws {
        _ = try XCTUnwrap(env["DEMO_VIDEO"])
        let app = launch("0.5")
        if !app.buttons["Pausa"].exists { app.tap(); app.buttons["Pausa"].waitForHittable(timeout: 3) }
        app.buttons["Pausa"].tap(); _ = app.buttons["Seguir viendo"].waitForExistence(timeout: 3)
        shot("p1-pausado")
        XCUIDevice.shared.press(.home); sleep(6); app.activate()   // espera-fija: el rato fuera de la app es lo que se prueba
        app.waitForSettled(timeout: 10)
        shot("p2-de-vuelta")
        if !app.buttons["Seguir viendo"].exists { app.tap(); app.buttons["Seguir viendo"].waitForHittable(timeout: 3) }
        shot("p3-con-controles")
        app.buttons["Seguir viendo"].tap(); _ = app.buttons["Pausa"].waitForExistence(timeout: 3)
        shot("p4-play"); sleep(4); shot("p5-play-4s-despues")   // espera-fija: la captura mide cómo sigue a los 4 s de play
    }
    func testRaiseVideoByDragging() throws {
        _ = try XCTUnwrap(env["DEMO_VIDEO"])
        let app = launch("-1")
        let win = app.windows.firstMatch
        // la agarradera: el borde de abajo del video (cerca de y = 60 + alto 9/16 del ancho)
        _ = win.frame
        let start = win.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))   // lo negro de abajo: mueve el video
        let mid = win.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.66))
        let end = win.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        shot("r1-antes")
        start.press(forDuration: 0.05, thenDragTo: mid, withVelocity: 40, thenHoldForDuration: 0.6)
        shot("r2-un-poco")
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: 300, thenHoldForDuration: 0.2)
        shot("r3-arriba-0s"); sleep(1); shot("r4-arriba-1s")   // espera-fija: que no brinque al soltarlo se mira 1 s después
        // Al soltar ya se ven los controles: un toque solo si no (otro toque los escondería).
        if !app.buttons["player-close"].exists { app.tap(); app.buttons["player-close"].waitForHittable(timeout: 3) }
        shot("r5-controles")
        XCTAssertTrue(app.buttons["player-close"].exists, "con la barra de ✕")
        XCTAssertLessThan(app.buttons["player-close"].frame.maxY, app.windows.firstMatch.frame.maxY, "✕ dentro de la pantalla")
    }
}
