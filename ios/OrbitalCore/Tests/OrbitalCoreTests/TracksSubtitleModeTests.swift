import XCTest
@testable import OrbitalCore

/// Regla (26 nov 2026): con el audio en tu idioma, o en el de los subtítulos que pediste, solo los forzados. Igual en la TV
/// (`tests/test_player.py::test_audio_in_your_language_starts_without_subtitles`).
final class TracksSubtitleModeTests: XCTestCase {
    func testAudioInYourLanguageNeedsOnlyForced() {
        XCTAssertEqual(TrackChooser.modeFor(.language("en"), audioLanguage: "es", home: "es"), .forced, "Mario en español, subtítulos en inglés")
        XCTAssertEqual(TrackChooser.modeFor(.language("es"), audioLanguage: "spa", home: "es"), .forced, "español con subtítulos en español")
        XCTAssertEqual(TrackChooser.modeFor(.language("es"), audioLanguage: "en", home: "es"), .language("es"), "inglés: sí")
        XCTAssertEqual(TrackChooser.modeFor(.language("en"), audioLanguage: "en", home: "es"), .language("en"), "inglés con subtítulos en inglés: los pediste (29 nov)")
        XCTAssertEqual(TrackChooser.modeFor(.off, audioLanguage: "ja", home: "es"), .off)
    }

    func testResumeSubtitlesOnlyComeBackWithTheAudioTheyWentWith() {
        func keeps(_ sub: String, _ saved: String?, _ now: String?, chosen: Bool = true) -> Bool {
            TrackChooser.keepsResumeSubtitle(subtitle: sub, savedAudio: saved, nowAudio: now, chosen: chosen, home: "es")
        }
        XCTAssertFalse(keeps("spa", "eng", "es-419"), "inglés → latino: sobran")
        XCTAssertFalse(keeps("spa", nil, "spa"), "sin saber con qué audio: sobran")
        XCTAssertTrue(keeps("spa", "spa", "es"), "español con español: los pusiste tú")
        XCTAssertFalse(keeps("spa", "spa", "es", chosen: false), "español con español que puso el motor (13 dic): sobran")
        XCTAssertTrue(keeps("spa", "eng", "eng"), "inglés con español: se quedan")
        XCTAssertTrue(keeps("spa", "eng", nil), "no se sabe qué suena: se quedan")
        XCTAssertFalse(keeps("eng", "eng", "es-419"), "inglés con inglés → latino: en tu idioma, sin completos")
        XCTAssertTrue(keeps("eng", "spa", "es", chosen: true), "los pusiste tú con español: se respetan")
        XCTAssertTrue(keeps("spa", "lat", "es-419"), "pusiste español con audio «lat» (latino, no latín): se respetan")
    }

    /// Lo que se le pide al motor antes de abrir (lo enciende solo): la misma regla (13 dic 2026).
    func testSubtitlesAskedAtLoadFollowTheSameRule() {
        func ask(_ resumed: String? = nil, _ resumedAudio: String? = nil, chosen: Bool = true, setting: String, forced: Bool = false, audio: String?) -> [String] {
            TrackChooser.subtitlesAtLoad(resumed: resumed, resumedAudio: resumedAudio, chosen: chosen, setting: setting, onlyForced: forced, audio: audio, home: "es")
        }
        XCTAssertEqual(ask(setting: "es", audio: "es-419"), [], "latino: sin subtítulos en español")
        XCTAssertEqual(ask(setting: "en", audio: "es"), [], "español: ni los de inglés")
        XCTAssertEqual(ask(setting: "es", audio: "en"), ["es"], "inglés: los tuyos")
        XCTAssertEqual(ask(setting: "es", forced: true, audio: "en"), [], "solo carteles: el motor no los elige")
        XCTAssertEqual(ask("spa", "eng", setting: "es", audio: "es-419"), [], "los de cuando sonaba inglés, no")
        XCTAssertEqual(ask("spa", "spa", setting: "es", audio: "es"), ["spa"], "los pusiste tú con español: sí")
        XCTAssertEqual(ask("spa", "spa", chosen: false, setting: "es", audio: "es"), [], "los puso el motor con español: no")
        XCTAssertEqual(ask(setting: "es", audio: nil), ["es"], "sin saber qué suena: los de Ajustes")
    }

    /// «lat» en una pista de audio es latino (antes se leía como latín y la regla no sabía que sonaba español).
    func testLatTagIsLatinoNotLatin() {
        XCTAssertEqual(SubtitleLanguage.code("lat"), "es")
        XCTAssertEqual(TrackChooser.modeFor(.language("es"), audioLanguage: SubtitleLanguage.code("lat") ?? "", home: "es"), .forced)
    }

    /// «und», «zxx», «mul» y «mis» no son un idioma (el sistema los devolvía tal cual).
    /// TMDB dice «cn» para el chino de Hong Kong: el original es «zh», y la pista en cantonés («yue») que no elegiste es ese
    /// original (revisión 11).
    func testCnOriginalIsChineseLikeACantoneseTrack() {
        XCTAssertEqual(TitleOrigin(language: "cn").originalCode, "zh")
        XCTAssertEqual(TitleOrigin(language: "jpn").originalCode, "ja")
        let yue = ResumeChoice.Track(language: "yue", title: nil, chosen: false)
        XCTAssertNotNil(TrackChooser.resumeAudio(yue, titleAudio: "es", original: TitleOrigin(language: "cn").originalCode, sameEpisode: false))
        XCTAssertNotNil(TrackChooser.resumeAudio(yue, titleAudio: "es", original: "cn", sameEpisode: false))
    }

    func testUndeterminedTagsAreNoLanguage() {
        for tag in ["und", "zxx", "mul", "mis", "UND"] { XCTAssertNil(SubtitleLanguage.code(tag), tag) }
        // Los de tres letras que traduce el sistema (no los de `aliases`) y los que no tienen de dos.
        XCTAssertEqual(SubtitleLanguage.code("jpn"), "ja")
        XCTAssertEqual(SubtitleLanguage.code("fra"), "fr")
        XCTAssertEqual(SubtitleLanguage.code("deu"), "de")
        XCTAssertEqual(SubtitleLanguage.code("zho"), "zh")
        for real in ["yue", "fil", "haw", "chr", "grc", "gsw"] { XCTAssertEqual(SubtitleLanguage.code(real), real, "\(real) es un idioma") }
        XCTAssertEqual(SubtitleLanguage.code("tgl"), "tl")
        XCTAssertEqual(SubtitleLanguage.code("cmn"), "zh")
        XCTAssertNil(SubtitleLanguage.code("xyz"))
    }

    /// El audio de la película antes que el descriptivo o los comentarios, aunque esos vengan primero o marcados de fábrica.
    func testMainAudioBeforeCommentaryOrDescriptive() {
        let commentary = MediaTrack(id: 1, kind: .audio, language: "eng", title: "Director", isDefault: true, isCommentary: true)
        let described = MediaTrack(id: 2, kind: .audio, language: "spa", title: "Audio descriptivo")
        let main = MediaTrack(id: 3, kind: .audio, language: "eng", title: "English")
        let latino = MediaTrack(id: 4, kind: .audio, language: "spa", title: "Latino")
        XCTAssertEqual(TrackChooser.audio([commentary, main], language: "en")?.id, 3)
        XCTAssertEqual(TrackChooser.audio([described, latino, main], language: "es", latin: true)?.id, 4)
        XCTAssertEqual(TrackChooser.audio([described, main], language: "fr")?.id, 3, "sin tu idioma: la de la película")
        XCTAssertEqual(TrackChooser.audio([commentary], language: "en")?.id, 1, "si solo hay esa, esa")
    }

    /// Revisión 7: una sola forma de saber el idioma. «jpn» es «ja» al elegir pista, «latino» es latino y el título recuerda
    /// cualquier idioma de audio (antes solo español e inglés).
    func testEveryLanguageCodeMeansTheSameEverywhere() {
        let jpn = MediaTrack(id: 3, kind: .audio, language: "jpn"), yue = MediaTrack(id: 4, kind: .audio, language: "yue")
        XCTAssertTrue(TrackChooser.matches(jpn, "ja"))
        XCTAssertTrue(TrackChooser.matches(yue, "yue"))
        XCTAssertFalse(TrackChooser.matches(jpn, "es"))
        XCTAssertEqual(TrackChooser.audio([MediaTrack(id: 2, kind: .audio, language: "spa"), jpn], language: "ja")?.id, 3)
        XCTAssertEqual(TrackChooser.audioCode(MediaTrack(id: 1, kind: .audio, language: "latino")), "es-419")
        let prefs = TitlePreferences(InMemoryKeyValueStore())
        prefs.remember(metaID: "tt1", audioTrack: "jpn")
        XCTAssertEqual(prefs.languages(for: "tt1", settings: AppSettings()).prefs.audio, "ja")
        prefs.remember(metaID: "tt2", audioTrack: "yue")
        XCTAssertEqual(prefs.languages(for: "tt2", settings: AppSettings()).prefs.audio, "zh", "el cantonés, como lo conocen las versiones")
    }
}
