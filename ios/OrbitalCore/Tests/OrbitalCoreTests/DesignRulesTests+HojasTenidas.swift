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
        // En los archivos del reproductor, ningún vidrio que no sea un círculo o una cápsula (los botones): una hoja con su
        // propio glassEffect, se escriba como se escriba, quedaría sin teñir.
        let player = files.filter { $0.name.hasPrefix("PlayerScreen") || $0.name.hasPrefix("SubtitlePanel") || $0.name.hasPrefix("SubtitleSync")
            || ["EpisodesPanel.swift", "ChoiceSheet.swift", "AllSourcesList.swift", "VersionList.swift"].contains($0.name) }
        check(hits(#"glassEffect\((?![^\n]*in: (Circle|Capsule)\(\))"#, in: player),
              "Una hoja del reproductor sin teñir: usa .playerSheetGlass(in:)")
        // El color tiñe el vidrio mismo (llega a la orilla: la regla del vidrio teñido), y lo pone el reproductor con el arte.
        let piece = try text("PlayerSheetGlass.swift")
        XCTAssertTrue(piece.contains(".regular.tint($0.glass.opacity(PlayerSheetTint.alpha))"), "El vidrio se tiñe con .tint, no con un relleno debajo")
        XCTAssertTrue(try text("PlayerScreen.swift").contains(".playerSheetTint(art: current.poster)") && piece.contains(".environment(\\.playerSheetTint, Demo.sheetHue.map { ArtColors.sheetColors(hue: $0) } ?? tint.colors?.sheet)"),
                      "El reproductor pone el color de lo que ves")
        // Lo elegido: el relleno turquesa suave vive solo en la pieza (es la tercera excepción de «el turquesa no pinta fondos»).
        XCTAssertTrue(try text("SubtitlePanel+Rows.swift").contains(".playerSheetSelected(selected)"), "Lo elegido de «Audio y subtítulos», en turquesa")
        XCTAssertTrue(try text("EpisodesPanel.swift").contains(".playerSheetSelected(now)"), "El episodio que suena, en turquesa")
        XCTAssertTrue(try text("AllSourcesList.swift").contains(".playerSheetSelected(currentIsPlaying && source.index == current)")
                      && text("PlayerScreen+Panel.swift").contains("selected: option.id == model.source?.index && playingCode == row.code"),
                      "«Versión»: la que ves, con el relleno de lo elegido")
        XCTAssertTrue(piece.contains(".environment(\\.inPlayerSheet, true)") && piece.contains("on && inSheet ?"),
                      "Fuera de una hoja del reproductor (Ajustes, el control remoto), lo elegido no se rellena")
        let fill = files.filter { $0.lines.joined(separator: "\n").contains("PlayerSheetTint.selectedAlpha") }.map(\.name)
        XCTAssertEqual(fill, ["PlayerSheetGlass.swift"], "El relleno turquesa de lo elegido solo en la pieza")
    }
}
