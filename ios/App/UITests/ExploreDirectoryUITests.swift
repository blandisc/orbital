import XCTest

final class ExploreDirectoryUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-demo", "-demo-mute", "-demo-trakt", "-demo-tmdb", "-demo-tab", "1",
                               "-demo-mode", "lists", "-demo-no-idle", "-demo-appearance", "dark"]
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

    func testDirectoryRoundTrip() {
        XCTAssertTrue(app.buttons["paraTi-walk-mosaic"].waitForExistence(timeout: 24))
        capture("P12-arriba")
        let left = visible("explore-platforms")
        let right = app.buttons["explore-genres"].firstMatch
        XCTAssertTrue(right.waitForExistence(timeout: 5))
        XCTAssertEqual(left.frame.width, right.frame.width, accuracy: 1)
        XCTAssertEqual(left.frame.minX, app.frame.width - right.frame.maxX, accuracy: 1)
        XCTAssertFalse(left.frame.intersects(right.frame))
        capture("P12-portada")
        for section in ["platforms", "genres", "studios", "awards", "years", "seasons", "collections"] {
            visible("explore-" + section).tap()
            if section != "collections" {
                let prefix = "directory-" + section.dropLast() + "-"
                let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
                XCTAssertTrue(entry.waitForExistence(timeout: 12), section)
                if section == "years" {
                    let decade = app.buttons["explore-decade-1990"]
                    XCTAssertTrue(decade.waitForExistence(timeout: 4))
                    decade.tap()
                    XCTAssertTrue(app.buttons["directory-year-1998"].waitForExistence(timeout: 4))
                }
                capture("P12-" + section)
                let card = section == "years" ? app.buttons["directory-year-1998"] : entry
                card.tap()
                XCTAssertTrue(card.waitForNonExistence(timeout: 6))
                if section == "years" { XCTAssertTrue(app.staticTexts["1998"].waitForExistence(timeout: 8)) }
                capture("P12-dentro-" + section)
                back()
                XCTAssertTrue(card.waitForExistence(timeout: 6))
            } else {
                XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 8))
                let oscar = app.buttons["repisa-oscar"]
                XCTAssertTrue(oscar.waitForExistence(timeout: 12))
                capture("P12-collections")
                oscar.tap()
                XCTAssertTrue(oscar.waitForNonExistence(timeout: 6))
                back()
                XCTAssertTrue(oscar.waitForExistence(timeout: 6))
            }
            back()
            XCTAssertTrue(app.buttons["explore-" + section].waitForExistence(timeout: 8))
        }
    }
}
