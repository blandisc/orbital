import XCTest

final class ExploreDirectoryUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-demo", "-demo-mute", "-demo-trakt", "-demo-tmdb", "-demo-tab", "1",
                               "-demo-mode", "lists", "-demo-rate", "-demo-no-idle", "-demo-appearance", "dark"]
        app.launch()
    }

    private func visible(_ id: String) -> XCUIElement {
        let target = app.buttons[id].firstMatch
        for _ in 0..<5 {
            if target.waitForExistence(timeout: 2), target.isHittable, target.frame.midY < app.frame.height - 90 { return target }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(target.isHittable, id)
        return target
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func back() {
        let button = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    func testCollectionsAtFloatingBar() {
        XCTAssertTrue(app.buttons["paraTi-walk-mosaic"].waitForExistence(timeout: 24))
        let first = visible("explore-platforms")
        let card = app.buttons["explore-collections"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 6))
        let shift = app.frame.maxY - 52 - card.frame.midY
        if abs(shift) > 8 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: shift < 0 ? 0.75 : 0.25))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: shift)), withVelocity: .slow, thenHoldForDuration: 0.4)
        }
        XCTAssertEqual(card.frame.midX, app.frame.midX, accuracy: 1)
        XCTAssertEqual(card.frame.minX, first.frame.minX, accuracy: 1)
        capture("Colecciones")
        card.tap()
        let oscar = app.buttons["repisa-oscar"]
        XCTAssertTrue(oscar.waitForExistence(timeout: 12))
        oscar.tap()
        XCTAssertTrue(oscar.waitForNonExistence(timeout: 6))
        back()
        XCTAssertTrue(oscar.waitForExistence(timeout: 6))
        back()
        XCTAssertTrue(card.waitForExistence(timeout: 6))
    }

    func testDirectoryRoundTrip() {
        XCTAssertTrue(app.buttons["paraTi-walk-mosaic"].waitForExistence(timeout: 24))
        let reminder = app.descendants(matching: .any)["rating-reminder"].firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 8))
        capture("P12-arriba")
        let left = visible("explore-platforms")
        let right = app.buttons["explore-genres"].firstMatch
        XCTAssertTrue(right.waitForExistence(timeout: 5))
        XCTAssertEqual(left.frame.width, right.frame.width, accuracy: 1)
        XCTAssertEqual(left.frame.minX, app.frame.width - right.frame.maxX, accuracy: 1)
        XCTAssertFalse(left.frame.intersects(right.frame))
        if left.frame.maxY > app.frame.height - 180 { app.swipeUp(velocity: .slow) }
        if app.frame.height > 800 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            let shift = 178 - left.frame.minY
            if abs(shift) > 12 {
                start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: shift)), withVelocity: .slow, thenHoldForDuration: 0.3)
            }
        }
        XCTAssertTrue(reminder.waitForNonExistence(timeout: 3))
        capture("P12-portada")
        let layout = app.buttons["explore-layout"].firstMatch
        XCTAssertTrue(layout.waitForExistence(timeout: 4))
        layout.tap()
        XCTAssertTrue(left.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["showcase-all"].firstMatch.waitForExistence(timeout: 6))
        layout.tap()
        XCTAssertTrue(left.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["showcase-all"].firstMatch.waitForNonExistence(timeout: 5))
        for section in ["platforms", "genres", "studios", "awards", "years", "seasons", "collections"] {
            visible("explore-" + section).tap()
            if section != "collections" {
                let prefix = "directory-" + section.dropLast() + "-"
                let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
                XCTAssertTrue(entry.waitForExistence(timeout: 12), section)
                if ["platforms", "genres", "studios", "awards"].contains(section) {
                    let other = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).element(boundBy: 1)
                    XCTAssertTrue(other.waitForExistence(timeout: 4))
                    let a = entry.frame, b = other.frame
                    XCTAssertEqual(a.midY, b.midY, accuracy: 1, section)
                    XCTAssertEqual(a.minX, app.frame.width - b.maxX, accuracy: 1, section)
                    XCTAssertEqual(a.width, b.width, accuracy: 1, section)
                    XCTAssertFalse(a.intersects(b), section)
                }
                if section == "platforms" { capture("P12-platforms") }
                if section == "years" {
                    let decade = app.buttons["explore-decade-1990"]
                    XCTAssertTrue(decade.waitForExistence(timeout: 4))
                    decade.tap()
                    XCTAssertTrue(app.buttons["directory-year-1998"].waitForExistence(timeout: 4))
                }
                let card: XCUIElement
                switch section {
                case "years": card = app.buttons["directory-year-1998"]
                case "seasons": card = app.buttons["directory-season-sanvalentin"]
                default: card = entry
                }
                if ["genres", "seasons", "years"].contains(section) {
                    XCTAssertTrue(card.waitForExistence(timeout: 5))
                    let ready = NSPredicate(format: "value != nil AND value != ''")
                    let loaded = XCTNSPredicateExpectation(predicate: ready, object: card)
                    XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 12), .completed, section)
                    capture("P12-" + section)
                    if section == "seasons" {
                        let change = NSPredicate(format: "value != %@", card.value as? String ?? "")
                        let moved = XCTNSPredicateExpectation(predicate: change, object: card)
                        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 14), .completed)
                        capture("P12-auto-seasons")
                    }
                    let original = card.value as? String
                    let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.50))
                    let end = card.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.50))
                    start.press(forDuration: 0.08, thenDragTo: end)
                    capture("P12-scroll-" + section)
                    if section != "years" { XCTAssertNotEqual(card.value as? String, original, section) }
                } else {
                    capture("P12-" + section)
                }
                if section == "genres" {
                    app.swipeUp(velocity: .slow)
                    capture("P12-mas-generos")
                    app.swipeUp(velocity: .fast)
                    XCTAssertTrue(app.buttons["directory-genre-ciencia-ficcion"].isHittable)
                    capture("P12-ciencia-ficcion")
                    app.swipeDown(velocity: .fast)
                    XCTAssertTrue(card.isHittable)
                }
                if section == "seasons" {
                    app.swipeUp(velocity: .slow)
                    XCTAssertTrue(app.buttons["directory-season-muertos"].isHittable)
                    capture("P12-mas-temporadas")
                    app.swipeDown(velocity: .fast)
                }
                if section == "awards" {
                    card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.86)).tap()
                } else { card.tap() }
                XCTAssertTrue(card.waitForNonExistence(timeout: 6))
                if section == "years" { XCTAssertTrue(app.staticTexts["1998"].waitForExistence(timeout: 8)) }
                if section == "genres" {
                    let hero = app.buttons["genre-spotlight"]
                    XCTAssertTrue(hero.waitForExistence(timeout: 8))
                    XCTAssertTrue(hero.isHittable)
                    capture("P12-dentro-genres")
                    hero.tap()
                    XCTAssertTrue(hero.waitForNonExistence(timeout: 6))
                    back()
                    XCTAssertTrue(hero.waitForExistence(timeout: 6))
                } else { capture("P12-dentro-" + section) }
                if section == "platforms" {
                    let movies = app.buttons["kind-movie"]
                    XCTAssertTrue(movies.waitForExistence(timeout: 5))
                    movies.tap()
                    let featured = app.buttons["platform-spotlight"].firstMatch
                    XCTAssertTrue(featured.waitForExistence(timeout: 8))
                    capture("P12-netflix-peliculas")
                    featured.tap()
                    XCTAssertTrue(featured.waitForNonExistence(timeout: 8))
                    back()
                    XCTAssertTrue(featured.waitForExistence(timeout: 8))
                    app.buttons["kind-series"].tap()
                }
                back()
                XCTAssertTrue(card.waitForExistence(timeout: 6))
            } else {
                XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 8))
                let oscar = app.buttons["repisa-oscar"]
                XCTAssertTrue(oscar.waitForExistence(timeout: 12))
                capture("P12-collections")
                oscar.tap()
                XCTAssertTrue(oscar.waitForNonExistence(timeout: 6))
                capture("P12-oscar-coleccion")
                back()
                XCTAssertTrue(oscar.waitForExistence(timeout: 6))
            }
            back()
            XCTAssertTrue(app.buttons["explore-" + section].waitForExistence(timeout: 8))
        }
    }
}
