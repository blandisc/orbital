import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// «Lo nuevo de lo tuyo»: lo que salió y lo que viene en una sola línea, sin repetir y en orden.
final class HomeTimelineTests: XCTestCase {
    func airing(_ imdb: String, _ title: String, daysFromNow: Double) -> Airing {
        let at = Date(timeIntervalSince1970: 1_800_000_000 + daysFromNow * 86400)
        let series = Suggestion(kind: "series", imdb: imdb, title: title, poster: "", wide: "", reason: .watching)
        return Airing(series: series, season: 1, first: 1, last: 1, count: 1, episodeTitle: "", aired: at,
                      day: Calendar.current.startOfDay(for: at), network: "", atDawn: false)
    }

    func testJuntaLoQueSalioYLoQueVieneEnOrden() {
        let recent = [airing("tt2", "B", daysFromNow: -1), airing("tt1", "A", daysFromNow: -3)]
        let upcoming = [airing("tt3", "C", daysFromNow: 2), airing("tt4", "D", daysFromNow: 0)]
        XCTAssertEqual(HomeModel.timeline(recent: recent, upcoming: upcoming).map(\.series.imdb), ["tt1", "tt2", "tt4", "tt3"])
    }

    func testLoDeHoyQueAunNoSaleNoEsNuevo() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let later = airing("tt1", "A", daysFromNow: 0.1), earlier = airing("tt2", "B", daysFromNow: -0.01)
        XCTAssertEqual(later.moment(now: now), Calendar.current.isDate(later.aired, inSameDayAs: now) ? .soon(days: 0) : .soon(days: 1))
        XCTAssertEqual(earlier.moment(now: now), Calendar.current.isDate(earlier.aired, inSameDayAs: now) ? .new : .out)
        XCTAssertEqual(airing("tt3", "C", daysFromNow: -2).moment(now: now), .out)
        XCTAssertEqual(airing("tt4", "D", daysFromNow: 3).moment(now: now), .soon(days: 3))
        XCTAssertEqual(HomeModel.nowIndex(in: [earlier, later], now: now), 1)
        XCTAssertEqual(HomeModel.nowIndex(in: [earlier], now: now), 1)
    }

    func testNoRepiteElMismoDia() {
        let today = airing("tt1", "A", daysFromNow: 0)
        XCTAssertEqual(HomeModel.timeline(recent: [today], upcoming: [today]).count, 1)
    }

    func testWeeklySeriesKeepsItsNextEpisodeAfterToday() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let sunday = airing("tt1", "A", daysFromNow: -3)
        let next = airing("tt1", "A", daysFromNow: 4)
        let both = HomeModel.onePerSeries([sunday, next], now: now)
        XCTAssertEqual(both.map(\.id), [sunday.id, next.id])
        XCTAssertEqual(HomeModel.nowIndex(in: both, now: now), 1)
        XCTAssertEqual(HomeModel.onePerSeries(both, now: next.aired).map(\.id), [next.id])
    }

    func testCadaSerieUnaVezPorLado() {
        let line = [airing("tt1", "A", daysFromNow: -3), airing("tt1", "A", daysFromNow: -1), airing("tt2", "B", daysFromNow: 2),
                    airing("tt1", "A", daysFromNow: 4), airing("tt2", "B", daysFromNow: 6)]
        let one = HomeModel.onePerSeries(line, now: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(one.map(\.id), [line[1].id, line[2].id, line[3].id])
    }

    /// EN-6A: el Top 10 de Netflix lleva su puesto oficial (si falta el 5, el 6 sigue siendo 6); uno mezclado se cuenta.
    func testElTopDiezNoSeRenumera() {
        func s(_ r: Int?) -> Suggestion { Suggestion(kind: "series", imdb: "tt\(r ?? 0)", title: "", poster: "", wide: "", reason: .popular, rank: r) }
        XCTAssertEqual(HomeModel.officialRanks([s(1), s(2), s(4), s(6)], perKind: true), [1, 2, 4, 6])
        XCTAssertEqual(HomeModel.officialRanks([s(1), s(3), s(4)], perKind: false), [1, 2, 3])
        XCTAssertEqual(HomeModel.officialRanks([s(1), s(nil)], perKind: true), [1, 2])
        XCTAssertEqual(HomeModel.officialRanks([], perKind: true), [])
    }
}
