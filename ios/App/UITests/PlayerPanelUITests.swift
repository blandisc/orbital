import XCTest

/// El reproductor: botones con nombre y la hoja «Audio y subtítulos» (con su pestaña «Versión»).
final class PlayerPanelUITests: XCTestCase {
    private func checkVersionRows(_ app: XCUIApplication, name: String) {
        let bilingual = app.buttons["version-es-419-4K"].firstMatch
        let dual = app.buttons["version-es-419-1080p"].firstMatch
        guard bilingual.waitForExistence(timeout: 12), dual.waitForExistence(timeout: 5) else {
            XCTFail("Faltan las dos versiones anunciadas en latino")
            return
        }
        XCTAssertTrue(bilingual.label.contains("Inglés"), bilingual.label)
        XCTAssertFalse(dual.label.contains("Inglés"), dual.label)
        XCTAssertGreaterThanOrEqual(bilingual.frame.height, 44)
        XCTAssertEqual(bilingual.frame.minX, dual.frame.minX, accuracy: 1)
        XCTAssertEqual(bilingual.frame.maxX, dual.frame.maxX, accuracy: 1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testVersionsBeforePlaying() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-versions", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "movie:tt22022452", "-demo-open", "sources"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        checkVersionRows(app, name: "Ficha")
        let all = app.buttons["sources-all"]
        XCTAssertTrue(all.waitForHittable(timeout: 6))
        all.tap()
        XCTAssertTrue(all.waitForHittable(timeout: 6))
        all.tap()
        XCTAssertTrue(app.buttons["version-es-419-4K"].firstMatch.waitForExistence(timeout: 8))
    }

    func testAudioAndSubtitlesOpensFromTheSubtitleButtonWithItsVersionTab() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-versions", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "movie:tt22022452", "-demo-open", "play"]
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        _ = app.buttons["player-loading"].waitForDisappearance(timeout: 20)
        let subtitles = app.buttons["player-next-subtitle"]
        for _ in 0..<3 where !subtitles.waitForHittable(timeout: 2) { app.tap() }
        XCTAssertTrue(subtitles.waitForHittable(timeout: 10))
        subtitles.tap()
        let versionTab = app.buttons["subtitle-dock-version-tab"]
        guard versionTab.waitForHittable(timeout: 10) else { return XCTFail("Falta la pestaña Versión") }
        XCTAssertTrue(app.buttons["subtitle-dock-heard"].exists)
        XCTAssertTrue(app.buttons["subtitle-dock-read"].exists)
        versionTab.tap()
        XCTAssertTrue(app.buttons["sources-all"].waitForExistence(timeout: 8))
        checkVersionRows(app, name: "Reproductor")
        app.buttons["subtitle-dock-read"].tap()
        let done = app.buttons["subtitle-dock-done"]
        XCTAssertTrue(done.waitForHittable(timeout: 5))
        done.tap()
        XCTAssertTrue(versionTab.waitForNonExistence(timeout: 5))
    }

    /// «Episodios» (solo el ícono): abre la lista bajo el video, con el que suena marcado; tocar otro lo pone.
    func testEpisodesButtonOpensTheListAndPlaysThePickedEpisode() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-demo-player-portrait"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let episodes = app.buttons["player-episodes"]
        if !episodes.waitForExistence(timeout: 15) { app.tap() }
        XCTAssertTrue(episodes.waitForExistence(timeout: 10), "el ícono «Episodios» en la barra")
        XCTAssertEqual(episodes.label, "Episodios", "VoiceOver lo nombra aunque no tenga texto")
        // Los controles se esconden solos: si ya se fueron (o van de salida), un toque los trae antes de tocar «Episodios».
        for _ in 0..<2 where !app.buttons["episodes-done"].exists {
            if !(episodes.exists && episodes.isHittable) { app.tap(); _ = episodes.waitForExistence(timeout: 5) }
            episodes.tap()
            _ = app.buttons["episodes-done"].waitForExistence(timeout: 5)
        }
        let six = app.buttons.matching(NSPredicate(format: "label CONTAINS 'episodio 6,'")).firstMatch
        XCTAssertTrue(six.waitForExistence(timeout: 10), "la lista con el episodio 6")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'episodio 5,' AND value == 'Viendo'")).firstMatch.exists, "el que suena dice «Viendo»")
        six.tap()
        XCTAssertTrue(app.buttons["episodes-done"].waitForNonExistence(timeout: 5), "la lista se cierra al elegir")
        app.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'E6'")).firstMatch.waitForExistence(timeout: 15), "ya suena el episodio 6")
    }

    /// En vertical (abierta con `-demo-player audio`): bajo el video, con su título y «Listo», que la cierra.
    func testAudioAndSubtitlesInPortrait() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-demo-player-portrait", "-demo-player", "audio"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let done = app.buttons["subtitle-dock-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 20), "abre «Audio y subtítulos» bajo el video")
        XCTAssertTrue(app.buttons["subtitle-dock-heard"].exists && app.buttons["subtitle-dock-read"].exists,
                      "con sus pestañas «Audio» y «Subtítulos», sin título (OL-A)")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5), "«Listo» la cierra")
    }

    /// En horizontal el siguiente episodio es una cinta pegada al borde derecho, como en la TV (26 nov 2026): «Ahora no» y su
    /// tarjeta llegan hasta el marco, sin aire a la derecha.
    func testUpNextIsARibbonOnTheRightEdge() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-demo-player-state", "upnext"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        XCTAssertTrue(app.buttons["Ahora no"].waitForExistence(timeout: 15), "la tarjeta del siguiente episodio")
        app.waitForSettled(timeout: 5)
        if let folder = ProcessInfo.processInfo.environment["SHOTS"] {
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/upnext-cinta.png"))
        }
        let screen = app.windows.firstMatch.frame
        let button = app.buttons["Ahora no"].frame
        // El botón queda a un aire de tarjeta de la orilla de la cinta, y la cinta, en el borde (más la zona segura).
        XCTAssertGreaterThan(button.maxX, screen.maxX - 140, "la cinta va pegada al borde derecho, no flota con aire")
    }

    /// Bloqueado: sale el aviso de arriba y se va solo; un toque trae «Desbloquear» y ese botón desbloquea.
    /// La tarjeta de «Siguiente episodio» no se ve.
    func testLockShowsAnUnlockButtonAndHidesUpNext() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-demo-player-state", "upnext"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        XCTAssertTrue(app.buttons["Ahora no"].waitForExistence(timeout: 20), "la tarjeta del siguiente episodio")
        app.tap()
        if !app.buttons["player-more"].waitForExistence(timeout: 3) { app.tap() }
        let more = app.buttons["player-more"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let lock = app.buttons["player-lock"]
        XCTAssertTrue(lock.waitForExistence(timeout: 3), "el «⋯» abre con Bloquear")
        sleep(6)   // espera-fija: más que lo que tardan los controles en esconderse; se mide que el globo sigue abierto
        XCTAssertTrue(lock.exists, "con el «⋯» abierto los controles no se esconden")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "player-more"; shot.lifetime = .keepAlways; add(shot)
        lock.tap()
        let notice = app.descendants(matching: .any)["player-lock-notice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 3), "al bloquear aparece el aviso")
        XCTAssertFalse(app.buttons["player-unlock"].exists, "al bloquear no sale «Desbloquear»")
        XCTAssertFalse(app.buttons["Ahora no"].exists, "bloqueado, la tarjeta no se ve ni se toca")
        XCTAssertTrue(notice.waitForNonExistence(timeout: 4), "y se va solo")
        app.tap()
        let unlock = app.buttons["player-unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 3), "un toque trae «Desbloquear»")
        unlock.tap()
        XCTAssertTrue(app.buttons["player-close"].waitForExistence(timeout: 3), "desbloquear trae los controles")
        XCTAssertTrue(app.buttons["Ahora no"].exists, "y la tarjeta")
    }

    /// El zoom: al tocarlo sale el aviso con el modo nuevo (se captura justo después del toque).
    func testZoomShowsItsToast() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play"]
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        _ = app.buttons["Cargando"].waitForDisappearance(timeout: 20)
        if !app.buttons["player-more"].waitForExistence(timeout: 3) { app.tap() }
        XCTAssertTrue(app.buttons["player-more"].waitForExistence(timeout: 5))
        app.buttons["player-more"].tap()   // el zoom va en el «⋯», con el modo puesto a la derecha
        let zoom = app.buttons["player-zoom"]
        XCTAssertTrue(zoom.waitForExistence(timeout: 5))
        zoom.tap()
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "player-zoom-toast"; shot.lifetime = .keepAlways; add(shot)
        XCUIDevice.shared.orientation = .portrait
    }

    /// El «⋯» ya no repite «Audio y subtítulos» (era la misma hoja que el botón de subtítulos).
    func testTheMoreMenuDoesNotRepeatAudioAndSubtitles() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play", "-demo-player-portrait"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        _ = app.buttons["Cargando"].waitForDisappearance(timeout: 20)
        let more = app.buttons["player-more"]
        if !more.waitForHittable(timeout: 3) { app.tap() }
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        XCTAssertTrue(app.buttons["player-lock"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["player-settings"].exists)
    }
}
