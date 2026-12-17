import XCTest
import OrbitalCore
@testable import OrbitalModels

final class PlatformHubTests: XCTestCase {
    func testBrandAliasesKeepEachSourceAndTypeOnce() throws {
        let lists = [
            ForYouList(id: "jw:hbo", title: "", group: .platforms, brand: " Max ", splitsKinds: false),
            ForYouList(id: "jw:hbo", title: "", group: .platforms, brand: "HBO Max", logo: "h.png", splitsKinds: true),
            ForYouList(id: "tmdb:hbo", title: "", group: .platforms, brand: "hbo", splitsKinds: true),
            ForYouList(id: "chart:netflix", title: "", group: .platforms, brand: "Netflix", splitsKinds: true),
            ForYouList(id: "jw:netflix", title: "", group: .platforms, brand: "netflix", splitsKinds: true),
            ForYouList(id: "other", title: "", group: .platforms, brand: "Netflix Extra", splitsKinds: false),
        ]
        let hubs = PlatformPlanner.hubs(lists)
        XCTAssertEqual(hubs.map(\.brand), ["hbo", "netflix", "Netflix Extra"])
        let hbo = try XCTUnwrap(hubs.first)
        XCTAssertEqual(hbo.logo, "h.png")
        XCTAssertEqual(hbo.rankings.map(\.id), ["jw:hbo:series", "jw:hbo:movie"])
        let netflix = try XCTUnwrap(hubs.first { $0.brand == "netflix" })
        XCTAssertEqual(netflix.rankings.map(\.id), ["chart:netflix:series", "chart:netflix:movie", "jw:netflix:series", "jw:netflix:movie"])
        let plans = ShelfPlanner.plan(lists)
        XCTAssertEqual(plans.filter { $0.id == "jw:hbo" }.count, 1)
        XCTAssertTrue(try XCTUnwrap(plans.first { $0.id == "tmdb:hbo" }).isFallback)
    }

    func testAliasesKeepBestOfficialRankAndDoNotMergeTitlesByName() {
        func film(_ id: String, _ rank: Int) -> Suggestion {
            Suggestion(kind: "movie", imdb: id, title: "Dune", poster: "p", wide: "w", reason: .popular, rank: rank)
        }
        var best = film("video:tt1", 2)
        best.movement = 3
        let rows = [film("tt1", 5), best, film("tt2", 4), film("movie:tt1", 6)]
        let distinct = PlatformPlanner.distinctTitles(rows)
        XCTAssertEqual(distinct.map(\.imdb), ["video:tt1", "tt2"])
        XCTAssertEqual(distinct.compactMap(\.rank), [2, 4])
        XCTAssertEqual(distinct.first?.movement, 3)
        XCTAssertEqual(PlatformPlanner.distinctTitles(distinct), distinct)
    }

    @MainActor
    func testCoverTakesThreeDifferentWorksFromCachedShelf() throws {
        let rig = try ServicesRig()
        let model = ParaTiModel(rig.services)
        let list = ForYouList(id: "jw:prime", title: "", group: .platforms, brand: "prime", splitsKinds: true)
        let rows = ["tt1", "video:tt1", "tt2", "tt3"].map {
            Suggestion(kind: "movie", imdb: $0, title: $0, poster: "p", wide: "w", reason: .popular)
        }
        model.seedRailForTesting(listID: list.id, splits: true, rows)
        let hub = try XCTUnwrap(PlatformPlanner.hubs([list]).first)
        XCTAssertEqual(model.cover(of: hub).map(\.imdb), ["tt1", "tt2", "tt3"])
        let shelf = try XCTUnwrap(ShelfPlanner.plan([list]).first)
        XCTAssertEqual(model.items(for: shelf).map(\.imdb), ["tt1", "tt2", "tt3"])
    }

    func testPlatformsGroupTheirRealRankingsAndUsePopularOnlyWithoutOne() {
        let lists = [
            ForYouList(id: "recs", title: "", group: .discover, splitsKinds: true),
            ForYouList(id: "chart:netflix", title: "Top 10 en Netflix", group: .platforms, brand: "netflix", logo: "n.png", splitsKinds: true),
            ForYouList(id: "jw:disney", title: "Tendencias en Disney+", group: .platforms, brand: "disney", logo: "d.png", splitsKinds: true),
            ForYouList(id: "tmdb:disney", title: "Disney+", group: .platforms, brand: "disney", splitsKinds: true),
            ForYouList(id: "tmdb:hbo", title: "HBO Max", group: .platforms, brand: "hbo", splitsKinds: true),
        ]
        let hubs = PlatformPlanner.hubs(lists)
        XCTAssertEqual(hubs.map(\.brand), ["netflix", "disney", "hbo"], "en el orden en que llegan")
        XCTAssertEqual(hubs[0].name, "Netflix")
        XCTAssertEqual(hubs[0].rankings.map(\.id), ["chart:netflix:series", "chart:netflix:movie"])
        XCTAssertEqual(hubs[0].rankings.first?.source, .netflixTop10)
        XCTAssertEqual(hubs[1].rankings.map(\.source), [.justWatch, .justWatch], "Disney+ tiene ranking: lo popular de TMDB no entra")
        XCTAssertEqual(hubs[2].rankings.map(\.source), [.popular, .popular], "HBO Max sin ranking: lo popular")
        XCTAssertEqual(hubs[1].logo, "d.png")
    }
}
