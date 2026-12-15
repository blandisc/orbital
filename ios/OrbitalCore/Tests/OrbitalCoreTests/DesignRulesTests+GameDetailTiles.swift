import XCTest

/// La ficha de un juego se arma como la de una película (JD-C, Fernando, 4 dic 2026): «Jugar» blanco arriba y una sola fila de
/// cuatro tarjetas con nombre, con las mismas piezas de la película (`ActionTileRow` y `ActionTileLabel`), sin botones redondos.
/// JL-B (Fer, 15 dic 2026): Favorito · Ajustes para jugar · Más · Bajar (o En el iPhone); OD-B: OneDrive vive en «Más», y
/// «Abrir en …» también, así que «Más» sale siempre. Una sola puerta a tus partidas: la tarjeta «Tu partida» bajo el resumen
/// (antes una tarjeta «Partidas» y un renglón que abrían la misma hoja).
extension DesignRulesTests {
    func testGameDetailUsesTheSameActionTilesAsAMovie() throws {
        let files = try sources(["Screens"])
        let detail = try XCTUnwrap(files.first { $0.name == "GameDetailView.swift" }).lines.joined(separator: "\n")
        let title = try XCTUnwrap(files.first { $0.name == "TitleView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(title.contains("ActionTileRow {"), "la película usa `ActionTileRow`")
        XCTAssertTrue(detail.contains("ActionTileRow(wraps: true) {"), "la ficha del juego usa la misma fila de tarjetas que la película")
        for name in ["Favorito", "Ajustes para jugar", "Más", "Bajar", "En el iPhone"] {
            XCTAssertTrue(detail.contains("ActionTileLabel(title: Text(\"\(name)\")"), "falta la tarjeta «\(name)»")
        }
        // OD-B: OneDrive no es una tarjeta (la TV lo guarda sola; la tarjeta parecía un paso por hacer): su ajuste va dentro de «Más».
        XCTAssertFalse(detail.contains("title: Text(verbatim: \"OneDrive\")"), "volvió una tarjeta «OneDrive» a la fila de acciones")
        XCTAssertFalse(detail.contains("oneDriveTitle"), "volvió una tarjeta «OneDrive» a la fila de acciones")
        XCTAssertTrue(detail.contains("Button(\"No guardar en OneDrive\"") && detail.contains("Button(\"Guardar en OneDrive\""), "«Más» lleva «No guardar / Guardar en OneDrive»")
        XCTAssertFalse(detail.contains("DSMoreMenu(tile: true)"), "«Más» es el menú de la fila, no el de los tres puntos")
        // JL-B: una sola puerta a tus partidas, «Abrir en …» dentro de «Más» y «Más» siempre (nunca un menú vacío).
        XCTAssertFalse(detail.contains("ActionTileLabel(title: Text(\"Partidas\")"), "volvió la tarjeta «Partidas»: la puerta es «Tu partida»")
        XCTAssertEqual(detail.components(separatedBy: "GameSaveDoor(").count - 1, 2, "la tarjeta «Tu partida», aquí y en un juego que sigue en la TV")
        XCTAssertFalse(detail.contains("extraRow("), "volvieron los renglones sueltos bajo las tarjetas")
        XCTAssertTrue(detail.contains("Menu { moreItems(game) }") && !detail.contains("if catalog.reachable, game.cloud != nil ||"), "«Más» sale siempre")
        XCTAssertTrue(detail.contains("Label(\"Abrir en \\(phone.engine.name)\""), "«Abrir en …» con el nombre de la app de su consola, en «Más»")
        let tiles = try XCTUnwrap(try sources(["Design"]).first { $0.name == "TitleActions.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(tiles.contains(".lineLimit(2).multilineTextAlignment(.center)") && tiles.contains("view[ActionTileWraps.self]"),
                      "«Ajustes para jugar» parte su nombre en dos antes que cortarse, y la fila lo sabe")
    }
}
