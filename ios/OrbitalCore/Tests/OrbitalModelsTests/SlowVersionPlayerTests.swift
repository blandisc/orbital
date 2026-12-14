import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// SL-1 en el reproductor del iPhone (Fernando, 14 dic 2026; la TV ya lo hacía): una versión que se traba seguido se cambia
/// sola por otra del mismo idioma, en el mismo segundo, una vez por video, con «Busco otra versión más rápida». Si no hay otra
/// en ese idioma, no pasa nada.
@MainActor
final class SlowVersionPlayerTests: XCTestCase {
    let eng = MediaTrack(id: 1, kind: .audio, language: "eng")

    func rig(latinoOnlyOther: Bool = false) async throws -> Rig {
        let rig = try Rig()
        var streams: [JSON] = [
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.WEB-DL\n💾 2 GB", "url": "https://rd.example/web.mkv"]),
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.LATINO\n💾 2 GB", "url": "https://rd.example/latino.mkv"]),
        ]
        if !latinoOnlyOther {
            streams.append(.object(["name": "T\n720p [RD+]", "title": "Show.S01E01.720p.BluRay\n💾 1 GB", "url": "https://rd.example/bluray.mkv"]))
        }
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": .array(streams)]
        rig.settings.update { $0.audio = "en"; $0.subtitles = "en" }
        rig.engine.bytes = 0
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300, audio: [eng], selectedAudio: 1))
        await rig.model.handle(rig.playing(301, audio: [eng], selectedAudio: 1))   // ya corre (no es el arranque)
        XCTAssertTrue(rig.model.source?.release.contains("LATINO") == false, "precondición: suena una en inglés")
        return rig
    }

    /// Sonaba, se detuvo `seconds` a llenar el búfer bajando `bytesPerSecond`, y siguió.
    func wait(_ rig: Rig, at position: Double, bytesPerSecond: Int, seconds: TimeInterval = 3) async {
        rig.clock.advance(20)
        await rig.model.handle(rig.playing(position, audio: [eng], state: .buffering, selectedAudio: 1))
        rig.clock.advance(seconds)
        rig.engine.bytes = (rig.engine.bytes ?? 0) + Int(Double(bytesPerSecond) * seconds)
        await rig.model.handle(rig.playing(position + 0.1, audio: [eng], selectedAudio: 1))
    }

    func testThreeSlowWaitsSwitchToAnotherInTheSameLanguageAtTheSameSecond() async throws {
        let rig = try await rig()
        let first = try XCTUnwrap(rig.model.source)
        let loads = rig.engine.loads.count
        await wait(rig, at: 400, bytesPerSecond: 100_000)   // 0,8 Mbps
        await wait(rig, at: 450, bytesPerSecond: 100_000)
        XCTAssertEqual(rig.engine.loads.count, loads, "dos esperas todavía no")
        await wait(rig, at: 500, bytesPerSecond: 100_000)
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads + 1, "a la tercera, otra versión")
        let now = try XCTUnwrap(rig.model.source)
        XCTAssertNotEqual(now.index, first.index)
        XCTAssertFalse(now.release.contains("LATINO"), "del mismo idioma: inglés, nunca la latina")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 500.1, accuracy: 0.5, "en el mismo segundo")
        XCTAssertEqual(rig.model.notice, .lookingForFasterVersion, "«Busco otra versión más rápida»")
        XCTAssertNil(rig.model.request?.sourceIndex, "no cuenta como elegida por ti")
    }

    func testFastWaitsAreYourInternetFillingNotASlowVersion() async throws {
        let rig = try await rig()
        let loads = rig.engine.loads.count
        for position in [400.0, 450, 500, 550] { await wait(rig, at: position, bytesPerSecond: 1_000_000) }   // 8 Mbps
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "bajando a más de 2 Mbps no se cambia")
    }

    func testWaitsSpreadOverMoreThanTwoMinutesDoNotSwitch() async throws {
        let rig = try await rig()
        let loads = rig.engine.loads.count
        for position in [400.0, 500, 600, 700] {
            rig.clock.advance(60)   // con la espera, una cada ~83 s: nunca tres en dos minutos
            await wait(rig, at: position, bytesPerSecond: 100_000)
        }
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads)
    }

    func testOnlyOncePerVideo() async throws {
        let rig = try await rig()
        let loads = rig.engine.loads.count
        for position in [400.0, 450, 500] { await wait(rig, at: position, bytesPerSecond: 100_000) }
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads + 1)
        await rig.model.handle(rig.playing(500.2, audio: [eng], selectedAudio: 1))
        await rig.model.handle(rig.playing(501, audio: [eng], selectedAudio: 1))
        for position in [600.0, 650, 700] { await wait(rig, at: position, bytesPerSecond: 100_000) }
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads + 1, "si la otra también va lenta, es tu internet: no se cambia otra vez")
    }

    func testWithoutAnotherInTheSameLanguageNothingHappens() async throws {
        let rig = try await rig(latinoOnlyOther: true)
        let loads = rig.engine.loads.count
        for position in [400.0, 450, 500] { await wait(rig, at: position, bytesPerSecond: 100_000) }
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "la otra es latina: por lenta nunca se cambia de idioma")
        XCTAssertNil(rig.model.notice, "ni aviso")
    }

    func testTheLoadAfterASeekIsNotAWait() async throws {
        let rig = try await rig()
        let loads = rig.engine.loads.count
        for position in [400.0, 450, 500] {
            rig.clock.advance(20)
            await rig.model.seek(to: position)
            await rig.model.handle(rig.playing(position, audio: [eng], state: .buffering, selectedAudio: 1))
            rig.clock.advance(3)
            rig.engine.bytes = (rig.engine.bytes ?? 0) + 300_000
            await rig.model.handle(rig.playing(position + 0.1, audio: [eng], selectedAudio: 1))
        }
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "saltar y esperar a que cargue no es que la versión se trabe")
    }

    /// Lo que pasa después de una carga lenta: sonaba la otra y se detiene a esperar el búfer, todo con la misma pista inglesa.
    func playOn(_ rig: Rig, at position: Double) async {
        await rig.model.handle(rig.playing(position, audio: [eng], selectedAudio: 1))
        await rig.model.handle(rig.playing(position + 1, audio: [eng], selectedAudio: 1))
    }

    /// Revisión 1: la lista vieja se pide otra vez con tope; si no llega, se usa la que había y la versión se busca por su
    /// huella, nunca por su número en otra lista (ahí el mismo número era una CAM latina).
    func testAnOldListThatDoesNotArriveInTimeUsesTheOneItHad() async throws {
        let rig = try await rig()
        let current = try XCTUnwrap(rig.model.source)
        rig.clock.advance(700)   // los enlaces ya son viejos (más de 600 s)
        rig.model.slow.refreshLimit = 0.3
        let url = "https://a.example/stream/series/tt0386676%3A1%3A1.json"
        let mine = rig.model.sourceChoices.map { $0.release }
        // La lista nueva tarda más que el tope y trae otro orden: el número de la otra inglesa ahí es una CAM latina.
        var reordered: [JSON] = mine.map { release in
            let file = release.contains("LATINO") ? "latino" : release.contains("BluRay") ? "bluray" : "web"
            return .object(["name": "T\n1080p [RD+]", "title": .string("\(release)\n💾 2 GB"), "url": .string("https://rd.example/\(file).mkv")])
        }
        reordered.reverse()
        reordered.insert(.object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.CAM.LATINO\n💾 1 GB", "url": "https://rd.example/cam.mkv"]), at: 0)
        rig.http.json[url] = ["streams": .array(reordered)]
        rig.http.delays[url] = 1500
        for position in [400.0, 450, 500] { await wait(rig, at: position, bytesPerSecond: 100_000) }
        await rig.model.waitForTransition()
        let opened = try XCTUnwrap(rig.engine.loads.last?.url.absoluteString)
        XCTAssertNotEqual(opened, "https://rd.example/cam.mkv", "nunca otra versión por el mismo número en otra lista")
        XCTAssertFalse(opened.contains("latino"), "del mismo idioma")
        XCTAssertNotEqual(rig.model.source?.key, current.key, "sí cambió, con la lista que había")
        XCTAssertTrue(opened.hasSuffix("bluray.mkv") || opened.hasSuffix("web.mkv"))
    }

    /// Revisión 2: lo que eliges tú no se cambia solo, aunque se trabe.
    func testTheVersionYouPickedIsNeverSwitchedBySpeed() async throws {
        let rig = try await rig()
        let other = try XCTUnwrap(rig.model.sourceChoices.first { !$0.release.contains("LATINO") && $0.index != rig.model.source?.index })
        await wait(rig, at: 400, bytesPerSecond: 100_000)
        await wait(rig, at: 450, bytesPerSecond: 100_000)
        await rig.model.switchSource(to: other.index)   // la eliges a mano
        await playOn(rig, at: 450)
        let loads = rig.engine.loads.count
        await wait(rig, at: 500, bytesPerSecond: 100_000)   // las dos de antes no cuentan contra la tuya
        for position in [550.0, 600, 650] { await wait(rig, at: position, bytesPerSecond: 100_000) }   // ni tres suyas
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "la elegiste tú: se queda")
        XCTAssertEqual(rig.model.source?.index, other.index)
    }

    /// Revisión 2: cada carga cuenta sus esperas desde cero (como la TV); las de la versión anterior no cuentan.
    func testEachLoadCountsItsOwnWaits() async throws {
        let rig = try await rig()
        await wait(rig, at: 400, bytesPerSecond: 100_000)
        await wait(rig, at: 450, bytesPerSecond: 100_000)
        await rig.model.retryWithAnotherSource("se cortó")?.value   // otra versión, no elegida por ti
        await playOn(rig, at: 450)
        let loads = rig.engine.loads.count
        await wait(rig, at: 500, bytesPerSecond: 100_000)
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "una espera de esta carga, no tres")
    }

    /// Revisión 3: arrastrar la barra a media espera (o justo antes) no es que la versión se trabe.
    func testDraggingTheBarIsNotAWait() async throws {
        let rig = try await rig()
        let loads = rig.engine.loads.count
        for position in [400.0, 450, 500] {
            rig.clock.advance(20)
            await rig.model.handle(rig.playing(position, audio: [eng], state: .buffering, selectedAudio: 1))
            rig.clock.advance(1)
            rig.model.scrub(to: position + 30)   // arrastras a media espera
            rig.clock.advance(2)
            rig.engine.bytes = (rig.engine.bytes ?? 0) + 300_000
            await rig.model.handle(rig.playing(position + 30, audio: [eng], selectedAudio: 1))
        }
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads)
    }

    /// La otra versión no abre: se vuelve a la de antes, en el mismo segundo.
    func testIfTheFasterOneFailsItGoesBackToTheOneBefore() async throws {
        let rig = try await rig()
        let first = try XCTUnwrap(rig.model.source)
        for position in [400.0, 450, 500] { await wait(rig, at: position, bytesPerSecond: 100_000) }
        await rig.model.waitForTransition()
        XCTAssertNotEqual(rig.model.source?.index, first.index)
        await rig.model.handle(rig.playing(0, state: .failed("no abre")))
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.model.source?.key, first.key, "a la de antes")
        XCTAssertNil(rig.model.request?.sourceIndex, "y no queda como «la elegiste tú» (el cambio fue solo)")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 500.1, accuracy: 0.5, "en el mismo segundo")
    }

    /// Ronda 2, 1: el búfer atorado 20 s recarga la MISMA versión; sus esperas siguen contando (y esa también cuenta). Antes
    /// se borraban y la versión que peor se traba nunca cambiaba.
    func testAStalledReloadOfTheSameVersionKeepsCounting() async throws {
        let rig = try await rig()
        let first = try XCTUnwrap(rig.model.source)
        await wait(rig, at: 400, bytesPerSecond: 100_000)
        // La segunda espera no termina: a los 20 s se pide la misma versión otra vez.
        rig.clock.advance(20)
        await rig.model.handle(rig.playing(450, audio: [eng], state: .buffering, selectedAudio: 1))
        await rig.model.tick()
        rig.clock.advance(15); rig.engine.bytes = (rig.engine.bytes ?? 0) + 1_500_000
        await rig.model.tick()
        rig.clock.advance(6); rig.engine.bytes = (rig.engine.bytes ?? 0) + 600_000
        await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, first.playbackURL?.absoluteString, "precondición: recargó la misma")
        await playOn(rig, at: 450)
        let loads = rig.engine.loads.count
        await wait(rig, at: 500, bytesPerSecond: 100_000)
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads + 1, "a la tercera (contando la atorada), otra versión")
        XCTAssertNotEqual(rig.model.source?.key, first.key)
    }

    /// Lo que eliges en la ficha se busca por su huella: en la lista del reproductor el mismo número puede ser otra versión.
    func testTheVersionPickedInTheTitleIsFoundByItsKey() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.WEB-DL\n💾 2 GB", "url": "https://rd.example/web.mkv"]),
            .object(["name": "T\n720p [RD+]", "title": "Show.S01E01.720p.BluRay\n💾 1 GB", "url": "https://rd.example/bluray.mkv"]),
        ]]
        rig.settings.update { $0.audio = "en"; $0.subtitles = "en" }
        let found = try await rig.finder.find(kind: "series", videoID: "tt0386676:1:1", prefs: Preferences(audio: "en"))
        let web = try XCTUnwrap(found.first { $0.release.contains("WEB-DL") }), bluray = try XCTUnwrap(found.first { $0.release.contains("BluRay") })
        var request = rig.request()
        request.sourceIndex = web.index   // en la ficha, ese número era otra
        request.sourceKey = bluray.key
        await rig.model.begin(request)
        XCTAssertEqual(rig.engine.loads.first?.url.absoluteString, "https://rd.example/bluray.mkv", "suena la que elegiste, no la del mismo número")
        XCTAssertEqual(rig.model.request?.sourceIndex, bluray.index, "y su número queda el de esta lista")
    }

    /// Revisión 5: sin bytes nuevos no hay dato (AirPlay, un motor que no cuenta): no se cambia.
    func testNoNewBytesIsNoDataNotZeroMbps() async throws {
        let rig = try await rig()
        let loads = rig.engine.loads.count
        for position in [400.0, 450, 500] { await wait(rig, at: position, bytesPerSecond: 0) }
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads)
    }

    /// Revisión 6: una pista «spa» sin variante, con latino pedido, cuenta como latino (castellano no es «el mismo idioma»).
    func testPlainSpanishTrackIsTheVariantYouAskedFor() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.SPANISH\n💾 2 GB", "url": "https://rd.example/spanish.mkv"]),
        ]]
        await rig.model.begin(rig.request())
        let spa = MediaTrack(id: 1, kind: .audio, language: "spa")
        await rig.model.handle(rig.playing(300, audio: [spa], selectedAudio: 1))
        XCTAssertEqual(rig.titlePrefs.languages(for: "tt0386676", settings: rig.settings.value).prefs.wanted, "es-419", "precondición: pides latino")
        XCTAssertEqual(rig.model.heardForSpeed(), "es-419")
    }
}
