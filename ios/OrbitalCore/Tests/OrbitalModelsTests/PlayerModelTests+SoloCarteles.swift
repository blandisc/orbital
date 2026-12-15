import XCTest
import OrbitalCore
@testable import OrbitalModels

/// SI-A «Audio y subtítulos» (Fer, 14 dic 2026): «Solo carteles» es su propia opción. Lo que eliges se respeta en el siguiente
/// episodio, tocar un idioma pone los completos (nunca los carteles) y «Probar otra» y la lista de versiones no caen en ellos.
@MainActor
extension PlayerModelTests {
    private var signs: MediaTrack { MediaTrack(id: 13, kind: .subtitle, language: "spa", title: "Forzados", isForced: true) }

    /// Elegiste los carteles en el episodio 1: el 2 arranca con los carteles, no con los completos (la queja del 13 dic).
    func testSignsYouPickedComeBackNextEpisode() async throws {
        let rig = try nextEpisodeRig()
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [spa], subs: [subEn, subEs, signs], selectedAudio: 2, selectedSubtitle: 11))
        let pickedSigns = try XCTUnwrap(rig.model.signsVersion(language: "es"), "los carteles del video, aunque la lista los esconda")
        await rig.model.selectVersion(pickedSigns)
        XCTAssertEqual(SubtitlePicks(rig.kv).pick(metaID: "tt0386676")?.signs, true, "se recuerda que son solo carteles")
        await rig.model.handle(rig.playing(11, audio: [spa], subs: [subEn, subEs, signs], selectedAudio: 2, selectedSubtitle: 13))
        await rig.model.playEpisode("tt0386676:1:2"); await rig.model.waitForTransition()
        let mark = rig.engine.calls.count
        await rig.model.handle(rig.playing(0, audio: [spa], subs: [subEn, subEs, signs], selectedAudio: 2))
        XCTAssertEqual(rig.engine.calls.dropFirst(mark).last { $0.hasPrefix("sub ") }, "sub 13", "el episodio 2 con los carteles, no los completos")
    }

    /// Un audio sin idioma («und», muchos mkv): no se sabe si cambió, así que los carteles que elegiste vuelven en el
    /// siguiente episodio, como al reanudar (`keepsResumeSubtitle`). Revisión de f01870bbe, punto 1.
    func testSoloCartelesComeBackWhenTheAudioDoesNotSayItsLanguage() async throws {
        let und = MediaTrack(id: 2, kind: .audio, language: "und")
        XCTAssertTrue(SubtitleFilter.signsFit(savedAudio: "und", heard: "und", signs: "es"), "sin idioma ahora: se conservan")
        XCTAssertTrue(SubtitleFilter.signsFit(savedAudio: "spa", heard: nil, signs: "es"), "sin idioma ahora: se conservan")
        XCTAssertFalse(SubtitleFilter.signsFit(savedAudio: "spa", heard: "eng", signs: "es"), "con los dos idiomas y distintos, no")
        let rig = try nextEpisodeRig()
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [und], subs: [subEn, subEs, signs], selectedAudio: 2, selectedSubtitle: 11))
        await rig.model.selectVersion(try XCTUnwrap(rig.model.signsVersion(language: "es")))
        await rig.model.handle(rig.playing(11, audio: [und], subs: [subEn, subEs, signs], selectedAudio: 2, selectedSubtitle: 13))
        await rig.model.playEpisode("tt0386676:1:2"); await rig.model.waitForTransition()
        let mark = rig.engine.calls.count
        await rig.model.handle(rig.playing(0, audio: [und], subs: [subEn, subEs, signs], selectedAudio: 2))
        XCTAssertEqual(rig.engine.calls.dropFirst(mark).last { $0.hasPrefix("sub ") }, "sub 13", "con el mismo audio sin idioma, vuelven los carteles")
    }

    /// Elegiste los carteles en español sobre un latino sin etiqueta («und»); el episodio 2 suena en inglés etiquetado: los
    /// carteles no dicen lo que dice el inglés, así que no vuelven (revisión de 70e2a953b, punto 1). Con un guardado sin
    /// idioma, solo valen si ahora suena el idioma de los carteles o el tuyo.
    func testSoloCartelesPickedOnAnUnlabeledAudioStayOffOverEnglish() async throws {
        XCTAssertFalse(SubtitleFilter.signsFit(savedAudio: "und", heard: "eng", signs: "es"), "guardado sin idioma, ahora inglés: no")
        XCTAssertFalse(SubtitleFilter.signsFit(savedAudio: nil, heard: "eng", signs: "es"), "guardado de antes, ahora inglés: no")
        XCTAssertTrue(SubtitleFilter.signsFit(savedAudio: "und", heard: "spa", signs: "es"), "ahora suena el idioma de los carteles: sí")
        XCTAssertTrue(SubtitleFilter.signsFit(savedAudio: "und", heard: "eng", signs: "en"), "carteles en inglés sobre inglés: sí")
        XCTAssertFalse(SubtitleFilter.signsFit(savedAudio: "und", heard: "spa", signs: "en"), "carteles en inglés sobre el doblaje: no")
        let und = MediaTrack(id: 2, kind: .audio, language: "und")
        let rig = try nextEpisodeRig()
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [und], subs: [subEn, subEs, signs], selectedAudio: 2, selectedSubtitle: 11))
        await rig.model.selectVersion(try XCTUnwrap(rig.model.signsVersion(language: "es")))
        XCTAssertEqual(SubtitlePicks(rig.kv).pick(metaID: "tt0386676")?.audio, "und", "se guardó con el audio sin idioma")
        await rig.model.handle(rig.playing(11, audio: [und], subs: [subEn, subEs, signs], selectedAudio: 2, selectedSubtitle: 13))
        await rig.model.playEpisode("tt0386676:1:2"); await rig.model.waitForTransition()
        let mark = rig.engine.calls.count
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs, signs], selectedAudio: 1))
        XCTAssertFalse(rig.engine.calls.dropFirst(mark).contains("sub 13"), "con audio en inglés no vuelven los carteles en español")
    }

    /// Carteles en inglés elegidos sobre un audio sin idioma («und»); el episodio siguiente suena en inglés etiquetado: es el
    /// idioma de los carteles, así que vuelven. Antes la regla de los completos (`keepsResumeSubtitle`) pedía el mismo audio
    /// etiquetado y los tiraba, aunque `signsFit` dijera que sí (revisión de b670ad429, punto 1).
    func testSoloCartelesInEnglishPickedOnAnUnlabeledAudioComeBackOverEnglish() async throws {
        let signsEn = MediaTrack(id: 14, kind: .subtitle, language: "eng", title: "Forced", isForced: true)
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.model.subtitlePicks?.remember(metaID: "tt0386676", SubtitlePick(language: "en", audio: "und", signs: true))
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs, signsEn], selectedAudio: 1))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 14", "suena inglés: vuelven tus carteles en inglés")
    }

    /// Lo mismo al reanudar el episodio («Continuar»): carteles en inglés tuyos, guardados con un audio «und», y ahora suena
    /// inglés etiquetado (revisión de b670ad429, punto 1).
    func testSoloCartelesInEnglishResumeOverEnglishWhenTheSavedAudioHadNoLanguage() async throws {
        let signsEn = MediaTrack(id: 14, kind: .subtitle, language: "eng", title: "Forced", isForced: true)
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "und", title: nil),
                                                                          subtitle: .init(language: "eng", title: "Forced", chosen: true)), share: false)
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs, signsEn], selectedAudio: 1))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 14", "al reanudar, tus carteles en inglés sobre el inglés")
    }

    /// Carteles en inglés elegidos sobre un audio «und»; el siguiente episodio suena con el doblaje en español etiquetado: los
    /// carteles en inglés no dicen nada de ese doblaje, así que no vuelven, aunque el español sea tu idioma (revisión de
    /// 46de5e73c: «o el tuyo» los dejaba volver).
    func testSoloCartelesInEnglishPickedOnAnUnlabeledAudioStayOffOverTheSpanishDub() async throws {
        let signsEn = MediaTrack(id: 14, kind: .subtitle, language: "eng", title: "Forced", isForced: true)
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.model.subtitlePicks?.remember(metaID: "tt0386676", SubtitlePick(language: "en", audio: "und", signs: true))
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(0, audio: [spa], subs: [subEn, subEs, signsEn], selectedAudio: 2))
        XCTAssertFalse(rig.engine.calls.contains("sub 14"), "suena el doblaje en español: sin tus carteles en inglés")
    }

    /// Lo mismo al reanudar («Continuar») con el doblaje en español etiquetado (revisión de 46de5e73c).
    func testSoloCartelesInEnglishDoNotResumeOverTheSpanishDubWhenTheSavedAudioHadNoLanguage() async throws {
        let signsEn = MediaTrack(id: 14, kind: .subtitle, language: "eng", title: "Forced", isForced: true)
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "und", title: nil),
                                                                          subtitle: .init(language: "eng", title: "Forced", chosen: true)), share: false)
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [spa], subs: [subEn, subEs, signsEn], selectedAudio: 2))
        XCTAssertFalse(rig.engine.calls.contains("sub 14"), "al reanudar con el doblaje en español: sin tus carteles en inglés")
    }

    /// Con la app en inglés, los completos en inglés que elegiste oyendo japonés vuelven en un episodio doblado al español: el
    /// español no es tu idioma, así que no los vuelve sobrantes (revisión de 105580d57: «Este va bien» tomaba el español por tuyo).
    func testPickedEnglishVersionComesBackOverASpanishDubWhenTheAppIsInEnglish() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.uiLanguage = "en"; $0.audio = "es"; $0.subtitles = "es" }
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.model.subtitlePicks?.remember(metaID: "tt0386676", SubtitlePick(language: "en", audio: "jpn"))
        await rig.model.begin(rig.request(fromStart: true))
        await rig.model.handle(rig.playing(0, audio: [spa], subs: [subEn, subEs], selectedAudio: 2))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("sub ") }, "sub 10", "tus completos en inglés, no la regla")
    }

    /// Sin completos en ese idioma, tocarlo no vuelve a poner los carteles ni los guarda como elegidos: dice que no hay.
    func testTouchingALanguageWithoutFullSubtitlesKeepsWhatWasOn() async throws {
        let rig = try twoSources()
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [spa], subs: [subEn, signs], selectedAudio: 2, selectedSubtitle: 13))
        let mark = rig.engine.calls.count
        let found = await rig.model.chooseFullLanguage("es")
        XCTAssertFalse(found, "no hay completos en español: quien llama avisa")
        XCTAssertFalse(rig.engine.calls.dropFirst(mark).contains { $0.hasPrefix("sub ") || $0.hasPrefix("addsub") }, "no se toca nada")
        XCTAssertNil(SubtitlePicks(rig.kv).pick(metaID: "tt0386676"), "y no se guarda nada como elegido")
        XCTAssertTrue(rig.model.fullSubtitleVersions(language: "es").isEmpty)
    }

    /// Los carteles guardados con una descarga (`foreignOnly`) no cuentan como versión completa: ni en la lista, ni en
    /// «Probar otra».
    func testSavedSignsAreNotAFullVersion() async throws {
        let rig = try twoSources()
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        var request = rig.request()
        request.savedSubtitles = [SavedSubtitle(file: "subs/es-3.srt", language: "es", foreignOnly: true)]
        let savedSigns = MediaTrack(id: 14, kind: .subtitle, language: "spa", title: "es-3")
        await rig.model.begin(request)
        await rig.model.handle(rig.playing(10, audio: [eng], subs: [subEn, subEs, savedSigns], selectedAudio: 1, selectedSubtitle: 11))
        XCTAssertEqual(rig.model.fullSubtitleVersions(language: "es").map(\.id), ["track-11"], "solo la completa")
        XCTAssertEqual(rig.model.signsVersion(language: "es")?.id, "track-14", "los guardados son los carteles")
        let mark = rig.engine.calls.count
        await rig.model.tryAnotherVersion()
        XCTAssertFalse(rig.engine.calls.dropFirst(mark).contains("sub 14"), "«Probar otra» no cae en los carteles")
    }

    /// Elegiste los carteles en español oyendo latino; el episodio 2 suena en inglés: los carteles no dicen lo que dice el
    /// inglés, así que no vuelven solos (decide la regla). Revisión de f4d32c4c7, punto 1.
    func testSignsYouPickedStayOffWhenTheNextEpisodeSoundsInAnotherLanguage() async throws {
        let rig = try nextEpisodeRig()
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [spa], subs: [subEn, subEs, signs], selectedAudio: 2, selectedSubtitle: 11))
        await rig.model.selectVersion(try XCTUnwrap(rig.model.signsVersion(language: "es")))
        XCTAssertEqual(SubtitlePicks(rig.kv).pick(metaID: "tt0386676")?.signs, true)
        await rig.model.handle(rig.playing(11, audio: [spa], subs: [subEn, subEs, signs], selectedAudio: 2, selectedSubtitle: 13))
        await rig.model.playEpisode("tt0386676:1:2"); await rig.model.waitForTransition()
        let mark = rig.engine.calls.count
        await rig.model.handle(rig.playing(0, audio: [eng], subs: [subEn, subEs, signs], selectedAudio: 1))
        XCTAssertFalse(rig.engine.calls.dropFirst(mark).contains("sub 13"), "con audio en inglés no vuelven los carteles en español")
    }

    /// Mantener presionado el botón con un pick de carteles: con el mismo audio vuelven los carteles; con otro, no.
    func testHoldingTheButtonOnlyBringsSignsBackWithTheirAudio() async throws {
        let rig = try twoSources()
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        rig.settings.update { $0.audio = "es"; $0.subtitles = "es" }
        SubtitlePicks(rig.kv).remember(metaID: "tt0386676", SubtitlePick(language: "es", audio: "spa", signs: true))
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(10, audio: [eng], subs: [subEn, subEs, signs], selectedAudio: 1))
        await rig.model.handle(rig.playing(11, audio: [eng], subs: [subEn, subEs, signs], selectedAudio: 1))   // apagados
        rig.model.versionBeforeOff = nil
        var mark = rig.engine.calls.count
        await rig.model.toggleSubtitles(languages: ["es"])
        XCTAssertEqual(rig.engine.calls.dropFirst(mark).last { $0.hasPrefix("sub ") }, "sub 11", "oyendo inglés: los completos, no los carteles")
        // Lo de arriba guardó los completos como elegidos; vuelve el pick de carteles, ahora oyendo latino y con todo apagado.
        SubtitlePicks(rig.kv).remember(metaID: "tt0386676", SubtitlePick(language: "es", audio: "spa", signs: true))
        rig.model.subtitlePicks = SubtitlePicks(rig.kv)
        await rig.model.handle(rig.playing(20, audio: [spa], subs: [subEn, subEs, signs], selectedAudio: 2))
        rig.model.versionBeforeOff = nil
        mark = rig.engine.calls.count
        let same = await rig.model.toggleSubtitles(languages: ["es"])
        XCTAssertEqual(rig.engine.calls.dropFirst(mark).last { $0.hasPrefix("sub ") }, "sub 13")
        XCTAssertEqual(same?.id, "track-13", "con el audio con que los elegiste, vuelven los carteles")
    }
}
