import XCTest

final class JourneyUITests: XCTestCase {
    func testJourney() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-trakt", "-demo-tmdb", "-demo-tab", "1", "-demo-mode", "lists", "-demo-shelf", "band", "-demo-no-idle", "-demo-appearance", "dark"]
        app.launch()
        func capture(_ name: String) {
            let a = XCTAttachment(screenshot: app.screenshot())
            a.name = name; a.lifetime = .keepAlways; add(a)
        }
        func button(_ id: String) -> XCUIElement { app.buttons[id].firstMatch }
        let pin = button("journey-pin")
        XCTAssertTrue(button("band-hero").waitForExistence(timeout: 25))
        for _ in 0..<3 {
            if pin.waitForExistence(timeout: 4) { break }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(pin.waitForExistence(timeout: 6))
        let hero = button("band-hero")
        let first = hero.label
        let mix = button("journey-mix")
        XCTAssertEqual(pin.frame.midY, mix.frame.midY, accuracy: 2)
        XCTAssertLessThanOrEqual(pin.frame.maxX, mix.frame.minX)
        XCTAssertGreaterThanOrEqual(pin.frame.minX, app.frame.minX)
        XCTAssertLessThanOrEqual(mix.frame.maxX, app.frame.maxX)
        XCTAssertFalse(button("band-thumb-0").exists, "la portada activa no se repite entre las alternativas")
        XCTAssertTrue(app.staticTexts["Otras sugerencias"].exists)
        capture("Idea-y-alternativas")
        pin.tap()
        let next = button("band-thumb-1")
        next.tap()
        XCTAssertNotEqual(hero.label, first)
        pin.tap()
        button("band-thumb-2").tap()
        pin.tap()
        button("band-thumb-0").tap()
        XCTAssertEqual(hero.label, first)
        let compare = button("journey-compare")
        let more = button("journey-more")
        XCTAssertEqual(pin.frame.midY, compare.frame.midY, accuracy: 2)
        XCTAssertEqual(pin.frame.midY, more.frame.midY, accuracy: 2)
        XCTAssertEqual(pin.frame.height, mix.frame.height, accuracy: 2)
        XCTAssertLessThanOrEqual(compare.frame.maxX, mix.frame.minX)
        XCTAssertLessThanOrEqual(mix.frame.maxX, more.frame.minX)
        capture("Acciones")
        compare.tap()
        capture("Finalistas")
        button("journey-remove-1").tap()
        XCTAssertFalse(button("journey-remove-2").exists)
        XCTAssertTrue(button("journey-remove-1").exists)
        button("journey-return").tap()
        XCTAssertEqual(hero.label, first)
        let branch = button("journey-path-0")
        for _ in 0..<2 where !branch.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(app.staticTexts["Seguir otra pista"].exists)
        capture("Pistas-separadas")
        XCTAssertTrue(branch.waitForExistence(timeout: 6))
        let second = button("journey-path-1")
        if second.exists, abs(branch.frame.minY - second.frame.minY) < 2 {
            XCTAssertEqual(branch.frame.width, second.frame.width, accuracy: 2)
            XCTAssertEqual(branch.frame.minX - app.frame.minX, app.frame.maxX - second.frame.maxX, accuracy: 2)
        }
        branch.tap()
        XCTAssertTrue(button("journey-back").waitForExistence(timeout: 5))
        XCTAssertNotEqual(hero.label, first)
        capture("Destino")
        button("journey-back").tap()
        XCTAssertEqual(hero.label, first)
        button("journey-more").tap()
        button("Hoy no").tap()
        XCTAssertNotEqual(hero.label, first)
        button("journey-more").tap()
        button("Deshacer").tap()
        XCTAssertEqual(hero.label, first)
        button("journey-mix").tap()
        capture("Otra")
    }
}
