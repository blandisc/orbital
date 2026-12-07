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

    /// Fer, 5 dic 2026 (compilación 3202, Downsizing en 4K, 2 min y medio fuera): «me salgo, un minuto, regreso y me pide y
    /// carga de nuevo la película». iOS congeló la app; el motor creía que el video seguía entero, se quedó 8 s congelado y se
    /// pidió todo otra vez. Ahora el modelo nota que la app estuvo congelada (su reloj dejó de correr) y se lo dice al motor,
    /// que rearma ahí mismo; y mientras el motor rearma, no se le pide el video de nuevo encima.
    func testComingBackAfterTheAppWasFrozenTellsTheEngineAndLetsItRearmInPlace() async throws {
        let rig = try await playingRig()
        await rig.model.tick()                                   // el reloj corre cada segundo mientras la app vive
        rig.model.appDidEnterBackgroundFully()
        rig.clock.advance(1); await rig.model.tick()
        rig.clock.advance(150)                                   // iOS congeló la app: el reloj no corrió
        let loads = rig.engine.loads.count
        await rig.model.appDidBecomeActive()
        XCTAssertEqual(rig.engine.restoredFrozen, true, "el motor sabe que la app estuvo congelada: comprueba y rearma sin esperar")
        await rig.model.handle(rig.playing(301, state: .loading)) // el motor rearma el video ahí mismo
        rig.clock.advance(PlayerModel.foregroundStallSeconds + 1)
        await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "mientras el motor rearma no se pide la película otra vez")
        await rig.model.handle(rig.playing(301)); await rig.model.handle(rig.playing(303))
        rig.clock.advance(60); await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "ya avanza: nada se vuelve a pedir")
        XCTAssertTrue(rig.model.failedSources.isEmpty)
        XCTAssertFalse(rig.engine.calls.contains("stop"), "ni se detuvo el motor")
    }

    /// Un rearmado que no termina tampoco se espera para siempre: pasado el rato de más, se pide de nuevo (la misma versión).
    func testARearmThatNeverFinishesIsAskedAgainInTheSameVersion() async throws {
        let rig = try await playingRig()
        await rig.model.tick()
        rig.model.appDidEnterBackgroundFully()
        rig.clock.advance(150)
        let loads = rig.engine.loads.count
        await rig.model.appDidBecomeActive()
        await rig.model.handle(rig.playing(301, state: .loading))
        rig.clock.advance(PlayerModel.foregroundStallSeconds + 1); await rig.model.tick()
        rig.clock.advance(PlayerModel.foregroundRearmSeconds + 1); await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads + 1)
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/best.mkv", "la misma versión")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 301, accuracy: 1)
    }

    /// Una salida corta con la app viva (el reloj siguió corriendo) no es una app congelada: el motor sigue como iba.
    func testAShortExitWithTheAppAliveIsNotFrozen() async throws {
        let rig = try await playingRig()
        await rig.model.tick()
        rig.model.appDidEnterBackgroundFully()
        for _ in 0..<20 { rig.clock.advance(1); await rig.model.tick() }
        await rig.model.appDidBecomeActive()
        XCTAssertEqual(rig.engine.restoredFrozen, false)
    }

    /// Salir y volver nunca tacha una versión ni la cambia sola por otra (compilación 3201: la 4K pasó sola a una 1080p
    /// latina). Si el video se cortó estando fuera, al volver se pide la misma; si no abre, una vez más; y si tampoco, se dice
    /// que se cortó y tú decides.
    func testLeavingAndComingBackNeverCrossesOutAVersionNorSwitchesToAnother() async throws {
        let rig = try await playingRig()
        rig.model.appDidEnterBackgroundFully()
        await rig.model.handle(rig.playing(301, state: .failed("se cortó la conexión")))   // iOS cortó la conexión estando fuera
        rig.clock.advance(150)
        let loads = rig.engine.loads.count
        rig.engine.failing = ["https://rd.example/best.mkv"]      // y al volver tampoco abre
        await rig.model.appDidBecomeActive()
        for _ in 0..<6 { await rig.model.waitForTransition(); try await Task.sleep(nanoseconds: 30_000_000) }
        let after = rig.engine.loads.dropFirst(loads)
        XCTAssertEqual(after.count, 2, "se pidió la misma, y una vez más")
        XCTAssertTrue(after.allSatisfy { $0.url.absoluteString == "https://rd.example/best.mkv" }, "nunca otra versión")
        XCTAssertTrue(after.allSatisfy { abs($0.start - 301) <= 1 }, "en el mismo punto")
        XCTAssertTrue(rig.model.failedSources.isEmpty, "la versión no queda tachada")
        XCTAssertEqual(rig.model.failure, .sourceDied, "se dice que se cortó: tú decides")
    }
}
