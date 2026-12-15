import XCTest
import OrbitalCore
@testable import OrbitalModels

/// SI-A «Oyes y lees» (Fer, 14 dic 2026): «Solo carteles» es su propia opción. Lo que eliges se respeta en el siguiente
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
}
