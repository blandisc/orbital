import XCTest

/// Los segundos de la sincronía de subtítulos se escriben igual en todo el panel: con coma en español («+4,9 s»), como la TV.
/// Con una película real (7 dic 2026), «ajustado solo» decía «+4,9 s» y, al reabrir, «recordado para esta versión» «+4.9 s».
/// Regla en `docs/ios-interfaz.md` § «Un aviso arriba a la vez» (párrafo de la sincronía).
extension DesignRulesTests {
    func testSubtitleSyncSecondsUseOneFormat() throws {
        let design = try sources(["Design"]).filter { $0.name.hasPrefix("Subtitle") }
        XCTAssertFalse(design.isEmpty)
        var wrong: [String] = []
        for file in design {
            var inWords = false
            for (i, line) in file.lines.enumerated() {
                if line.contains("enum SubtitleSyncWords") { inWords = true }
                if inWords, line.hasPrefix("}") { inWords = false; continue }
                let code = line.components(separatedBy: "//").first ?? line
                if !inWords, code.range(of: #"String\(format: "%\+?\.1f"#, options: .regularExpression) != nil {
                    wrong.append("\(file.name):\(i + 1)")
                }
            }
        }
        XCTAssertEqual(wrong, [], "los segundos de la sincronía pasan por `SubtitleSyncWords` (coma en español)")
    }
}
