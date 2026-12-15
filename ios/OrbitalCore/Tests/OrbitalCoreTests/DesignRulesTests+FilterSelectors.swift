import XCTest

/// FS-A y LF-A (Fer, 15 dic 2026: en el Duo abierto los selectores del filtro avanzado «están pegados a un lado»): van de orilla
/// a orilla, como la cuadrícula y el botón de abajo, y «Limpiar» es un ícono que no le compite a «Ver resultados».
extension DesignRulesTests {
    func testFilterSelectorsFillTheWidth() throws {
        let files = try sources(["Design", "Screens"])
        let filter = files.filter { $0.name.hasPrefix("AdvancedFilter") }
        let selectorLines = filter.flatMap { file in file.lines.indices.filter { file.lines[$0].contains("DSSelector") }.map { (file, $0) } }
        XCTAssertFalse(selectorLines.isEmpty)
        for (file, i) in selectorLines {
            let near = file.lines[i..<min(file.lines.count, i + 4)].joined(separator: "\n")
            XCTAssertTrue(near.contains(".filling()"), "\(file.name):\(i + 1): un selector del filtro avanzado va de orilla a orilla (`.filling()`)")
        }
        let sheet = try XCTUnwrap(files.first { $0.name == "AdvancedFilterSheet.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(sheet.contains("DSIconButton(symbol: DS.Symbol.clearFilters"), "«Limpiar» es un botón de ícono")
        XCTAssertFalse(sheet.contains("Button(\"Limpiar\")"), "sin la cápsula de texto «Limpiar»")
    }
}

extension DesignRulesTests {
    /// Con los dos puntajes y «Cualquiera», todo lo que dice lo puesto dice «o» (el cajón, el cuadro y los resultados).
    func testLosDosPuntajesDicenYoO() throws {
        let files = try sources(["Design", "Screens"])
        let editor = try XCTUnwrap(files.first { $0.name == "FilterRatingEditor.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(editor.contains("f.ratingMatch == .any ? Text(\"\\(tmdb) o \\(stars)\")"), "el resumen de los resultados")
        XCTAssertTrue(editor.contains("filter.ratingMatch == .any ? \"o\" : \"y\""), "el resumen del cajón")
        XCTAssertTrue(editor.contains("DSSelector<AdvancedFilter.RatingMatch>"), "el selector «Las dos · Cualquiera»")
        let tile = try XCTUnwrap(files.first { $0.name == "FilterTile.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(tile.contains("f.ratingEither ? \"o ★\""), "el cuadro de Calificación")
    }
}

extension DesignRulesTests {
    /// Una imagen solo recibe toques dentro de su marco (Fer, 15 dic 2026: el «Mejor resultado» se llevaba el toque del filtro).
    func testArtOnlyTakesTouchesInsideItsFrame() throws {
        let files = try sources(["Design"])
        let posters = try XCTUnwrap(files.first { $0.name == "Posters.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(posters.contains("content.contentShape(Rectangle())"), "PosterView: los toques en su marco")
        let editorial = try XCTUnwrap(files.first { $0.name == "Editorial.swift" }).lines.joined(separator: "\n")
        let cover = try XCTUnwrap(editorial.components(separatedBy: "struct CoverCard").dropFirst().first?.components(separatedBy: "struct WideCard").first)
        XCTAssertTrue(cover.contains(".contentShape(RoundedRectangle"), "CoverCard: solo su tarjeta recibe el toque")
    }
}
