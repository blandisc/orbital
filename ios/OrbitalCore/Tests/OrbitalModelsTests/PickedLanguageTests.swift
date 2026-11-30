import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Elegir una versión en el renglón de un idioma («Inglés» de una dual, «Solo este episodio») hace que suene ese idioma esa
/// vez, aunque la serie siga en español (Fernando, 29 nov 2026: la pastilla de «Continuar» decía 🇲🇽 y sonaba en español).
@MainActor
final class PickedLanguageTests: XCTestCase {
    let eng = MediaTrack(id: 1, kind: .audio, language: "eng"), spa = MediaTrack(id: 2, kind: .audio, language: "spa")

    func testTheLanguageOfTheRowYouPickedPlaysOnlyThisTime() async throws {
        let rig = try PlayerModelTests().twoSources()
        rig.settings.update { $0.audio = "es" }
        var request = rig.request()
        request.audioLanguage = "en"
        await rig.model.begin(request)
        await rig.model.handle(rig.playing(0, audio: [eng, spa], subs: [], selectedAudio: 2))
        XCTAssertTrue(rig.engine.calls.contains("audio 1"), "suena el inglés que elegiste: \(rig.engine.calls)")
        XCTAssertEqual(rig.titlePrefs.languages(for: "tt0386676", settings: rig.settings.value).prefs.audio, "es",
                       "la serie sigue en español: era solo este episodio")
    }

    func testWithoutAPickedLanguageTheSeriesLanguagePlays() async throws {
        let rig = try PlayerModelTests().twoSources()
        rig.settings.update { $0.audio = "es" }
        await rig.model.begin(rig.request())
        await rig.model.handle(rig.playing(0, audio: [eng, spa], subs: [], selectedAudio: 1))
        XCTAssertTrue(rig.engine.calls.contains("audio 2"), "sin elegir idioma, el de la serie")
    }

    /// Ya lo viste en español (lo recuerda «Continuar»): el renglón «Inglés» gana en el audio; los subtítulos de entonces se quedan.
    func testThePickedLanguageBeatsWhatContinueRemembers() async throws {
        let rig = try PlayerModelTests().twoSources()
        rig.settings.update { $0.audio = "es" }
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", audio: .init(language: "spa"),
                                                                          subtitle: .init(off: true)))
        var request = rig.request()
        request.audioLanguage = "en"
        await rig.model.begin(request)
        await rig.model.handle(rig.playing(0, audio: [eng, spa], subs: [], selectedAudio: 2))
        XCTAssertEqual(rig.engine.calls.last { $0.hasPrefix("audio ") }, "audio 1", "al final suena el inglés: \(rig.engine.calls)")
    }

    /// «Solo este episodio»: el siguiente (automático o desde «Episodios») vuelve al idioma de la serie.
    func testTheNextEpisodeGoesBackToTheSeriesLanguage() async throws {
        let rig = try PlayerModelTests().nextEpisodeRig()
        var request = rig.request()
        request.audioLanguage = "en"
        await rig.model.begin(request)
        await rig.model.handle(rig.playing(10))
        await rig.model.playEpisode("tt0386676:1:2")
        await rig.model.waitForTransition()
        XCTAssertNil(rig.model.request?.audioLanguage, "el siguiente episodio ya no lleva el idioma de «solo este»")
        XCTAssertEqual(rig.model.request?.videoID, "tt0386676:1:2")
    }
}
