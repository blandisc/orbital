import XCTest

/// En el iPhone Duo abierto nada cae en el pliegue (Fernando, 30 nov 2026: «una app súper checada… que haga sentido respecto a
/// este nuevo form factor»). Las cuadrículas a lo ancho de la ventana (Buscar, Biblioteca, tus listas, los canales, los
/// resultados) se arman con `DS.Fold`: la mitad de las columnas en cada pantalla y la bisagra entre las dos de en medio.
/// Regla en `docs/ios-interfaz.md` § «iPhone Duo».
extension DesignRulesTests {
    func testGridsSplitAtTheDuoFold() throws {
        // Lo que nunca va a lo ancho del Duo: dentro de una hoja o una columna (los filtros, el avatar, los ajustes, las
        // acciones de la ficha), adornos de las lecciones, el calendario (siete días no se parten), el mosaico de una portada,
        // la bienvenida. Juegos lo adopta su propia sesión (30 nov 2026: rehace la pestaña en `GamesHome`).
        let inside = ["StoryScenes", "Collections.swift", "Deck.swift", "SettingsParts", "AdvancedFilterEditors", "Onboarding/",
                      "ReleaseCalendar", "TitleView.swift", "/Games/"]
        let loose = try sources().filter { f in !inside.contains { f.path.contains($0) } }.flatMap { f in
            f.lines.filter { $0.contains("LazyVGrid(columns:") && !$0.contains("Fold") && !$0.contains("fold") && !$0.contains("pairColumns") }
                .map { "\(f.path): \($0.trimmingCharacters(in: .whitespaces))" }
        }
        XCTAssertEqual(loose, [], "Una cuadrícula a lo ancho sin DS.Fold: en el Duo abierto una columna cae en el pliegue")
    }
}
