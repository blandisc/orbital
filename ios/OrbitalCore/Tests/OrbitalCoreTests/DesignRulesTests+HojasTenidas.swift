import XCTest

/// CL-C (Fer, 14 dic 2026: «un poco más de color, de diferentes colores… con tu sensibilidad artística»): las hojas sobre el
/// video se tiñen del color de lo que ves y lo elegido va en turquesa. Una sola pieza (`PlayerSheetGlass.swift`) lo hace, para
/// que la pausa de los juegos la use igual; el AA del texto lo mide `PlayerSheetTintTests`.
extension DesignRulesTests {
    func testPlayerSheetsWearTheColorOfWhatYouWatch() throws {
        let files = try sources(["Design", "Screens"])
        func text(_ name: String) throws -> String { try XCTUnwrap(files.first { $0.name == name }, name).lines.joined(separator: "\n") }
        // Todas las hojas del reproductor usan el vidrio teñido; ninguna arma el suyo.
        for name in ["SubtitlePanel+Dock.swift", "EpisodesPanel.swift", "SubtitleSync.swift", "PlayerScreen+Panel.swift", "ChoiceSheet.swift"] {
            XCTAssertTrue(try text(name).contains(".playerSheetGlass(in: RoundedRectangle(cornerRadius: DS.PlayerPanel.radius"), "\(name): vidrio teñido")
        }
        XCTAssertTrue(try text("PlayerScreen+Controles.swift").contains("moreMenu(model).playerSheetGlass(in: glass)"), "El «⋯» (velocidad), teñido")
        check(hits(#"glassEffect\(\.regular, in: RoundedRectangle\(cornerRadius: DS\.PlayerPanel\.radius"#, in: files),
              "Una hoja del reproductor sin teñir: usa .playerSheetGlass(in:)")
        // El color tiñe el vidrio mismo (llega a la orilla: la regla del vidrio teñido), y lo pone el reproductor con el arte.
        let piece = try text("PlayerSheetGlass.swift")
        XCTAssertTrue(piece.contains(".regular.tint($0.opacity(PlayerSheetTint.alpha))"), "El vidrio se tiñe con .tint, no con un relleno debajo")
        XCTAssertTrue(try text("PlayerScreen.swift").contains(".playerSheetTint(art: current.poster)") && piece.contains(".environment(\\.playerSheetTint, Self.demoTint ?? tint.colors?.sheet)"),
                      "El reproductor pone el color de lo que ves")
        // Lo elegido: el relleno turquesa suave vive solo en la pieza (es la tercera excepción de «el turquesa no pinta fondos»).
        XCTAssertTrue(try text("SubtitlePanel+Rows.swift").contains(".playerSheetSelected(selected)"), "Lo elegido de «Audio y subtítulos», en turquesa")
        XCTAssertTrue(try text("EpisodesPanel.swift").contains(".playerSheetSelected(now)"), "El episodio que suena, en turquesa")
        let fill = files.filter { $0.lines.joined(separator: "\n").contains("PlayerSheetTint.selectedAlpha") }.map(\.name)
        XCTAssertEqual(fill, ["PlayerSheetGlass.swift"], "El relleno turquesa de lo elegido solo en la pieza")
    }
}
