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
                if line.contains("DS.Games.boxAspect") {
                    offenders.append("\(source.name):\(i + 1) caja en 3:4 fija (usa `console.boxAspect`)")
                }
            }
        }
        XCTAssertEqual(offenders, [], "la caja de un juego, en la forma de su consola y con la portada completa")
    }
}
