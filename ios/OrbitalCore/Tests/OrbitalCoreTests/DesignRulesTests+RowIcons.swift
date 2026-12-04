import XCTest

/// Los íconos de un renglón miden lo mismo (Fernando, 3 dic 2026: «el icono de juegos en ajustes está desalineado los
/// demás»). El control de «Juegos» y la pieza de «Complementos» son más anchos que los demás símbolos: con la letra se
/// salían de su lugar y se veían más grandes. Todos van en la misma caja y se achican para caber.
extension DesignRulesTests {
    func testRowIconsShareOneBox() throws {
        let row = try XCTUnwrap(try sources(["Design"]).first { $0.name == "DSRow.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(row.contains(".resizable().scaledToFit()"), "el ícono de un renglón se achica para caber en su caja")
        XCTAssertTrue(row.contains("maxWidth: iconWidth, maxHeight: glyph"), "la caja del ícono tiene ancho y alto")
    }

    /// «Cuando picas iniciar un juego sin querer… un botoncito de cancelar» (Fernando, 3 dic 2026): el telón trae «Cancelar» y
    /// cerrarlo de verdad no abre nada (antes la espera iba con `try?` y el juego se abría igual).
    func testGameLaunchCanBeCancelled() throws {
        let launch = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "GameLaunchView.swift" }).lines
        XCTAssertTrue(launch.contains { $0.contains("Text(\"No abrir\")") }, "el telón de un juego trae «No abrir» (como la TV)")
        XCTAssertFalse(launch.contains { $0.contains("try? await Task.sleep(for: DS.Games.curtain)") },
                       "la espera del telón se corta al cancelar (sin try?)")
        XCTAssertTrue(launch.contains { $0.contains("guard !Task.isCancelled") }, "cancelado, no se abre la app del juego")
    }
}
