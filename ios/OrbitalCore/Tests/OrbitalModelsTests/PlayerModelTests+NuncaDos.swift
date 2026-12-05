import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Nunca suenan dos, y el segundo plano no cambia de versión a ciegas (Fer, 5 dic 2026, compilación 3191: «se dejó de cargar,
/// lo cerré, abrí otro y se escuchaba el audio doble»).
extension PlayerModelTests {
    private func playingRig() async throws -> Rig {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        await rig.model.handle(rig.playing(301))
        return rig
    }

    /// Cerrar mientras la carga todavía resuelve el enlace: el motor no abre nada después (antes la carga se creía vigente).
    func testALoadSupersededWhileItPreparesNeverOpensTheEngine() async throws {
        let rig = try await playingRig()
        rig.model.resumeSync = Task { try? await Task.sleep(nanoseconds: 300_000_000) }   // la carga espera aquí
        let loads = rig.engine.loads.count
        rig.model.startReload(at: 301, resume: true)
        while rig.engine.calls.filter({ $0 == "stop" }).isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
        await rig.model.close()
        await rig.model.waitForTransition()
        try await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(rig.engine.loads.count, loads, "una carga que se quedó atrás no abre el motor: nunca suenan dos")
        XCTAssertEqual(rig.engine.calls.last, "stop", "y el motor queda detenido")
    }

    /// Lo mismo cuando la dejó atrás otra carga (cambiar de versión dos veces seguidas).
    func testALoadSupersededByAnotherLoadNeverOpensTheEngine() async throws {
        let rig = try await playingRig()
        rig.model.resumeSync = Task { try? await Task.sleep(nanoseconds: 300_000_000) }
        let loads = rig.engine.loads.count
        rig.model.startReload(at: 301, resume: true)
        while rig.engine.calls.filter({ $0 == "stop" }).isEmpty { try await Task.sleep(nanoseconds: 5_000_000) }
        rig.model.generation += 1   // otra carga tomó su lugar
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "la carga superada no abre el motor")
    }

    /// En segundo plano no se recarga ni se cambia de versión: queda pendiente y se hace al volver.
    func testNothingReloadsOrFallsBackInTheBackgroundAndItRecoversOnReturn() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())   // la carga empezó y nunca llega a sonar
        let first = rig.engine.loads.last
        let loads = rig.engine.loads.count
        rig.model.appDidEnterBackgroundFully()
        rig.clock.advance(PlaybackRules.startupTimeout + 120)   // 3 min fuera: el plazo de 45 s se cumpliría de sobra
        await rig.model.tick()
        rig.model.startReload(at: 300, resume: true)
        _ = rig.model.retryWithAnotherSource("prueba")
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "en segundo plano no se carga nada")
        XCTAssertTrue(rig.model.failedSources.isEmpty, "y ninguna versión se tacha por el tiempo fuera")
        await rig.model.appDidBecomeActive()
        await rig.model.waitForTransition()
        XCTAssertGreaterThan(rig.engine.loads.count, loads, "al volver se recupera enseguida")
        XCTAssertEqual(rig.engine.loads.last?.start ?? -1, first?.start ?? -2, accuracy: 301)
        await rig.model.tick()
        XCTAssertTrue(rig.model.failedSources.count <= 1, "el tiempo fuera no cuenta en el plazo de arranque")
    }

    /// Una carga congelada fuera se vuelve a pedir en el mismo punto, sin esperar el plazo ni tachar la versión.
    func testAFrozenLoadIsRequestedAgainAtTheSamePointOnReturn() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        let loads = rig.engine.loads
        rig.model.appDidEnterBackgroundFully()
        rig.clock.advance(180)
        await rig.model.appDidBecomeActive()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads.count + 1)
        XCTAssertEqual(rig.engine.loads.last?.url, loads.last?.url, "la misma versión, no otra")
        XCTAssertEqual(rig.engine.loads.last?.start, loads.last?.start, "en el mismo punto")
        XCTAssertTrue(rig.model.failedSources.isEmpty)
    }

    /// Una salida de un segundo (el Centro de notificaciones, girar) con la carga a media apertura no la vuelve a pedir: se
    /// mataba la carga buena y la versión quedaba tachada (Fer, 5 dic 2026, compilación 3201: la 4K pasó sola a una 1080p).
    func testAShortExitDoesNotRestartALoadInFlight() async throws {
        let rig = try twoSources()
        rig.engine.hangLoads = true                                    // el motor se queda abriendo el archivo
        let opening = Task { await rig.model.begin(rig.request()) }
        for _ in 0..<500 where rig.engine.hungLoads < 1 { await Task.yield() }
        XCTAssertEqual(rig.engine.hungLoads, 1)
        let loads = rig.engine.loads.count
        rig.model.appDidEnterBackgroundFully()
        rig.clock.advance(1)
        await rig.model.appDidBecomeActive()
        for _ in 0..<200 { await Task.yield() }
        XCTAssertEqual(rig.engine.loads.count, loads, "la carga sigue: no se pide otra vez")
        XCTAssertTrue(rig.model.failedSources.isEmpty, "ni se tacha la versión")
        await rig.model.close(); opening.cancel()
    }
}
