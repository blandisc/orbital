import XCTest

/// Las piezas de una ficha miden lo mismo (Fernando, 3 dic 2026, de la ficha de un juego: la pieza de «En tu iPhone» «está más
/// grande que las demás»). Cada pieza tomaba el alto de su dato: uno de dos renglones («Va bien (probado por ti)») dejaba más
/// chica a la de al lado. Ahora el dato aparta sus dos renglones siempre, y los mosaicos de una película o serie siguen con el
/// mismo alto (`ActionTileLabel`, con su alto mínimo).
extension DesignRulesTests {
    func testFichaPiecesAreAllTheSameSize() throws {
        let files = try sources(["Screens", "Design"])
        let tiles = try XCTUnwrap(files.first { $0.name == "GameFactTiles.swift" }).lines
        let values = tiles.filter { $0.contains("fact.value.recipe(") }
        XCTAssertFalse(values.isEmpty, "GameFactTiles pinta el dato de cada pieza")
        for line in values {
            XCTAssertTrue(line.contains("reservesSpace: true"), "el dato de una pieza aparta sus renglones: todas miden lo mismo")
        }
        let label = try XCTUnwrap(files.first { $0.name == "TitleActions.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(label.contains("minHeight: metrics.minHeight"), "los mosaicos de una ficha de película o serie, con el mismo alto")
    }
}
