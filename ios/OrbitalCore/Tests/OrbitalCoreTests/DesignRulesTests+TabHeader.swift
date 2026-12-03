import XCTest

/// Todas las pestañas llevan el mismo encabezado y los ajustes de cada sección viven en Ajustes (EJ-B · AJ-A, Fernando, 3 dic
/// 2026: «la parte de arriba debería ser la misma también en juegos… sus ajustes deberían estar dentro de los ajustes»).
/// Juegos era la única pestaña sin tu foto: traía descargas, «Elegir por mí» y un engrane con «Ajustes de juegos».
extension DesignRulesTests {
    func testEveryTabHasTheSameHeaderAndSettingsLiveInSettings() throws {
        let files = try sources(["Screens", "Design"])
        // La raíz de cada pestaña pone tu foto arriba a la derecha (abre Ajustes).
        let roots = ["HomeHeader.swift", "HomeView+BarHeader.swift", "BrowseView.swift", "ListsView.swift", "GamesHome.swift"]
        for name in roots {
            let text = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)").lines.joined(separator: "\n")
            XCTAssertTrue(text.contains("ProfileButton("), "\(name): la pestaña lleva tu foto arriba a la derecha (`ProfileButton`)")
            // Un engrane solo lleva a Ajustes mismos (un aviso vacío con «Abrir Ajustes»), nunca a ajustes propios de la pestaña.
            let gears = text.components(separatedBy: "\n").filter { $0.contains("systemImage: \"gearshape\")") && !$0.contains("SettingsRoute()") }
            XCTAssertEqual(gears, [], "\(name): sin engrane propio; sus ajustes van en Ajustes")
        }
        var offenders: [String] = []
        for source in files {
            for (i, line) in source.lines.enumerated() {
                let code = line.components(separatedBy: "//").first ?? line
                // Un camino propio a los ajustes de una sección («GamesSettingsRoute») en vez de una página de Ajustes.
                if code.range(of: #"\b[A-Z]\w*SettingsRoute\b"#, options: .regularExpression) != nil {
                    offenders.append("\(source.name):\(i + 1) ajustes propios de una sección (van como página de `SettingsPage`)")
                }
            }
        }
        XCTAssertEqual(offenders, [], "Ajustes de cada sección dentro de Ajustes")
        // Ajustes › Juegos existe solo donde está la pestaña Juegos.
        let settings = try XCTUnwrap(files.first { $0.name == "SettingsView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(settings.contains("if GamesTab.isOn {\n                SettingsLink(.games)"), "el renglón «Juegos» solo con la pestaña Juegos")
    }
}
