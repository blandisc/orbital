import XCTest

/// GO-B (Fer, 14 dic 2026, como la TV): lo que se ve dice los géneros en el orden en que los marcaste. Nada arma la lista de
/// géneros (o de «No quiero») del filtro avanzado recorriendo el catálogo ni ordenándola: se usa `chosenGenres` y
/// `chosenExcluded`. Antes el resumen y el mosaico de Género decían «Comedia y Terror» aunque marcaras Terror primero. Regla en
/// `docs/ios-interfaz.md` § «Una lista por dentro». Lo que arma la consulta a TMDB (ahí el orden no cambia lo que sale) lleva al
/// final del renglón `// genre-order: consulta`.
extension DesignRulesTests {
    static let genreOrderQueryMark = "// genre-order: consulta"

    /// El código sin comentarios (`//` y `/* */`): una mención en un comentario no cuenta como uso. Lo que va entre comillas se
    /// respeta (un `//` dentro de un texto no es comentario). Los renglones se conservan, para decir dónde está cada caso.
    static func withoutComments(_ code: String) -> String {
        var out = "", chars = Array(code), i = 0, inString = false, block = 0
        while i < chars.count {
            let c = chars[i], next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if block > 0 {
                if c == "*", next == "/" { block -= 1; i += 2; continue }
                if c == "/", next == "*" { block += 1; i += 2; continue }
                if c == "\n" { out.append(c) }
                i += 1; continue
            }
            if inString {
                out.append(c)
                if c == "\\", let next { out.append(next); i += 2; continue }
                if c == "\"" || c == "\n" { inString = false }
                i += 1; continue
            }
            if c == "\"" { inString = true; out.append(c); i += 1; continue }
            if c == "/", next == "*" { block = 1; i += 2; continue }
            if c == "/", next == "/" { while i < chars.count, chars[i] != "\n" { i += 1 }; continue }
            out.append(c); i += 1
        }
        return out
    }

    /// Los renglones de una regla de orden que se encuentran en `code` (sin comentarios; los marcados como consulta no cuentan).
    static func genreOrderProblems(in source: String, file: String) -> [String] {
        let owner = #"(?:\bf|\bfilter|\basked|context\.filter|model\.filter|self)"#
        var patterns = [
            // El catálogo filtrado por lo marcado, en uno o varios renglones y con `filter {`, `filter({` o `for … where`.
            #"filterGenres\s*\.\s*filter\s*\(?\s*\{[^}]*\b(?:genres|excluded)\s*\.\s*contains"#,
            #"filterGenres\s+where[^{]*\b(?:genres|excluded)\s*\.\s*contains"#,
            // Lo marcado del filtro, ordenado o recorrido como conjunto.
            owner + #"\.(?:genres|excluded)\s*\.\s*(?:sorted|map|compactMap|first|forEach)\b"#,
            #"Array\(\s*"# + owner + #"\.(?:genres|excluded)\s*\)"#,
        ]
        // Dentro del filtro mismo, sin dueño.
        if file.hasPrefix("AdvancedFilter") {
            patterns.append(#"(?<![\w.])(?:genres|excluded)\s*\.\s*(?:sorted|map|compactMap|first|forEach)\b"#)
            patterns.append(#"Array\(\s*(?:genres|excluded)\s*\)"#)
        }
        let lines = source.components(separatedBy: "\n")
        let code = withoutComments(source)
        var found: [String] = []
        for p in patterns.map({ try! NSRegularExpression(pattern: $0, options: [.dotMatchesLineSeparators]) }) {
            for m in p.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
                let line = code[..<Range(m.range, in: code)!.lowerBound].components(separatedBy: "\n").count
                if lines[line - 1].contains(genreOrderQueryMark) { continue }
                found.append("\(file):\(line)")
            }
        }
        return found
    }

    func testGenresAreSaidInTheOrderYouMarkedThem() throws {
        var problems: [String] = []
        for folder in ["ios/App/Sources", "ios/OrbitalCore/Sources"] {
            let root = repo.appendingPathComponent(folder)
            let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }
                .filter { $0.pathExtension == "swift" } ?? []
            XCTAssertFalse(files.isEmpty, folder)
            for file in files {
                problems += Self.genreOrderProblems(in: try String(contentsOf: file, encoding: .utf8), file: file.lastPathComponent)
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
        XCTAssertTrue(core.contains("for g in chosenGenres { add(.dropGenre(g.slug))"), "las salidas que quitan un género")
    }

    /// La regla ve las formas del error, y no la engañan un comentario ni un texto.
    func testGenreOrderRuleSeesTheOriginalMistakes() {
        let bad = [
            "for g in Tmdb.filterGenres where genres.contains(g.slug) { add(g) }",   // el error original de `rescueTries`
            "let a = Tmdb.filterGenres.filter({ x in\n  f.genres.contains(x.slug) })",
            "let b = f.genres.sorted()",
            "let c = Array(filter.excluded)",
            "genres.forEach { print($0) }",
        ]
        for code in bad { XCTAssertFalse(Self.genreOrderProblems(in: code, file: "AdvancedFilter.swift").isEmpty, code) }
        let fine = [
            "// for g in Tmdb.filterGenres where genres.contains(g.slug)",
            "/* f.genres.sorted() */ let x = 1",
            "let s = \"// no es comentario\"; let y = f.chosenGenres",
            "let w = Tmdb.filterGenres.filter { genres.contains($0.slug) } " + Self.genreOrderQueryMark,
        ]
        for code in fine { XCTAssertEqual(Self.genreOrderProblems(in: code, file: "AdvancedFilter.swift"), [], code) }
        XCTAssertEqual(Self.withoutComments("let s = \"a // b\" // c\n/* d\n e */x"), "let s = \"a // b\" \n\nx")
    }
}
