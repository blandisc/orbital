import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

@MainActor
final class PlayerModelTests: XCTestCase {
    func twoSources(_ rig: Rig? = nil) throws -> Rig {
        let r = try rig ?? Rig()
        r.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [
            r.stream("best", size: "💾 2 GB"), r.stream("second", size: "💾 2.2 GB", name: "T\n1080p")]]
        return r
    }

    func testBeginPicksTheBestSourceAndResumesWhereYouLeftOff() async throws {
        let rig = try Rig(remote: ["_id": "tt0386676", "state": ["video_id": "tt0386676:1:1", "timeOffset": 300_000, "duration": 1_320_000]])
        _ = try twoSources(rig)
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.loads.count, 1)
        XCTAssertEqual(rig.engine.loads[0].url.absoluteString, "https://rd.example/best.mkv", "la que ya está en Real-Debrid primero")
        XCTAssertEqual(rig.engine.loads[0].start, 300, "continúa donde ibas (lo del teléfono)")
        XCTAssertEqual(rig.model.phase, .preparing)
        await rig.model.handle(rig.playing(300))
        XCTAssertEqual(rig.model.phase, .playing)
    }

    /// «Atrás» mientras el video todavía abre: al terminar de abrir, el motor se calla (Fernando, 3 dic 2026: «le di para atrás
    /// y se siguió reproduciendo en el fondo»).
    func testClosingWhileItStillOpensLeavesItSilent() async throws {
        let rig = try twoSources()
        rig.engine.slowLoad = 0.3
        let opening = Task { await rig.model.begin(rig.request()) }
        while rig.engine.loads.isEmpty { try await Task.sleep(nanoseconds: 10_000_000) }
        await rig.model.close()
        await opening.value
        XCTAssertEqual(rig.engine.calls.last, "stop", "lo último que oye el motor es «detente», no la carga que terminó tarde")
        XCTAssertEqual(rig.model.phase, .closed)
    }

    /// Desde Mi media: tu copia de OneDrive primero; si falla, Real-Debrid en el mismo punto.
    func testMiMediaPlaysYourOwnCopyFirstAndFallsBackToRealDebrid() async throws {
        let rig = try twoSources()
        let own = OneDriveLibrary.source(OneDriveFile(id: "f1", name: "Show.S01E01.2160p.mkv", path: "Series/Show.S01E01.2160p.mkv", size: 5_000_000_000,
                                                      info: OneDriveName(kind: "series", title: "Show", season: 1, episode: 1)),
                                         url: URL(string: "https://onedrive.example/own.mkv")!)
        rig.model.ownSource = { _, _ in own }
        var request = rig.request()
        request.ownCopy = true
        await rig.model.begin(request)
        XCTAssertEqual(rig.engine.loads.map(\.url.absoluteString), ["https://onedrive.example/own.mkv"])
        await rig.model.handle(rig.playing(0, state: .failed("403")))
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://onedrive.example/own.mkv", "su enlace dura ~1 h: primero se pide otro de tu copia")
        await rig.model.handle(rig.playing(0, state: .failed("403")))
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/best.mkv", "tu copia volvió a fallar: la de Real-Debrid")
    }

    func testWithoutMiMediaYourCopyIsNotUsed() async throws {
        let rig = try twoSources()
        rig.model.ownSource = { _, _ in XCTFail("solo desde Mi media"); return nil }
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.loads.first?.url.absoluteString, "https://rd.example/best.mkv")
    }

    func testFromStartIgnoresSavedPosition() async throws {
        let rig = try Rig(remote: ["_id": "tt0386676", "state": ["video_id": "tt0386676:1:1", "timeOffset": 300_000, "duration": 1_320_000]])
        _ = try twoSources(rig)
        await rig.model.begin(rig.request(fromStart: true))
        XCTAssertEqual(rig.engine.loads[0].start, 0)
    }

    func testNoSourcesShowsAClearError() async throws {
        let rig = try Rig()
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.model.phase, .failed("No hay versiones en Real-Debrid para este título."))
        XCTAssertTrue(rig.engine.loads.isEmpty)
    }

    func testPlayThatDoesNotMoveShowsLoadingAndReloadsAtTheSamePoint() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        await rig.model.handle(rig.playing(300, state: .paused))   // pausado (por ejemplo, al volver a la app)
        XCTAssertFalse(rig.model.awaitingPlayback, "en pausa no hay nada pendiente")
        await rig.model.togglePlay()
        XCTAssertTrue(rig.model.awaitingPlayback, "pediste que sonara y aún no avanza: la pantalla enseña la carga")
        await rig.model.handle(rig.playing(300.1))
        XCTAssertTrue(rig.model.awaitingPlayback, "dice que suena pero no avanza")
        await rig.model.handle(rig.playing(301))
        XCTAssertFalse(rig.model.awaitingPlayback, "ya avanza: se quita la carga")
        // Otra vez, y ahora no avanza nunca: a los 3 s se pide el video otra vez en el mismo punto.
        await rig.model.handle(rig.playing(301, state: .paused))
        await rig.model.togglePlay()
        let loadsBefore = rig.engine.loads.count
        rig.clock.advance(2)
        await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loadsBefore)
        rig.clock.advance(1)
        await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loadsBefore + 1)
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 301, accuracy: 1)
        XCTAssertFalse(rig.model.awaitingPlayback)
    }

    func testPauseDuringBufferingKeepsDiagnosticsAndCancelsRecovery() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        let loads = rig.engine.loads.count
        await rig.model.handle(rig.playing(300, state: .buffering))
        XCTAssertNotNil(rig.model.slow.diagnosticStart)
        await rig.model.pause()
        await rig.model.handle(rig.playing(300, state: .paused))
        XCTAssertNil(rig.model.slow.diagnosticStart)
        XCTAssertTrue(rig.model.slow.waits.isEmpty)
        await rig.model.play()
        rig.clock.advance(2)
        await rig.model.pause()
        rig.clock.advance(5)
        await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads)
    }

    func testPauseWorksWhileLoading() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        await rig.model.handle(rig.playing(300, state: .buffering))
        XCTAssertTrue(rig.model.wantsToPlay)
        await rig.model.togglePlay()
        XCTAssertEqual(rig.engine.calls.last, "pause", "en búfer el botón pausa (antes pedía play y no hacía caso)")
    }

    func testBackFromBackgroundReloadsWhenTheEngineCannotRearm() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        rig.model.appDidEnterBackgroundFully()
        rig.engine.restores = false
        let before = rig.engine.loads.count
        await rig.model.appDidBecomeActive()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, before + 1, "se pide el mismo video otra vez")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 300, accuracy: 1)
        XCTAssertTrue(rig.model.reconnecting, "y la pantalla enseña la carga")
    }

    /// Y sin tachar la versión ni pasar sola a otra: salir y volver no dice nada de la versión (Fer, 5 dic 2026, compilación
    /// 3201: la 4K pasó sola a una 1080p latina). Se dice que se cortó y tú decides.
    func testAReloadThatNeverStartsStopsWithAnErrorInsteadOfLoadingForeverOrSwitchingVersion() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        rig.model.appDidEnterBackgroundFully()
        rig.engine.restores = false
        await rig.model.appDidBecomeActive()   // se pide otra vez… y el motor nunca arranca
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 300, accuracy: 1, "en el punto donde ibas, no desde 0:00")
        let before = rig.engine.loads.count
        rig.clock.advance(PlaybackRules.startupTimeout + 1)
        await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, before, "pasado el plazo no pasa sola a otra versión")
        XCTAssertEqual(rig.model.failure, .sourceDied, "se dice que se cortó (antes: cargando para siempre)")
        XCTAssertTrue(rig.model.failedSources.isEmpty, "y la versión no queda tachada")
    }

    func testBackFromBackgroundReloadsIfItDoesNotMoveIn8Seconds() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        rig.model.appDidEnterBackgroundFully()
        await rig.model.appDidBecomeActive()   // el motor dice que rearmó
        let before = rig.engine.loads.count
        await rig.model.handle(rig.playing(300))   // pero no avanza
        rig.clock.advance(PlayerModel.foregroundStallSeconds + 1)
        await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, before + 1)
    }

    func testStartupTimeoutTriesTheNextSourceAtTheSamePoint() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        rig.clock.advance(PlaybackRules.startupTimeout + 1)
        await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.map(\.url.absoluteString), ["https://rd.example/best.mkv", "https://rd.example/second.mkv"])
        XCTAssertEqual(rig.model.notice, .triedAnotherSource(attempt: 2, of: 2), "el intento que empieza, de cuántos habrá")
        XCTAssertTrue(rig.engine.calls.contains("stop"))
    }

    func testAFailureBeforeOrAfterPlayingTriesAnotherSourceAtTheSamePoint() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, state: .failed("403")))
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, 2)
        await rig.model.handle(rig.playing(0))
        XCTAssertEqual(rig.model.phase, .playing)
        // Se corta a mitad: como en Orbital, se cambia de fuente y se sigue donde ibas.
        rig.clock.advance(5)
        await rig.model.handle(rig.playing(100))
        await rig.model.handle(rig.playing(100, state: .failed("se cortó")))
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.model.phase, .failed("Ninguna versión funcionó."), "ya no quedan más fuentes")
        XCTAssertEqual(rig.engine.loads.count, 2)
    }

    func testARepeatedFailureNotificationDoesNotBurnTheNextSource() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": .array((1...4).map { rig.stream("s\($0)", size: "💾 \($0) GB") })]
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, state: .failed("a")))
        await rig.model.waitForTransition()
        await rig.model.handle(rig.playing(0, state: .failed("a")))      // el motor avisa dos veces del mismo fallo
        XCTAssertEqual(rig.engine.loads.count, 2, "el segundo aviso es del video que ya se descartó")
    }

    func testSnapshotsFromThePreviousVideoAreIgnoredWhileTheNextOneLoads() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
        rig.clock.advance(PlaybackRules.upNextCountdown + 1)
        await rig.model.handle(rig.playing(1304)); await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.model.request?.videoID, "tt0386676:1:2")
        XCTAssertFalse(rig.model.snapshot.state == .playing && rig.model.phase == .playing, "el nuevo episodio todavía no empezó: lo del anterior no cuenta")
        await rig.model.handle(rig.playing(1320, state: .ended))   // el motor aún entrega el final del episodio viejo… ya con el nuevo cargando
        XCTAssertEqual(rig.engine.loads.count, 2)
    }

    func testTheNextEpisodeShowsItsOwnName() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
        rig.clock.advance(PlaybackRules.upNextCountdown + 1)
        await rig.model.handle(rig.playing(1304)); await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.model.request?.videoID, "tt0386676:1:2")
        XCTAssertTrue(rig.model.request?.episodeLabel.contains("E2") == true, "no el «T1 · E1» del anterior: \(rig.model.request?.episodeLabel ?? "")")
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/e2.mkv")
    }

    func testGivesUpAfterFourRetries() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": .array((1...8).map { rig.stream("s\($0)", size: "💾 \($0) GB") })]
        for n in 1...8 { rig.engine.failing.insert("https://rd.example/s\(n).mkv") }
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.model.phase, .failed("Ninguna versión funcionó."))
        XCTAssertEqual(rig.engine.loads.count, PlaybackRules.maxSourceRetries + 1)
    }

    /// Cada `PlaybackRules.saveEvery` (15 s desde el 23 nov 2026: si la app se cierra de golpe pierdes a lo más eso), al pausar y al cerrar.
    func testProgressIsSavedRegularlyOnPauseAndOnClose() async throws {
        let rig = try twoSources()
        let every = Int(PlaybackRules.saveEvery)   // desde el minuto 1:40: un guardado al principio con casi nada visto no cuenta (`minPositionToSave`)
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(100))
        for second in 1..<every { rig.clock.advance(1); await rig.model.handle(rig.playing(100 + Double(second))); await rig.model.tick() }
        XCTAssertTrue(rig.saved().isEmpty, "antes de \(every) s no se guarda")
        rig.clock.advance(1); await rig.model.handle(rig.playing(100 + Double(every))); await rig.model.tick()
        XCTAssertEqual(rig.saved().count, 1)
        XCTAssertEqual(rig.saved()[0].position, 100 + Double(every))
        // Pausar guarda
        rig.clock.advance(2); await rig.model.handle(rig.playing(102 + Double(every), state: .paused))
        XCTAssertEqual(rig.saved().count, 2)
        // Cerrar guarda dónde te quedaste y lo visto
        await rig.model.close()
        XCTAssertEqual(rig.saved().count, 3)
        XCTAssertEqual(rig.model.phase, .closed)
        XCTAssertEqual(rig.saved().last?.videoID, "tt0386676:1:1")
        let watchedAtFirstSave = try XCTUnwrap(rig.saved().first?.watched)
        XCTAssertTrue(abs(watchedAtFirstSave - Double(every)) <= 2, "se sumaron los segundos que de verdad viste: \(watchedAtFirstSave)")
    }

    func testPausedTimeDoesNotCountAsWatched() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(3); await rig.model.handle(rig.playing(13, state: .paused))   // guarda: ya vio 3 s
        rig.clock.advance(600); await rig.model.handle(rig.playing(13, state: .paused)) // 10 minutos en pausa
        rig.clock.advance(30); await rig.model.handle(rig.playing(13))
        rig.clock.advance(5); await rig.model.handle(rig.playing(18))
        await rig.model.close()
        XCTAssertLessThan(rig.saved().map(\.watched).reduce(0, +), 20)
    }

    /// V2 (Fernando, 13 nov 2026): un canal de Inicio a medias se guarda para retomarlo, marcado como del canal (tu orden queda
    /// apartado); terminado, queda visto sin pasar al siguiente. `ChannelProgressTests` cubre las reglas de la biblioteca.
    func testChannelPlaybackHalfwayCanBeResumedButFinishedDoesNotMoveTheSeries() async throws {
        let rig = try twoSources()
        var request = rig.request()
        request.offTheRecord = true
        await rig.model.begin(request)
        await rig.model.handle(rig.playing(10))
        for step in 1...12 { rig.clock.advance(5); await rig.model.handle(rig.playing(10 + Double(step) * 5)) }   // un minuto viéndolo
        await rig.model.tick()
        rig.clock.advance(2); await rig.model.handle(rig.playing(72, state: .paused))
        await rig.model.close()
        XCTAssertFalse(rig.saved().isEmpty); XCTAssertTrue(rig.saved().allSatisfy(\.channel))
        let halfway = try XCTUnwrap(rig.library.entry("tt0386676"))
        XCTAssertEqual(halfway.videoID, "tt0386676:1:1"); XCTAssertNotNil(halfway.detour, "a medias: sale en «Seguir viendo»")
        XCTAssertTrue(halfway.inContinue)
        XCTAssertEqual(TitleModel.continueVideoID(kind: "series", metaID: "tt0386676", entry: halfway, seasons: []), "tt0386676:1:1",
                       "la ficha ofrece continuar el episodio que dejaste")

        let again = try twoSources()
        await again.model.begin(request)
        await again.model.handle(again.playing(10))
        again.clock.advance(1300); await again.model.handle(again.playing(1310))
        await again.model.close()
        let done = try XCTUnwrap(again.library.entry("tt0386676"))
        XCTAssertTrue(done.seen.contains("tt0386676:1:1"))
        XCTAssertFalse(done.nextUp, "no deja «Sigue: T1 E2»"); XCTAssertFalse(done.inContinue)
    }

    func testOpeningAndClosingWithoutWatchingDoesNotTouchTheLibrary() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(3))
        await rig.model.close()
        XCTAssertTrue(rig.saved().isEmpty)
    }

    func testBackgroundSavesImmediately() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(30); await rig.model.handle(rig.playing(40))
        await rig.model.appDidEnterBackground()
        XCTAssertEqual(rig.saved().count, 1)
    }

    /// 4 nov: al volver del PiP la pantalla se puso gris y el motor dijo «segundo 0»; se guardó 0 y la película salió de
    /// «Seguir viendo». Ahora se guarda donde ibas; si tú lo llevas al principio, eso sí se guarda.
    func testAnEngineThatFallsToZeroDoesNotEraseWhereYouWere() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(900))
        rig.clock.advance(30); await rig.model.handle(rig.playing(930))
        rig.clock.advance(5); await rig.model.handle(rig.playing(0, state: .buffering))
        await rig.model.appDidEnterBackground()
        let offset = try XCTUnwrap(rig.saved().last?.position)
        XCTAssertEqual(offset, 930, accuracy: 1, "donde ibas, no el 0 del motor")
        await rig.model.seek(to: 0)
        XCTAssertEqual(PlayerModel.positionToSave(0, lastGood: rig.model.lastGoodPosition), 0, "lo llevaste tú al principio")
    }

    // MARK: pistas
    let eng = MediaTrack(id: 1, kind: .audio, language: "eng", codec: "EAC3", channels: "5.1", isDefault: true)
    let spa = MediaTrack(id: 2, kind: .audio, language: "spa", codec: "AC3", channels: "5.1")
    let subEn = MediaTrack(id: 10, kind: .subtitle, language: "eng")
    let subEs = MediaTrack(id: 11, kind: .subtitle, language: "spa")

    func testChoosesYourAudioAndSubtitlesAndRemembersWhatYouChange() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "en" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [eng, spa], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertTrue(rig.engine.calls.contains("audio 2"))
        // 26 nov 2026: suena en español (tu idioma), así que sin los subtítulos en inglés de Ajustes.
        XCTAssertFalse(rig.engine.calls.contains("sub 10"), "con el audio en tu idioma, sin subtítulos completos")
        await rig.model.selectAudio(1)   // cambias al inglés viendo esta serie
        let remembered = rig.titlePrefs.languages(for: "tt0386676", settings: rig.settings.value)
        XCTAssertEqual(remembered.prefs.audio, "en")
        await rig.model.selectSubtitle(nil)
        XCTAssertEqual(rig.titlePrefs.languages(for: "tt0386676", settings: rig.settings.value).subtitles, "")
    }

    /// La regla de la TV: «Continuar» vuelve con la misma fuente y la misma pista de subtítulos con que lo dejaste.
    func testContinueUsesTheSourceAndSubtitlesYouLeftItWith() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "en"; $0.subtitles = "en" }
        await rig.model.begin(rig.request())
        let second = try XCTUnwrap(rig.model.sourceChoices.first { $0.playbackURL?.absoluteString.contains("second") == true })
        let latino = MediaTrack(id: 12, kind: .subtitle, language: "spa", title: "Latinoamérica")
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", source: second.key,
                                                                          subtitle: .init(language: "spa", title: "Latinoamérica")))
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/second.mkv", "la fuente con la que lo dejaste")
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs, latino], selectedAudio: 1))
        XCTAssertTrue(rig.engine.calls.contains("sub 12"), "la misma pista (Latinoamérica, no la otra en español)")
        XCTAssertFalse(rig.engine.calls.contains("sub 10"), "no la de Ajustes")
        await rig.model.begin(rig.request(fromStart: true))
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/best.mkv", "«Desde el principio» elige como siempre")
    }

    func testClosingRemembersTheSourceAndTracksYouHad() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(120, audio: [eng, spa], subs: [subEn, subEs], selectedAudio: 2, selectedSubtitle: 11))
        await rig.model.close()
        let choice = try XCTUnwrap(rig.titlePrefs.resumeChoice(metaID: "tt0386676", videoID: "tt0386676:1:1"))
        XCTAssertEqual(choice.source, rig.model.sourceChoices.first?.key ?? choice.source)
        XCTAssertEqual(choice.audio?.language, "spa")
        XCTAssertEqual(choice.subtitle?.language, "spa")
        XCTAssertNil(rig.titlePrefs.resumeChoice(metaID: "tt0386676", videoID: "tt0386676:1:2"), "es de ese episodio, no del siguiente")
    }

    /// IntroDB: sin capítulos en el archivo, «Saltar resumen» y «Saltar intro» salen de las marcas de la comunidad, y los
    /// créditos marcados adelantan «Siguiente episodio».
    func testCommunityMarksSkipTheRecapAndIntro() async throws {
        let rig = try twoSources()
        let model = PlayerModel(engine: rig.engine, finder: rig.finder, watch: rig.watch, titlePrefs: rig.titlePrefs, settings: rig.settings, clock: { rig.clock.now },
                                skipSegments: { _ in SkipSegments(intro: 60...120, recap: 0...45, credits: 1200...1320) })
        await model.begin(rig.request())
        await model.handle(rig.playing(10))
        try await Task.sleep(nanoseconds: 50_000_000)   // las marcas llegan aparte
        await model.handle(rig.playing(11))
        XCTAssertEqual(model.skipKind, .recap)
        XCTAssertEqual(model.skipIntroTo, 45)
        await model.handle(rig.playing(70))
        XCTAssertEqual(model.skipKind, .intro)
        XCTAssertEqual(model.skipIntroTo, 120)
        await model.handle(rig.playing(300))
        XCTAssertNil(model.skipIntroTo)
    }

    /// IntroDB que no responde a la primera: se reintenta, y el botón sale en cuanto llegan las marcas (sin otro aviso del motor).
    /// El reintento lo suelta la prueba (`RetryGate`), no un reloj: antes, con 0,01 s, el reintento a veces llegaba antes de la
    /// primera comprobación y la prueba fallaba al azar (revisión del 11 nov 2026).
    func testCommunityMarksAreRetriedAndShowTheButtonAsSoonAsTheyArrive() async throws {
        let rig = try twoSources()
        final class Calls: @unchecked Sendable { var n = 0 }
        let calls = Calls()
        let gate = RetryGate()
        let model = PlayerModel(engine: rig.engine, finder: rig.finder, watch: rig.watch, titlePrefs: rig.titlePrefs, settings: rig.settings, clock: { rig.clock.now },
                                skipSegments: { _ in calls.n += 1; return calls.n == 1 ? nil : SkipSegments(intro: 0...31) })
        model.segmentRetryDelays = [2]
        model.segmentRetryWait = { _ in await gate.wait() }
        await model.begin(rig.request())
        await model.handle(rig.playing(5))
        await model.handle(rig.playing(5.6))
        await gate.waitUntilSomeoneWaits()   // la primera petición falló y el reintento está detenido en el disparador
        XCTAssertEqual(calls.n, 1)
        XCTAssertNil(model.skipIntroTo, "sin marcas todavía, no hay botón")
        await gate.open()
        for _ in 0..<10_000 where model.skipIntroTo == nil { await Task.yield() }
        XCTAssertEqual(calls.n, 2, "la primera falla y se pide otra vez")
        XCTAssertEqual(model.skipIntroTo, 31, "sin esperar el siguiente aviso del motor")
    }

    /// SA-1 (Fer, 11 dic 2026, igual que la TV): de fábrica los subtítulos son ingleses; con audio en inglés salen, y al cambiar el
    /// audio a español se quitan (solo carteles), y de vuelta a inglés regresan.
    func testSubtitlesFollowTheAudio() async throws {
        XCTAssertEqual(AppSettings().subtitles, "en", "de fábrica, subtítulos en inglés")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "en"; $0.subtitles = "en" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [eng, spa], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertTrue(rig.engine.calls.contains("sub 10"), "audio en inglés: subtítulos en inglés")
        await rig.model.selectAudio(2)
        XCTAssertEqual(rig.engine.calls.last, "sub none", "a español: sin subtítulos completos")
        await rig.model.selectAudio(1)
        XCTAssertEqual(rig.engine.calls.last, "sub 10", "de vuelta a inglés: los ingleses")
    }

    func testAsksYourAddonsForSubtitlesWhenTheVideoHasNone() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        rig.http.json["https://a.example/subtitles/series/tt0386676%3A1%3A1.json"] = ["subtitles": [["url": "https://s.example/es.srt", "lang": "spa"]]]
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn], selectedAudio: 1))
        XCTAssertEqual(rig.engine.subs.map(\.absoluteString), ["https://s.example/es.srt"])
        await rig.model.handle(rig.playing(1, audio: [eng], subs: [subEn, MediaTrack(id: 12, kind: .subtitle, language: "spa")], selectedAudio: 1))
        XCTAssertTrue(rig.engine.calls.contains("sub 12"), "el subtítulo nuevo se activa")
    }

    /// «Este va bien» en una serie: en el siguiente episodio se pone el de la misma copia (grupo), aunque el video traiga uno.
    /// Lo que mandó la TV (o el otro aparato) para este mismo episodio gana a lo que este iPhone recordaba del título:
    /// misma versión, mismo audio, mismos subtítulos (Fernando, 25 nov 2026).
    func testHandoffTracksBeatWhatThisDeviceRemembered() async throws {
        let rig = try twoSources()
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        let subs: JSON = ["subtitles": [["url": "https://s.example/b.srt", "lang": "spa", "release": "Show.WEB-DL-NTb", "downloads": 5]]]
        rig.http.json["https://a.example/subtitles/series/tt0386676%3A1%3A1.json"] = subs
        rig.http.json["https://a.example/subtitles/series/tt0386676%3A1%3A2.json"] = subs
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A2.json"] = rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"]
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs], selectedAudio: 1))
        await rig.model.ensureSubtitleSearch()
        let web = try XCTUnwrap(rig.model.subtitleVersions(language: "es").first { $0.id == "https://s.example/b.srt" })
        await rig.model.selectVersion(web, trying: true)
        await rig.model.handle(rig.playing(1, audio: [eng], subs: [subEn, subEs, MediaTrack(id: 20, kind: .subtitle, language: "spa")], selectedAudio: 1, selectedSubtitle: 20))
        rig.model.confirmSubtitle()   // en este iPhone elegiste esa copia de internet para la serie
        let before = rig.engine.subs.count
        await rig.model.begin(rig.request(video: "tt0386676:1:2"))
        // Mientras carga llega lo que mandó la TV para el episodio 2: la pista del video «Latinoamérica».
        let latino = MediaTrack(id: 12, kind: .subtitle, language: "spa", title: "Latinoamérica")
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:2", subtitle: .init(language: "spa", title: "Latinoamérica")), share: false)
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs, latino], selectedAudio: 1))
        XCTAssertTrue(rig.engine.calls.contains("sub 12"), "los subtítulos que mandó la TV")
        XCTAssertEqual(rig.engine.subs.count, before, "no la copia de internet que este iPhone recordaba")
    }

    /// Fernando, 25 nov 2026: la versión que estabas viendo «no abría» justo después de un cambio de versión (el cierre de la
    /// anterior cancelaba la carga nueva). Una carga cancelada se intenta otra vez con la misma, no se descarta.
    func testACancelledLoadRetriesTheSameVersion() async throws {
        let rig = try twoSources()
        rig.engine.cancelOnce = ["https://rd.example/best.mkv"]
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.loads.map(\.url.absoluteString), ["https://rd.example/best.mkv", "https://rd.example/best.mkv"], "la misma, dos veces")
        XCTAssertTrue(rig.model.failedSources.isEmpty, "no se da por mala")
    }

    func testThisOneWorksPicksTheSameReleaseNextEpisode() async throws {
        let rig = try twoSources()
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        let subs: JSON = ["subtitles": [["url": "https://s.example/a.srt", "lang": "spa", "release": "Show.HDTV-LOL", "downloads": 900],
                                        ["url": "https://s.example/b.srt", "lang": "spa", "release": "Show.WEB-DL-NTb", "downloads": 5],
                                        ["url": "https://s.example/sdh.srt", "lang": "spa", "release": "Show.WEB-DL-NTb", "hearing_impaired": true]]]
        rig.http.json["https://a.example/subtitles/series/tt0386676%3A1%3A1.json"] = subs
        rig.http.json["https://a.example/subtitles/series/tt0386676%3A1%3A2.json"] = subs
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs], selectedAudio: 1))
        await rig.model.ensureSubtitleSearch()
        let versions = rig.model.subtitleVersions(language: "es")
        XCTAssertEqual(versions.count, 3, "la del video y dos de internet (sin la de sordos)")
        await rig.model.selectVersion(versions[2], trying: true)   // Show.WEB-DL-NTb
        XCTAssertEqual(rig.model.tryingSubtitles, "es")
        await rig.model.handle(rig.playing(1, audio: [eng], subs: [subEn, subEs, MediaTrack(id: 20, kind: .subtitle, language: "spa")], selectedAudio: 1, selectedSubtitle: 20))
        XCTAssertEqual(rig.model.selectedVersionID, "https://s.example/b.srt")
        rig.model.confirmSubtitle()
        XCTAssertNil(rig.model.tryingSubtitles)
        XCTAssertEqual(SubtitlePicks(rig.kv).pick(metaID: "tt0386676")?.group, "ntb")
        await rig.model.begin(rig.request(video: "tt0386676:1:2"))
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertEqual(rig.engine.subs.last?.absoluteString, "https://s.example/b.srt", "la misma copia, no la del video")
    }

    /// El ajuste de tiempo se recuerda por versión: cambias a otra (se pregunta «¿Va a tiempo?») y al volver se pone solo.
    func testSubtitleOffsetIsRememberedPerVersionAndTriedOnesAreMarked() async throws {
        let rig = try twoSources()
        rig.model.subtitleOffsets = SubtitleOffsets(rig.kv)
        rig.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        let subEs2 = MediaTrack(id: 12, kind: .subtitle, language: "spa", title: "Castellano")
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs, subEs2], selectedAudio: 1, selectedSubtitle: 11))
        rig.model.nudgeSubtitles(by: 1.5)
        XCTAssertEqual(SubtitleOffsets(rig.kv).offset(metaID: "tt0386676", versionID: rig.model.offsetKey("track-11")), 1.5)
        XCTAssertTrue(rig.model.offsetKey("track-11").hasSuffix("|track-11"), "por subtítulo y por archivo (la misma pista es otra en otro archivo)")
        let other = try XCTUnwrap(rig.model.subtitleVersions(language: "es").first { $0.id == "track-12" })
        await rig.model.selectVersion(other)
        XCTAssertEqual(rig.model.subtitleDelay, 0, "otra versión, sin ajuste")
        XCTAssertTrue(rig.model.askInSync)
        XCTAssertEqual(rig.model.triedVersionIDs, ["track-11"])
        await rig.model.handle(rig.playing(1, audio: [eng], subs: [subEn, subEs, subEs2], selectedAudio: 1, selectedSubtitle: 12))
        await rig.model.tryAnotherVersion()   // la única sin probar ya es la 11: vuelve, con su ajuste
        XCTAssertTrue(rig.engine.calls.contains("sub 11"))
        XCTAssertEqual(rig.model.subtitleDelay, 1.5)
        XCTAssertEqual(rig.model.restoredDelay, 1.5)
        rig.model.confirmInSync()
        XCTAssertFalse(rig.model.askInSync)
        // Otro día: arranca con esa versión y el ajuste se pone solo.
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.model.subtitleDelay, 0)
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs, subEs2], selectedAudio: 1, selectedSubtitle: 11))
        XCTAssertEqual(rig.model.subtitleDelay, 1.5)
    }

    /// Regresar 10 s con los subtítulos apagados los enseña un momento (sin recordarlos como elegidos).
    func testSkipBackShowsSubtitlesBriefly() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "en"; $0.subtitles = "" ; $0.uiLanguage = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(100, audio: [eng], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertFalse(rig.engine.calls.contains("sub 11"))
        await rig.model.skip(-10)
        XCTAssertTrue(rig.engine.calls.contains("sub 11"), "se ven al regresar")
        rig.settings.update { $0.subtitlesOnSkipBack = false }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(100, audio: [eng], subs: [subEn, subEs], selectedAudio: 1))
        let before = rig.engine.calls.filter { $0 == "sub 11" }.count
        await rig.model.skip(-10)
        XCTAssertEqual(rig.engine.calls.filter { $0 == "sub 11" }.count, before, "apagado en Ajustes")
    }

    func testDoesNotFetchSubtitlesWhenAudioAlreadyInYourLanguage() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [spa], subs: [], selectedAudio: 2))
        XCTAssertTrue(rig.engine.subs.isEmpty)
    }

    /// 13 dic 2026 (Fer: «por qué me pones español con subtítulos en español como default»): el motor enciende solo, al
    /// abrir, los subtítulos que se le piden. Con el audio en tu idioma ya no se le piden y, si los trae puestos, se apagan.
    func testSpanishAudioDoesNotStartWithSpanishSubtitles() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.latinSpanish = true; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.preparedSubtitles, [], "no se le piden al motor")
        await rig.model.handle(rig.playing(0, audio: [eng, spa], subs: [subEn, subEs], selectedAudio: 2, selectedSubtitle: 11))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub none", "los que puso el motor se apagan")

        let english = try twoSources()
        english.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        await english.model.begin(english.request())
        XCTAssertEqual(english.engine.preparedSubtitles, ["es"], "audio en inglés: los de Ajustes, desde el primer cuadro")
    }

    /// Revisión del 13 dic 2026: lo que puso el motor se guardaba cada 15 s como «español con español» y «Continuar» lo traía
    /// como tuyo. Sin la marca de «lo pusiste tú», no vuelve.
    func testContinueDoesNotBringBackSubtitlesTheEngineChose() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "spa", title: nil),
                                                                          subtitle: .init(language: "spa", title: nil)), share: false)
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.preparedSubtitles, [], "ni se le piden al motor")
        await rig.model.handle(rig.playing(0, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertFalse(rig.engine.calls.contains("sub 11"), "los puso el motor: no vuelven")
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub none", "se le dice al motor que nada")
    }

    /// La versión que elegiste viendo en inglés no se pone sola en otro episodio en latino (revisión del 13 dic 2026).
    func testPickedVersionFromAnotherAudioDoesNotComeBackInYourLanguage() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.model.subtitlePicks?.remember(metaID: "tt0386676", SubtitlePick(language: "es", audio: "eng"))
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(0, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertFalse(rig.engine.calls.contains("sub 11"), "suena latino: sin los que elegiste para el inglés")

        // Con el mismo audio, tu versión sí: una que la regla no pondría (inglés con inglés; la regla diría español).
        let english = try twoSources()
        english.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        english.model.subtitlePicks = SubtitlePicks(english.kv)
        english.model.subtitlePicks?.remember(metaID: "tt0386676", SubtitlePick(language: "en", audio: "eng"))
        await english.model.begin(english.request(fromStart: true))
        await english.model.handle(english.playing(0, audio: [eng], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertTrue(english.engine.calls.contains("sub 10"), "con el mismo audio, tu versión sí")
        XCTAssertFalse(english.engine.calls.contains("sub 11"), "no la de la regla")
    }

    /// Pusiste a mano subtítulos en español con el audio en español en el primer minuto: siguen al cambiar de versión y en el
    /// siguiente episodio (revisión del 13 dic 2026: se perdían).
    func testYourSubtitlesWithYourAudioFollowToAnotherVersionAndTheNextEpisode() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        await rig.model.selectSubtitle(11)
        await rig.model.handle(rig.playing(12, audio: [spa], subs: [subEn, subEs], selectedAudio: 2, selectedSubtitle: 11))
        let second = try XCTUnwrap(rig.model.sourceChoices.first { $0.playbackURL?.absoluteString.contains("second") == true })
        await rig.model.switchSource(to: second.index)
        let before = rig.engine.calls.count
        await rig.model.handle(rig.playing(12, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertEqual(rig.engine.calls.dropFirst(before).last { $0.hasPrefix("sub ") }, "sub 11", "en la otra versión, los tuyos")

        let next = try nextEpisodeRig()
        next.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await next.model.begin(next.request())
        await next.model.handle(next.playing(10, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        await next.model.selectSubtitle(11)
        await next.model.handle(next.playing(20, audio: [spa], subs: [subEn, subEs], selectedAudio: 2, selectedSubtitle: 11))
        await next.model.playEpisode("tt0386676:1:2"); await next.model.waitForTransition()
        XCTAssertEqual(next.engine.preparedSubtitles, ["spa"], "el siguiente episodio los pide desde el primer cuadro")
        let mark = next.engine.calls.count
        await next.model.handle(next.playing(0, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertEqual(next.engine.calls.dropFirst(mark).last { $0.hasPrefix("sub ") }, "sub 11", "y se ponen")
    }

    /// Segunda revisión (14 dic 2026): el «apagados» que decidió la regla con audio latino no viaja como tuyo. Si el siguiente
    /// episodio solo trae inglés, decide la regla (subtítulos en español).
    func testRuleOffDoesNotTravelToAnotherAudio() async throws {
        let rig = try nextEpisodeRig()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub none", "latino: la regla los apaga")
        await rig.model.playEpisode("tt0386676:1:2"); await rig.model.waitForTransition()
        let mark = rig.engine.calls.count
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertEqual(rig.engine.calls.dropFirst(mark).last { $0.hasPrefix("sub ") }, "sub 11", "solo inglés: subtítulos en español")
    }

    /// «Solo este episodio» en español sobre un «Continuar» de inglés con español: suena español, sin subtítulos completos.
    func testOnlyThisEpisodeInSpanishDecidesWithThatAudio() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "eng", title: nil),
                                                                          subtitle: .init(language: "spa", title: nil, chosen: true)), share: false)
        var request = rig.request(); request.audioLanguage = "es"
        await rig.model.begin(request)
        await rig.model.handle(rig.playing(0, audio: [eng, spa], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertTrue(rig.engine.calls.contains("audio 2"), "suena el español que elegiste")
        XCTAssertFalse(rig.engine.calls.contains("sub 11"), "sin subtítulos en español sobre audio en español")
    }

    /// Volver de segundo plano (o reconectar) en el primer minuto: los subtítulos que pusiste siguen.
    func testYourSubtitlesSurviveAReloadInTheFirstMinute() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        await rig.model.selectSubtitle(11)
        await rig.model.handle(rig.playing(12, audio: [spa], subs: [subEn, subEs], selectedAudio: 2, selectedSubtitle: 11))
        await rig.model.reloadCurrentSource(at: 12, resume: true)
        let mark = rig.engine.calls.count
        await rig.model.handle(rig.playing(12, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertEqual(rig.engine.calls.dropFirst(mark).last { $0.hasPrefix("sub ") }, "sub 11", "los tuyos, otra vez")
    }

    /// Tocas unos subtítulos mientras se buscan en internet los de la versión que elegiste: no se apagan al terminar.
    func testSubtitlesYouTouchWhileDecidingStay() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.model.subtitlePicks?.remember(metaID: "tt0386676", SubtitlePick(language: "fr", group: "NTb", audio: "eng"))
        let search = "https://a.example/subtitles/series/tt0386676%3A1%3A1.json"
        // La versión elegida sí existe en internet: aun así, ganan los que tocaste mientras se buscaba.
        rig.http.json[search] = ["subtitles": [["url": "https://s.example/fr.srt", "lang": "fre", "release": "Show.WEB-DL-NTb", "downloads": 5]]]
        rig.http.delays[search] = 400
        await rig.model.begin(rig.request(fromStart: true))
        let deciding = Task { await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs], selectedAudio: 1)) }
        try await Task.sleep(nanoseconds: 150_000_000)
        await rig.model.selectSubtitle(10)
        await deciding.value
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 10", "se quedan los que tocaste")
        XCTAssertFalse(rig.engine.calls.contains { $0.hasPrefix("addsub") }, "la versión de internet no se pone encima")
    }

    /// Tercera revisión (14 dic 2026): con audio en otro idioma (japonés) salían sin subtítulos: la regla creía que sonaba español.
    func testForeignAudioGetsSubtitlesInYourLanguage() async throws {
        let jpn = MediaTrack(id: 3, kind: .audio, language: "jpn")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(0, audio: [jpn], subs: [subEn, subEs], selectedAudio: 3))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "anime en japonés: subtítulos en español")

        let picked = try twoSources()
        picked.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        picked.model.subtitlePicks = SubtitlePicks(picked.kv)
        picked.model.subtitlePicks?.remember(metaID: "tt0386676", SubtitlePick(language: "es", audio: "jpn"))
        await picked.model.begin(picked.request(fromStart: true))
        await picked.model.handle(picked.playing(0, audio: [jpn], subs: [subEn, subEs], selectedAudio: 3))
        XCTAssertEqual(picked.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "la versión que elegiste con japonés, con japonés")
    }

    /// Los carteles que puso la regla en un episodio en latino no pasan al siguiente en inglés.
    func testRuleSignsDoNotTravelToTheNextEpisode() async throws {
        let signs = MediaTrack(id: 13, kind: .subtitle, language: "spa", title: "Forzados", isForced: true)
        let rig = try nextEpisodeRig()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [spa], subs: [subEn, subEs, signs], selectedAudio: 2))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 13", "latino: solo los carteles")
        await rig.model.handle(rig.playing(11, audio: [spa], subs: [subEn, subEs, signs], selectedAudio: 2, selectedSubtitle: 13))
        await rig.model.playEpisode("tt0386676:1:2"); await rig.model.waitForTransition()
        let mark = rig.engine.calls.count
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs, signs], selectedAudio: 1))
        XCTAssertEqual(rig.engine.calls.dropFirst(mark).last { $0.hasPrefix("sub ") }, "sub 11", "en inglés: subtítulos completos")
    }

    /// Un canal o la ruleta no guardan el «Continuar» del título, y al cambiar de versión se guarda la nueva, no la que dejas.
    func testRememberingSkipsChannelsAndKeepsTheVersionYouGoTo() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        var channel = rig.request(); channel.offTheRecord = true
        await rig.model.begin(channel)
        await rig.model.handle(rig.playing(10, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        await rig.model.selectSubtitle(11)
        await rig.model.handle(rig.playing(12, audio: [spa], subs: [subEn, subEs], selectedAudio: 2, selectedSubtitle: 11))
        await rig.model.reloadCurrentSource(at: 12, resume: true)
        XCTAssertNil(rig.titlePrefs.lastChoice(metaID: "tt0386676"), "un canal no es tu «Continuar»")

        let titled = try twoSources()
        await titled.model.begin(titled.request())
        await titled.model.handle(titled.playing(10, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        let second = try XCTUnwrap(titled.model.sourceChoices.first { $0.playbackURL?.absoluteString.contains("second") == true })
        await titled.model.switchSource(to: second.index)
        XCTAssertEqual(titled.titlePrefs.lastChoice(metaID: "tt0386676")?.source, second.key, "se guarda la versión a la que te cambias")
    }

    /// Unos subtítulos tuyos que este archivo no trae (ni dicen su idioma): no se dan por «puestos por ti» y decide la regla.
    func testYourSavedSubtitlesThatAreNotHereLetTheRuleDecide() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "eng", title: nil),
                                                                          subtitle: .init(title: "Rara", chosen: true)), share: false)
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "la regla: inglés con subtítulos en español")
    }

    /// Pones subtítulos en español con audio latino, sales en el primer minuto y das «Continuar»: siguen ahí.
    func testYourSubtitlesSurviveLeavingInTheFirstMinute() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        await rig.model.selectSubtitle(11)
        await rig.model.handle(rig.playing(20, audio: [spa], subs: [subEn, subEs], selectedAudio: 2, selectedSubtitle: 11))
        await rig.model.close()
        // «Continuar» (lo que se lee al volver a abrir; que vuelvan con la marca lo prueba testSpanishAudioDoesNotStartWithSpanishSubtitles).
        let saved = try XCTUnwrap(rig.titlePrefs.lastChoice(metaID: "tt0386676")?.subtitle, "se guardan al salir en el primer minuto")
        XCTAssertEqual(saved.language, "spa")
        XCTAssertEqual(saved.chosen, true, "como tuyos")
        XCTAssertTrue(TrackChooser.subtitlesAtLoad(resumed: saved.language, resumedAudio: "spa", chosen: saved.chosen == true, setting: "es",
                                                   onlyForced: false, audio: "es-419", home: "es").contains("spa"), "y se piden al volver")
    }

    /// Cuarta revisión (14 dic 2026): un audio sin idioma («und», «zxx», «mul», «mis») no es un idioma extranjero: con tu
    /// idioma en Ajustes arranca sin subtítulos completos, como siempre.
    func testAudioWithoutLanguageStartsWithoutFullSubtitles() async throws {
        for tag in ["und", "zxx", "mul", "mis"] {
            let rig = try twoSources()
            rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
            await rig.model.begin(rig.request(fromStart: true))
            XCTAssertEqual(rig.engine.preparedSubtitles, [], "\(tag): ni se le piden al motor")
            await rig.model.handle(rig.playing(0, audio: [MediaTrack(id: 4, kind: .audio, language: tag)], subs: [subEn, subEs], selectedAudio: 4))
            XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub none", "\(tag): sin subtítulos completos")
        }
    }

    /// Ronda 5 (14 dic 2026): un idioma de verdad sin código de dos letras («yue», cantonés) es extranjero: con tus Ajustes en
    /// español arranca con los subtítulos completos en español, no solo con los carteles.
    func testCantoneseAudioGetsSubtitlesInYourLanguage() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(0, audio: [MediaTrack(id: 4, kind: .audio, language: "yue")], subs: [subEn, subEs], selectedAudio: 4))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "cantonés: subtítulos en español")
    }

    /// Cambias a mano a una pista sin idioma («und»): suena como tus Ajustes (español), así que no se encienden los completos.
    func testSwitchingToAudioWithoutLanguageDoesNotTurnOnFullSubtitles() async throws {
        let und = MediaTrack(id: 4, kind: .audio, language: "und")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(10, audio: [eng, und], subs: [subEn, subEs], selectedAudio: 1, selectedSubtitle: 11))
        let mark = rig.engine.calls.count
        await rig.model.selectAudio(4)
        XCTAssertEqual(rig.engine.calls.dropFirst(mark).last { $0.hasPrefix("sub ") }, "sub none", "sin idioma = el tuyo: sin completos")
    }

    /// Revisión 6 (14 dic 2026): «Continuar» en cantonés con tus subtítulos en español vuelve al cantonés aunque la pista se
    /// llame distinto, no al doblaje en español.
    func testContinueInCantoneseComesBackInCantonese() async throws {
        let cantonese = MediaTrack(id: 6, kind: .audio, language: "yue", title: "粵語")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "yue", title: "Cantonese"),
                                                                          subtitle: .init(language: "spa", title: nil, chosen: true)), share: false)
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.preparedAudio?.first, "yue", "el motor se prepara con el cantonés, no con «es»")
        await rig.model.handle(rig.playing(0, audio: [spa, cantonese], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertTrue(rig.engine.calls.contains("audio 6"), "vuelve el cantonés: \(rig.engine.calls)")
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "con tus subtítulos en español")
    }

    /// Tocaste el inglés a mano en este título y luego pasas a una pista sin idioma: suena como tus Ajustes, no como inglés.
    func testSwitchingToAudioWithoutLanguageAfterEnglishDoesNotTurnOnFullSubtitles() async throws {
        let und = MediaTrack(id: 4, kind: .audio, language: "und")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(10, audio: [eng, spa, und], subs: [subEn, subEs], selectedAudio: 2))
        await rig.model.selectAudio(1)
        await rig.model.handle(rig.playing(11, audio: [eng, spa, und], subs: [subEn, subEs], selectedAudio: 1, selectedSubtitle: 11))
        let mark = rig.engine.calls.count
        await rig.model.selectAudio(4)
        XCTAssertEqual(rig.engine.calls.dropFirst(mark).last { $0.hasPrefix("sub ") }, "sub none", "sin idioma = el tuyo, no el inglés de antes")
    }

    /// Revisión 7 (14 dic 2026): el siguiente episodio en cantonés o japonés (subtítulos que puso la regla) vuelve a ese audio
    /// y la regla le pone los subtítulos en español; no regresa al doblaje ni se vuelve a abrir el video.
    func testNextEpisodeInCantoneseOrJapaneseKeepsThatAudioWithYourSubtitles() async throws {
        for (tag, title) in [("yue", "粵語"), ("jpn", "日本語")] {
            let foreign = MediaTrack(id: 6, kind: .audio, language: tag, title: title)
            let rig = try twoSources()
            rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
            rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: tag, title: "Original", chosen: true),
                                                                              subtitle: .init(language: "spa", title: nil, chosen: false)), share: false)
            await rig.model.begin(rig.request())
            XCTAssertEqual(rig.engine.preparedAudio?.first, SubtitleLanguage.code(tag), "\(tag): el motor se prepara con ese audio")
            await rig.model.handle(rig.playing(0, audio: [spa, foreign], subs: [subEn, subEs], selectedAudio: 2))
            XCTAssertTrue(rig.engine.calls.contains("audio 6"), "\(tag): vuelve ese audio: \(rig.engine.calls)")
            XCTAssertFalse(rig.engine.calls.contains("audio 2"), "\(tag): no el doblaje")
            XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "\(tag): subtítulos en español")
            XCTAssertEqual(rig.engine.loads.count, 1, "\(tag): sin volver a abrir el video")
        }
    }

    /// El audio con que lo dejaste decide aunque «Continuar» no corra (tu versión de subtítulos elegida con japonés gana):
    /// suena japonés, no el doblaje, y vuelve tu versión.
    func testLastAudioInJapaneseDecidesEvenWithYourPickedVersion() async throws {
        let jpn = MediaTrack(id: 6, kind: .audio, language: "jpn")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.model.subtitlePicks?.remember(metaID: "tt0386676", SubtitlePick(language: "es", audio: "jpn"))
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "jpn", title: nil, chosen: true),
                                                                          subtitle: .init(language: "spa", title: nil, chosen: false)), share: false)
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(0, audio: [spa, jpn], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertTrue(rig.engine.calls.contains("audio 6"), "suena japonés: \(rig.engine.calls)")
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "tu versión con japonés")
        XCTAssertTrue(rig.model.subtitleChosenByYou, "los puso tu versión, no la regla")
        XCTAssertEqual(rig.model.currentChoice()?.audio?.chosen, true, "el japonés que pusiste tú sigue siendo tuyo para el siguiente")
    }

    /// «Continuar» encontró la pista con que lo dejaste (la segunda en inglés; el video abrió en español): la regla no la cambia
    /// por la primera en inglés.
    func testNextEpisodeKeepsTheAudioTrackYouLeft() async throws {
        let surround = MediaTrack(id: 1, kind: .audio, language: "eng", title: "English 5.1", isDefault: true)
        let stereo = MediaTrack(id: 9, kind: .audio, language: "eng", title: "English Stereo")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "eng", title: "English Stereo", chosen: true),
                                                                          subtitle: .init(language: "spa", title: nil, chosen: false)), share: false)
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [spa, surround, stereo], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("audio ") }, "audio 9", "la que dejaste: \(rig.engine.calls)")
        XCTAssertEqual(rig.model.currentChoice()?.audio?.chosen, true, "la que pusiste tú sigue siendo tuya para el siguiente")

        // Con tus subtítulos también («Continuar» los deja como estaban): la marca del audio sigue.
        let both = try twoSources()
        both.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        both.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "eng", title: "English Stereo", chosen: true),
                                                                           subtitle: .init(language: "spa", title: nil, chosen: true)), share: false)
        await both.model.begin(both.request())
        await both.model.handle(both.playing(0, audio: [spa, surround, stereo], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertEqual(both.engine.calls.last { $0.hasPrefix("audio ") }, "audio 9")
        XCTAssertEqual(both.model.currentChoice()?.audio?.chosen, true, "tu audio sigue siendo tuyo")
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "en inglés: subtítulos en español")
    }

    /// Revisión 8: lo dejaste en japonés y este archivo no lo trae (inglés marcado de fábrica y latino): suena tu latino de
    /// Ajustes, con un solo cambio de audio (antes la regla lo cambiaba dos veces y acababa en inglés).
    func testLastAudioThatIsNotInThisFileLetsYourLanguageDecideWithOneSwitch() async throws {
        let english = MediaTrack(id: 1, kind: .audio, language: "eng", isDefault: true)
        let latino = MediaTrack(id: 8, kind: .audio, language: "spa", title: "Latino")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.latinSpanish = true }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "jpn", title: nil),
                                                                          subtitle: .init(language: "spa", title: nil, chosen: false)), share: false)
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [english, latino], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertEqual(rig.engine.calls.filter { $0.hasPrefix("audio ") }, ["audio 8"], "el latino, una sola vez")
        XCTAssertNotEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "latino: sin completos en español")
    }

    /// Una sola función de idiomas para el reproductor y la órbita del panel: el de la última vez si el archivo lo trae (también
    /// desde el segundo 0), el de Ajustes si no, y la versión que pediste en un idioma gana.
    func testHeardLanguagesAreTheSameForThePlayerAndThePanel() async throws {
        let jpn = MediaTrack(id: 6, kind: .audio, language: "jpn")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.latinSpanish = true }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "jpn", title: nil, chosen: true)), share: false)
        await rig.model.begin(rig.request(fromStart: true))
        XCTAssertEqual(rig.model.heardLanguages([spa, jpn])?.prefs.audio, "ja", "desde el segundo 0 también")
        XCTAssertEqual(rig.model.heardLanguages([])?.prefs.audio, "ja", "sin pistas todavía: la de la última vez")
        let without = rig.model.heardLanguages([spa])?.prefs
        XCTAssertEqual(without?.audio, "es", "el archivo no trae japonés: tu idioma")
        XCTAssertEqual(without?.spanish, "es-419")
        let asked = try twoSources()
        asked.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "jpn", title: nil)), share: false)
        var request = asked.request(fromStart: true); request.audioLanguage = "en"
        await asked.model.begin(request)
        XCTAssertEqual(asked.model.heardLanguages([spa, jpn, eng])?.prefs.audio, "en", "la versión que pediste en inglés gana")
    }

    /// Revisión 9: el episodio 1 solo traía inglés y no tocaste nada; el 2 trae latino e inglés: arranca en latino, sin
    /// subtítulos completos (lo que sonó sin que lo pusieras no se arrastra, como los subtítulos). Lo guardado antes de la
    /// marca cuenta como no elegido; el inglés que sí tocaste sí pasa.
    func testAudioYouDidNotChooseDoesNotTravelToTheNextEpisode() async throws {
        let latino = MediaTrack(id: 8, kind: .audio, language: "spa", title: "Latino")
        let rig = try nextEpisodeRig()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.latinSpanish = true }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [eng], subs: [subEn, subEs], selectedAudio: 1))
        await rig.model.handle(rig.playing(11, audio: [eng], subs: [subEn, subEs], selectedAudio: 1, selectedSubtitle: 11))
        await rig.model.playEpisode("tt0386676:1:2"); await rig.model.waitForTransition()
        let mark = rig.engine.calls.count
        await rig.model.handle(rig.playing(0, audio: [eng, latino], subs: [subEn, subEs], selectedAudio: 1))
        let after = Array(rig.engine.calls.dropFirst(mark))
        XCTAssertEqual(after.last { $0.hasPrefix("audio ") }, "audio 8", "en latino: \(after)")
        XCTAssertNotEqual(after.last { $0.hasPrefix("sub ") }, "sub 11", "sin completos en español")

        let old = try twoSources()
        old.settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.latinSpanish = true }
        old.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "eng", title: nil, chosen: false)), share: false)
        await old.model.begin(old.request())
        await old.model.handle(old.playing(0, audio: [eng, latino], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertEqual(old.engine.calls.last { $0.hasPrefix("audio ") }, "audio 8", "guardado como no elegido: no pasa: \(old.engine.calls)")

        // Tocar el audio lo marca al guardar.
        let touched = try twoSources()
        touched.settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.latinSpanish = true }
        await touched.model.begin(touched.request())
        await touched.model.handle(touched.playing(10, audio: [eng, latino], subs: [subEn, subEs], selectedAudio: 8))
        XCTAssertEqual(touched.model.currentChoice()?.audio?.chosen, false, "sin tocarlo: «no lo tocaste», explícito")
        await touched.model.selectAudio(1)
        await touched.model.handle(touched.playing(11, audio: [eng, latino], subs: [subEn, subEs], selectedAudio: 1, selectedSubtitle: 11))
        XCTAssertEqual(touched.model.currentChoice()?.audio?.chosen, true, "el inglés que tocaste queda marcado")

        // La marca sola (sin el audio del título guardado) basta para que pase.
        let yours = try twoSources()
        yours.settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.latinSpanish = true }
        yours.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "eng", title: nil, chosen: true)), share: false)
        await yours.model.begin(yours.request())
        await yours.model.handle(yours.playing(0, audio: [latino, eng], subs: [subEn, subEs], selectedAudio: 8))
        XCTAssertEqual(yours.engine.calls.last { $0.hasPrefix("audio ") }, "audio 1", "el inglés que pusiste tú pasa")
    }

    /// Revisión 10: lo guardado sin marca (antes de la marca, o lo que manda la TV) cuenta como antes: el japonés de otro
    /// episodio sigue en japonés.
    func testAudioWithoutTheMarkStillTravelsLikeBefore() async throws {
        let jpn = MediaTrack(id: 6, kind: .audio, language: "jpn")
        let tv = try XCTUnwrap(ResumeChoice.Track.parse(["off": false, "lang": "jpn", "title": "", "url": ""]))
        XCTAssertNil(tv.chosen, "la TV no manda la marca")
        for saved in [ResumeChoice.Track(language: "jpn", title: nil), tv] {
            let rig = try twoSources()
            rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
            rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: saved), share: false)
            await rig.model.begin(rig.request())
            await rig.model.handle(rig.playing(0, audio: [spa, jpn], subs: [subEn, subEs], selectedAudio: 2))
            XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("audio ") }, "audio 6", "sigue en japonés: \(rig.engine.calls)")
            XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "con subtítulos en español")
        }
    }

    /// B (revisión 10): el audio que no elegiste pasa si es el idioma original de la obra (una serie en inglés que sonó en
    /// inglés sigue en inglés, con subtítulos en español); en una serie japonesa, el episodio que solo traía inglés no se arrastra.
    func testAudioYouDidNotChooseTravelsOnlyInTheOriginalLanguage() async throws {
        let latino = MediaTrack(id: 8, kind: .audio, language: "spa", title: "Latino")
        let jpn = MediaTrack(id: 6, kind: .audio, language: "jpn")
        let english = MediaTrack(id: 1, kind: .audio, language: "eng")   // sin «por defecto»: decide la regla, no la marca del archivo
        for (original, tracks, expected) in [("en", [english, latino], 1), ("ja", [jpn, english], 6)] {
            let rig = try twoSources()
            rig.settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.latinSpanish = true }
            rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "eng", title: nil, chosen: false)), share: false)
            await rig.model.begin(rig.request())
            rig.model.source?.originalLanguage = original
            await rig.model.handle(rig.playing(0, audio: tracks, subs: [subEn, subEs], selectedAudio: 1))
            let audio = rig.engine.calls.last { $0.hasPrefix("audio ") } ?? "audio 1"   // sin cambio: el que ya suena
            XCTAssertEqual(audio, "audio \(expected)", "original \(original): \(rig.engine.calls)")
            XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "original \(original): subtítulos en español")
        }
    }

    /// Revisión 11: el original cuenta solo si el título no tiene audio recordado o lo recordado es ese idioma. Guardado en
    /// latino, un episodio que sonó en inglés sin tocarlo (original inglés) no se arrastra: el siguiente suena en latino.
    func testOriginalDoesNotBeatTheAudioYouRememberedForTheTitle() async throws {
        let latino = MediaTrack(id: 8, kind: .audio, language: "spa", title: "Latino")
        let english = MediaTrack(id: 1, kind: .audio, language: "eng")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.latinSpanish = true }
        rig.titlePrefs.remember(metaID: "tt0386676", audioTrack: "es-419")
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "eng", title: nil, chosen: false)), share: false)
        await rig.model.begin(rig.request())
        rig.model.source?.originalLanguage = "en"
        await rig.model.handle(rig.playing(0, audio: [english, latino], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("audio ") }, "audio 8", "suena en latino: \(rig.engine.calls)")
    }

    /// Desde una descarga o tu OneDrive la fuente no sabe el original: lo guarda «Continuar» del episodio anterior (revisión 11).
    func testOriginalTravelsInContinueForDownloadsAndYourMedia() async throws {
        let latino = MediaTrack(id: 8, kind: .audio, language: "spa", title: "Latino")
        let english = MediaTrack(id: 1, kind: .audio, language: "eng")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.latinSpanish = true }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "eng", title: nil, chosen: false),
                                                                       original: "en"), share: false)
        await rig.model.begin(rig.request())
        rig.model.source?.originalLanguage = nil
        await rig.model.handle(rig.playing(0, audio: [english, latino], subs: [subEn, subEs], selectedAudio: 1))
        XCTAssertNil(rig.engine.calls.last { $0.hasPrefix("audio ") }, "sigue en el inglés original: \(rig.engine.calls)")
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 11", "con subtítulos en español")
        XCTAssertEqual(rig.model.currentChoice()?.original, "en", "y lo vuelve a guardar")
    }

    /// El episodio 1 solo traía castellano (no lo elegiste); el 2 trae latino y castellano: suena tu latino.
    func testSpanishVariantYouDidNotChooseDoesNotTravel() async throws {
        let castellano = MediaTrack(id: 7, kind: .audio, language: "spa", title: "Castellano")
        let latino = MediaTrack(id: 8, kind: .audio, language: "spa", title: "Latino")
        for mark in [false, nil] as [Bool?] {
            let rig = try twoSources()
            rig.settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.latinSpanish = true }
            rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "spa", title: "Castellano", chosen: mark)), share: false)
            await rig.model.begin(rig.request())
            await rig.model.handle(rig.playing(0, audio: [castellano, latino], subs: [subEn, subEs], selectedAudio: 7))
            XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("audio ") }, "audio 8", "marca \(String(describing: mark)): tu latino: \(rig.engine.calls)")
        }
    }

    /// La órbita del panel nombra el audio como las versiones («yue» → «zh»); el reproductor elige con el de la pista. Y el de
    /// la última vez solo cuenta si viene entre las pistas que se elegirían (los comentarios en japonés no cuentan).
    func testPanelNamesTheAudioLikeTheVersionsAndSkipsCommentary() async throws {
        let yue = MediaTrack(id: 6, kind: .audio, language: "yue")
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "yue", title: nil, chosen: true)), share: false)
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [spa, yue], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertEqual(rig.model.heardLanguages([spa, yue])?.prefs.audio, "yue", "el reproductor, con el de la pista")
        XCTAssertEqual(rig.model.heardVersionPreferences()?.audio, "zh", "el panel, como las versiones")

        let commentary = MediaTrack(id: 7, kind: .audio, language: "jpn", title: "Commentary", isCommentary: true)
        let jp = try twoSources()
        jp.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        jp.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:9", audio: .init(language: "jpn", title: nil, chosen: true)), share: false)
        await jp.model.begin(jp.request())
        XCTAssertEqual(jp.model.heardLanguages([spa, commentary])?.prefs.audio, "es", "solo comentarios en japonés: tu idioma")
    }

    /// Una pista sin idioma al abrir suena como tus Ajustes (o la versión que pediste), no como el audio que tocaste en el
    /// título: es el mismo respaldo al abrir, en «Continuar» y al cambiarla a mano.
    func testAudioWithoutLanguageAtLoadSoundsLikeYourSettingsNotTheTitle() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", audioTrack: "eng")
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(0, audio: [MediaTrack(id: 4, kind: .audio, language: "und")], subs: [subEn, subEs], selectedAudio: 4))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub none", "sin idioma = Ajustes (español): sin completos")
    }

    /// Los idiomas de la película salen sin el descriptivo ni los comentarios (si solo hay de esos, cuentan).
    func testRealAudioSkipsCommentaryAndDescriptive() {
        let commentary = MediaTrack(id: 1, kind: .audio, language: "fra", title: "Commentaire", isCommentary: true)
        let described = MediaTrack(id: 2, kind: .audio, language: "deu", title: "Audiodescripción")
        let main = MediaTrack(id: 3, kind: .audio, language: "eng", title: "English")
        XCTAssertEqual(PlayerModel.realAudio([commentary, described, main], source: nil), ["en"])
        XCTAssertEqual(PlayerModel.realAudio([commentary], source: nil), ["fr"])
        // Los que no tienen código de dos letras o no están en la tabla corta, también.
        let yue = MediaTrack(id: 4, kind: .audio, language: "yue"), ara = MediaTrack(id: 5, kind: .audio, language: "ara")
        XCTAssertEqual(PlayerModel.realAudio([yue, ara], source: nil), ["yue", "ar"])
    }

    /// «Continuar» con tu audio en español: vuelve el de la película, no el descriptivo del mismo idioma que viene primero.
    func testContinuePicksTheMainAudioNotTheDescriptiveOne() async throws {
        let described = MediaTrack(id: 5, kind: .audio, language: "spa", title: "Audio descriptivo")
        // Mismo idioma con la descriptiva primero. Con tus subtítulos guardados, «Continuar» decide el audio (sin ellos la regla lo
        // vuelve a escoger). El respaldo «la única de español» no tiene caso propio: cuando no encuentra, la regla escoge la misma.
        for (kind, audio) in [("mismo idioma", [eng, described, spa])] {
            let rig = try twoSources()
            rig.settings.update { $0.audio = "en"; $0.subtitles = "es" }
            rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "spa", title: "Español"),
                                                                              subtitle: .init(language: "eng", title: nil, chosen: true)), share: false)
            await rig.model.begin(rig.request())
            await rig.model.handle(rig.playing(0, audio: audio, subs: [subEn, subEs], selectedAudio: 1))
            XCTAssertTrue(rig.engine.calls.contains("audio 2"), "\(kind): el de la película: \(rig.engine.calls)")
            XCTAssertFalse(rig.engine.calls.contains("audio 5"), "\(kind): no el descriptivo")
        }
    }

    /// «Continuar» del mismo episodio con datos viejos (audio «und», español sin la marca de que lo pusiste tú): no vuelven.
    func testContinueWithAudioWithoutLanguageDoesNotBringBackTheEngineSubtitles() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "und", title: nil),
                                                                          subtitle: .init(language: "spa", title: nil)), share: false)
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.preparedSubtitles, [], "ni se le piden al motor")
        await rig.model.handle(rig.playing(0, audio: [MediaTrack(id: 4, kind: .audio, language: "und")], subs: [subEn, subEs], selectedAudio: 4))
        XCTAssertFalse(rig.engine.calls.contains("sub 11"), "los del motor no vuelven")
    }

    /// Apagas los subtítulos a mano y cambias el audio: se quedan apagados.
    func testSubtitlesYouTurnedOffStayOffWhenTheAudioChanges() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [eng, spa], subs: [subEn, subEs], selectedAudio: 1, selectedSubtitle: 11))
        await rig.model.selectSubtitle(nil)
        await rig.model.handle(rig.playing(11, audio: [eng, spa], subs: [subEn, subEs], selectedAudio: 1))
        let mark = rig.engine.calls.count
        await rig.model.selectAudio(2)
        await rig.model.selectAudio(1)
        XCTAssertFalse(rig.engine.calls.dropFirst(mark).contains { $0.hasPrefix("sub ") && $0 != "sub none" }, "los apagaste tú")
    }

    /// 11 dic 2026: Los Simpson en latino arrancaban con subtítulos en español. «Continuar» traía los que dejaste con el audio
    /// en inglés; ahora suena español: sobran. Si los pusiste con ese mismo audio, se respetan.
    func testContinueDropsSubtitlesSavedForAnotherAudioWhenTheyMatchWhatYouHear() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "eng", title: nil),
                                                                          subtitle: .init(language: "spa", title: nil)), share: false)
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertFalse(rig.engine.loads.isEmpty, "sí arrancó")
        XCTAssertFalse(rig.engine.calls.contains("sub 11"), "suena español: sin los subtítulos en español de cuando sonaba inglés")
        XCTAssertTrue(rig.engine.subs.isEmpty, "ni se buscan en internet")

        let yours = try twoSources()
        yours.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        yours.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "spa", title: nil),
                                                                            subtitle: .init(language: "spa", title: nil, chosen: true)), share: false)
        await yours.model.begin(yours.request())
        await yours.model.handle(yours.playing(0, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertTrue(yours.engine.calls.contains("sub 11"), "los pusiste con el audio en español: se respetan")
    }

    /// Quieres latino y cambias A MANO a la que dice castellano: trae inglés y castellano (comprobado por sus pistas). La
    /// elegiste tú: no se insiste con «cambiar a latino». Y las pistas quedan «comprobadas» para la próxima vez.
    func testOffersTheVersionInYourSpanishWhenThisOneDoesNotHaveIt() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.LATINO\n💾 2 GB", "url": "https://rd.example/latino.mkv"]),
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.ENG.CASTELLANO\n💾 2 GB", "url": "https://rd.example/castellano.mkv"]),
        ]]
        rig.settings.update { $0.audio = "es"; $0.latinSpanish = true }
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.loads.first?.url.absoluteString, "https://rd.example/latino.mkv", "la latina primero")
        let castilian = try XCTUnwrap(rig.model.sourceChoices.first { $0.release.contains("CASTELLANO") })
        let latino = try XCTUnwrap(rig.model.sourceChoices.first { $0.release.contains("LATINO") })
        await rig.model.switchSource(to: castilian.index)
        let spain = MediaTrack(id: 2, kind: .audio, language: "spa", title: "Castellano")
        await rig.model.handle(rig.playing(0, audio: [eng, spain], subs: [], selectedAudio: 2))
        XCTAssertNil(rig.model.notice, "la elegiste tú: no se ofrece volver a cambiar")
        XCTAssertEqual(rig.model.request?.sourceIndex, castilian.index)
        _ = latino
        XCTAssertEqual(rig.titlePrefs.checkedAudio(castilian.key), [AudioLanguage("en", .checked), AudioLanguage("es-ES", .checked)], "quedó comprobada")
    }

    /// «Continuar» en el siguiente episodio: la misma versión (su familia `bingeGroup`), no la que se recomendaría de cero.
    func testNextEpisodeKeepsTheVersionFamilyYouWereWatching() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A2.json"] = ["streams": [
            rig.stream("best", size: "💾 2 GB", binge: "group-b"), rig.stream("mine", size: "💾 2.2 GB", name: "T\n1080p [RD+]", binge: "group-a")]]
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", source: "Torrentio|old|1", binge: "group-a"))
        await rig.model.begin(rig.request(video: "tt0386676:1:2"))
        XCTAssertEqual(rig.engine.loads.first?.url.absoluteString, "https://rd.example/mine.mkv", "la misma familia que el episodio anterior")
    }

    /// Fernando, 6 nov: «No está en tu idioma» confundía (salía aunque tú escogieras ese idioma): ya no se avisa.
    func testNoLongerWarnsWhenNoAudioTrackIsYourLanguage() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEs], selectedAudio: 1))
        XCTAssertNotEqual(rig.model.notice, .audioNotInYourLanguage)
    }

    // MARK: intro y siguiente episodio
    /// El caso del iPhone el 31 oct: pausaste ya pasada la intro, saliste de la app y al volver el motor rearmado dijo un momento
    /// 0:00 (y en pausa ya no volvió a avisar): salía «Saltar intro» y se quedaba. Hasta que el motor confirma donde ibas, no hay botón.
    func testBackFromBackgroundInPauseDoesNotBringBackSkipIntro() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        let chapters = [Chapter(title: "Intro", time: 0), Chapter(title: "Capítulo 2", time: 90)]
        await rig.model.handle(rig.playing(600, chapters: chapters))
        await rig.model.handle(rig.playing(601, chapters: chapters))
        await rig.model.pause()
        await rig.model.handle(rig.playing(601, chapters: chapters, state: .paused))
        XCTAssertNil(rig.model.skipIntroTo)
        rig.model.appDidEnterBackgroundFully()
        await rig.model.appDidBecomeActive()
        await rig.model.handle(rig.playing(0, chapters: chapters, state: .paused))
        XCTAssertNil(rig.model.skipIntroTo, "el 0:00 del motor rearmado no es donde ibas")
        await rig.model.handle(rig.playing(600, chapters: chapters, state: .paused))
        XCTAssertNil(rig.model.skipIntroTo)
        await rig.model.handle(rig.playing(0, chapters: chapters, state: .paused))
        XCTAssertNil(rig.model.skipIntroTo)
        await rig.model.seek(to: 30)
        await rig.model.handle(rig.playing(30, chapters: chapters, state: .paused))
        XCTAssertEqual(rig.model.skipIntroTo, 90, "si tú regresas a la intro, el botón sí sale")
    }

    /// El caso del 29 nov 2026 (Los Anillos de Poder T2 E5, resumen del 0:00 al 2:27): a la mitad, el motor se rearma al sumar
    /// un subtítulo de internet y dice un momento 0:00 (y en pausa ya no avisa más): salía «Saltar resumen» y se quedaba.
    func testAnUnrequestedJumpBackDoesNotBringBackSkipRecap() async throws {
        let rig = try twoSources()
        let model = PlayerModel(engine: rig.engine, finder: rig.finder, watch: rig.watch, titlePrefs: rig.titlePrefs, settings: rig.settings, clock: { rig.clock.now },
                                skipSegments: { _ in SkipSegments(intro: 144...235, recap: 0...147) })
        await model.begin(rig.request())
        await model.handle(rig.playing(1800, duration: 3600))
        try await Task.sleep(nanoseconds: 50_000_000)   // las marcas llegan aparte
        await model.handle(rig.playing(1801, duration: 3600))
        XCTAssertNil(model.skipIntroTo)
        await model.handle(rig.playing(0, duration: 3600, state: .paused))
        XCTAssertNil(model.skipIntroTo, "el 0:00 del motor rearmado no es donde vas")
        await model.handle(rig.playing(3, duration: 3600, state: .paused))
        XCTAssertNil(model.skipIntroTo)
        await model.handle(rig.playing(1801, duration: 3600))
        await model.handle(rig.playing(1802, duration: 3600))
        XCTAssertNil(model.skipIntroTo)
        await model.seek(to: 10)
        await model.handle(rig.playing(10, duration: 3600))
        XCTAssertEqual(model.skipKind, .recap, "si tú regresas al resumen, el botón sí sale")
        XCTAssertEqual(model.skipIntroTo, 147)
    }

    /// Regresas tú al principio desde la mitad: un cuadro viejo que llega mientras el motor busca no esconde «Saltar resumen».
    func testAStaleFrameDuringYourSeekKeepsSkipRecap() async throws {
        let rig = try twoSources()
        let model = PlayerModel(engine: rig.engine, finder: rig.finder, watch: rig.watch, titlePrefs: rig.titlePrefs, settings: rig.settings, clock: { rig.clock.now },
                                skipSegments: { _ in SkipSegments(intro: 144...235, recap: 0...147) })
        await model.begin(rig.request())
        await model.handle(rig.playing(1200, duration: 3600))
        try await Task.sleep(nanoseconds: 50_000_000)
        await model.handle(rig.playing(1201, duration: 3600))
        await model.seek(to: 5)
        await model.handle(rig.playing(1201, duration: 3600))   // el cuadro de antes del salto
        await model.handle(rig.playing(5, duration: 3600))
        await model.handle(rig.playing(6, duration: 3600))
        XCTAssertEqual(model.skipIntroTo, 147, "«Saltar resumen» sale: el salto atrás lo pediste tú")
    }

    /// Fernando, 3 dic 2026 (Los Anillos de Poder en 4K): al tocar «Saltar intro» el botón se va al instante y no regresa con
    /// los cuadros de la intro que aún llegan mientras el salto va en camino (parecía que no había hecho nada).
    func testTappingSkipIntroHidesItWhileTheJumpIsOnItsWay() async throws {
        let rig = try twoSources()
        let model = PlayerModel(engine: rig.engine, finder: rig.finder, watch: rig.watch, titlePrefs: rig.titlePrefs, settings: rig.settings, clock: { rig.clock.now },
                                skipSegments: { _ in SkipSegments(intro: 338...413) })
        await model.begin(rig.request())
        await model.handle(rig.playing(340, duration: 4500))
        try await Task.sleep(nanoseconds: 50_000_000)
        await model.handle(rig.playing(341, duration: 4500))
        XCTAssertEqual(model.skipIntroTo, 413)
        XCTAssertGreaterThan(model.skipProgress, 0, "la raya del botón ya avanzó un poco")
        await model.skipIntro()
        XCTAssertNil(model.skipIntroTo, "se va en cuanto lo tocas")
        await model.handle(rig.playing(342, duration: 4500))
        await model.handle(rig.playing(343, duration: 4500))
        XCTAssertNil(model.skipIntroTo, "los cuadros de la intro que aún llegan no lo traen de vuelta")
        await model.handle(rig.playing(413, duration: 4500))
        await model.handle(rig.playing(414, duration: 4500))
        XCTAssertNil(model.skipIntroTo)
        await model.seek(to: 350)
        await model.handle(rig.playing(350, duration: 4500))
        XCTAssertEqual(model.skipIntroTo, 413, "si regresas tú a la intro, vuelve a salir")
    }

    /// Volviste a la app y el motor nunca regresa al punto exacto (cae en otro cuadro clave, o se cambió de versión): pasado un
    /// rato sonando, el ancla deja de contar. Antes el botón no volvía a salir en todo el episodio.
    func testAnAnchorTheEngineNeverReachesExpiresWhilePlaying() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        let chapters = [Chapter(title: "Intro", time: 0), Chapter(title: "Capítulo 2", time: 90)]
        await rig.model.handle(rig.playing(600, chapters: chapters))
        await rig.model.handle(rig.playing(601, chapters: chapters))
        rig.model.skipAnchor = 601
        await rig.model.handle(rig.playing(30, chapters: chapters))
        XCTAssertNil(rig.model.skipIntroTo, "recién puesta, el ancla manda")
        rig.clock.advance(PlayerModel.skipAnchorLimit + 1)
        await rig.model.handle(rig.playing(39, chapters: chapters))
        XCTAssertEqual(rig.model.skipIntroTo, 90, "sonando un rato ahí, ya es donde vas")
    }

    /// Pausaste dentro de la intro: al volver el botón sigue ahí.
    func testBackFromBackgroundInsideTheIntroKeepsTheButton() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        let chapters = [Chapter(title: "Intro", time: 0), Chapter(title: "Capítulo 2", time: 90)]
        await rig.model.handle(rig.playing(40, chapters: chapters))
        await rig.model.handle(rig.playing(41, chapters: chapters))
        await rig.model.pause()
        await rig.model.handle(rig.playing(41, chapters: chapters, state: .paused))
        rig.model.appDidEnterBackgroundFully()
        await rig.model.appDidBecomeActive()
        await rig.model.handle(rig.playing(40, chapters: chapters, state: .paused))
        XCTAssertEqual(rig.model.skipIntroTo, 90)
    }

    /// En pausa, volver a la app tras un rato fuera rearma el video sin la ruedita (se ve el cuadro y el play); si tocas play
    /// mientras, ahí sí carga y suena en cuanto está listo.
    func testBackFromBackgroundInPauseRearmsWithoutShowingTheLoad() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(600))
        await rig.model.handle(rig.playing(601))
        await rig.model.pause()
        await rig.model.handle(rig.playing(601, state: .paused))
        rig.model.appDidEnterBackgroundFully()
        rig.engine.hangRestore = true
        let back = Task { await rig.model.appDidBecomeActive() }
        try await Task.sleep(nanoseconds: 50_000_000)
        await rig.model.handle(rig.playing(0, state: .loading))
        XCTAssertTrue(rig.model.restoringQuietly)
        XCTAssertEqual(PlayerPresentation.loadKind(rig.model), .none, "rearmando en pausa: sin carga a la vista")
        await rig.model.togglePlay()
        XCTAssertNotEqual(PlayerPresentation.loadKind(rig.model), .none, "tocaste play: ahora sí, la carga")
        await rig.engine.stop()   // el motor termina de rearmar
        await back.value
        XCTAssertFalse(rig.model.restoringQuietly)
        XCTAssertEqual(rig.engine.calls.last, "play", "suena lo que pediste")
    }

    // MARK: volver a la app nunca te hace esperar para seguir (queja de Fernando, 12 nov: «que se reproduzca inmediatamente»)
    /// Pausado en `pos`, a segundo plano y de vuelta. `hang`: el motor se queda rearmando (salida larga: soltó el video).
    private func pausedAndBack(_ rig: Rig, at pos: Double = 601, hang: Bool) async throws -> Task<Void, Never> {
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(pos - 1))
        await rig.model.handle(rig.playing(pos))
        await rig.model.pause()
        await rig.model.handle(rig.playing(pos, state: .paused))
        rig.model.appDidEnterBackgroundFully()
        rig.engine.hangRestore = hang
        let back = Task { await rig.model.appDidBecomeActive() }
        if hang { try await Task.sleep(nanoseconds: 50_000_000) } else { await back.value }
        return back
    }

    /// Salida corta (el motor no soltó el video): play va directo al motor, sin volver a pedir el video ni enseñar carga.
    func testShortTripOutInPausePlaysAtOnceWithoutReloading() async throws {
        let rig = try twoSources()
        _ = try await pausedAndBack(rig, hang: false)
        let loads = rig.engine.loads.count
        await rig.model.togglePlay()
        XCTAssertEqual(rig.engine.calls.last, "play", "el toque llega al motor al instante")
        await rig.model.handle(rig.playing(601.5))
        XCTAssertEqual(PlayerPresentation.loadKind(rig.model), .none, "suena: sin carga")
        XCTAssertEqual(rig.engine.loads.count, loads, "no se volvió a pedir el video")
        XCTAssertFalse(rig.engine.calls.contains("stop"), "ni se soltó")
    }

    /// Salida larga: tocas play mientras el motor rearma. El toque llega al motor en ese momento (no espera a que termine), y
    /// aunque el motor ya avance antes de terminar de rearmar (eso borra `playRequest`), al final suena: un solo toque.
    func testPlayDuringTheRearmIsNeverLost() async throws {
        let rig = try twoSources()
        let back = try await pausedAndBack(rig, hang: true)
        await rig.model.handle(rig.playing(0, state: .loading))   // a media carga el motor dice 0:00
        await rig.model.togglePlay()
        XCTAssertEqual(rig.engine.calls.last, "play", "el toque llega al motor ya, a media carga")
        XCTAssertTrue(rig.model.awaitingPlayback)
        await rig.model.handle(rig.playing(602))                   // el motor abrió y ya avanza
        XCTAssertFalse(rig.model.awaitingPlayback)
        await rig.engine.stop()                                    // termina de rearmar
        await back.value
        XCTAssertEqual(rig.engine.calls.last, "play", "suena sin tocar otra vez (antes quedaba en pausa)")
        XCTAssertEqual(rig.model.phase, .playing)
    }

    /// A media carga el motor pasa un instante por «búfer»: tocar el play que ves sigue siendo play (antes se tomaba como pausa).
    func testABufferingBlipWhileRearmingDoesNotTurnPlayIntoPause() async throws {
        let rig = try twoSources()
        let back = try await pausedAndBack(rig, hang: true)
        await rig.model.handle(rig.playing(0, state: .buffering))
        XCTAssertFalse(rig.model.wantsToPlay, "el botón enseña play")
        await rig.model.togglePlay()
        XCTAssertEqual(rig.engine.calls.last, "play")
        XCTAssertTrue(rig.model.awaitingPlayback)
        XCTAssertEqual(PlayerPresentation.loadKind(rig.model), .soon, "la carga solo si de verdad tarda")
        await rig.model.togglePlay()                               // y si te arrepientes, pausa
        XCTAssertEqual(rig.engine.calls.last, "pause")
        await rig.engine.stop()
        await back.value
        XCTAssertEqual(rig.engine.calls.last, "stop", "lo último que pediste fue pausa: no suena solo")
        await rig.model.tick()
        XCTAssertNotEqual(rig.engine.calls.last, "play")
    }

    /// Salida muy larga (el enlace caducó y el motor no pudo rearmar): tocaste play, así que se pide otra vez donde ibas, se ve la
    /// carga y suena solo en cuanto abre, sin un segundo toque.
    func testPlayDuringARearmThatFailsReloadsAndStartsByItself() async throws {
        let rig = try twoSources()
        let back = try await pausedAndBack(rig, hang: true)
        await rig.model.togglePlay()
        await rig.model.handle(rig.playing(0, state: .loading))
        rig.engine.restores = false
        let loads = rig.engine.loads.count
        await rig.engine.stop()
        await back.value
        XCTAssertEqual(rig.engine.loads.count, loads + 1, "se pidió otra vez")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 601, accuracy: 1, "donde ibas")
        XCTAssertNotEqual(rig.engine.calls.last, "pause", "tocaste play: no se queda en pausa al abrir")
        XCTAssertEqual(PlayerPresentation.loadKind(rig.model), .now, "y la carga se ve")
        await rig.model.handle(rig.playing(601.5))
        XCTAssertEqual(rig.model.phase, .playing, "suena solo")
    }

    func testIntroCanBeSkippedOnlyInsideTheIntroChapter() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        let chapters = [Chapter(title: "Intro", time: 0), Chapter(title: "Capítulo 2", time: 90), Chapter(title: "Credits", time: 1250)]
        await rig.model.handle(rig.playing(10, chapters: chapters))
        XCTAssertNil(rig.model.skipIntroTo, "el motor dice «suena», pero el video aún carga: sin botón")
        await rig.model.handle(rig.playing(10, chapters: chapters, state: .buffering))
        XCTAssertNil(rig.model.skipIntroTo, "se detuvo a llenar el búfer: sigue cargando")
        await rig.model.handle(rig.playing(10.6, chapters: chapters))
        XCTAssertEqual(rig.model.skipIntroTo, 90, "ya corre: sale el botón")
        await rig.model.skipIntro()
        XCTAssertTrue(rig.engine.calls.contains("seek 90"))
        await rig.model.handle(rig.playing(300, chapters: chapters))
        XCTAssertNil(rig.model.skipIntroTo)
    }

    func nextEpisodeRig() throws -> Rig {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [rig.stream("e1", binge: "grp")]]
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A2.json"] = ["streams": [rig.stream("e2", binge: "grp")]]
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A3.json"] = ["streams": [rig.stream("e3", binge: "grp")]]
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A4.json"] = ["streams": [rig.stream("e4", binge: "grp")]]
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A5.json"] = ["streams": [rig.stream("e5", binge: "grp")]]
        return rig
    }

    func testUpNextAppearsBeforeTheEndPreloadsAndAdvancesAfterTheCountdown() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1150))   // a 170 s del final: se busca ya el siguiente
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(rig.http.calls.contains { $0.contains("tt0386676%3A1%3A2") }, "la fuente del siguiente ya está buscada")
        XCTAssertNil(rig.model.upNext)
        rig.clock.advance(1); await rig.model.handle(rig.playing(1295))   // a 25 s del final
        XCTAssertEqual(rig.model.upNext?.videoID, "tt0386676:1:2")
        XCTAssertEqual(rig.model.upNext?.label, "T1 · E2")
        rig.clock.advance(PlaybackRules.upNextCountdown + 1)
        await rig.model.handle(rig.playing(1304)); await rig.model.tick(); await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/e2.mkv", "la misma calidad (bingeGroup) en el siguiente")
        XCTAssertEqual(rig.engine.loads.last?.start, 0, "el siguiente empieza desde el principio")
        XCTAssertEqual(rig.library.entry("tt0386676")?.videoID, "tt0386676:1:2", "el teléfono ya apunta al siguiente")
    }

    /// «Episodios» y «Siguiente» en el reproductor: el siguiente ya se sabe al abrir, y elegir otro lo pone desde el principio.
    func testPickingAnEpisodePlaysItFromTheStart() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.model.nextUp?.videoID, "tt0386676:1:2")
        XCTAssertEqual(rig.model.nextUp?.label, "T1 · E2")
        await rig.model.handle(rig.playing(300))
        await rig.model.playEpisode("tt0386676:1:2")
        XCTAssertEqual(rig.model.request?.videoID, "tt0386676:1:2")
        XCTAssertTrue(rig.model.request?.episodeLabel.contains("E2") == true)
        XCTAssertEqual(rig.engine.loads.last?.start, 0, "desde el principio")
        let loads = rig.engine.loads.count
        await rig.model.playEpisode("tt0386676:1:2")
        XCTAssertEqual(rig.engine.loads.count, loads, "el que ya suena no se vuelve a abrir")
    }

    func testCancelingUpNextKeepsWatchingTheCurrentEpisode() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
        XCTAssertNotNil(rig.model.upNext)
        rig.model.cancelUpNext()
        rig.clock.advance(20); await rig.model.handle(rig.playing(1310)); await rig.model.tick(); await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, 1)
        XCTAssertNil(rig.model.upNext)
    }

    func testStillWatchingPromptAfterThreeAutoAdvances() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        for episode in 1...4 {
            await rig.model.handle(rig.playing(10))
            rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
            rig.clock.advance(PlaybackRules.upNextCountdown + 1)
            await rig.model.handle(rig.playing(1304)); await rig.model.tick(); await rig.model.waitForTransition()
            if episode < 4 { XCTAssertFalse(rig.model.stillWatchingPrompt, "episodio \(episode)") }
        }
        XCTAssertTrue(rig.model.stillWatchingPrompt)
        XCTAssertTrue(rig.engine.calls.contains("pause"))
        XCTAssertEqual(rig.engine.loads.count, 4, "tres saltos solos y el cuarto espera")
        await rig.model.confirmStillWatching()
        XCTAssertFalse(rig.model.stillWatchingPrompt)
        XCTAssertEqual(rig.engine.loads.count, 5)
    }

    func testTouchingTheScreenResetsTheStillWatchingCounter() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        for _ in 1...2 {
            await rig.model.handle(rig.playing(10))
            rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
            rig.clock.advance(PlaybackRules.upNextCountdown + 1)
            await rig.model.handle(rig.playing(1304)); await rig.model.tick()
        }
        await rig.model.seek(to: 5)   // tocaste la pantalla
        for _ in 1...3 {
            await rig.model.handle(rig.playing(10))
            rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
            rig.clock.advance(PlaybackRules.upNextCountdown + 1)
            await rig.model.handle(rig.playing(1304)); await rig.model.tick()
        }
        XCTAssertFalse(rig.model.stillWatchingPrompt)
    }

    func testEndOfTheLastEpisodeClosesAndMarksItWatched() async throws {
        let rig = try Rig()
        let last = "tt0386676:2:21"
        rig.http.json["https://a.example/stream/series/tt0386676%3A2%3A21.json"] = ["streams": [rig.stream("last")]]
        await rig.model.begin(rig.request(video: last))
        await rig.model.handle(rig.playing(1300))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1320, state: .ended))
        XCTAssertEqual(rig.model.phase, .closed)
        XCTAssertEqual(rig.saved().last?.finished, true)
        XCTAssertEqual(rig.library.entry("tt0386676")?.inContinue, false, "terminada: sale de Seguir viendo")
    }

    /// El caso del iPhone el 29 oct: volviste a la app, el video no avanzó, se pidió otra vez… y el motor se colgó abriendo el
    /// archivo. Antes el reloj se quedaba esperando esa carga, nadie revisaba el plazo y cargaba para siempre.
    func testAHungEngineNeverFreezesTheClockAndTheVersionIsNotCrossedOut() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        rig.model.appDidEnterBackgroundFully()
        await rig.model.appDidBecomeActive()                 // el motor dice que rearmó…
        await rig.model.handle(rig.playing(300))              // …pero no avanza
        rig.engine.hangLoads = true
        rig.clock.advance(PlayerModel.foregroundStallSeconds + 1)
        await rig.model.tick()                                // se pide otra vez (y el motor se cuelga): el reloj vuelve igual
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(rig.engine.hungLoads, 1, "el motor quedó abriendo el archivo")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 300, accuracy: 1, "en el punto donde ibas")
        rig.clock.advance(PlaybackRules.startupTimeout + 1)
        await rig.model.tick()                                // el plazo se revisa: se suelta esa carga y se dice que se cortó
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(rig.model.failure, .sourceDied, "el plazo se revisó: ya no carga para siempre")
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/best.mkv", "sin pasar sola a otra versión por haber salido y vuelto")
        XCTAssertTrue(rig.model.failedSources.isEmpty, "ni tacharla")
        await rig.engine.stop()                               // suelta la que quedó colgada para terminar la prueba
    }

    /// Con la carga trabada, elegir otra versión a mano la abre (antes quedaba detrás de la trabada y solo se veía la carga).
    func testChoosingAnotherVersionWhileTheEngineIsStuckOpensIt() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        rig.model.appDidEnterBackgroundFully()
        await rig.model.appDidBecomeActive()
        await rig.model.handle(rig.playing(300))
        rig.engine.hangLoads = true
        rig.clock.advance(PlayerModel.foregroundStallSeconds + 1)
        await rig.model.tick()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(rig.engine.hungLoads, 1, "el motor quedó abriendo el archivo")
        rig.engine.hangLoads = false
        let second = try XCTUnwrap(rig.model.sourceChoices.first { $0.playbackURL?.absoluteString == "https://rd.example/second.mkv" })
        await rig.model.switchSource(to: second.index)
        XCTAssertEqual(rig.engine.hungLoads, 0, "se soltó la carga trabada")
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/second.mkv")
        await rig.model.handle(rig.playing(301))
        XCTAssertEqual(rig.model.phase, .playing, "suena la versión que elegiste")
    }

    /// Ya sonaba y se quedó esperando datos (la red o Real-Debrid se atoraron): a los 20 s se pide otra vez en el mismo punto
    /// (antes, cargando para siempre). Un búfer corto no hace nada.
    func testPlaybackStuckBufferingIsRequestedAgainInPlace() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(600))
        let loads = rig.engine.loads.count
        await rig.model.handle(rig.playing(605, state: .buffering))
        await rig.model.tick()
        rig.clock.advance(10)
        await rig.model.tick()
        XCTAssertEqual(rig.engine.loads.count, loads, "un búfer corto: se espera")
        rig.clock.advance(PlayerModel.bufferingStallSeconds)
        await rig.model.tick()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(rig.engine.loads.count, loads + 1, "se pidió otra vez")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 605, accuracy: 1, "donde ibas")
        XCTAssertEqual(rig.engine.loads.last?.url, rig.engine.loads[loads - 1].url, "la misma versión")
    }

    /// Sonando con la pantalla apagada (el Duo cerrado), el video se atora y el motor se pausa esperando datos: como la app sigue
    /// viva, se da por atorado y al abrir el teléfono se pide otra vez donde ibas (antes ya no cargaba) (10 dic 2026, un Simpson se quedó así).
    func testStuckWhilePlayingWithTheScreenOffIsRequestedAgain() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(110))
        rig.model.appDidEnterBackgroundFully()
        await rig.model.tick()
        let loads = rig.engine.loads.count
        await rig.model.handle(rig.playing(113, state: .buffering))
        rig.model.requestPlayback()
        await rig.model.handle(rig.playing(113, state: .paused))
        for _ in 0..<Int(PlayerModel.foregroundStallSeconds) + 2 { rig.clock.advance(1); await rig.model.tick() }
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(rig.engine.calls.contains("seek 113"), "primero se destraba ahí mismo, con la pantalla apagada")
        XCTAssertEqual(rig.engine.loads.count, loads, "sin abrir el video otra vez estando fuera")
        XCTAssertNil(rig.model.pendingRecovery)
        for _ in 0..<Int(PlayerModel.foregroundStallSeconds) + 2 { rig.clock.advance(1); await rig.model.tick() }
        XCTAssertNotNil(rig.model.pendingRecovery, "tampoco avanzó: se deja para cuando vuelvas")
        rig.clock.advance(30)
        await rig.model.appDidBecomeActive()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads + 1, "al abrir el teléfono se pide otra vez, sin quedarse cargando")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 113, accuracy: 1, "donde ibas")
    }

    /// Igual, pero el motor se queda en búfer sin que nadie pida play: a los 20 s se da por atorado y al abrir se pide otra vez.
    func testStuckBufferingWithTheScreenOffIsRequestedAgainOnReturn() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(110))
        rig.model.appDidEnterBackgroundFully()
        await rig.model.tick()
        let loads = rig.engine.loads.count
        await rig.model.handle(rig.playing(113, state: .buffering))
        for _ in 0..<Int(PlayerModel.bufferingStallSeconds) + 2 { rig.clock.advance(1); await rig.model.tick() }
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(rig.engine.calls.contains("seek 113"), "primero se destraba ahí mismo")
        for _ in 0..<Int(PlayerModel.foregroundStallSeconds) + 2 { rig.clock.advance(1); await rig.model.tick() }
        XCTAssertNotNil(rig.model.pendingRecovery)
        await rig.model.appDidBecomeActive()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads + 1)
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 113, accuracy: 1, "donde ibas")
    }

    /// Con la pantalla apagada, pedir el mismo punto lo destraba y sigue sonando: al abrir el teléfono no se pide nada otra vez.
    func testAStallWithTheScreenOffRecoversWithoutOpeningThePhone() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(110))
        rig.model.appDidEnterBackgroundFully()
        await rig.model.tick()
        let loads = rig.engine.loads.count
        await rig.model.handle(rig.playing(113, state: .buffering))
        for _ in 0..<Int(PlayerModel.bufferingStallSeconds) + 2 { rig.clock.advance(1); await rig.model.tick() }
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(rig.engine.calls.contains("seek 113"))
        rig.clock.advance(1); await rig.model.handle(rig.playing(115))
        for _ in 0..<30 { rig.clock.advance(1); await rig.model.tick() }
        XCTAssertNil(rig.model.pendingRecovery, "ya suena: nada pendiente")
        XCTAssertFalse(rig.model.awaitingPlayback)
        XCTAssertEqual(rig.engine.loads.count, loads, "nunca se abrió el video otra vez")
    }

    /// Lo pausaste tú desde la pantalla bloqueada: no es un atoro; al abrir no se pide nada otra vez.
    func testPausedFromTheLockScreenIsNotTakenForAStall() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(110))
        rig.model.appDidEnterBackgroundFully()
        await rig.model.pause()
        await rig.model.handle(rig.playing(112, state: .paused))
        let loads = rig.engine.loads.count
        for _ in 0..<40 { rig.clock.advance(1); await rig.model.tick() }
        XCTAssertNil(rig.model.pendingRecovery)
        await rig.model.appDidBecomeActive()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.count, loads, "no se pide otra vez")
    }

    /// El siguiente episodio (automático) se cuelga al abrir: el reloj vuelve igual y su plazo lo saca de la carga.
    func testAutoNextEpisodeThatHangsDoesNotFreezeTheClock() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
        XCTAssertNotNil(rig.model.upNext)
        rig.engine.hangLoads = true
        rig.clock.advance(PlaybackRules.upNextCountdown + 1)
        await rig.model.handle(rig.playing(1304))
        await rig.model.tick()                                   // antes se quedaba aquí para siempre
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(rig.engine.hungLoads, 1, "el siguiente quedó abriendo")
        rig.clock.advance(PlaybackRules.startupTimeout + 1)
        await rig.model.tick()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(rig.engine.hungLoads, 0, "se soltó la carga trabada (otra versión o el aviso de que no abrió)")
        await rig.engine.stop()
    }

    /// Un «suena» viejo (del video anterior, que se quedó formado) no da por arrancada la versión nueva: sigue su plazo y, si
    /// no abre, se vuelve a la que veías.
    func testALeftoverPlayingFromTheOldVersionDoesNotCountForTheNewOne() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        rig.engine.hangLoads = true
        let second = try XCTUnwrap(rig.model.sourceChoices.first { $0.playbackURL?.absoluteString == "https://rd.example/second.mkv" })
        let switching = Task { await rig.model.switchSource(to: second.index) }
        try await Task.sleep(nanoseconds: 100_000_000)
        await rig.model.handle(rig.playing(301))                 // aviso viejo de la versión anterior
        XCTAssertFalse(rig.model.hasPlayed, "no cuenta como que ya suena")
        XCTAssertEqual(rig.model.phase, .preparing)
        rig.engine.hangLoads = false
        rig.clock.advance(PlaybackRules.startupTimeout + 1)
        await rig.model.tick()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, rig.engine.loads.first?.url.absoluteString, "volvió a la que veías")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 300, accuracy: 1)
        await rig.engine.stop()   // suelta lo que siga colgado para terminar la prueba
        _ = await switching.value
    }

    /// Al volver a la app el motor se cuelga rearmando el video: a los 8 s se pide otra vez en el mismo punto.
    func testARestoreThatHangsAfterComingBackIsRequestedAgain() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(300))
        rig.model.appDidEnterBackgroundFully()
        rig.engine.hangRestore = true
        let coming = Task { await rig.model.appDidBecomeActive() }
        try await Task.sleep(nanoseconds: 100_000_000)
        let loads = rig.engine.loads.count
        rig.clock.advance(PlayerModel.foregroundStallSeconds + 1)
        await rig.model.tick()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(rig.engine.loads.count, loads + 1, "se pidió otra vez")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 300, accuracy: 1, "donde ibas")
        await rig.engine.stop()   // suelta lo que siga colgado para terminar la prueba
        _ = await coming.value
    }

    func testAVersionThatNeverOpensGoesBackToTheOneYouWereWatching() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(600))
        let other = try XCTUnwrap(rig.model.sourceChoices.first { $0.playbackURL?.absoluteString.contains("second") == true })
        await rig.model.switchSource(to: other.index)   // la versión nueva nunca arranca (el motor se queda abriéndola)
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/second.mkv")
        rig.clock.advance(PlaybackRules.startupTimeout + 1)
        await rig.model.tick()
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/best.mkv", "vuelve a la que veías (antes: cargando para siempre)")
        XCTAssertEqual(rig.engine.loads.last?.start ?? 0, 600, accuracy: 1, "en el mismo punto")
        XCTAssertEqual(rig.model.notice, .switchFailedBack, "y lo dice")
    }

    func testSwitchSourceKeepsPickedLanguageAndRestoresItOnFailure() async throws {
        let rig = try twoSources()
        var request = rig.request()
        request.audioLanguage = "es-419"
        await rig.model.begin(request)
        await rig.model.handle(rig.playing(600))
        let other = try XCTUnwrap(rig.model.sourceChoices.first { $0.playbackURL?.absoluteString.contains("second") == true })
        await rig.model.switchSource(to: other.index, language: "en")
        XCTAssertEqual(rig.model.request?.audioLanguage, "en")
        XCTAssertTrue(rig.model.goBackAfterSwitch())
        XCTAssertEqual(rig.model.request?.audioLanguage, "es-419")
    }

    func testSwitchSourceKeepsThePosition() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(600))
        let other = try XCTUnwrap(rig.model.sourceChoices.first { $0.playbackURL?.absoluteString.contains("second") == true })
        await rig.model.switchSource(to: other.index)
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/second.mkv")
        XCTAssertEqual(rig.engine.loads.last?.start, 600)
    }

    func testTraktHearsAboutABigJumpSoWatchingNowStaysRight() async throws {
        let api = "https://api.trakt.tv"
        let secrets = InMemorySecrets()
        secrets.set(SecretKey.traktTokens, #"{"access_token":"AT","refresh_token":"RT","expires_at":\#(1_760_000_000 + 86400)}"#)
        let probe = FakeHTTP()
        let trakt = Trakt(http: probe, secrets: secrets, clientID: "CID", clock: { Date(timeIntervalSince1970: 1_760_000_000) }, pause: { _ in })
        let rig = try Rig(trakt: trakt)
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [rig.stream("a")]]
        probe.json["\(api)/scrobble/start"] = [:]
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(100))
        XCTAssertEqual(probe.calls.filter { $0.hasSuffix("/scrobble/start") }.count, 1)
        await rig.model.seek(to: 105)                                    // un saltito no se avisa
        await rig.model.handle(rig.playing(105))
        XCTAssertEqual(probe.calls.filter { $0.hasSuffix("/scrobble/start") }.count, 1)
        await rig.model.seek(to: 700)
        await rig.model.handle(rig.playing(700))
        let starts = probe.bodies("\(api)/scrobble/start")
        XCTAssertEqual(starts.count, 2, "Trakt recibe el avance nuevo")
        guard case .double(let progress)? = JSON.parse(starts[1])?["progress"] else { return XCTFail("sin progreso") }
        XCTAssertEqual(progress, 700.0 / 1320 * 100, accuracy: 0.5)
    }

    /// Un Trakt con sesión propia en su propia red falsa (`probe`), y lo que dejaste en pausa en otro dispositivo.
    func traktRig(remote: JSON? = nil, paused: JSON = []) throws -> (Rig, FakeHTTP) {
        let secrets = InMemorySecrets()
        secrets.set(SecretKey.traktTokens, #"{"access_token":"AT","refresh_token":"RT","expires_at":\#(1_760_000_000 + 86400)}"#)
        let probe = FakeHTTP()
        let trakt = Trakt(http: probe, secrets: secrets, clientID: "CID", clock: { Date(timeIntervalSince1970: 1_760_000_000) }, pause: { _ in })
        let rig = try Rig(remote: remote, trakt: trakt)
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [rig.stream("a")]]
        probe.json["https://api.trakt.tv/sync/playback?extended=full"] = paused
        for action in ["start", "pause", "stop"] { probe.json["https://api.trakt.tv/scrobble/\(action)"] = [:] }
        return (rig, probe)
    }

    static let pausedOnTheTV: JSON = [["progress": 50, "paused_at": "2025-10-09T08:00:00.000Z", "id": 7, "type": "episode",
                                       "episode": ["season": 1, "number": 1], "show": ["ids": ["imdb": "tt0386676"]]]]

    /// Lo dejaste en la TV después que en el iPhone: se sigue donde dice Trakt (el punto exacto), con la duración que el teléfono ya conoce.
    func testResumesFromTraktWhenItsPauseIsNewerThanStremio() async throws {
        let (rig, _) = try traktRig(remote: ["_id": "tt0386676", "state": ["video_id": "tt0386676:1:1", "timeOffset": 300_000, "duration": 1_320_000,
                                                                          "lastWatched": "2025-10-08T08:00:00.000Z"]],
                                    paused: Self.pausedOnTheTV)
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.loads.first?.start, 660, "50 % de 1320 s, el punto exacto (Trakt es más reciente; D6-A)")
    }

    func testStremioStillWinsWhenItIsNewer() async throws {
        let (rig, _) = try traktRig(remote: ["_id": "tt0386676", "state": ["video_id": "tt0386676:1:1", "timeOffset": 300_000, "duration": 1_320_000,
                                                                          "lastWatched": "2025-10-09T09:00:00.000Z"]],
                                    paused: Self.pausedOnTheTV)
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.loads.first?.start, 300)
    }

    /// Solo el porcentaje (Stremio no tiene ese episodio): se empieza y, en cuanto el motor dice cuánto dura, se va a ese punto;
    /// Trakt recibe el «Viendo» ya con ese avance.
    func testATraktPercentWithoutDurationSeeksOnceTheEngineKnowsIt() async throws {
        let (rig, probe) = try traktRig(paused: Self.pausedOnTheTV)
        await rig.model.begin(rig.request())
        XCTAssertEqual(rig.engine.loads.first?.start, 0)
        await rig.model.handle(rig.playing(0, duration: 2000))
        XCTAssertTrue(rig.engine.calls.contains("seek 1000"), "50 % de 2000 s, el punto exacto (viene de otro aparato; D6-A)")
        await rig.model.handle(rig.playing(1000, duration: 2000))
        XCTAssertEqual(rig.engine.calls.filter { $0.hasPrefix("seek") }.count, 1, "una sola vez")
        let progress = try XCTUnwrap(JSON.parse(try XCTUnwrap(probe.bodies("https://api.trakt.tv/scrobble/start").first))?["progress"]?.doubleValue)
        XCTAssertEqual(progress, 50, accuracy: 0.5)
    }

    func testFromStartIgnoresTrakt() async throws {
        let (rig, probe) = try traktRig(paused: Self.pausedOnTheTV)
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(0, duration: 2000))
        XCTAssertFalse(rig.engine.calls.contains { $0.hasPrefix("seek") })
        XCTAssertFalse(probe.calls.contains { $0.contains("/sync/playback") })
    }

    /// Pausar manda `pause` con el avance exacto (una vez por pausa) y cerrar manda `stop`: Trakt guarda ese punto para el otro
    /// dispositivo.
    func testPauseAndCloseSendTheExactProgressToTrakt() async throws {
        let (rig, probe) = try traktRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(330))
        await rig.model.handle(rig.playing(660, state: .paused))
        await rig.model.handle(rig.playing(660, state: .paused))
        await rig.model.close()
        func progress(_ action: String) -> [Double] {
            probe.bodies("https://api.trakt.tv/scrobble/\(action)").compactMap { JSON.parse($0)?["progress"]?.doubleValue }
        }
        XCTAssertEqual(progress("pause"), [50], "una pausa, un aviso")
        XCTAssertEqual(progress("stop"), [50])
    }

    func testTheChosenSpeedSurvivesAnotherSource() async throws {
        let rig = try twoSources()
        await rig.model.begin(rig.request())
        XCTAssertFalse(rig.engine.calls.contains { $0.hasPrefix("rate") }, "a velocidad normal no se toca el motor")
        await rig.model.setRate(1.5)
        XCTAssertEqual(rig.engine.calls.last, "rate 1.5")
        let other = try XCTUnwrap(rig.model.sourceChoices.first { $0.playbackURL?.absoluteString.contains("second") == true })
        await rig.model.switchSource(to: other.index)
        XCTAssertEqual(rig.engine.calls.filter { $0 == "rate 1.5" }.count, 2, "el video nuevo empieza en 1x: se vuelve a poner")
        XCTAssertEqual(rig.model.rate, 1.5)
    }

    func testOfflinePlaybackUsesTheLocalFileWithoutAskingForSources() async throws {
        let rig = try Rig()
        var request = rig.request()
        request.localFile = URL(fileURLWithPath: "/tmp/video.mkv")
        await rig.model.begin(request)
        XCTAssertEqual(rig.engine.loads.map(\.url.path), ["/tmp/video.mkv"])
        XCTAssertFalse(rig.http.calls.contains { $0.contains("/stream/") })
    }

    func testScrubThenReleaseSeeksOnceToTheLastPointInOrder() async throws {
        let rig = try Rig()
        await rig.model.begin(rig.request())
        let before = rig.engine.calls.count
        rig.model.scrub(to: 100); rig.model.scrub(to: 200); rig.model.scrub(to: 300)
        await rig.model.seek(to: 320)
        try await Task.sleep(nanoseconds: 2 * PlaybackRules.streamScrubInterval)
        XCTAssertEqual(Array(rig.engine.calls.dropFirst(before)), ["seek 320"], "solo el último punto, una vez, y nada viejo después")
    }

    func testScrubKeepsTheLatestPointWhileASeekIsInFlight() async throws {
        let rig = try Rig()
        await rig.model.begin(rig.request())
        let before = rig.engine.calls.count
        rig.model.scrub(to: 100)
        await Task.yield(); await Task.yield()
        rig.model.scrub(to: 150); rig.model.scrub(to: 180)
        try await Task.sleep(nanoseconds: 3 * PlaybackRules.streamScrubInterval)
        XCTAssertEqual(rig.engine.calls.dropFirst(before).last, "seek 180", "el punto final del arrastre no se pierde")
    }
}

@MainActor
final class PlayerModelRobustnessTests: XCTestCase {
    func nextEpisodeRig() throws -> Rig {
        let rig = try Rig()
        for n in 1...5 { rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A\(n).json"] = ["streams": [rig.stream("e\(n)", binge: "grp")]] }
        return rig
    }

    func testClosingTwiceSavesOnce() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        for sec in 1...30 { rig.clock.advance(1); await rig.model.handle(rig.playing(10 + Double(sec))) }
        async let a: Void = rig.model.close(), b: Void = rig.model.close()
        _ = await (a, b)
        XCTAssertEqual(rig.saved().count, 1)
    }

    func testClosingWhileMovingToTheNextEpisodeDoesNotReopenThePlayer() async throws {
        let rig = try nextEpisodeRig()
        rig.saves.delay = 0.08                                     // guardar el episodio terminado tarda
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
        await rig.model.playNextNow()                              // «Ver ahora»… y a media transición…
        let moving = Task { await rig.model.playNextNow() }
        try await Task.sleep(nanoseconds: 20_000_000)
        await rig.model.close()                                    // …el usuario cierra
        await moving.value
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.model.phase, .closed)
        XCTAssertLessThanOrEqual(rig.engine.loads.count, 2)
        let loadsAfterClose = rig.engine.loads.count
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(rig.engine.loads.count, loadsAfterClose, "tras cerrar no se vuelve a cargar nada")
    }

    func testWatchNowAndTheCountdownDoNotMoveTwice() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
        rig.clock.advance(PlaybackRules.upNextCountdown + 1)
        async let a: Void = rig.model.playNextNow(), b: Void = rig.model.tick()
        _ = await (a, b)
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.map(\.url.absoluteString), ["https://rd.example/e1.mkv", "https://rd.example/e2.mkv"])
    }

    func testEndedMovesToTheNextEpisodeWithoutBeingCancelledByItself() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1320, state: .ended))
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.last?.url.absoluteString, "https://rd.example/e2.mkv")
        XCTAssertEqual(rig.model.request?.videoID, "tt0386676:1:2")
    }

    func testWatchedSecondsDuringASlowSaveAreNotLost() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        for sec in 1...59 { rig.clock.advance(1); await rig.model.handle(rig.playing(10 + Double(sec))) }
        rig.clock.advance(1); await rig.model.handle(rig.playing(70))
        rig.saves.delay = 0.08
        async let saving: Void = rig.model.tick()                  // el guardado de las 60 s tarda…
        try await Task.sleep(nanoseconds: 20_000_000)
        for sec in 1...20 { rig.clock.advance(1); await rig.model.handle(rig.playing(70 + Double(sec))) }   // …y se sigue viendo
        await saving
        rig.saves.delay = 0
        await rig.model.close()
        let total = rig.saved().map(\.watched).reduce(0, +)
        XCTAssertTrue((78...82).contains(total), "los ~80 s vistos se reparten entre los guardados, sin perder ni repetir: \(total)")
    }

    func testTheExternalSubtitleIsActivatedEvenForAMovie() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/movie/tt1.json"] = ["streams": [rig.stream("m")]]
        rig.http.json["https://a.example/subtitles/movie/tt1.json"] = ["subtitles": [["url": "https://s.example/es.srt", "lang": "spa"]]]
        rig.settings.update { $0.audio = "en"; $0.subtitles = "es" }
        let eng = MediaTrack(id: 1, kind: .audio, language: "eng"), subEn = MediaTrack(id: 10, kind: .subtitle, language: "eng")
        await rig.model.begin(PlayRequest(kind: "movie", metaID: "tt1", videoID: "tt1", originalTitle: "Peli", displayTitle: "Peli"))
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn], selectedAudio: 1))
        await rig.model.handle(rig.playing(1, audio: [eng], subs: [subEn, MediaTrack(id: 11, kind: .subtitle, language: "spa")], selectedAudio: 1))
        XCTAssertTrue(rig.engine.calls.contains("sub 11"), "en una película (sin siguiente episodio) el subtítulo también se activa")
    }

    func testTracksLabelledWithUnderscoresMatchYourLanguage() async throws {
        XCTAssertTrue(TrackChooser.matches(MediaTrack(id: 1, kind: .audio, language: "es_MX"), "es"))
        XCTAssertTrue(TrackChooser.matches(MediaTrack(id: 1, kind: .audio, language: "es_419"), "es"))
        XCTAssertFalse(TrackChooser.matches(MediaTrack(id: 1, kind: .audio, language: "esperanto"), "es"))
    }

    func testPickingASubtitleTrackWithoutALanguageDoesNotSwitchSubtitlesOffForTheShow() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [rig.stream("a")]]
        await rig.model.begin(rig.request())
        let unlabeled = MediaTrack(id: 7, kind: .subtitle, language: nil)
        await rig.model.handle(rig.playing(0, subs: [unlabeled]))
        await rig.model.selectSubtitle(7)
        XCTAssertEqual(rig.titlePrefs.languages(for: "tt0386676", settings: rig.settings.value).subtitles, "es", "sigue como estaba en Ajustes")
    }

    func testOpeningCreditsAtTheStartDoNotTriggerNextEpisode() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, chapters: [Chapter(title: "Opening Credits", time: 0), Chapter(title: "Capítulo 1", time: 60)]))
        XCTAssertNil(rig.model.upNext)
    }

    func testTheNextEpisodeCardGoesAwayIfYouSeekBackFarFromTheEnd() async throws {
        let rig = try nextEpisodeRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
        XCTAssertNotNil(rig.model.upNext)
        rig.clock.advance(1); await rig.model.handle(rig.playing(600))
        XCTAssertNil(rig.model.upNext)
    }

    func testEngineErrorsDoNotLeakTheVideoURL() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [rig.stream("only", url: "https://rd.example/realdebrid=SECRET/a.mkv")]]
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, state: .failed("Failed to open https://rd.example/realdebrid=SECRET/a.mkv: 403")))
        await rig.model.waitForTransition()
        if case .failed(let message) = rig.model.phase { XCTAssertFalse(message.contains("SECRET")) } else { XCTFail("debía fallar") }
    }

    func testNonFiniteEngineValuesDoNotBreakSaving() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [rig.stream("a")]]
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(.nan, duration: .infinity))
        rig.clock.advance(30); await rig.model.handle(rig.playing(.infinity, duration: .infinity))
        await rig.model.close()
        XCTAssertEqual(rig.model.phase, .closed)
    }

    func testOfflineEpisodePlaysTheNextDownloadedOneNotTheSameFileAgain() async throws {
        let rig = try Rig()
        let next = LocalEpisode(file: URL(fileURLWithPath: "/tmp/ep2.mkv"), subtitles: [])
        let model = PlayerModel(engine: rig.engine, finder: rig.finder, watch: rig.watch, titlePrefs: rig.titlePrefs, settings: rig.settings, clock: { rig.clock.now },
                                localEpisode: { _, video in video == "tt0386676:1:2" ? next : nil })
        var request = rig.request()
        request.localFile = URL(fileURLWithPath: "/tmp/ep1.mkv")
        var finished: [String] = []
        model.onFinishedLocal = { finished.append($0.videoID) }
        await model.begin(request)
        await model.handle(rig.playing(10))
        rig.clock.advance(1); await model.handle(rig.playing(1295))
        XCTAssertEqual(model.upNext?.videoID, "tt0386676:1:2")
        rig.clock.advance(PlaybackRules.upNextCountdown + 1)
        await model.handle(rig.playing(1304)); await model.tick()
        await model.waitForTransition()
        XCTAssertEqual(rig.engine.loads.map(\.url.path), ["/tmp/ep1.mkv", "/tmp/ep2.mkv"], "el siguiente episodio descargado, no el mismo archivo con otro id")
        XCTAssertEqual(finished, ["tt0386676:1:1"], "el episodio descargado que se terminó se avisa (para «Borrar al terminar de verlo»)")
    }

    func testOfflineWithoutTheNextEpisodeDownloadedShowsNoNextCard() async throws {
        let rig = try Rig()
        var request = rig.request()
        request.localFile = URL(fileURLWithPath: "/tmp/ep1.mkv")
        await rig.model.begin(request)
        await rig.model.handle(rig.playing(10))
        rig.clock.advance(1); await rig.model.handle(rig.playing(1295))
        XCTAssertNil(rig.model.upNext)
    }

    func testStaleSourceListIsRefreshedBeforeSwitching() async throws {
        let rig = try Rig()
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [rig.stream("old1"), rig.stream("old2", size: "💾 3 GB", name: "T\n1080p")]]
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(500))
        let old2 = try XCTUnwrap(rig.model.sourceChoices.first { $0.playbackURL?.absoluteString.contains("old2") == true })
        rig.clock.advance(StreamFinder.cacheSeconds + 60)                // pasó más de lo que dura un enlace de Real-Debrid
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [rig.stream("old1"), rig.stream("old2", size: "💾 3 GB", name: "T\n1080p")]]
        await rig.model.switchSource(to: old2.index)
        XCTAssertEqual(rig.http.calls.filter { $0.contains("/stream/series/") }.count, 2, "se volvió a pedir la lista antes de cambiar")
        XCTAssertEqual(rig.engine.loads.last?.start, 500)
    }

    // MARK: scrobble a Trakt (CEN-46)

    /// Un reproductor con Trakt conectado y su red falsa aparte, para contar lo que se le avisa.
    func traktRig(request: Bool = true) throws -> (rig: Rig, probe: FakeHTTP, log: ScrobbleLog) {
        let secrets = InMemorySecrets()
        secrets.set(SecretKey.traktTokens, #"{"access_token":"AT","refresh_token":"RT","expires_at":\#(1_760_000_000 + 86400)}"#)
        let probe = FakeHTTP()
        let trakt = Trakt(http: probe, secrets: secrets, clientID: "CID", clock: { Date(timeIntervalSince1970: 1_760_000_000) }, pause: { _ in })
        let log = ScrobbleLog()
        let rig = try Rig(trakt: trakt, scrobbleLog: log)
        rig.http.json["https://a.example/stream/series/tt0386676%3A1%3A1.json"] = ["streams": [rig.stream("a"), rig.stream("b", size: "💾 3 GB", name: "T\n1080p")]]
        for action in ["start", "pause", "stop"] { probe.json["https://api.trakt.tv/scrobble/\(action)"] = [:] }
        return (rig, probe, log)
    }

    /// El `progress` del primer aviso de esa acción (Trakt lo recibe como número: 50 o 50.5).
    func percent(_ probe: FakeHTTP, _ action: String) -> Double? {
        switch JSON.parse(probe.bodies("https://api.trakt.tv/scrobble/\(action)")[0])?["progress"] {
        case .double(let d)?: return d
        case .int(let i)?: return Double(i)
        default: return nil
        }
    }

    func scrobbles(_ probe: FakeHTTP) -> [String] { probe.calls.filter { $0.contains("/scrobble/") }.map { String($0.split(separator: "/").last!) } }

    func testStartIsNotSentUntilTheEngineActuallyPlays() async throws {
        let (rig, probe, _) = try traktRig()
        await rig.model.begin(rig.request())
        XCTAssertTrue(scrobbles(probe).isEmpty, "pedir el video no es verlo")
        await rig.model.handle(rig.playing(0, state: .loading))
        await rig.model.handle(rig.playing(0, state: .buffering))
        XCTAssertTrue(scrobbles(probe).isEmpty, "cargando o armando buffer tampoco")
        await rig.model.handle(rig.playing(12))
        XCTAssertEqual(scrobbles(probe), ["start"])
    }

    func testStartWaitsForTheDurationWhenTheEngineDoesNotKnowItYet() async throws {
        let (rig, probe, _) = try traktRig()
        var request = rig.request()
        request.meta = nil                              // sin ficha tampoco hay duración de respaldo
        await rig.model.begin(request)
        await rig.model.handle(rig.playing(5, duration: 0))
        XCTAssertTrue(scrobbles(probe).isEmpty, "sin duración no hay porcentaje")
        await rig.model.handle(rig.playing(9, duration: 1320))
        XCTAssertEqual(scrobbles(probe), ["start"], "en cuanto se sabe, se avisa")
        await rig.model.handle(rig.playing(10, duration: 1320))
        XCTAssertEqual(scrobbles(probe), ["start"], "una sola vez")
    }

    func testPausingSendsPauseAndResumingEvenThroughBufferingSendsStartAgain() async throws {
        let (rig, probe, _) = try traktRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(100))
        rig.clock.advance(1)
        await rig.model.handle(rig.playing(101, state: .paused))
        XCTAssertEqual(scrobbles(probe), ["start", "pause"])
        await rig.model.handle(rig.playing(101, state: .paused))             // el motor repite lo mismo: no se repite el aviso
        XCTAssertEqual(scrobbles(probe), ["start", "pause"])
        await rig.model.handle(rig.playing(101, state: .buffering))          // al reanudar un stream pasa por «cargando»
        await rig.model.handle(rig.playing(102))
        XCTAssertEqual(scrobbles(probe), ["start", "pause", "start"], "antes Trakt se quedaba en pausa")
    }

    func testClosingSendsStopWithTheRealPercentageOnlyOnce() async throws {
        let (rig, probe, log) = try traktRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(660))
        await rig.model.close()
        await rig.model.close()
        XCTAssertEqual(scrobbles(probe), ["start", "stop"])
        let progress = try XCTUnwrap(percent(probe, "stop"))
        XCTAssertEqual(progress, 50, accuracy: 0.1)
        XCTAssertEqual(log.status.last?.action, .stop)
        XCTAssertEqual(log.status.last?.title, "The Office T1 · E1")
    }

    func testFinishingAnEpisodeSendsStopNearOneHundredBeforeTheNextOnesStart() async throws {
        let (rig, probe, _) = try traktRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(100))
        rig.clock.advance(1)
        await rig.model.handle(rig.playing(1320, state: .ended))
        await rig.model.waitForTransition()
        XCTAssertEqual(scrobbles(probe).prefix(2), ["start", "stop"])
        let progress = try XCTUnwrap(percent(probe, "stop"))
        XCTAssertEqual(progress, 100, accuracy: 0.1)
    }

    func testAnotherSourceAnnouncesStartAgainWhereYouWere() async throws {
        let (rig, probe, _) = try traktRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(600))
        let other = try XCTUnwrap(rig.model.sourceChoices.first { $0.playbackURL?.absoluteString.contains("/b.mkv") == true })
        await rig.model.switchSource(to: other.index)
        await rig.model.handle(rig.playing(600, state: .loading))
        XCTAssertEqual(scrobbles(probe), ["start"])
        await rig.model.handle(rig.playing(601))
        XCTAssertEqual(scrobbles(probe), ["start", "start"], "la fuente nueva suena: Trakt recibe el avance donde va")
    }

    func testGoingToTheBackgroundSavesProgressButDoesNotClaimThatYouStopped() async throws {
        // El audio sigue sonando en segundo plano (UIBackgroundModes: audio), así que NO es un `stop`: Trakt lo marcaría visto a ≥ 80 %.
        let (rig, probe, _) = try traktRig()
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(1200))
        await rig.model.appDidEnterBackground()
        XCTAssertEqual(scrobbles(probe), ["start", "pause"], "una pausa, no un cierre: Trakt guarda dónde ibas por si iOS suspende la app")
        XCTAssertEqual(rig.library.entry("tt0386676")?.position, 1200, "en el teléfono sí se guarda")
    }
}

/// Un disparador para reintentos: quien espera se queda detenido hasta que la prueba lo abre.
actor RetryGate {
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var watchers: [CheckedContinuation<Void, Never>] = []
    private var isOpen = false
    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiting.append($0); for w in watchers { w.resume() }; watchers = [] }
    }
    func waitUntilSomeoneWaits() async {
        if !waiting.isEmpty { return }
        await withCheckedContinuation { watchers.append($0) }
    }
    func open() { isOpen = true; for w in waiting { w.resume() }; waiting = [] }
}
