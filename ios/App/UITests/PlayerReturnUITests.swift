import XCTest

/// Salir de la app y volver, con la app de verdad y un MKV largo servido desde la Mac (`scripts/ios_video_server.py`, con
/// `DEMO_VIDEO` apuntando a él; sin `DEMO_VIDEO` no corre). Fer, 8 dic 2026: «salgo de la app, vuelvo, le doy reproducir y se
/// vuelve a cargar» y, con «Un Simpson al azar» en el iPhone Duo, «cada vez que salgo y regreso, cambia de episodio».
final class PlayerReturnUITests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    /// Cuánto se está fuera: más que lo que iOS deja vivo el video en pausa (~30 s), para que el motor lo suelte.
    private var away: UInt32 { UInt32(env["AWAY"] ?? "") ?? 45 }

    private func launch(_ open: [String]) throws -> XCUIApplication {
        let video = try XCTUnwrap(env["DEMO_VIDEO"], "sin DEMO_VIDEO: sirve un MKV largo con scripts/ios_video_server.py")
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-video", video] + open
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        return app
    }

    private func note(_ text: String) {
        print("[volver] \(text)")
        guard let folder = env["SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let file = "\(folder)/volver.txt"
        let old = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
        try? (old + text + "\n").write(toFile: file, atomically: true, encoding: .utf8)
    }

    private func shot(_ name: String) {
        guard let folder = env["SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }

    /// El botón grande, con los controles a la vista (se esconden solos: un toque los trae).
    private func bigButton(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let b = app.buttons[label]
        for _ in 0..<3 where !(b.exists && b.isHittable) { app.tap(); _ = b.waitForExistence(timeout: 2) }
        return b
    }

    /// Que se vaya la carga y suene unos segundos (el punto ya avanzó).
    private func waitForPlaying(_ app: XCUIApplication) {
        _ = app.buttons["player-close"].waitForExistence(timeout: 10)
        app.buttons["player-loading"].waitForDisappearance(timeout: 30)
        sleep(3)   // espera-fija: que el video avance unos segundos antes de pausar o salir
    }

    /// «12:34 / 25:00» → 754.
    private func position(_ app: XCUIApplication) -> Double? {
        guard let value = app.descendants(matching: .any)["player-scrub"].value as? String,
              let shown = value.components(separatedBy: " / ").first else { return nil }
        let parts = shown.split(separator: ":").compactMap { Double($0) }
        guard !parts.isEmpty else { return nil }
        return parts.reduce(0) { $0 * 60 + $1 }
    }

    /// En pausa, un rato largo fuera (el motor suelta el video) y de vuelta: tocar play suena en el mismo punto, sin pasar por la
    /// pantalla de carga ni volver a empezar.
    func testPlayRightAfterALongTimeAwayGoesOnAtTheSamePoint() throws {
        let app = try launch(["-demo-title", "series:tt0386676", "-demo-open", "play", "-demo-player-portrait"])
        waitForPlaying(app)
        bigButton(app, "Pausa").tap()
        XCTAssertTrue(app.buttons["Seguir viendo"].waitForExistence(timeout: 5), "en pausa")
        let before = try XCTUnwrap(position(app), "se lee dónde va")
        XCUIDevice.shared.press(.home)
        sleep(away)   // espera-fija: el rato fuera de la app (más de lo que iOS deja vivo el video) es lo que se prueba
        app.activate()
        let back = Date()
        let play = bigButton(app, "Seguir viendo")
        XCTAssertTrue(play.exists, "al volver está el play, no una pantalla de carga")
        shot("volver-1-de-vuelta")
        play.tap()
        let tapped = Date()
        // Suena cuando el punto avanza (no cuando el botón cambia: eso es al instante).
        var moved: Date?, sawLoading = false, last = before
        while moved == nil, Date().timeIntervalSince(tapped) < 20 {
            if app.buttons["Cargando"].exists { sawLoading = true }
            if let now = position(app) { last = now; if now >= before + 1 { moved = Date() } }
        }
        shot("volver-2-sonando")
        let wait = (moved ?? Date()).timeIntervalSince(tapped)
        note(String(format: "fuera %d s · iba en %.0f s · del regreso al toque %.1f s · del toque a avanzar un segundo %.1f s · quedó en %.0f s · carga a la vista: %@",
                    away, before, tapped.timeIntervalSince(back), wait, last, sawLoading ? "sí" : "no"))
        XCTAssertNotNil(moved, "tras tocar play el video avanza")
        XCTAssertLessThan(last, before + 15, "sigue donde iba (no brinca ni vuelve a empezar)")
        XCTAssertGreaterThanOrEqual(last, before, "y no regresa al principio")
        XCTAssertLessThan(wait, 4, "y suena pronto: un segundo de video más lo que tarda el motor en rearmarlo")
    }

    /// En pausa más de lo que el motor aguanta (~30 s fuera): al volver, el video se reabre en silencio donde iba y se queda en
    /// pausa (no arranca solo); tocar play un rato después suena de inmediato, sin la pantalla de carga (Fer, 8 dic 2026).
    func testALongPauseAwayReopensQuietlyAndStaysPaused() throws {
        let app = try launch(["-demo-title", "series:tt0386676", "-demo-open", "play", "-demo-player-portrait"])
        waitForPlaying(app)
        bigButton(app, "Pausa").tap()
        XCTAssertTrue(app.buttons["Seguir viendo"].waitForExistence(timeout: 5), "en pausa")
        let before = try XCTUnwrap(position(app), "se lee dónde va")
        XCUIDevice.shared.press(.home)
        sleep(max(away, 35))   // espera-fija: el rato fuera de la app (más de lo que aguanta el motor) es lo que se prueba
        app.activate()
        // El rearmado en silencio: ni carga a la vista ni arranque solo mientras se reabre.
        var sawLoading = false
        let back = Date()
        while Date().timeIntervalSince(back) < 6 {
            if app.buttons["Cargando"].exists { sawLoading = true }
            usleep(200_000)   // espera-fija: se mira 6 s que no salga la carga ni arranque solo
        }
        let play = bigButton(app, "Seguir viendo")
        XCTAssertTrue(play.exists, "sigue en pausa: no arrancó solo")
        let still = try XCTUnwrap(position(app))
        XCTAssertLessThan(abs(still - before), 2, "y en el mismo punto")
        shot("pausa-larga-1-de-vuelta")
        play.tap()
        let tapped = Date()
        var moved: Date?
        while moved == nil, Date().timeIntervalSince(tapped) < 20 {
            if app.buttons["Cargando"].exists { sawLoading = true }
            if let now = position(app), now >= before + 1 { moved = Date() }
        }
        shot("pausa-larga-2-sonando")
        let wait = (moved ?? Date()).timeIntervalSince(tapped)
        note(String(format: "pausa larga: fuera %d s · iba en %.0f s · del toque a avanzar un segundo %.1f s · carga a la vista: %@",
                    max(away, 35), before, wait, sawLoading ? "sí" : "no"))
        XCTAssertNotNil(moved, "tras tocar play el video avanza")
        XCTAssertFalse(sawLoading, "sin pantalla de carga al volver ni al tocar play")
        XCTAssertLessThan(wait, 2.5, "ya estaba reabierto: suena al instante")
    }

    /// Sonando con la pantalla apagada, la conexión se atora a media película (servidor con `ATORAR`): el video se destraba solo,
    /// sin abrir el teléfono, y al volver va mucho más adelante del atoro (Fer, 10 dic 2026: un Simpson se paró con el Duo
    /// cerrado y ya no cargaba). Solo corre con `STALL_TEST=1` y el servidor arrancado con `ATORAR`.
    func testAStallWithTheScreenOffRecoversOnItsOwn() throws {
        try XCTSkipUnless(env["STALL_TEST"] == "1", "necesita el servidor con ATORAR")
        let app = try launch(["-demo-title", "series:tt0386676", "-demo-open", "play", "-demo-player-portrait"])
        waitForPlaying(app)
        _ = bigButton(app, "Pausa")
        let before = try XCTUnwrap(position(app), "ya suena")
        XCUIDevice.shared.press(.home)
        sleep(150)   // espera-fija: con la pantalla apagada el atoro tiene que pasar y destrabarse solo
        app.activate()
        app.waitForSettled(timeout: 5)
        _ = bigButton(app, "Pausa")
        let now = try XCTUnwrap(position(app))
        shot("atoro-de-vuelta")
        note(String(format: "atoro con la pantalla apagada: iba en %.0f s, al volver en %.0f s", before, now))
        XCTAssertGreaterThan(now, before + 100, "siguió sonando fuera: se destrabó sin abrir el teléfono")
    }

    /// «Un Simpson al azar»: salir y volver deja el mismo episodio, sonando donde iba.
    func testTheRandomSimpsonsEpisodeStaysWhenYouLeaveAndComeBack() throws {
        let app = try launch(["-demo-free-tabs", "-demo-open", "control-simpsons"])
        let title = app.descendants(matching: .any)["player-title"]
        for _ in 0..<10 where !title.exists { _ = title.waitForExistence(timeout: 2); if !title.exists { app.tap() } }
        XCTAssertTrue(title.waitForExistence(timeout: 5), "el episodio al azar ya suena")
        let episode = title.label
        app.buttons["player-loading"].waitForDisappearance(timeout: 30)
        sleep(3)   // espera-fija: que suene unos segundos antes de salir
        _ = bigButton(app, "Pausa")
        let before = try XCTUnwrap(position(app))
        XCUIDevice.shared.press(.home)
        sleep(min(away, 15))   // espera-fija: el rato fuera de la app es lo que se prueba
        app.activate()
        app.waitForSettled(timeout: 10)
        _ = bigButton(app, "Pausa")
        shot("simpson-de-vuelta")
        XCTAssertTrue(title.exists, "el reproductor sigue abierto")
        XCTAssertEqual(title.label, episode, "el mismo episodio: no se tira el azar otra vez")
        let after = try XCTUnwrap(position(app))
        note(String(format: "Simpson: «%@» · iba en %.0f s · al volver %.0f s", episode, before, after))
        XCTAssertGreaterThanOrEqual(after, before, "sigue donde iba, no desde el principio")
        XCTAssertFalse(app.buttons["Cargando"].exists, "sin pantalla de carga")
    }

    /// Cerrar el episodio al azar regresa a Inicio y ahí se queda: ni vuelve a abrir el mismo ni gira otro.
    func testClosingTheRandomEpisodeGoesBackHomeAndStaysThere() throws {
        let app = try launch(["-demo-free-tabs", "-demo-open", "control-simpsons"])
        let title = app.descendants(matching: .any)["player-title"]
        for _ in 0..<10 where !title.exists { _ = title.waitForExistence(timeout: 2); if !title.exists { app.tap() } }
        XCTAssertTrue(title.waitForExistence(timeout: 5), "el episodio al azar ya suena")
        let close = app.buttons["player-close"].firstMatch
        if !(close.exists && close.isHittable) { app.tap() }
        close.tap()
        sleep(8)   // espera-fija: se mira más de lo que tarda la ruleta en girar y abrir otro (que NO pase)
        shot("simpson-cerrado")
        XCTAssertFalse(title.exists, "el reproductor se cerró y no se abrió otro")
        XCTAssertFalse(app.buttons["Cancelar"].exists, "y la ruleta se fue con él")
        XCTAssertTrue(app.tabBars.firstMatch.exists || app.buttons["Inicio"].exists, "de vuelta en Inicio")
    }
}
