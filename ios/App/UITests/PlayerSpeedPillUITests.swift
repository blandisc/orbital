import XCTest

/// El ×2 con toques reales (Fernando, 5 dic 2026): mantener lo pone, soltar lo quita, mantener y deslizar lo fija y el aviso
/// pasa a «fijo». Con `ORBITAL_SPEED_SHOTS=<carpeta>` deja capturas para revisarlas a ojo.
final class PlayerSpeedPillUITests: XCTestCase {
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-player-ipod", ""]
        app.launch()
        sleep(10)
        return app
    }

    private func shot(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["ORBITAL_SPEED_SHOTS"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }

    func testHoldShowsThePillAndReleaseHidesIt() {
        let app = launch()
        let spot = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { self.shot("holding") }
        spot.press(forDuration: 2.0)
        sleep(1)
        XCTAssertFalse(app.otherElements["speed-pill"].exists, "al soltar, el aviso se va")
        XCTAssertFalse(app.otherElements["speed-pill-locked"].exists, "soltar sin deslizar no deja el ×2 fijo")
    }

    func testHoldAndSlideLocksIt() {
        let app = launch()
        sleep(2)   // el giro a horizontal ya terminó
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        // Con el dedo puesto el aviso ya está fijo (soltar lo deja 1 s y cada consulta tarda): se mira en medio del toque.
        // El toque empieza ~1,5 s después de la llamada (XCUITest busca y espera): se muestrea cada 0,25 s durante unos 3 s.
        var sawLocked = false, sawPill = false
        let probe = expectation(description: "muestreo del aviso")
        DispatchQueue.global().async {
            for i in 0..<14 {
                usleep(250_000)
                if app.descendants(matching: .any)["speed-pill-locked"].exists { sawLocked = true; self.shot("locked-\(i)") }
                else if app.descendants(matching: .any)["speed-pill"].exists { sawPill = true; self.shot("holding-\(i)") }
            }
            probe.fulfill()
        }
        from.press(forDuration: 0.6, thenDragTo: to, withVelocity: 1500, thenHoldForDuration: 0.5)
        wait(for: [probe], timeout: 10)
        XCTAssertTrue(sawPill, "mantener pone el aviso")
        XCTAssertTrue(sawLocked, "mantener y deslizar fija el ×2")
        sleep(3)
        XCTAssertFalse(app.descendants(matching: .any)["speed-pill-locked"].exists, "fijo y suelto, el aviso se va solo")
    }
}
