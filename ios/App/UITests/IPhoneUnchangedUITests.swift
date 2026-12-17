import XCTest

/// Lo que se hizo para el iPad y la Mac no cambia el iPhone (`docs/producto/ipad-y-mac-2026-10.md`): el control es la hoja
/// de siempre (no el panel), Buscar enseña dos géneros por renglón y la ficha y Ajustes van a todo lo ancho (sin el margen
/// de lectura). Guarda una captura de cada una en `ORBITAL_SHOTS` (o /tmp/orbital-shots). En un iPad no corre.
final class IPhoneUnchangedUITests: XCTestCase {
    private var app: XCUIApplication!
    private var folder: String { ProcessInfo.processInfo.environment["ORBITAL_SHOTS"] ?? "/tmp/orbital-shots" }
    private var width: CGFloat { app.windows.firstMatch.frame.width }

    override func setUpWithError() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "solo en iPhone")
        continueAfterFailure = true
        app = XCUIApplication()
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    }

    private func open(_ args: [String]) {
        app.terminate()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle"] + args
        app.launch()
    }

    private func shot(_ name: String) {
        app.waitForSettled(timeout: 5)
        let device = "\(Int(width))x\(Int(app.windows.firstMatch.frame.height))"
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/iphone-\(device)-\(name).png"))
    }

    func testElCarruselDeInicioRespondeAlArranqueYAlDeslizar() {
        open(["-demo-splash"])
        let hero = app.descendants(matching: .any)["home-hero"].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 15))
        let titles = hero.descendants(matching: .any).matching(identifier: "home-hero-title")
        func foregroundTitle() -> XCUIElement? {
            let window = app.windows.firstMatch.frame
            return titles.allElementsBoundByIndex.first { title in
                title.isHittable && title.frame.midX > window.minX && title.frame.midX < window.maxX
            }
        }
        XCTAssertTrue(waitUntil { foregroundTitle() != nil })
        let first = foregroundTitle()?.label
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Inicio-carrusel"
        capture.lifetime = .keepAlways
        add(capture)
        let window = app.windows.firstMatch
        let left = window.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.28))
        let right = window.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.28))
        right.press(forDuration: 0.05, thenDragTo: left, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(waitUntil(8) {
            guard let title = foregroundTitle() else { return false }
            return title.label != first
        }, "deslizar sobre el arte cambia la portada")
        left.press(forDuration: 0.05, thenDragTo: right, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(waitUntil(8) { foregroundTitle()?.label == first }, "deslizar de vuelta recupera la portada")
    }

    func testTheRemoteIsTheUsualSheet() {
        open(["-demo-tv-now", "-demo-open", "remote-full"])
        let type = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Escribir en la TV' OR placeholderValue CONTAINS 'Escribir en la TV'")).firstMatch
        XCTAssertTrue(type.waitForExistence(timeout: 30), "el control completo no abre")
        XCTAssertFalse(app.buttons["remote-panel-close"].exists, "en el iPhone el control no es el panel del iPad")
        shot("control")
    }

    /// Tocar un póster abre la ficha a pantalla completa, como siempre (el panel de la derecha es solo del iPad y la Mac).
    func testAPosterOpensTheTitleFullScreen() {
        open(["-demo-tab", "1", "-demo-mode", "lists"])   // los pósters viven en Explorar (Buscar es el campo)
        let poster = app.buttons["title-link"].firstMatch
        XCTAssertTrue(poster.waitForExistence(timeout: 30), "no hay pósters en Explorar")
        poster.tap()
        XCTAssertTrue(app.buttons["title-play"].waitForExistence(timeout: 20), "la ficha no abrió")
        XCTAssertFalse(app.buttons["title-panel-close"].exists, "en el iPhone la ficha no va en un panel")
    }

    func testTitleAndSettingsUseTheFullWidth() {
        open(["-demo-tmdb", "-demo-title", "series:tt0386676"])
        let play = app.buttons["title-play"]
        XCTAssertTrue(play.waitForExistence(timeout: 30), "falta el botón de ver")
        // «Ver» lleva su versión al lado (`title-sources`, la botonera partida) o va solo: el renglón entero va de orilla a orilla.
        let sources = app.buttons["title-sources"]
        let row = sources.exists ? play.frame.union(sources.frame) : play.frame
        XCTAssertGreaterThan(row.width, width - 80, "el botón de ver va casi de orilla a orilla (sin margen de lectura)")
        shot("ficha")
        open(["-demo-open", "settings"])
        let profile = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Tu perfil'")).firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 30), "Ajustes no abre")
        XCTAssertLessThan(profile.frame.minX, 60, "Ajustes con sus márgenes de siempre")
        shot("ajustes")
    }
}
