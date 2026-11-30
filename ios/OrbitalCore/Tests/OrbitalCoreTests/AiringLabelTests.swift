import XCTest
@testable import OrbitalCore

/// Los estrenos de un día: cada temporada en su tarjeta y el rótulo dice cuáles son (revisión del 30 nov 2026: un especial y
/// un episodio de la T3 el mismo día decían «T0 E2–E5»; E1 y E3 decían «E1–E3», como si fueran tres).
final class AiringLabelTests: XCTestCase {
    func testSeasonsAreSeparateAndTwoApartAreNotARange() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let show = TraktEntry(kind: "series", imdb: "tt1", title: "Show", year: nil, runtime: nil, episodes: nil, overview: "", traktID: nil)
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        let rows = [TraktAiring(show: show, season: 0, episode: 5, aired: at), TraktAiring(show: show, season: 3, episode: 2, aired: at),
                    TraktAiring(show: show, season: 4, episode: 1, aired: at), TraktAiring(show: show, season: 4, episode: 3, aired: at)]
        let label: (Int, Int) -> String = { "T\($0) E\($1)" }
        let groups = ForYou.airings(rows, now: at, calendar: cal)
        XCTAssertEqual(groups.map { $0.episodeLabel(label) }.sorted(), ["T0 E5", "T3 E2", "T4 E1, E3"])
    }
}
