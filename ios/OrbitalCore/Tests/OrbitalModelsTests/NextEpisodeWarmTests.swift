import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// S7 y S1 (6 dic): qué se calienta antes de «Ver» (el siguiente episodio y el primero de «Seguir viendo»).
@MainActor
final class NextEpisodeWarmTests: XCTestCase {
    private func source(_ index: Int, url: String, cached: Bool, resolution: String = "1080p") -> Source {
        var s = Source(index: index, addon: "Torrentio", stream: .object(["url": .string(url)]), transportURL: "")
        s.release = "Show S01E02 \(resolution)"; s.debrid = true; s.cached = cached; s.resolution = resolution
        return s
    }

    func testNextEpisodeWarmsTheInstantVersionAndFlags4KForSeveralConnections() {
        let hd = source(1, url: "https://rd.example/a.mkv", cached: true)
        let warm = PlayerModel.nextToWarm([hd], resume: nil, family: nil)
        XCTAssertEqual(warm?.0.absoluteString, "https://rd.example/a.mkv")
        XCTAssertEqual(warm?.1, false)
        let uhd = source(2, url: "https://rd.example/b.mkv", cached: true, resolution: "4K")
        XCTAssertEqual(PlayerModel.nextToWarm([uhd], resume: nil, family: nil)?.1, true, "un 4K va por el intermediario")
    }

    func testNothingIsWarmedWhenTheVersionDoesNotStartRightAway() {
        XCTAssertNil(PlayerModel.nextToWarm([source(1, url: "https://rd.example/a.mkv", cached: false)], resume: nil, family: nil))
        XCTAssertNil(PlayerModel.nextToWarm([], resume: nil, family: nil))
    }

    private func item(videoID: String? = "tt1:1:2") -> HomeItem {
        HomeItem(metaID: "tt1", kind: "series", title: "T", originalTitle: "T", poster: nil, background: nil, videoID: videoID,
                 progress: 0.4, season: 1, episode: 2, timeLeft: "", leftMinutes: 20, nextUp: false)
    }

    func testHomeWarmsOnlyOnWifiAndNotAgainRightAway() {
        let now = Date()
        XCTAssertTrue(HomeWarmup.shouldWarm(item(), cellular: false, last: nil, now: now))
        XCTAssertFalse(HomeWarmup.shouldWarm(item(), cellular: true, last: nil, now: now), "nunca con datos móviles")
        XCTAssertFalse(HomeWarmup.shouldWarm(item(), cellular: false, last: now.addingTimeInterval(-10), now: now), "Inicio aparece muchas veces")
        XCTAssertTrue(HomeWarmup.shouldWarm(item(), cellular: false, last: now.addingTimeInterval(-HomeWarmup.again - 1), now: now))
        XCTAssertFalse(HomeWarmup.shouldWarm(item(videoID: nil), cellular: false, last: nil, now: now))
    }
}
