import XCTest

/// LD2-B (27 nov 2026): en la pantalla de afuera del Duo, Inicio va en el renglón de la hora: el logo, el control y tu foto a la
/// izquierda; la hora, la señal y la cámara a la derecha. Nada escondido en un botón «…», y los dos botones se tocan. En
/// cualquier otro iPhone (el 17 Pro) el encabezado sigue debajo de la hora, como siempre. Solo corre en iPhone.
final class DuoHomeBarUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "solo en iPhone")
        app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-appearance", "light"]
        app.launch()
    }

    private var duo: Bool {
        let f = app.windows.firstMatch.frame
        return f.height > f.width && f.width / f.height > 0.6
    }

    func testHomeSharesTheClockRowOnlyOnTheDuo() {
        let remote = app.buttons["home-remote"]
        XCTAssertTrue(remote.waitForExistence(timeout: 30), "el control, en el encabezado de Inicio")
        let profile = app.buttons["Ajustes"].firstMatch
        XCTAssertTrue(profile.exists, "y tu foto")
        let top = app.windows.firstMatch.frame.minY
        if duo {
            // El renglón de la hora mide ~50: los dos botones caben ahí, no debajo.
            XCTAssertLessThan(remote.frame.midY - top, 60, "en el Duo, el control va en el renglón de la hora")
            XCTAssertLessThan(profile.frame.midY - top, 60, "y tu foto también")
            XCTAssertFalse(app.buttons["Más"].exists, "nada escondido en «…»")
            let screen = app.windows.firstMatch.frame
            if screen.width >= 600 {
                XCTAssertGreaterThan(remote.frame.minX, screen.midX, "El par queda a la derecha del centro")
                XCTAssertGreaterThan(profile.frame.midX, screen.minX + screen.width * 0.70)
                assertDistinctButtonCenters(remote, profile)
                XCTAssertEqual(remote.frame.midY, profile.frame.midY, accuracy: 3)
                XCTAssertTrue(profile.isHittable)
            }
        } else {
            XCTAssertGreaterThan(remote.frame.midY - top, 60, "en los demás iPhone, el encabezado sigue debajo de la hora")
        }
        XCTAssertTrue(remote.isHittable)
        remote.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Pad de la TV"].waitForExistence(timeout: 10), "el control abre")
    }

    func testDuoKeepsOneRowAndRemoteDuringPlayback() throws {
        try XCTSkipUnless(duo, "solo en el Duo de pie")
        app.launchArguments += ["-demo-tv-horror", "-demo-downloads", "-demo-free-tabs", "-demo-tab", "0"]
        app.launch()
        let remote = app.buttons["home-remote"]
        let logo = app.descendants(matching: .any)["Orbital"].firstMatch
        let profile = app.buttons["Ajustes"].firstMatch
        XCTAssertTrue(remote.waitForHittable(timeout: 20))
        XCTAssertTrue(logo.waitForExistence(timeout: 10))
        XCTAssertTrue(profile.waitForHittable(timeout: 5))
        if app.windows.firstMatch.frame.width >= 600 {
            XCTAssertGreaterThan(logo.frame.width, logo.frame.height * 2, "la pantalla interior muestra el nombre junto al planeta")
        } else {
            XCTAssertLessThan(logo.frame.width, logo.frame.height * 2, "la exterior deja libre el espacio del nombre")
        }
        XCTAssertEqual(profile.frame.midY, remote.frame.midY, accuracy: 3)
        XCTAssertEqual(profile.frame.midY, logo.frame.midY, accuracy: 4)
        XCTAssertLessThan(logo.frame.maxX, remote.frame.minX)
        // La zona táctil ampliada del icono puede entrar en el espacio entre botones. Ambos centros quedan disponibles.
        assertDistinctButtonCenters(remote, profile)
        XCTAssertFalse(app.buttons["Más"].exists)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        if app.windows.firstMatch.frame.width >= 600 {
            XCTAssertLessThan(profile.frame.midY, app.windows.firstMatch.frame.minY + 60)
            XCTAssertEqual(profile.frame.midY, remote.frame.midY, accuracy: 3)
            XCTAssertEqual(profile.frame.midY, logo.frame.midY, accuracy: 4)
        }
        shot.name = "DuoVertical"
        shot.lifetime = .keepAlways
        add(shot)
        remote.tap()
        XCTAssertTrue(app.descendants(matching: .any)["remote-sheet"].firstMatch.waitForExistence(timeout: 10))
    }

    func testOpenDuoKeepsActionsOnTheRightInLandscape() throws {
        try XCTSkipUnless(duo && app.windows.firstMatch.frame.width >= 600, "requiere la pantalla interior del Duo")
        app.launchArguments += ["-demo-tv-horror", "-demo-downloads", "-demo-free-tabs", "-demo-tab", "0"]
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }
        for orientation: UIDeviceOrientation in [.landscapeLeft, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            let remote = app.buttons["home-remote"]
            let profile = app.buttons["Ajustes"].firstMatch
            let window = app.windows.firstMatch
            let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in window.frame.width > window.frame.height }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 8), .completed)
            XCTAssertTrue(remote.waitForHittable(timeout: 10))
            XCTAssertTrue(profile.isHittable)
            XCTAssertGreaterThan(remote.frame.midX, window.frame.midX)
            assertDistinctButtonCenters(remote, profile)
            XCTAssertEqual(remote.frame.midY, profile.frame.midY, accuracy: 3)
        }
    }

    private func assertDistinctButtonCenters(_ remote: XCUIElement, _ profile: XCUIElement,
                                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThan(remote.frame.midX, profile.frame.minX, file: file, line: line)
        XCTAssertGreaterThan(profile.frame.midX, remote.frame.maxX, file: file, line: line)
    }

    func testConsoleNoticeTogglesHelpAndRetainsRetry() {
        app.terminate()
        app.launchArguments += ["-demo-down", "orbital"]
        app.launch()
        let help = app.buttons["degraded-help"].firstMatch
        XCTAssertTrue(help.waitForHittable(timeout: 32))
        let impact = app.staticTexts["El control y el envío a la TV están en pausa."].firstMatch
        XCTAssertTrue(impact.exists)
        let detail = app.staticTexts["Qué revisar en tu consola"].firstMatch
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        XCTAssertFalse(detail.exists)
        capture("Aviso-compacto")
        help.tap()
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Puedes seguir explorando y ver tus descargas."].exists)
        capture("Aviso-con-ayuda")
        help.tap()
        XCTAssertTrue(detail.waitForNonExistence(timeout: 5))
        let retry = app.buttons["degraded-action"].firstMatch
        XCTAssertTrue(retry.isHittable)
        XCTAssertGreaterThanOrEqual(retry.frame.height, 43.5, "el área de toque se conserva aunque la cápsula se vea más baja")
        retry.tap()
        XCTAssertTrue(help.waitForHittable(timeout: 30))
    }

    func testTheAvatarOpensSettings() {
        let profile = app.buttons["Ajustes"].firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 30))
        XCTAssertTrue(profile.isHittable, "tu foto se toca")
        profile.tap()
        XCTAssertTrue(app.navigationBars["Ajustes"].waitForExistence(timeout: 10), "y abre Ajustes")
    }

    /// DK-B: al bajar, la barra de pestañas se encoge a un solo botón (la pestaña en la que estás); al subir, vuelve completa.
    func testTheTabBarShrinksWhenScrollingDown() {
        let explore = app.tabBars.buttons["Explorar"]
        XCTAssertTrue(explore.waitForExistence(timeout: 30), "la barra completa al abrir")
        XCTAssertTrue(explore.isHittable)
        let window = app.windows.firstMatch
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        from.press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        waitUntil(5) { !(explore.exists && explore.isHittable) }
        XCTAssertFalse(explore.exists && explore.isHittable, "al bajar, la barra se encoge a un botón")
        // Al subir con la mano (un deslizar con impulso, como el pulgar): iOS regresa la barra. Un arrastre lento sin soltar no
        // cuenta como «subir» para iOS (28 nov 2026: así fallaba esta prueba, no la app).
        for _ in 0..<3 where !(explore.exists && explore.isHittable) {
            app.swipeDown(velocity: .fast)
            waitUntil(3) { explore.exists && explore.isHittable }
        }
        XCTAssertTrue(explore.exists && explore.isHittable, "al subir, vuelve completa")
    }

    /// HB1-B: el filtro de Inicio va en la esquina de la portada en todo iPhone (primero el Duo; desde el 27 nov también los
    /// demás, «lo más posible la misma aplicación»); se abre con los tres y filtra.
    func testTheKindFilterSitsOnTheHeroOnTheDuo() {
        let pill = app.buttons["kind-all"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 30), "el filtro de Inicio")
        let top = app.windows.firstMatch.frame.minY
        XCTAssertGreaterThan(pill.frame.minY - top, 60, "sobre la portada (no en el renglón de arriba)")
        XCTAssertGreaterThan(pill.frame.midX, app.windows.firstMatch.frame.midX, "en su esquina derecha")
        XCTAssertFalse(app.navigationBars.buttons["kind-all"].exists, "y no se repite arriba")
        pill.tap()
        let movies = app.buttons["kind-movie"].firstMatch
        XCTAssertTrue(movies.waitForExistence(timeout: 5), "se abre con los tres")
        movies.tap()
        XCTAssertTrue(app.buttons["kind-movie"].firstMatch.waitForExistence(timeout: 5), "y se queda en Películas")
    }
}
