import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// SL-1, revisión 4: lo que eliges a mano o reabres con «Continuar» se reconoce por su huella, y volver de un cambio que no
/// abrió deja lo elegido como estaba.
@MainActor
extension SlowVersionPlayerTests {
    /// 1: con la lista ya vieja, tocar una versión la renueva; se abre la que tocaste (por su huella), no la que ahora tiene
    /// su número.
    func testAStaleListOpensTheOneYouTouched() async throws {
        let (rig, _) = try await rigWithYourPick()
        let web = try XCTUnwrap(rig.model.sourceChoices.first { $0.release.contains("WEB-DL") })
        renewLinks(rig)
        rig.clock.advance(PlayerModel.choicesLifetime + 1)
        await rig.model.switchSource(to: web.index)
        let now = try XCTUnwrap(rig.model.source)
        XCTAssertNotEqual(rig.model.sourceChoices.first { $0.index == web.index }?.key, web.key, "precondición: su número es de otra")
        XCTAssertEqual(now.key, web.key, "se abre la que tocaste")
        XCTAssertEqual(now.playbackURL?.absoluteString, "https://rd.example/new/web.mkv", "con su enlace nuevo")
        XCTAssertEqual(rig.model.request?.sourceKey, web.key, "y es la tuya")
    }

    /// 2: «Continuar» reabre la versión que elegiste tú y sigue siendo tuya; la que puso la app, no.
    func testContinueKeepsWhoChoseTheVersion() async throws {
        for chosen in [true, false] {
            let rig = try Rig()
            rig.http.json[Self.streamsURL] = ["streams": [
                .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.WEB-DL\n💾 2 GB", "url": "https://rd.example/web.mkv"]),
                .object(["name": "T\n720p [RD+]", "title": "Show.S01E01.720p.BluRay\n💾 1 GB", "url": "https://rd.example/bluray.mkv"]),
            ]]
            rig.settings.update { $0.audio = "en"; $0.subtitles = "en" }
            let found = try await rig.finder.find(kind: "series", videoID: "tt0386676:1:1", prefs: Preferences(audio: "en"))
            let bluray = try XCTUnwrap(found.first { $0.release.contains("BluRay") })
            rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", source: bluray.key, sourceChosen: chosen), share: false)
            await rig.model.begin(rig.request())
            XCTAssertEqual(rig.model.source?.key, bluray.key, "precondición: reabre con la que dejaste")
            XCTAssertEqual(rig.model.playingYourPick, chosen, chosen ? "la elegiste tú: sigue siendo tuya" : "la puso la app: se puede cambiar sola")
            XCTAssertEqual(rig.model.request?.sourceKey, chosen ? bluray.key : nil)
        }
    }

    /// 2: lo que se guarda para «Continuar» dice si la versión la elegiste tú.
    func testTheResumeChoiceSaysYouChoseIt() async throws {
        let (rig, bluray) = try await rigWithYourPick()
        XCTAssertEqual(rig.model.currentChoice()?.source, bluray.key)
        XCTAssertEqual(rig.model.currentChoice()?.sourceChosen, true)
    }

    /// 4: la app había puesto la versión; eliges otra a mano y no abre: se vuelve a la de antes y no queda como «tuya».
    func testGoingBackLeavesTheAppsPickTheApps() async throws {
        let rig = try Rig()
        rig.http.json[Self.streamsURL] = ["streams": [
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.WEB-DL\n💾 2 GB", "url": "https://rd.example/web.mkv"]),
            .object(["name": "T\n720p [RD+]", "title": "Show.S01E01.720p.BluRay\n💾 1 GB", "url": "https://rd.example/bluray.mkv"]),
        ]]
        rig.settings.update { $0.audio = "en"; $0.subtitles = "en" }
        rig.engine.bytes = 0
        await rig.model.begin(rig.request())
        await playOn(rig, at: 300)
        let first = try XCTUnwrap(rig.model.source)
        XCTAssertNil(rig.model.request?.sourceKey, "precondición: la puso la app")
        let other = try XCTUnwrap(rig.model.sourceChoices.first { $0.key != first.key })
        await rig.model.switchSource(to: other.index)
        await rig.model.handle(rig.playing(0, state: .failed("no abre")))
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.model.source?.key, first.key, "no abrió: a la de antes")
        XCTAssertNil(rig.model.request?.sourceKey, "y sigue siendo de la app")
        XCTAssertNil(rig.model.request?.sourceIndex)
        XCTAssertFalse(rig.model.playingYourPick)
    }
}
