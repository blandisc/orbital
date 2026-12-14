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
}
