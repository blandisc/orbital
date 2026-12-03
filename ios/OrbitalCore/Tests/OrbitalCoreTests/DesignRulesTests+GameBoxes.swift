import XCTest

/// La caja de un juego tiene la forma de la de su consola y su portada se ve completa (Fernando, 1 dic 2026, en su Duo: «las
/// cajas del Game Boy Advance son cuadradas… no se ven bien las carátulas, se ven como que un poquito cortadas»). Todas iban
/// en 3:4 y la portada llenaba recortándose. Ahora cada portada de juego (`game.art.cover`) va con `whole: true` y su marco
/// con `console.boxAspect`; `DS.Games.boxAspect` (3:4) queda solo para lo que no tiene consola.
extension DesignRulesTests {
    func testGameBoxesKeepTheirConsoleShapeAndWholeCover() throws {
        var offenders: [String] = []
        for source in try sources() where source.path.contains("/Screens/Games/") {
            for (i, line) in source.lines.enumerated() {
                if line.contains("GameArt("), line.contains("url: game.art.cover"), !line.contains("whole: true") {
                    offenders.append("\(source.name):\(i + 1) portada sin `whole: true`")
                }
                // Todas las cajas de una fila o lista miden lo mismo (Fernando, 3 dic 2026: una caja «se ve más grande que las
                // demás»): la forma sale de la fila (`GameBox.slot(fila)`), nunca de cada consola por su lado.
                if line.contains("GameBox(game:"), !line.contains("slot: GameBox.slot(") {
                    offenders.append("\(source.name):\(i + 1) caja sin la forma de su fila (`slot: GameBox.slot(fila)`)")
                }
                if line.contains("/ game.console.boxAspect") {
                    offenders.append("\(source.name):\(i + 1) alto de una caja por su consola sola (usa la forma de su lista)")
                }
                if line.contains("DS.Games.boxAspect") {
                    offenders.append("\(source.name):\(i + 1) caja en 3:4 fija (usa `console.boxAspect`)")
                }
            }
        }
        // Y la caja se dibuja con la forma de su fila: así todas miden lo mismo y los nombres empiezan a la misma altura
        // (1 y 2 dic 2026), sin aire entre la portada y el título.
        let box = try XCTUnwrap(try sources().first { $0.name == "GamesView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(box.contains(".aspectRatio(slot ?? game.console.boxAspect"), "la caja toma la forma de su fila")
        XCTAssertEqual(offenders, [], "la caja de un juego, en la forma de su consola y con la portada completa")
    }
}
