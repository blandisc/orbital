import XCTest

/// «Toda pantalla lleva el cielo» (docs/ios-interfaz.md): una pantalla con título que vive en una pestaña o se abre encima
/// pone `Backdrop` detrás. Juegos (30 nov 2026) salía en blanco o negro liso y en claro sus tarjetas no se distinguían.
extension DesignRulesTests {
    func testEveryScreenHasTheSky() throws {
        let titled = #"\.dsNavigationTitle\(|\.dsInlineTitle\(|\.navigationTitle\(|navigationBarTitleDisplayMode"#
        // Las de dentro de una hoja llevan el vidrio de la hoja; una hoja abre su propio NavigationStack.
        let insideSheets: Set<String> = ["AdvancedFilterResults.swift", "DecideFilterPages.swift"]
        for file in try sources(["Screens"]) where !insideSheets.contains(file.name) {
            let text = file.lines.joined(separator: "\n")
            guard text.range(of: titled, options: .regularExpression) != nil, !text.contains("NavigationStack") else { continue }
            XCTAssertTrue(text.contains("Backdrop") || text.contains("backdropDeep"),
                          "\(file.name): una pantalla con título lleva el cielo (`.background(Backdrop())`)")
        }
        let games = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "GamesView.swift" }).lines.joined(separator: "\n")
        XCTAssertEqual(games.components(separatedBy: ".background(Backdrop())").count - 1, 2, "Juegos y cada consola llevan el cielo")
    }
}
