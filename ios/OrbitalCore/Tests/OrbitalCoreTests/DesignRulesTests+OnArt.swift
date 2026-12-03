import XCTest

/// Lo que va escrito sobre arte oscuro se lee en claro (3 dic 2026: en la franja «Para esta noche» y en las tarjetas sin logo
/// el nombre salía oscuro sobre oscuro en modo claro). Un `TitleLogo` de las entradas, si no trae `dark:`, va con `.onArt()`.
extension DesignRulesTests {
    func testTitleOverArtIsLight() throws {
        var problems: [String] = []
        let dir = repo.appendingPathComponent("ios/App/Sources/Design")
        for name in try FileManager.default.contentsOfDirectory(atPath: dir.path) where name.hasPrefix("Entradas") {
            let lines = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8).components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where line.contains("TitleLogo(") && !line.contains("dark:") {
                let next = lines[i..<min(i + 4, lines.count)].joined()
                if !next.contains(".onArt()") { problems.append("\(name):\(i + 1)") }
            }
        }
        check(problems, "Un nombre sobre arte va en claro: ponle .onArt() (o dark:) al TitleLogo")
    }
}

/// Una cifra en contorno no enseña sus uniones (3 dic 2026: el «2» del Top 10 se veía cruzado por dentro). Cada letra se
/// une en una sola pieza (`normalized()`) antes de trazarla.
extension DesignRulesTests {
    func testOutlinedDigitsHaveNoSeams() throws {
        let file = repo.appendingPathComponent("ios/App/Sources/Design/Entradas.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        let problems = text.contains("CTFontCreatePathForGlyph") && !text.contains("glyph.normalized()") ? ["Entradas.swift"] : []
        check(problems, "El contorno de una cifra dibuja sus uniones: une la letra con normalized() antes de trazarla")
    }
}
