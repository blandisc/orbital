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
                // Los nombres de una fila empiezan a la misma altura (Fernando, 1 dic 2026: «el top alineado del póster, pero
                // también el título»): cada caja reserva el hueco de la más alta de su fila o rejilla.
                if line.contains("GameBox(game:"), !line.contains("slot: GameBox.slot(") {
                    offenders.append("\(source.name):\(i + 1) caja sin el hueco de su fila (`slot: GameBox.slot(fila)`)")
                }
                if line.contains("DS.Games.boxAspect") {
                    offenders.append("\(source.name):\(i + 1) caja en 3:4 fija (usa `console.boxAspect`)")
                }
            }
        }
        // Y cada caja se para abajo de su hueco, pegada a su nombre (Fernando, 2 dic 2026: «solamente con el título alineado
        // abajo»): arriba de la caja más baja queda el aire, nunca entre la portada y el título.
        let box = try XCTUnwrap(try sources().first { $0.name == "GamesView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(box.contains(".overlay(alignment: .bottom) { art }"), "la caja va abajo de su hueco, junto a su nombre")
        XCTAssertEqual(offenders, [], "la caja de un juego, en la forma de su consola y con la portada completa")
    }

    /// En los capítulos de una serie, «Descargado», el anillo y «⋯» comparten columna: el ícono de la orilla va en su espacio de 44
    /// (15 dic 2026: «Descargado» se pegaba a la orilla y el «⋯» de los demás iba más adentro).
    func testEpisodeRowIconsShareOneColumn() throws {
        let source = try SourceCache.text(repo.appendingPathComponent("ios/App/Sources/Screens/EpisodeRows.swift"))
        XCTAssertTrue(source.contains("unwatchedIcon.frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)"),
                      "el ícono de la orilla de un capítulo va en el espacio de 44 del «⋯»")
    }
}
