import XCTest

/// GO-B (Fer, 14 dic 2026, como la TV): lo que se ve dice los géneros en el orden en que los marcaste. Ninguna pantalla arma
/// la lista de géneros (o de «No quiero») recorriendo el catálogo: usa `chosenGenres` y `chosenExcluded`. Antes el resumen y el
/// mosaico de Género decían «Comedia y Terror» aunque marcaras Terror primero. Regla en `docs/ios-interfaz.md` § «Una lista por
/// dentro» (los resultados) y en `AdvancedFilter.genreOrder`.
extension DesignRulesTests {
    func testGenresAreSaidInTheOrderYouMarkedThem() throws {
        let pattern = try NSRegularExpression(pattern: #"filterGenres\.filter\s*\{[^}]*\b(genres|excluded)\.contains"#)
        let root = repo.appendingPathComponent("ios/App/Sources")
        var problems: [String] = []
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let code = try String(contentsOf: file, encoding: .utf8)
            for (n, line) in code.components(separatedBy: "\n").enumerated()
            where pattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                problems.append("\(file.lastPathComponent):\(n + 1)")
            }
        }
        XCTAssertEqual(problems, [], "géneros en el orden del catálogo: usa `chosenGenres` / `chosenExcluded`")
        // Y los dos lugares que lo dicen hoy, por nombre (si vuelven al catálogo, esto falla).
        let filtro = try String(contentsOf: root.appendingPathComponent("Design/Filtro.swift"), encoding: .utf8)
        XCTAssertTrue(filtro.contains("let yes = f.chosenGenres") && filtro.contains("let no = f.chosenExcluded"), "el resumen de Género")
        let tile = try String(contentsOf: root.appendingPathComponent("Design/FilterTile.swift"), encoding: .utf8)
        XCTAssertTrue(tile.contains("context.filter.chosenGenres"), "el arte del mosaico de Género")
    }
}
