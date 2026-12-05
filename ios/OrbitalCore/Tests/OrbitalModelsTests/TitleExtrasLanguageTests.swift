import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Fer, 5 dic 2026: con la app en inglés, el lema de Yellowjackets salía en español («La verdad dolerá»). Lo de la ficha
/// rica (lema, «Más como esto», saga, tráiler) se pide a TMDB en el idioma de los títulos, no en el es-MX de siempre.
@MainActor
final class TitleExtrasLanguageTests: XCTestCase {
    func testTheTaglineFollowsTheTitleLanguage() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        SettingsModel(rig.services).update { $0.uiLanguage = "en" }
        rig.http.prefix["https://api.themoviedb.org/3/find/tt9000001"] = ["tv_results": [["id": 777]]]
        rig.http.prefix["https://api.themoviedb.org/3/tv/777?append_to_response"] = ["tagline": "Truth will hurt", "name": "Yellowjackets"]
        let title = TitleModel(rig.services, kind: "series", metaID: "tt9000001")
        await title.loadExtras()
        let asked = rig.http.calls.filter { $0.hasPrefix("https://api.themoviedb.org/3/tv/777?") }
        XCTAssertFalse(asked.isEmpty, "pidió la ficha rica")
        XCTAssertTrue(asked.allSatisfy { $0.contains("language=en-US") && !$0.contains("es-MX") }, "en inglés: \(asked)")
        XCTAssertEqual(title.extras?.tagline, "Truth will hurt")
    }
}
