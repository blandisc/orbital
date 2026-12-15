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
