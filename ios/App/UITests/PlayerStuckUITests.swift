import XCTest

/// El reproductor cuando una versión se queda cargando, y el panel «Audio y subtítulos» en vertical con un video 4:3, con el MKV
/// servido desde la Mac (`scripts/ios_software_path.sh`; con `HANG=v=1` la versión que abre primero nunca contesta). Las capturas van a
/// `SHOTS` (o /tmp/orbital-stuck). Sin `DEMO_VIDEO` no corre.
final class PlayerStuckUITests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private var folder: String { env["SHOTS"] ?? "/tmp/orbital-stuck" }

    private func shot(_ name: String) {
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }

    private func launch(stuckEpisode: Bool = false) throws -> XCUIApplication {
        let video = try XCTUnwrap(env["DEMO_VIDEO"], "sin DEMO_VIDEO: corre scripts/ios_software_path.sh")
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0096697", "-demo-open", "play",
                               "-demo-player-portrait", stuckEpisode ? "-demo-stuck-episode" : "-demo-versions", "-demo-video", video]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        return app
    }

    private func button(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        // Los controles se esconden solos: si no están (o van de salida), un toque los trae.
        let b = app.buttons[id]
        for _ in 0..<3 where !(b.exists && b.isHittable) { app.tap(); b.waitForHittable(timeout: 3) }
        return b
    }

    /// La versión que abre se queda cargando: elegir otra a mano la pone a sonar (antes solo se veía la carga).
    func testChoosingAnotherVersionWhileOneIsStuck() throws {
        let app = try launch()
        XCTAssertTrue(app.buttons["player-loading"].waitForExistence(timeout: 15), "se queda cargando")
        shot("s1-cargando")
        XCTAssertTrue(app.buttons["player-close"].waitForExistence(timeout: 5), "con ✕ a la vista mientras carga")
        button(app, "player-more").tap()
        XCTAssertTrue(app.buttons["player-versions"].waitForExistence(timeout: 5), "«Versión» en el «⋯» mientras carga")
        app.buttons["player-versions"].tap()
        app.buttons["sources-all"].tap()
        shot("s2-versiones")
        // Otra que ya está en Real-Debrid («4K · DV · 16.6 GB»): se abre su renglón y «Cambiar a esta».
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "4K · DV · 16.6 GB")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let change = app.buttons["all-sources-primary"]
        XCTAssertTrue(change.waitForExistence(timeout: 5))
        change.tap()
        change.waitForDisappearance(timeout: 5)
        XCTAssertTrue(app.buttons["Cargando"].waitForDisappearance(timeout: 20), "ya suena la que elegiste")
        shot("s3-cambiada")
        app.tap(); app.buttons["player-close"].waitForHittable(timeout: 3); shot("s3-toque")
        // La pantalla de su tamaño: antes, el fondo ambiente la estiraba a 1383 puntos y ✕ y «⋯» quedaban fuera.
        let screen = app.windows.firstMatch.frame
        XCTAssertTrue(screen.contains(app.buttons["player-close"].frame), "✕ dentro de la pantalla (\(app.buttons["player-close"].frame))")
        button(app, "player-more").tap()
        XCTAssertTrue(app.buttons["player-speed"].waitForExistence(timeout: 5))
        shot("s4-menu")
        XCTAssertFalse(app.buttons["player-zoom"].exists, "parado no hay zoom: el video en su franja, no agrandado")
    }

    /// Sin tocar nada: la versión trabada da paso sola a otra antes del plazo normal (antes, si se colgaba al pedirla otra vez,
    /// cargaba para siempre).
    func testAStuckVersionGivesWayOnItsOwn() throws {
        let app = try launch(stuckEpisode: true)
        let start = Date()
        XCTAssertTrue(app.buttons["player-loading"].waitForExistence(timeout: 15), "se queda cargando")
        XCTAssertTrue(app.buttons["player-close"].waitForExistence(timeout: 5), "✕ a la vista mientras carga")
        shot("a1-cargando")
        // 15 s para abrir más margen para lanzar y pintar en el simulador.
        XCTAssertTrue(app.buttons["Cargando"].waitForDisappearance(timeout: max(5, 30 - Date().timeIntervalSince(start))), "dio paso a otra antes del plazo normal")
        shot("a2-sonando")
        // El cambio automático ya puede mostrar los controles. Tocar sin mirar los ocultaba.
        XCTAssertTrue(button(app, "Pausa").isHittable, "ya suena otra versión")
        shot("a3-controles")
        let scrub = app.descendants(matching: .any)["player-scrub"]
        func seconds() -> Int? {
            guard scrub.exists, let label = scrub.value as? String,
                  let elapsed = label.components(separatedBy: " / ").first else { return nil }
            let parts = elapsed.split(separator: ":").compactMap { Int($0) }
            guard parts.count >= 2 else { return nil }
            return parts.reduce(0) { $0 * 60 + $1 }
        }
        let first = try XCTUnwrap(seconds())
        let limit = Date().addingTimeInterval(8)
        while Date() < limit {
            if !scrub.exists { _ = button(app, "Pausa") }
            if let current = seconds(), current > first { return }
        }
        XCTFail("La versión de reemplazo no avanzó")
    }

    /// El peor caso de abajo en vertical: el video hasta arriba (la barra de ✕ baja con los controles), la tarjeta de «Siguiente
    /// episodio» y letra muy grande. Todo dentro de la pantalla (antes se salían por abajo).
    func testTheControlsBelowTheVideoNeverLeaveTheScreen() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-demo-player-portrait", "-demo-player-state", "upnext", "-player-portrait-center", "0",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        _ = app.buttons["player-close"].waitForExistence(timeout: 15)
        app.buttons["player-loading"].waitForDisappearance(timeout: 20)
        let close = app.buttons["player-close"]
        close.waitForDisappearance(timeout: 10)   // que se escondan los controles antes de traerlos con un toque
        // Un toque a la vez (dos seguidos los vuelven a esconder), sobre el video: el centro de la pantalla cae en la tarjeta
        // de «Siguiente episodio», que no muestra los controles.
        let video = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18))
        for _ in 0..<3 where !close.exists { video.tap(); _ = close.waitForExistence(timeout: 2) }
        XCTAssertTrue(close.waitForHittable(timeout: 2), "con los controles a la vista")
        shot("c1-abajo")
        let screen = app.windows.firstMatch.frame
        print("✕ en \(close.frame), pantalla \(screen)")
        XCTAssertLessThanOrEqual(close.frame.maxY, screen.maxY, "la barra de ✕ dentro de la pantalla")
        XCTAssertTrue(close.isHittable, "y se puede tocar")
    }

    /// «Audio y subtítulos» en vertical: pegado abajo y del alto que pide, sin hueco debajo, al abrir y cerrar renglones, con los
    /// subtítulos apagados o prendidos, y al volver de «Versión».
    func testTheSubtitleDockSitsAtTheBottom() throws {
        let app = try launch()
        app.buttons["player-loading"].waitForDisappearance(timeout: 20)
        button(app, "player-next-subtitle").tap()
        let done = app.buttons["subtitle-dock-done"]
        XCTAssertTrue(done.waitForHittable(timeout: 5))
        let screen = app.windows.firstMatch.frame
        let last = app.buttons["subtitle-dock-version-tab"]
        let card = app.descendants(matching: .any)["subtitle-dock-card"]
        func checkBottom(_ step: String) {
            app.waitForSettled(timeout: 5)
            last.waitForHittable(timeout: 3)
            shot(step)
            let gap = screen.maxY - card.frame.maxY
            print("hueco abajo (\(step)): \(gap)")
            XCTAssertTrue(last.isHittable, "\(step): el panel se ve entero")
            XCTAssertLessThan(gap, 80, "\(step): el panel abajo, sin espacio muerto")
        }
        // S1 (11 nov): renglones con palomita, sin acordeones; cada idioma se pone con un toque y el panel sigue abajo.
        let row = { (name: String) in app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }
        row("Inglés").tap(); checkBottom("d1-ingles")
        row("Apagados").tap(); checkBottom("d2-apagados")
        row("Español").tap(); checkBottom("d3-espanol")
        XCTAssertTrue(app.buttons["subtitle-dock-looks"].exists, "«Aa» (Tamaño y Tiempo) a la vista, sin abrir nada")
        last.tap(); XCTAssertTrue(app.buttons["sources-all"].waitForHittable(timeout: 5)); shot("d4-version")
        app.buttons["subtitle-dock-read"].tap(); checkBottom("d5-de-vuelta")
    }
}
