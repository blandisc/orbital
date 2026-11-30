import XCTest

/// «Suena el idioma del renglón que tocaste» (`docs/ios-interfaz.md`, 29 nov 2026): ver aquí, en Mi media o mandarlo a la TV
/// llevan el idioma de la versión elegida (`Source.pickedLanguage`); antes sonaba el de la serie aunque eligieras «Inglés».
extension DesignRulesTests {
    func testEveryWayToPlayAChosenVersionCarriesItsLanguage() throws {
        let files = ["ios/App/Sources/Screens/TitleView+Acciones.swift", "ios/App/Sources/Screens/MiMediaView.swift",
                     "ios/App/Sources/App/AppEnvironment+Orbital.swift"]
        for file in files {
            let text = try String(contentsOf: repo.appendingPathComponent(file), encoding: .utf8)
            XCTAssertTrue(text.contains("pickedLanguage"), "\(file): la versión elegida lleva su idioma")
        }
        let sheet = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Screens/SourcesSheet.swift"), encoding: .utf8)
        XCTAssertTrue(sheet.contains("source.pickedLanguage = code"), "el renglón que tocaste dice el idioma")
    }
}
