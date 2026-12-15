import XCTest

/// GO-B (Fer, 14 dic 2026, como la TV): lo que se ve dice los géneros en el orden en que los marcaste. Nada arma la lista de
/// géneros (o de «No quiero») del filtro avanzado recorriendo el catálogo ni ordenándola: se usa `chosenGenres` y
/// `chosenExcluded`. Antes el resumen y el mosaico de Género decían «Comedia y Terror» aunque marcaras Terror primero. Regla en
/// `docs/ios-interfaz.md` § «Una lista por dentro». Lo que arma la consulta a TMDB (ahí el orden no cambia lo que sale) lleva al
/// final del renglón `// genre-order: consulta`.
extension DesignRulesTests {
    static let genreOrderQueryMark = "// genre-order: consulta"
    /// Una cuadrícula que enseña el catálogo entero (para marcar), en su orden a propósito.
    static let genreOrderCatalogMark = "// genre-order: catálogo"

    /// El código sin comentarios (`//` y `/* */`): una mención en un comentario no cuenta como uso. Lo que va entre comillas se
    /// respeta: un `//` o un `/*` dentro de un texto no es comentario, también en un texto de varios renglones (`"""`), en uno
    /// crudo (`#"…"#`, donde `\` no escapa) y dentro de `\(…)`, donde las comillas abren otro texto. Los renglones se
    /// conservan, para decir dónde está cada caso.
    static func withoutComments(_ code: String) -> String {
        enum Mode { case code(depth: Int), text(multi: Bool, hashes: Int) }
        var out = "", chars = Array(code), i = 0, block = 0
        var stack: [Mode] = [.code(depth: 0)]
        func at(_ j: Int) -> Character? { j < chars.count ? chars[j] : nil }
        func hashes(from j: Int) -> Int { var k = j; while at(k) == "#" { k += 1 }; return k - j }
        while i < chars.count {
            let c = chars[i], next = at(i + 1)
            if block > 0 {
                if c == "*", next == "/" { block -= 1; i += 2; continue }
                if c == "/", next == "*" { block += 1; i += 2; continue }
                if c == "\n" { out.append(c) }
                i += 1; continue
            }
            switch stack.last! {
            case .code(let depth):
                if c == "/", next == "*" { block = 1; i += 2; continue }
                if c == "/", next == "/" { while i < chars.count, chars[i] != "\n" { i += 1 }; continue }
                let h = hashes(from: i)
                if at(i + h) == "\"" {   // abre un texto: `"`, `"""`, `#"` o `#"""`
                    let multi = at(i + h + 1) == "\"" && at(i + h + 2) == "\""
                    let open = h + (multi ? 3 : 1)
                    out += String(chars[i..<i + open]); i += open
                    stack.append(.text(multi: multi, hashes: h)); continue
                }
                if stack.count > 1 {   // dentro de `\(…)`: el `)` que lo cierra regresa al texto
                    if c == "(" { stack[stack.count - 1] = .code(depth: depth + 1) }
                    if c == ")" {
                        if depth == 0 { stack.removeLast(); out.append(c); i += 1; continue }
                        stack[stack.count - 1] = .code(depth: depth - 1)
                    }
                }
                out.append(c); i += 1
            case .text(let multi, let h):
                if c == "\\", hashes(from: i + 1) == h {
                    let after = i + 1 + h
                    if at(after) == "(" { out += String(chars[i...after]); i = after + 1; stack.append(.code(depth: 0)); continue }
                    let end = min(after, chars.count - 1)
                    out += String(chars[i...end]); i = end + 1; continue   // un escape: `\"` no cierra
                }
                if c == "\"" {
                    let quotes = multi ? 3 : 1
                    if (0..<quotes).allSatisfy({ at(i + $0) == "\"" }), hashes(from: i + quotes) >= h {
                        out += String(chars[i..<i + quotes + h]); i += quotes + h
                        stack.removeLast(); continue
                    }
                }
                if c == "\n", !multi { stack.removeLast() }   // un texto de un renglón sin cerrar no se come el código de abajo
                out.append(c); i += 1
            }
        }
        return out
    }

    /// Lo que recorre o acomoda una lista (y por eso sale en el orden de un `Set`, el del hash).
    static let genreOrderWalks = "sorted|map|compactMap|flatMap|first|forEach|filter|joined|reduce|enumerated|prefix|dropFirst|lazy|union|intersection|subtracting|symmetricDifference"

    /// Los renglones de una regla de orden que se encuentran en `code` (sin comentarios; los marcados como consulta no cuentan).
    static func genreOrderProblems(in source: String, file: String) -> [String] {
        let owner = #"(?:\bf|\bfilter|\basked|context\.filter|model\.filter|self)"#
        let walks = genreOrderWalks
        var patterns = [
            // El catálogo filtrado por lo marcado, en uno o varios renglones: `filter {`, `filter({`, `compactMap {`,
            // `.lazy.filter`, una cadena antes (`.map(\.slug).filter {`), `for … where` o `for … { if … }`.
            #"filterGenres(?:\s*\.\s*\w+\s*(?:\([^(){}\n]*\))?)*\s*\.\s*\w+\s*\(?\s*\{[^}]*\b(?:genres|excluded)\s*\.\s*contains"#,
            #"\bin\s+(?:Tmdb\s*\.\s*)?filterGenres\s*(?:where[^{]*|\{[^}]*)\b(?:genres|excluded)\s*\.\s*contains"#,
            // Lo marcado del filtro, ordenado o recorrido como conjunto.
            owner + #"\.(?:genres|excluded)\s*\.\s*(?:"# + walks + #")\b"#,
            #"(?:Array(?:\s*<[^>]*>)?|\[\s*\w+\s*\])\s*\(\s*"# + owner + #"\.(?:genres|excluded)\s*\)"#,
            #"\bfor\s+[^{]*?\bin\s+"# + owner + #"\.(?:genres|excluded)\b(?!\s*\.)"#,
        ]
        // Todo `ForEach` sobre el catálogo (también envuelto: `Array(Tmdb.filterGenres.enumerated())`): solo la cuadrícula para
        // marcar, con `// genre-order: catálogo` en su renglón. La marca exime solo este patrón.
        let forEachCatalog = #"\bForEach\s*\([^)]*\bfilterGenres\b"#
        // Dentro del filtro mismo, sin dueño.
        if file.hasPrefix("AdvancedFilter") {
            patterns.append(#"(?<![\w.])(?:genres|excluded)\s*\.\s*(?:"# + walks + #")\b"#)
            patterns.append(#"(?:Array(?:\s*<[^>]*>)?|\[\s*\w+\s*\])\s*\(\s*(?:genres|excluded)\s*\)"#)
            patterns.append(#"\bfor\s+[^{]*?\bin\s+(?:genres|excluded)\b(?!\s*\.)"#)
        }
        let lines = source.components(separatedBy: "\n")
        let code = withoutComments(source)
        var found: [String] = []
        for (p, mark) in patterns.map({ ($0, genreOrderQueryMark) }) + [(forEachCatalog, genreOrderCatalogMark)] {
            let regex = try! NSRegularExpression(pattern: p, options: [.dotMatchesLineSeparators])
            for m in regex.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
                let line = code[..<Range(m.range, in: code)!.lowerBound].components(separatedBy: "\n").count
                if lines[line - 1].contains(mark) { continue }
                found.append("\(file):\(line)")
            }
        }
        return found
    }

    func testGenresAreSaidInTheOrderYouMarkedThem() throws {
        var problems: [String] = [], catalogMarks: [String] = []
        for folder in ["ios/App/Sources", "ios/OrbitalCore/Sources"] {
            let root = repo.appendingPathComponent(folder)
            let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }
                .filter { $0.pathExtension == "swift" } ?? []
            XCTAssertFalse(files.isEmpty, folder)
            for file in files {
                let text = try String(contentsOf: file, encoding: .utf8)
                problems += Self.genreOrderProblems(in: text, file: file.lastPathComponent)
                catalogMarks += text.components(separatedBy: "\n").filter { $0.contains(Self.genreOrderCatalogMark) }.map { _ in file.lastPathComponent }
            }
        }
        XCTAssertEqual(catalogMarks, ["AdvancedFilterEditors.swift"], "la marca del catálogo es solo de la cuadrícula para marcar")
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
            // Revisión 4: un Set se recorre en el orden del hash.
            "for g in f.genres { add(g) }",
            "for g in excluded where g != \"x\" { add(g) }",
            "let d = Tmdb.filterGenres.compactMap { genres.contains($0.slug) ? $0 : nil }",
            "let e = Tmdb.filterGenres.lazy.filter { excluded.contains($0.slug) }",
            "let e2 = f.genres.lazy.filter { $0 != \"x\" }",
            "for g in Tmdb.filterGenres {\n  if genres.contains(g.slug) { add(g) }\n}",
            "let h = genres.joined(separator: \", \")",
            "let i = excluded.filter { $0 != \"x\" }",
            "let j = genres.reduce(\"\") { $0 + $1 }",
            "for (n, g) in genres.enumerated() { add(n, g) }",
            "let k = Array(genres.prefix(2))",
            // Revisión 5: una cadena antes del `{`, `[String](…)` y las operaciones de conjunto.
            "let l = Tmdb.filterGenres.map(\\.slug).filter { genres.contains($0) }",
            "let m = [String](f.genres)",
            "let n = Array(f.genres.union(x))",
            "for g in f.genres.union(x) { add(g) }",
            "let o = excluded.subtracting(x).sorted()",
            // Revisión 6: lo marcado dicho en el orden del catálogo desde un `ForEach` sin marca, y `Array<String>(…)`.
            "ForEach(Tmdb.filterGenres, id: \\.slug) { g in if filter.genres.contains(g.slug) { Text(g.title) } }",
            "let p = Array<String>(f.genres)",
            // Revisión 7: la marca del catálogo no exime otra cosa, y un `ForEach` envuelto también cuenta.
            "let b = f.genres.sorted() " + Self.genreOrderCatalogMark,
            "ForEach(Array(Tmdb.filterGenres.enumerated()), id: \\.offset) { i, g in if filter.genres.contains(g.slug) { Text(g.title) } }",
            // Un texto no tapa lo que sigue: varios renglones con `/*`, una interpolación con `//` y uno crudo con `\`.
            "let s = \"\"\"\n  /* no es comentario\n  \"\"\"\nlet b = f.genres.sorted()",
            "let s = \"\\(x ? \"//\" : \"y\")\"; let b = f.genres.sorted()",
            "let r = #\"\\\"#; let q = \"/*\"; let b = f.genres.sorted()",
            "let r = #\"\"\"\n  a \\ /* b\n  \"\"\"#\nlet b = f.genres.sorted()",
            "let s = \"\\(a(\"x\")) /*\"; let b = f.genres.sorted()",
        ]
        for code in bad { XCTAssertFalse(Self.genreOrderProblems(in: code, file: "AdvancedFilter.swift").isEmpty, code) }
        let fine = [
            "// for g in Tmdb.filterGenres where genres.contains(g.slug)",
            "/* f.genres.sorted() */ let x = 1",
            "let s = \"// no es comentario\"; let y = f.chosenGenres",
            "let w = Tmdb.filterGenres.filter { genres.contains($0.slug) } " + Self.genreOrderQueryMark,
            "let s = \"\"\"\n  hola\n  \"\"\"\n/* f.genres.sorted() */ let y = 1",
            "let s = \"\\(a(\"x\"))\" // f.genres.sorted()",
            "let r = #\"a\\\"# // f.genres.sorted()",
            "if genres.contains(\"terror\") || excluded.isEmpty { for g in chosenGenres { add(g) } }",
            // La cuadrícula de géneros del editor va en el orden del catálogo a propósito, con su marca.
            "ForEach(Tmdb.filterGenres, id: \\.slug) { g in " + Self.genreOrderCatalogMark + "\n  let on = filter.excluded.contains(g.slug) }",
        ]
        for code in fine { XCTAssertEqual(Self.genreOrderProblems(in: code, file: "AdvancedFilter.swift"), [], code) }
        XCTAssertEqual(Self.withoutComments("let s = \"a // b\" // c\n/* d\n e */x"), "let s = \"a // b\" \n\nx")
        XCTAssertEqual(Self.withoutComments("a\"\\(b(\"//\"))\"c // d"), "a\"\\(b(\"//\"))\"c ")
        XCTAssertEqual(Self.withoutComments("#\"\\\"#/* x */y"), "#\"\\\"#y")
    }
}
