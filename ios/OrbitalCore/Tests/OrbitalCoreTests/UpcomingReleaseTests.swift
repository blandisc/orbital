import XCTest
@testable import OrbitalCore

/// EN5 «Llega pronto»: la cuenta atrás del sello cuenta días de calendario, no horas.
final class UpcomingReleaseTests: XCTestCase {
    func testDaysLeftCountsCalendarDays() {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 23))!
        let release = { (day: Int) in UpcomingRelease(tmdbID: 1, title: "X", poster: nil, backdrop: nil, date: calendar.date(from: DateComponents(year: 2026, month: 12, day: day))!) }
        XCTAssertEqual(release(4).daysLeft(from: now, calendar: calendar), 1)
        XCTAssertEqual(release(3).daysLeft(from: now, calendar: calendar), 0)
        XCTAssertEqual(release(13).daysLeft(from: now, calendar: calendar), 10)
    }
}
