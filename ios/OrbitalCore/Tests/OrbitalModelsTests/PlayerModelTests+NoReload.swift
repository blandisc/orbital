import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Lo que se elige o se hace dentro del reproductor no recarga el video (Fer, 5 dic 2026: «le puse subtítulos a una serie y
/// recargó todo el capítulo»; «regreso a la app después de un par de segundos y vuelve a cargar»).
extension PlayerModelTests {
    private func playingRig() async throws -> Rig {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        await rig.model.handle(rig.playing(301))
        return rig
    }

    func testChoosingSubtitlesAudioOrSpeedNeverReloadsTheVideo() async throws {
        let rig = try await playingRig()
        let loads = rig.engine.loads.count, stops = rig.engine.calls.filter { $0 == "stop" }.count
        await rig.model.selectSubtitle(2)
        await rig.model.selectSubtitle(nil)
        await rig.model.selectAudio(1)
        await rig.model.setRate(1.5)
        XCTAssertEqual(rig.engine.loads.count, loads, "elegir subtítulos, audio o velocidad no vuelve a cargar el video")
        XCTAssertEqual(rig.engine.calls.filter { $0 == "stop" }.count, stops, "ni lo detiene")
        XCTAssertFalse(rig.model.reconnecting)
    }

    func testABriefTripToTheBackgroundDoesNotReload() async throws {
        let rig = try await playingRig()
        let loads = rig.engine.loads.count
        rig.model.appDidEnterBackgroundFully()
        await rig.model.appDidBecomeActive()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "volver a la app a los pocos segundos no pide el video otra vez")
        XCTAssertFalse(rig.model.reconnecting)
        XCTAssertEqual(rig.model.snapshot.position, 301, accuracy: 1)
    }

    /// Fer, 8 dic 2026 (compilación 3368, La Liga Extraordinaria en pausa, 9 min fuera): vuelve, toca play mientras el video se
    /// rearma, a los 4 s sale otra vez y regresa. El plazo del play se cumplía estando fuera y al volver se pedía la película
    /// entera otra vez, con la pantalla de carga. El tiempo fuera no cuenta: al volver se rearma ahí mismo, sin pedirla.
    func testAPlayTappedJustBeforeLeavingNeverReloadsTheVideoOnReturn() async throws {
        let rig = try await playingRig()
        await rig.model.pause()
        await rig.model.handle(rig.playing(301, state: .paused))
        rig.model.appDidEnterBackgroundFully()
        rig.clock.advance(522)
        await rig.model.appDidBecomeActive()
        let loads = rig.engine.loads.count
        await rig.model.togglePlay()                       // «le doy reproducir»
        rig.clock.advance(4)
        rig.model.appDidEnterBackgroundFully()             // y salgo otra vez antes de que suene
        for _ in 0..<12 { rig.clock.advance(1); await rig.model.tick() }   // el reloj sigue un rato en segundo plano
        rig.clock.advance(40)
        await rig.model.appDidBecomeActive()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "volver no pide el video otra vez: el motor lo rearma donde iba")
        XCTAssertNotEqual(rig.model.phase, .preparing, "ni regresa a la pantalla de carga")
        XCTAssertFalse(rig.model.reconnecting)
    }
}
