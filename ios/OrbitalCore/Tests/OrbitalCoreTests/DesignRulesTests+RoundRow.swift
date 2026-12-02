import XCTest

/// Los botones redondos de un mismo renglón miden lo mismo (pulido de Juegos, 1 dic 2026). En la ficha de un juego el ♥ y el
/// «···» junto a «Jugar» eran de dos tamaños: el círculo crece con su símbolo y «···» es bajito. «···» (`DSMoreMenu`) va con su
/// símbolo en marco fijo, y el `DSIconButton` que tiene al lado también (`steady: true`).
extension DesignRulesTests {
    func testRoundButtonsInARowMatch() throws {
        let files = try sources()
        let buttons = try XCTUnwrap(files.first { $0.name == "Buttons.swift" }).lines.joined(separator: "\n")
        let menu = buttons.components(separatedBy: "struct DSMoreMenu").last?.components(separatedBy: "\nstruct ").first ?? ""
        XCTAssertTrue(menu.contains("DS.IconButton.steadyGlyph"), "«···» lleva su símbolo en marco fijo")
        var offenders: [String] = []
        for source in files where source.name != "ComponentPreviews.swift" {
            for (i, line) in source.lines.enumerated() where line.contains("DSMoreMenu {") {
                for j in max(0, i - 4)..<i where source.lines[j].contains("DSIconButton(") && !source.lines[j].contains("steady: true") {
                    offenders.append("\(source.name):\(j + 1)")
                }
            }
        }
        XCTAssertEqual(offenders, [], "un botón redondo junto a «···» va con `steady: true` (los dos del mismo tamaño)")
    }
}
