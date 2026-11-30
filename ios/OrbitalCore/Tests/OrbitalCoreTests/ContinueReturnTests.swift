import XCTest
@testable import OrbitalCore

/// Seguir viendo: cuándo un episodio cuenta como visto y cuándo una serie que ibas al día vuelve con su episodio nuevo.
/// Mismos casos que `tests/test_stremio.py` (la consola).
final class ContinueReturnTests: XCTestCase {
    func testAnEpisodeCountsAsSeenOnlyInItsLastStretch() {
        // Los Simpson (22 min): a 2 min del final (91 %) es la escena final, no los créditos.
        XCTAssertFalse(LibraryRules.finished(position: 1200, duration: 1320, kind: "series"))
        XCTAssertTrue(LibraryRules.finished(position: 1255, duration: 1320, kind: "series"))
        XCTAssertFalse(LibraryRules.finished(position: 3400, duration: 3600, kind: "series"))   // una hora: 90 s
        XCTAssertTrue(LibraryRules.finished(position: 3515, duration: 3600, kind: "series"))
        XCTAssertTrue(LibraryRules.finished(position: 9200, duration: 10140, kind: "movie"))     // películas: 90 %
        XCTAssertFalse(LibraryRules.finished(position: 9000, duration: 10140, kind: "movie"))
        XCTAssertFalse(LibraryRules.finished(position: 100, duration: 0, kind: "series"))
    }

    private let now = 1_800_000_000.0

    private func show(e5: Double) -> JSON {
        let videos: [JSON] = [(3, now - 20 * 86400), (4, now - 5 * 86400), (5, e5)].map { n, at in
            .object(["id": .string("tt1:38:\(n)"), "season": .int(38), "episode": .int(n), "name": .string("E\(n)"),
                     "released": .string(LibraryRules.iso(at))])
        }
        return .object(["id": "tt1", "name": "The Simpsons", "videos": .array(videos)])
    }

    func testTheNextEpisodeMustHaveAired() {
        XCTAssertNil(CinemetaParsing.nextEpisode(show(e5: now + 5 * 86400), after: "tt1:38:4", now: now))   // sale en 5 días
        XCTAssertEqual(CinemetaParsing.nextEpisode(show(e5: now - 86400), after: "tt1:38:4", now: now), "tt1:38:5")
    }

    /// Terminaste E5 el 29 de noviembre a las 20 h en México (ya el 30 en UTC) y E6 sale el 30 (solo el día): al llegar el 30
    /// la serie vuelve con E6. Antes se comparaba la medianoche UTC con la hora en que terminaste y no volvía nunca
    /// (revisión del 30 nov 2026).
    func testFinishingTheNightBeforeTheReleaseStillBringsItBack() throws {
        var mexico = Calendar(identifier: .gregorian)
        mexico.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Mexico_City"))
        let finished = try XCTUnwrap(LibraryRules.epoch("2026-11-30T02:00:00.000Z"))   // 29 nov, 20:00 en México
        let videos: [JSON] = [5, 6].map { n in
            .object(["id": .string("tt2:1:\(n)"), "season": .int(1), "episode": .int(n), "name": .string("E\(n)"),
                     "released": .string(n == 5 ? "2026-11-23T00:00:00.000Z" : "2026-11-30T00:00:00.000Z")])
        }
        let meta: JSON = .object(["id": "tt2", "name": "Show", "videos": .array(videos)])
        XCTAssertNil(CinemetaParsing.nextEpisode(meta, after: "tt2:1:5", now: finished, calendar: mexico), "al terminar aún no salía")
        let morning = try XCTUnwrap(LibraryRules.epoch("2026-11-30T15:00:00.000Z"))   // 30 nov, 9:00 en México
        XCTAssertEqual(CinemetaParsing.newEpisode(meta, after: "tt2:1:5", since: finished, now: morning, calendar: mexico)?.id, "tt2:1:6")
    }

    func testACaughtUpSeriesComesBackWhenTheNewEpisodeAirs() throws {
        let finishedAt = now - 3 * 86400
        let new = try XCTUnwrap(CinemetaParsing.newEpisode(show(e5: now - 86400), after: "tt1:38:4", since: finishedAt, now: now))
        XCTAssertEqual(new.id, "tt1:38:5")
        XCTAssertNil(CinemetaParsing.newEpisode(show(e5: now + 86400), after: "tt1:38:4", since: finishedAt, now: now))      // aún no sale
        XCTAssertNil(CinemetaParsing.newEpisode(show(e5: now - 4 * 86400), after: "tt1:38:4", since: finishedAt, now: now))  // ya estaba

        let w = Watchable(id: "tt1", type: "series", name: "The Simpsons", poster: nil, videoID: "tt1:38:4", timeOffset: 0, duration: 0,
                          lastWatched: finishedAt, inContinue: false, inLibrary: false)
        XCTAssertTrue(w.mayReturn(now: now))
        XCTAssertFalse(w.mayReturn(now: now + 500 * 86400))   // hace más de 400 días: ya no
        let back = w.returning(videoID: new.id, released: new.released)
        XCTAssertTrue(back.inContinue && back.isNew)
        XCTAssertEqual(back.videoID, "tt1:38:5"); XCTAssertEqual(back.timeOffset, 1); XCTAssertEqual(back.lastWatched, new.released)
    }
}
