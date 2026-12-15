import XCTest

/// GO-B (Fer, 14 dic 2026, como la TV): lo que se ve dice los géneros en el orden en que los marcaste. Nada arma la lista de
/// géneros (o de «No quiero») del filtro avanzado recorriendo el catálogo ni ordenándola: se usa `chosenGenres` y
/// `chosenExcluded`. Antes el resumen y el mosaico de Género decían «Comedia y Terror» aunque marcaras Terror primero. Regla en
/// `docs/ios-interfaz.md` § «Una lista por dentro». Fuera: `AdvancedFilter+Discover.swift`, que arma la consulta a TMDB (ahí
/// el orden no cambia lo que sale).
extension DesignRulesTests {
    /// El código sin comentarios: una mención en un comentario no cuenta como uso.
    static func withoutComments(_ code: String) -> String {
        code.components(separatedBy: "\n").map { line in
            guard let r = line.range(of: "//") else { return line }
            return String(line[..<r.lowerBound])
        }.joined(separator: "\n")
    }

    func testGenresAreSaidInTheOrderYouMarkedThem() throws {
        let owner = #"(?:\bf|\bfilter|\basked|context\.filter|model\.filter)"#
        let patterns = [
            // El catálogo filtrado por lo marcado, en uno o varios renglones y con `filter {` o `filter({`.
            #"filterGenres\s*\.\s*filter\s*\(?\s*\{[^}]*\b(?:genres|excluded)\s*\.\s*contains"#,
            // Lo marcado del filtro, ordenado o recorrido como conjunto.
            owner + #"\.(?:genres|excluded)\s*\.\s*(?:sorted|map|compactMap|first)\b"#,
            #"Array\(\s*"# + owner + #"\.(?:genres|excluded)\s*\)"#,
        ].map { try! NSRegularExpression(pattern: $0, options: [.dotMatchesLineSeparators]) }
        var problems: [String] = []
        for folder in ["ios/App/Sources", "ios/OrbitalCore/Sources"] {
            let root = repo.appendingPathComponent(folder)
            let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }
                .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "AdvancedFilter+Discover.swift" } ?? []
            XCTAssertFalse(files.isEmpty, folder)
            for file in files {
                let code = Self.withoutComments(try String(contentsOf: file, encoding: .utf8))
                for p in patterns {
                    for m in p.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
                        let line = code[..<Range(m.range, in: code)!.lowerBound].components(separatedBy: "\n").count
                        problems.append("\(file.lastPathComponent):\(line)")
                    }
                }
            }
        }
        XCTAssertEqual(problems, [], "géneros en el orden del catálogo: usa `chosenGenres` / `chosenExcluded`")
        // Y por nombre, sin contar comentarios: si vuelven al catálogo, esto falla.
        func source(_ path: String) throws -> String {
            Self.withoutComments(try String(contentsOf: repo.appendingPathComponent(path), encoding: .utf8))
        }
        let filtro = try source("ios/App/Sources/Design/Filtro.swift")
        XCTAssertTrue(filtro.contains("let yes = f.chosenGenres") && filtro.contains("let no = f.chosenExcluded"), "el resumen de Género")
        XCTAssertTrue(try source("ios/App/Sources/Design/FilterTile.swift").contains("context.filter.chosenGenres"), "el arte del mosaico de Género")
        let core = try source("ios/OrbitalCore/Sources/OrbitalCore/AdvancedFilter.swift")
        XCTAssertTrue(core.contains("var moviesOnlyGenres: [TmdbGenre] { chosenGenres"), "el aviso de series")
        XCTAssertTrue(core.contains("let chosen = chosenGenres") && core.contains("return chosenExcluded.compactMap"), "los pares de series")
    }
}
