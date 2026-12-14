import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// SL-1, revisión 3: la versión se reconoce por su huella (`Source.key`), no por su número en una lista que se renueva.
@MainActor
extension SlowVersionPlayerTests {
    static let streamsURL = "https://a.example/stream/series/tt0386676%3A1%3A1.json"

    /// La misma lista con enlaces nuevos (caducaron) y dos versiones de más al principio: cada versión cambia de número.
    func renewLinks(_ rig: Rig) {
        rig.http.json[Self.streamsURL] = ["streams": [
            .object(["name": "T\n2160p [RD+]", "title": "Show.S01E01.2160p.REMUX\n💾 9 GB", "url": "https://rd.example/new/remux.mkv"]),
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.WEB-DL\n💾 2 GB", "url": "https://rd.example/new/web.mkv"]),
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.LATINO\n💾 2 GB", "url": "https://rd.example/new/latino.mkv"]),
            .object(["name": "T\n720p [RD+]", "title": "Show.S01E01.720p.BluRay\n💾 1 GB", "url": "https://rd.example/new/bluray.mkv"]),
        ]]
    }

    /// Una que elegiste tú en la ficha y sonando.
    func rigWithYourPick() async throws -> (Rig, Source) {
        let rig = try Rig()
        rig.http.json[Self.streamsURL] = ["streams": [
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.WEB-DL\n💾 2 GB", "url": "https://rd.example/web.mkv"]),
            .object(["name": "T\n720p [RD+]", "title": "Show.S01E01.720p.BluRay\n💾 1 GB", "url": "https://rd.example/bluray.mkv"]),
        ]]
        rig.settings.update { $0.audio = "en"; $0.subtitles = "en" }
        rig.engine.bytes = 0
        let found = try await rig.finder.find(kind: "series", videoID: "tt0386676:1:1", prefs: Preferences(audio: "en"))
        let bluray = try XCTUnwrap(found.first { $0.release.contains("BluRay") })
        var request = rig.request()
        request.sourceIndex = bluray.index; request.sourceKey = bluray.key
        await rig.model.begin(request)
        await playOn(rig, at: 300)
        XCTAssertEqual(rig.model.source?.key, bluray.key, "precondición: suena la tuya")
        return (rig, bluray)
    }

    /// 1: el enlace caducó y se pide la lista otra vez: la tuya trae otro número y sigue siendo tuya (no se cambia sola por
    /// lenta ni se te ofrece otra).
    func testAnExpiredLinkKeepsYourPickYours() async throws {
        let (rig, bluray) = try await rigWithYourPick()
        renewLinks(rig)
        let reloaded = await rig.model.reloadWithFreshLink(at: 300, resume: true, generation: rig.model.generation)
        XCTAssertTrue(reloaded, "precondición: abrió con el enlace nuevo")
        let now = try XCTUnwrap(rig.model.source)
        XCTAssertEqual(now.key, bluray.key)
        XCTAssertNotEqual(now.index, bluray.index, "precondición: en la lista nueva tiene otro número")
        XCTAssertEqual(rig.model.request?.sourceIndex, now.index, "su número es el de la lista nueva")
        XCTAssertTrue(rig.model.playingYourPick)
        await playOn(rig, at: 300)
        let loads = rig.engine.loads.count
        for position in [400.0, 450, 500] { await wait(rig, at: position, bytesPerSecond: 100_000) }
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "la elegiste tú: aunque se trabe, no se cambia sola")
    }

    /// 2: elegir otra a mano la vuelve «la tuya» también por su huella («Reintentar» ya no regresa a la de la ficha); si no
    /// abre, la de antes vuelve a ser la tuya.
    func testSwitchingByHandMovesYourPickWithItsKey() async throws {
        let (rig, bluray) = try await rigWithYourPick()
        let web = try XCTUnwrap(rig.model.sourceChoices.first { $0.release.contains("WEB-DL") })
        await rig.model.switchSource(to: web.index)
        XCTAssertEqual(rig.model.request?.sourceKey, web.key, "la tuya ahora es esta")
        XCTAssertEqual(rig.model.request?.sourceIndex, web.index)
        await rig.model.handle(rig.playing(0, state: .failed("no abre")))
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.model.source?.key, bluray.key, "no abrió: a la de antes")
        XCTAssertEqual(rig.model.request?.sourceKey, bluray.key, "y la de antes vuelve a ser la tuya")
    }

    /// 2: la versión elegida era de este episodio: el siguiente la escoge solo.
    func testTheNextEpisodeDoesNotCarryYourPick() async throws {
        let (rig, _) = try await rigWithYourPick()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A2.json"] = rig.http.json[Self.streamsURL]
        await rig.model.playEpisode("tt0386676:1:2"); await rig.model.waitForTransition()
        XCTAssertEqual(rig.model.request?.videoID, "tt0386676:1:2", "precondición: ya es el siguiente")
        XCTAssertNil(rig.model.request?.sourceKey)
        XCTAssertNil(rig.model.request?.sourceIndex)
    }

    /// 3: atorada 20 s y ya iba lenta, pero no hay otra en su idioma: se pide la misma otra vez (no se queda 20 s más).
    func testStalledWithoutAnotherReloadsTheSame() async throws {
        let rig = try await rig(latinoOnlyOther: true)
        let first = try XCTUnwrap(rig.model.source)
        await wait(rig, at: 400, bytesPerSecond: 100_000)
        await wait(rig, at: 450, bytesPerSecond: 100_000)
        let loads = rig.engine.loads.count
        rig.clock.advance(20)
        await rig.model.handle(rig.playing(500, audio: [eng], state: .buffering, selectedAudio: 1))
        await rig.model.tick()
        rig.clock.advance(15); rig.engine.bytes = (rig.engine.bytes ?? 0) + 1_500_000
        await rig.model.tick()
        rig.clock.advance(6); rig.engine.bytes = (rig.engine.bytes ?? 0) + 600_000
        await rig.model.tick()
        await rig.model.waitForTransition()   // decide que no hay otra…
        await rig.model.waitForTransition()   // …y pide la misma
        XCTAssertEqual(rig.engine.loads.count, loads + 1, "se pidió otra vez")
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, first.playbackURL?.absoluteString, "la misma: la otra es latina")
    }

    /// 4: lo que falló se recuerda por su huella: con la lista renovada no se vuelve a probar con otro número.
    func testAFailedVersionStaysFailedInARenewedList() async throws {
        let (rig, bluray) = try await rigWithYourPick()
        rig.model.markFailed(rig.model.source, "prueba")
        renewLinks(rig)
        let prefs = Preferences(audio: "en")
        rig.model.sourceChoices = try await rig.finder.find(kind: "series", videoID: "tt0386676:1:1", prefs: prefs, fresh: true)
        let renewed = try XCTUnwrap(rig.model.sourceChoices.first { $0.key == bluray.key })
        XCTAssertNotEqual(renewed.index, bluray.index, "precondición: otro número")
        XCTAssertTrue(rig.model.retrySkip.contains(renewed.index), "la que falló, con su número nuevo, no se prueba")
        XCTAssertFalse(rig.model.retrySkip.contains(bluray.index) && rig.model.sourceChoices.first { $0.index == bluray.index }?.key != bluray.key,
                       "y el número viejo, que ahora es otra versión, sí se puede probar")
    }
}
