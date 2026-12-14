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
}
