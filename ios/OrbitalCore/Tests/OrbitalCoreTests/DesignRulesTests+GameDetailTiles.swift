import XCTest

/// La ficha de un juego se arma como la de una película (JD-C, Fernando, 4 dic 2026): «Jugar» blanco arriba y una sola fila de
/// cuatro tarjetas con nombre (Favorito, Partidas, OneDrive, Bajar), con las mismas piezas de la película (`ActionTileRow` y
/// `ActionTileLabel`), sin botones redondos ni un «Más» dentro de la fila.
extension DesignRulesTests {
    func testGameDetailUsesTheSameActionTilesAsAMovie() throws {
        let files = try sources(["Screens"])
        let detail = try XCTUnwrap(files.first { $0.name == "GameDetailView.swift" }).lines.joined(separator: "\n")
        let title = try XCTUnwrap(files.first { $0.name == "TitleView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(title.contains("ActionTileRow {"), "la película usa `ActionTileRow`")
        XCTAssertTrue(detail.contains("ActionTileRow {"), "la ficha del juego usa la misma fila de tarjetas que la película")
        for name in ["Favorito", "Partidas", "OneDrive", "Bajar"] {
            XCTAssertTrue(detail.contains("ActionTileLabel(title: Text(\"\(name)\")") || detail.contains("ActionTileLabel(title: Text(verbatim: \"\(name)\")")
                          || (name == "OneDrive" && detail.contains("ActionTileLabel(title: Self.oneDriveTitle(")),   // JF-B: su nombre cambia mientras sube
                          "falta la tarjeta «\(name)»")
        }
        XCTAssertFalse(detail.contains("DSMoreMenu(tile: true)"), "la fila son cuatro tarjetas con nombre, sin «Más»")
    }
}
