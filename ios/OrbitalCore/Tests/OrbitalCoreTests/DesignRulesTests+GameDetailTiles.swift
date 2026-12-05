import XCTest

/// La ficha de un juego se arma como la de una película (JD-C, Fernando, 4 dic 2026): «Jugar» blanco arriba y una sola fila de
/// cuatro tarjetas con nombre (Favorito, Partidas, Más, Bajar; OD-B: OneDrive vive en «Más»), con las mismas piezas de la película (`ActionTileRow` y
/// `ActionTileLabel`), sin botones redondos.
extension DesignRulesTests {
    func testGameDetailUsesTheSameActionTilesAsAMovie() throws {
        let files = try sources(["Screens"])
        let detail = try XCTUnwrap(files.first { $0.name == "GameDetailView.swift" }).lines.joined(separator: "\n")
        let title = try XCTUnwrap(files.first { $0.name == "TitleView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(title.contains("ActionTileRow {"), "la película usa `ActionTileRow`")
        XCTAssertTrue(detail.contains("ActionTileRow {"), "la ficha del juego usa la misma fila de tarjetas que la película")
        for name in ["Favorito", "Partidas", "Más", "Bajar"] {
            XCTAssertTrue(detail.contains("ActionTileLabel(title: Text(\"\(name)\")"), "falta la tarjeta «\(name)»")
        }
        // OD-B: OneDrive no es una tarjeta (la TV lo guarda sola; la tarjeta parecía un paso por hacer): su ajuste va dentro de «Más».
        XCTAssertFalse(detail.contains("title: Text(verbatim: \"OneDrive\")"), "volvió una tarjeta «OneDrive» a la fila de acciones")
        XCTAssertFalse(detail.contains("oneDriveTitle"), "volvió una tarjeta «OneDrive» a la fila de acciones")
        XCTAssertTrue(detail.contains("Button(\"No guardar en OneDrive\"") && detail.contains("Button(\"Guardar en OneDrive\""), "«Más» lleva «No guardar / Guardar en OneDrive»")
        XCTAssertFalse(detail.contains("DSMoreMenu(tile: true)"), "«Más» es el menú de la fila, no el de los tres puntos")
    }
}
