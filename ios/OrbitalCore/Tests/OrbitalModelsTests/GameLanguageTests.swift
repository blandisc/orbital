import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// La ficha de los juegos que manda la TV llega en el idioma de fichas del iPhone (Ajustes › Idiomas › «Títulos y sinopsis»;
/// sin elegir, el de la app), igual que las de películas y series. Cambiarlo cambia la siguiente lista, sin reiniciar.
@MainActor
final class GameLanguageTests: XCTestCase {
    func testTheTVIsAskedInTheMetadataLanguage() throws {
        let rig = try ServicesRig(edition: .ultra)
        rig.secrets.set(SecretKey.orbitalToken, "secreto")
        rig.services.settings.update { $0.orbitalEnabled = true; $0.orbitalAddress = "tv.example"; $0.uiLanguage = "es"; $0.metadataLanguage = nil }
        XCTAssertEqual(rig.services.orbital.metadataLanguage, "es", "sin elegir: el de la app")
        rig.services.settings.update { $0.metadataLanguage = "en" }
        XCTAssertEqual(rig.services.orbital.metadataLanguage, "en")
    }
}
