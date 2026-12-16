import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// «Sigue» en los bordes (revisión del 30 nov 2026): marcar con una fecha pasada, quitar una temporada, los especiales y
/// el episodio que salió después de que te pusiste al día.
@MainActor
final class SigueEdgeTests: XCTestCase {
    let show = "tt0000077"

    func ep(_ s: Int, _ e: Int, _ released: String) -> JSON {
        ["id": .string("\(show):\(s):\(e)"), "season": .int(s), "episode": .int(e), "name": .string("E\(e)"), "released": .string(released)]
    }

    func rig(_ videos: [JSON]) throws -> ServicesRig {
        let rig = try ServicesRig()
        rig.http.json["https://v3-cinemeta.strem.io/meta/series/\(show).json"] = ["meta": ["id": .string(show), "name": "Serie", "type": "series", "videos": .array(videos)]]
        return rig
    }

    /// «Vista › Este episodio › El día que salió»: el siguiente ya salió hoy, aunque no ese día. Antes la serie se quedaba en
    /// el que viste y salía de Seguir viendo.
    func testMarkingWithAPastDateStillMovesToTheNext() async throws {
        let rig = try rig([ep(1, 1, "2020-01-01T00:00:00.000Z"), ep(1, 2, "2020-01-08T00:00:00.000Z")])
        await rig.services.watch.markWatched(kind: "series", metaID: show, videoID: "\(show):1:1", at: Date(timeIntervalSince1970: 1_577_880_000))
        let e = rig.services.library.entry(show)
        XCTAssertEqual(e?.videoID, "\(show):1:2")
        XCTAssertEqual(e?.nextUp, true)
    }

    /// «Toda la serie › Quitar de vistas»: vuelve al principio y sale de Seguir viendo; quitar una temporada regresa
    /// «Sigue» a su primer episodio.
    func testUnmarkingASeasonOrTheWholeSeriesMovesSigueBack() async throws {
        let rig = try rig([ep(1, 1, "2020-01-01"), ep(1, 2, "2020-01-08"), ep(2, 1, "2021-01-01"), ep(2, 2, "2021-01-08"), ep(2, 3, "2021-01-15")])
        let watch = rig.services.watch
        let all = ["\(show):1:1", "\(show):1:2", "\(show):2:1", "\(show):2:2"]
        await watch.markWatched(kind: "series", metaID: show, videos: all.map { ($0, Date(timeIntervalSince1970: 1_700_000_000)) })
        XCTAssertEqual(rig.services.library.entry(show)?.videoID, "\(show):2:3")
        await watch.unmarkWatched(kind: "series", metaID: show, videoIDs: ["\(show):2:1", "\(show):2:2"])
        XCTAssertEqual(rig.services.library.entry(show)?.videoID, "\(show):2:1", "quitar la T2: sigue en T2 E1")
        XCTAssertEqual(rig.services.library.entry(show)?.nextUp, true)
        await watch.unmarkWatched(kind: "series", metaID: show, videoIDs: ["\(show):1:1", "\(show):1:2"])
        let e = rig.services.library.entry(show)
        XCTAssertNil(e?.videoID, "sin nada visto: al principio")
        XCTAssertEqual(e?.nextUp, false)
        XCTAssertTrue(e?.seen.isEmpty ?? false)
    }

    /// Ver un especial entero no mueve dónde vas; marcarlo tampoco.
    func testASpecialDoesNotMoveWhereYouAre() async throws {
        let rig = try rig([ep(0, 1, "2020-06-01"), ep(1, 1, "2020-01-01"), ep(1, 2, "2020-01-08"), ep(1, 3, "2020-01-15")])
        let watch = rig.services.watch
        await watch.markWatched(kind: "series", metaID: show, videoID: "\(show):1:1")
        XCTAssertEqual(rig.services.library.entry(show)?.videoID, "\(show):1:2")
        await watch.markWatched(kind: "series", metaID: show, videoID: "\(show):0:1")
        XCTAssertEqual(rig.services.library.entry(show)?.videoID, "\(show):1:2", "marcar el especial no mueve «Sigue»")
        XCTAssertTrue(rig.services.library.entry(show)?.seen.contains("\(show):0:1") ?? false)
        let at = rig.clock.now.timeIntervalSince1970
        await watch.saveLocally(ProgressEvent(kind: "series", metaID: show, videoID: "\(show):0:2", originalTitle: "Serie", position: 600, duration: 1_200, watched: 600, at: at))
        await watch.saveLocally(ProgressEvent(kind: "series", metaID: show, videoID: "\(show):0:2", originalTitle: "Serie", position: 1_200, duration: 1_200, watched: 600, at: at + 600, finished: true))
        let e = rig.services.library.entry(show)
        XCTAssertEqual(e?.videoID, "\(show):1:2", "terminar un especial te regresa a donde ibas")
        XCTAssertEqual(e?.nextUp, true)
    }

    func testFutureNextUpKeepsLastReleasedEpisodeAndSeasonPlayable() async throws {
        let rig = try rig([ep(2, 14, "2020-01-01"), ep(2, 15, "2020-01-08"), ep(3, 1, "2099-01-01T00:00:00.000Z")])
        let last = "\(show):2:15", future = "\(show):3:1"
        rig.services.library.update(show, make: { LibraryEntry(metaID: self.show, kind: "series", name: "Serie") }) {
            $0.finish(videoID: last, next: future, at: 1_700_000_000)
        }
        let title = TitleModel(rig.services, kind: "series", metaID: show)
        await title.load()
        XCTAssertEqual(title.continueVideoID, last)
        XCTAssertEqual(title.selectedSeason, 2)
        XCTAssertNil(title.continueAirs)
        XCTAssertEqual(rig.services.library.entry(show)?.videoID, future)
        title.select(season: 3)
        XCTAssertNotNil(title.rows.first?.airs)
        let entry = rig.services.library.entry(show)
        XCTAssertEqual(TitleModel.continueVideoID(kind: "series", metaID: show, entry: entry,
                                                  seasons: title.seasons, now: 4_200_000_000), future)
        XCTAssertEqual(TitleModel.continueVideoID(kind: "series", metaID: show, entry: entry,
                                                  seasons: Array(title.seasons.suffix(1))), future)
    }

    /// Al día en el último que había y luego sale otro: la ficha pone el nuevo, no el que ya viste desde el principio.
    func testTheTitlePageOffersTheEpisodeThatCameOutAfter() {
        var e = LibraryMerge.make(show, kind: "series", name: "Serie")
        e.finish(videoID: "\(show):2:8", next: nil, at: 1_700_000_000)
        let eps = (7...9).map { Episode(id: "\(show):2:\($0)", episode: $0, title: "E\($0)", thumbnail: nil, overview: "", released: "2024-0\($0 - 6)-01T00:00:00.000Z", hasTitle: true) }
        let seasons = [Season(season: 2, episodes: eps)]
        let later = Date(timeIntervalSince1970: 1_720_000_000).timeIntervalSince1970
        XCTAssertEqual(TitleModel.continueVideoID(kind: "series", metaID: show, entry: e, seasons: seasons, now: later), "\(show):2:9")
        let before = Date(timeIntervalSince1970: 1_700_000_000).timeIntervalSince1970
        XCTAssertEqual(TitleModel.continueVideoID(kind: "series", metaID: show, entry: e, seasons: seasons, now: before), "\(show):2:8",
                       "sin uno nuevo todavía, el último que viste")
    }
}

/// Terminar un episodio sin red (en el avión, con lo descargado): no se sabe cuál sigue. Al volver la red, la serie regresa a
/// Seguir viendo con el siguiente, sin «Nuevo» (revisión del 30 nov 2026: salía para siempre).
@MainActor
final class SigueOfflineFinishTests: XCTestCase {
    func testFinishingOfflineComesBackAsSigueOnceOnline() async throws {
        let show = "tt0000078"
        let rig = try ServicesRig()
        let videos: [JSON] = (1...3).map { e in ["id": .string("\(show):1:\(e)"), "season": 1, "episode": .int(e), "name": .string("E\(e)"), "released": .string("2020-01-0\(e)T00:00:00.000Z")] }
        rig.http.json["https://v3-cinemeta.strem.io/meta/series/\(show).json"] = ["meta": ["id": .string(show), "name": "Serie", "type": "series", "videos": .array(videos)]]
        rig.http.offline = true
        let at = rig.clock.now.timeIntervalSince1970
        await rig.services.watch.saveLocally(ProgressEvent(kind: "series", metaID: show, videoID: "\(show):1:1", originalTitle: "Serie",
                                                           position: 1_200, duration: 1_200, watched: 1_200, at: at, finished: true))
        XCTAssertEqual(rig.services.library.entry(show)?.nextUp, false, "sin red no se sabe cuál sigue")
        rig.http.offline = false
        let back = await rig.services.watch.withReturning(rig.services.watch.library())
        let w = try XCTUnwrap(back.first { $0.id == show })
        XCTAssertEqual(w.videoID, "\(show):1:2")
        XCTAssertEqual(w.timeOffset, 1)
        XCTAssertFalse(w.isNew)
    }
}
