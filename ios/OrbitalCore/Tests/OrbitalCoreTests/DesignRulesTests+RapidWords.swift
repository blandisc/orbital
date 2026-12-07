import XCTest

/// Regla (7 dic 2026): Orbital hace el modo rápido sola, así que lo que ves en Juegos no te manda a otra app. StikDebug se
/// nombra solo donde de verdad hace falta: cuando falta en el iPhone y no hay modo rápido de Orbital, su botón de respaldo
/// y la pista de dónde sacar el archivo al importarlo. LocalDevVPN no se nombra nunca.
extension DesignRulesTests {
    func testGamesTextDoesNotSendYouToOtherApps() throws {
        let files = try sources(["Screens/Games"])
        var hits: [String] = []
        for file in files {
            for line in file.lines {
                let code = line.components(separatedBy: "//").first ?? line
                guard code.contains("\"") else { continue }
                if code.contains("LocalDevVPN") { hits.append("\(file.name): \(line)") }
                if code.range(of: "\"[^\"]*StikDebug[^\"]*\"", options: .regularExpression) != nil { hits.append(file.name) }
            }
        }
        XCTAssertEqual(hits.sorted(), ["GameLaunchView.swift", "RapidModeSettings.swift", "RapidModeSettings.swift"],
                       "un texto nuevo en Juegos manda a StikDebug o a LocalDevVPN; Orbital lo resuelve sola")
    }
}
