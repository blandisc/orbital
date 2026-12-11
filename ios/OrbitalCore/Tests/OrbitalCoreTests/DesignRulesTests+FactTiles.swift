import XCTest

/// Las piezas de una ficha miden lo mismo (Fernando, 3 dic 2026, de la ficha de un juego: la pieza de «En tu iPhone» «está más
/// grande que las demás») y no dejan aire muerto ni se cortan (el mismo día, más tarde: «todas tienen un espacio blanco» y «donde
/// dice dónde se juega se corta»). El dato y su nombre van en un renglón cada uno y se achican antes de cortarse; lo largo de
/// «Cómo corre» va en el nombre. Los mosaicos de una película o serie siguen con el mismo alto (`ActionTileLabel`).
extension DesignRulesTests {
    func testFichaPiecesAreAllTheSameSize() throws {
        let files = try sources(["Screens", "Design"])
        let tiles = try XCTUnwrap(files.first { $0.name == "GameFactTiles.swift" }).lines
        let values = tiles.filter { $0.contains("fact.value.recipe(") }
        XCTAssertFalse(values.isEmpty, "GameFactTiles pinta el dato de cada pieza")
        let names = tiles.filter { $0.contains("fact.label.recipe(") }
        for line in values + names {
            XCTAssertTrue(line.contains("lineLimit(1)") && line.contains("minimumScaleFactor("),
                          "el dato y el nombre de una pieza, un renglón cada uno y se achican antes de cortarse: todas miden lo mismo, sin aire muerto")
            XCTAssertFalse(line.contains("reservesSpace"), "sin renglones apartados: dejaban un espacio blanco en cada pieza")
        }
        XCTAssertFalse(tiles.contains { $0.contains("value: game.runsText") }, "en la pieza, «Cómo corre» sin quién lo probó (eso va en el nombre)")
        let label = try XCTUnwrap(files.first { $0.name == "TitleActions.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(label.contains("minHeight: metrics.minHeight"), "los mosaicos de una ficha de película o serie, con el mismo alto")
    }

    /// La misma regla en toda la sección de Juegos (3 dic 2026, «dale una pasada a toda la sección de jugar»): un texto de un
    /// renglón se achica antes de cortarse.
    func testGamesOneLineTextsShrinkBeforeCutting() throws {
        let games = try sources(["Screens/Games"])
        let cut = hits(#"\.lineLimit\(1\)"#, in: games, unless: #"minimumScaleFactor\("#)
        XCTAssertEqual(cut, [], "en Juegos, un texto de un renglón se achica antes de cortarse (minimumScaleFactor)")
    }
}

/// A2 de la TV (7 dic 2026, «pruebas tan estrictas como las de la tele»): en toda la app, un texto de un renglón se achica
/// antes de cortarse (`minimumScaleFactor`, en su renglón o en los dos siguientes) o dice por qué se corta a propósito
/// (`.dsClamp("motivo")`). Lo heredado tiene tope y solo baja: al arreglar uno, baja `lineLimitHeredado`.
extension DesignRulesTests {
    static let lineLimitHeredado = 158

    func lineLimitCuts(_ files: [Source]) -> [String] {
        var out: [String] = []
        for file in files {
            for (i, line) in file.lines.enumerated() {
                let code = line.trimmingCharacters(in: .whitespaces)
                if code.hasPrefix("//") || line.contains("ds-exception:") { continue }
                guard line.contains(".lineLimit(1)") else { continue }
                let near = file.lines[i..<min(i + 3, file.lines.count)].joined(separator: " ")
                if near.range(of: #"minimumScaleFactor\(|dsClamp\(""#, options: .regularExpression) != nil { continue }
                out.append("\(file.path):\(i + 1)")
            }
        }
        return out
    }

    func testOneLineTextsShrinkOrSayWhyTheyCut() throws {
        let cuts = lineLimitCuts(try sources())
        XCTAssertLessThanOrEqual(cuts.count, Self.lineLimitHeredado,
            "texto de un renglón que se corta sin achicarse: agrega `.minimumScaleFactor(…)` o `.dsClamp(\"motivo\")` (\(cuts.count) contra un tope de \(Self.lineLimitHeredado)):\n" + cuts.joined(separator: "\n"))
        XCTAssertGreaterThanOrEqual(cuts.count, Self.lineLimitHeredado,
            "bien: ya hay \(cuts.count) cortes heredados; baja `lineLimitHeredado` a \(cuts.count) para que no vuelvan")
    }

    /// La autoprueba del medidor: tres cortes conocidos se detectan y sus arreglos no.
    func testLineLimitMeterCatchesKnownCuts() {
        let file = Source(path: "Prueba.swift", lines: [
            "Text(a).lineLimit(1)", "Text(b).font(.title).lineLimit(1).padding()", "Text(c)", ".lineLimit(1)", "", "",
            "Text(d).lineLimit(1).minimumScaleFactor(0.8)", "Text(e).lineLimit(1).dsClamp(\"un nombre largo se corta\")",
            "Text(f).lineLimit(1)", "    .minimumScaleFactor(0.7)", "// Text(g).lineLimit(1)",
        ])
        XCTAssertEqual(lineLimitCuts([file]), ["Prueba.swift:1", "Prueba.swift:2", "Prueba.swift:4"])
    }
}
