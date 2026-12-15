import XCTest

/// Las reglas del sistema de diseño que salieron de la auditoría del 31 oct 2026 (docs/producto/auditoria-ios-2026-10-31/,
/// sección D), más la de las temporadas (1 nov). Revisan `ios/App/Sources/Design/` y `Screens/` completas (con sus subcarpetas, como `Screens/Onboarding/`).
/// Una excepción legítima se marca en su renglón con `ds-exception: <motivo>`; las que valen para un archivo entero
/// (el reproductor sobre el video, la tele de Los Simpson, la marca, el iPod, el mosaico y el cielo) están en cada regla.
final class DesignRulesTests: XCTestCase {
    var repo: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url
    }

    /// Un archivo de la app: su ruta desde `ios/App/Sources/` y sus renglones.
    struct Source { let path: String; let lines: [String]; var name: String { (path as NSString).lastPathComponent } }

    func sources(_ folders: [String] = ["Design", "Screens"]) throws -> [Source] {
        let root = repo.appendingPathComponent("ios/App/Sources")
        var out: [Source] = []
        for folder in folders {
            let base = root.appendingPathComponent(folder)
            let files = try XCTUnwrap(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)).allObjects
            for case let file as URL in files where file.pathExtension == "swift" {
                out.append(Source(path: file.path.replacingOccurrences(of: root.path + "/", with: ""), lines: try SourceCache.lines(file)))
            }
        }
        XCTAssertFalse(out.isEmpty, "faltan ios/App/Sources/Design y Screens")
        return out.sorted { $0.path < $1.path }
    }

    /// Los renglones de código (sin comentarios de renglón completo ni excepciones marcadas) que cumplen `pattern`.
    func hits(_ pattern: String, in files: [Source], skip: (Source) -> Bool = { _ in false }, unless: String? = nil) -> [String] {
        var out: [String] = []
        for file in files where !skip(file) {
            for (i, line) in file.lines.enumerated() {
                let code = line.trimmingCharacters(in: .whitespaces)
                if code.hasPrefix("//") || code.hasPrefix("///") || line.contains("ds-exception:") { continue }
                guard line.range(ofRegex: pattern) != nil else { continue }
                if let unless, line.range(ofRegex: unless) != nil { continue }
                out.append("\(file.path):\(i + 1): \(code.prefix(140))")
            }
        }
        return out
    }

    func isTokens(_ f: Source) -> Bool { f.name.hasPrefix("Tokens") }
    /// El reproductor dibuja sobre el video (siempre oscuro, sus propios controles): sus excepciones están documentadas.
    func isPlayer(_ f: Source) -> Bool {
        ["PlayerScreen", "PlayerControls", "PlayerIndicators", "PlayerFailureView", "SubtitlePanel", "SubtitleSync", "IPod", "PlayerEngines", "EpisodesPanel"]
            .contains { f.name.hasPrefix($0) }
    }
    /// Arte con reglas propias: la marca y la bienvenida, la tele de Los Simpson, el mosaico y el cielo.
    func isArt(_ f: Source) -> Bool {
        ["Brand", "Splash", "SimpsonsRoulette", "Mosaic", "Sky"].contains { f.name.hasPrefix($0) }
    }

    func check(_ problems: [String], _ rule: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(problems.isEmpty, "\(rule) (\(problems.count)):\n" + problems.joined(separator: "\n"), file: file, line: line)
    }

    // MARK: 1 · Tokens de pieza en la escala

    /// Los radios y los espacios de una pieza (`Tokens+*.swift`) salen de la escala (`DS.Radius.*`, `DS.Space.*`): un número
    /// suelto es un valor inventado. Lo que de verdad no es de la escala (el arte, una medida física) va en `allowedOffScale`
    /// con su motivo, o con `ds-exception:` en su renglón.
    static let allowedOffScale: [String: String] = [
        "Brand.planetRadius": "la marca se dibuja en su caja de 32 (geometría del logo, no una esquina)",
        "Ribbon.center": "dónde cruza la banda del listón: geometría del giro de 45°",
        "Backdrop.lowGlowRadius": "el radio del brillo del fondo (un degradado, no una esquina)",
        "Backdrop.immersiveGlowRadius": "el radio del brillo de la ficha inmersiva (un degradado)",
    ]

    /// La bandera mitad España, mitad México es una imagen que solo dibujan `Text.flagged`, `Text.flag` y `Text.withFlagImages`
    /// (Fernando, 9 nov 2026: «en algunos subtítulos aparece roto el ícono… verifica que en ningún lado esté roto»). Un texto
    /// simple con banderas, o una bandera en el título de una hoja (que no dibuja imágenes), sale como un cuadro roto: ahí va
    /// `LanguageFlags.plain`.
    /// Una imagen de la red empieza a bajar aunque quien la pinta no muestre nada mientras carga: la carga cuelga de un ancla
    /// propia de `RemoteImage`, no de su contenido (que puede ser vacío y entonces SwiftUI no lo monta). El 19 nov 2026 el muro
    /// de Explorar se quedó en las sombras de los pósters por eso. Y si falla, se vuelve a pedir mientras siga en pantalla
    /// (22 nov 2026, en la Mac: con la red ocupada, pósters que se quedaban vacíos hasta salir y volver a entrar).
    func testRemoteImageLoadsEvenWhenItsContentIsEmpty() throws {
        let file = try XCTUnwrap(try sources(["Design"]).first { $0.name == "RemoteImage.swift" })
        let tasks = file.lines.filter { $0.contains(".task(id: url)") }
        XCTAssertFalse(tasks.isEmpty, "RemoteImage ya no carga con .task(id: url)")
        XCTAssertTrue(tasks.allSatisfy { !$0.contains("content(") }, "la carga de RemoteImage no puede colgar del contenido")
        XCTAssertTrue(file.lines.contains { $0.contains("DS.Timing.imageRetries") }, "RemoteImage ya no vuelve a pedir la imagen que falló")
    }

    /// Una imagen nunca se ve borrosa: se baja al menos al tamaño en que se ve (Fer, 15 dic 2026: la grande de «Para esta
    /// noche», de ~370 pt, se pedía a 200, lo de un póster chico).
    func testAnImageIsNeverFetchedSmallerThanItIsShown() throws {
        let file = try XCTUnwrap(try sources(["Design"]).first { $0.name == "Posters.swift" })
        let text = file.lines.joined(separator: "\n")
        XCTAssertTrue(text.contains("RemoteImage(url: u, maxPoints: Self.decodePoints(maxPoints, box: box.size))"),
                      "PosterView pide la imagen al tamaño de su marco")
        let art = try XCTUnwrap(text.components(separatedBy: "private var art: some View {").dropFirst().first?.components(separatedBy: "private func filled").first)
        XCTAssertFalse(art.contains("maxPoints: maxPoints)"), "sin medir el marco, el arte grande se ve borroso")
        XCTAssertTrue(text.contains("let shown = max(box.width, box.height)"), "cuenta el lado más largo del marco")
    }

    func testTheSpanishFlagIsNeverDrawnAsABrokenBox() throws {
        let files = try sources()
        let plainFlags = hits(#"Text\(verbatim: *LanguageFlags\.(flag|flagged|flagOnly)\("#, in: files)
        let titles = hits(#"\.navigationTitle\(Text\.(withFlagImages|flagged|flag)\("#, in: files)
        XCTAssertTrue((plainFlags + titles).isEmpty, "Banderas que no se dibujan:\n" + (plainFlags + titles).joined(separator: "\n"))
    }

    func testPieceTokensStayOnTheScale() throws {
        let tokens = try sources(["Design"]).filter(isTokens)
        let decl = try NSRegularExpression(pattern: #"(\w+)\s*(?::\s*CGFloat)?\s*=\s*(-?[0-9][0-9.]*)\b(?!\s*[*/+])"#)
        let scaled = #"(?i)(radius|gap|padding|inset|spacing)$"#
        var problems: [String] = []
        for file in tokens {
            var scope: [String] = []
            for (i, line) in file.lines.enumerated() {
                if let m = line.range(ofRegex: #"^\s*(?:enum|struct)\s+(\w+)"#) {
                    let name = line[m].split(separator: " ").last.map(String.init) ?? ""
                    scope.append(name.trimmingCharacters(in: .punctuationCharacters))
                }
                if line.contains("ds-exception:") || !line.contains("static let") { continue }
                let ns = line as NSString
                for match in decl.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                    let name = ns.substring(with: match.range(at: 1))
                    guard name.range(ofRegex: scaled) != nil else { continue }
                    let key = "\(scope.last ?? "DS").\(name)"
                    if Self.allowedOffScale[key] != nil { continue }
                    problems.append("\(file.path):\(i + 1): \(key) = \(ns.substring(with: match.range(at: 2))) (usa DS.Radius.* o DS.Space.*)")
                }
                _ = i
            }
        }
        check(problems, "Tokens de pieza fuera de la escala")
    }

    // MARK: 2 · Sin cuentas que inventan valores

    func testNoArithmeticThatInventsValues() throws {
        let files = try sources()
        var problems: [String] = []
        problems += hits(#"DS\.Size\.hairline\s*\*\s*[0-9]"#, in: files)
        problems += hits(#"cornerRadius:\s*DS\.[A-Za-z.]+\s*[*/]\s*[0-9]"#, in: files, unless: #"/\s*2\b"#)
        problems += hits(#"tracking\(\s*-?DS\.[A-Za-z.]*(Radius|radius)"#, in: files)
        problems += hits(#"lineWidth:\s*DS\.Space\."#, in: files)
        check(problems, "Cuentas que inventan un valor (usa DS.Stroke, DS.Radius o un token con nombre)")
    }

    // MARK: 3 · Recetas sin torcer

    func testRecipesAreNotTwisted() throws {
        let files = try sources()
        let skip = { (f: Source) in ["PlayerControls", "IPod", "Brand", "SimpsonsRoulette"].contains { f.name.hasPrefix($0) } || self.isTokens(f) }
        var problems = hits(#"TextRecipe\.\w+\.font\.weight\("#, in: files, skip: skip)
        // También con un ternario: `(grande ? DS.TextRecipe.section : DS.TextRecipe.cardTitle).font.weight(.bold)` (así se le
        // escapaba el título de Art, OI-4 del 20 nov 2026).
        problems += hits(#"TextRecipe\.\w+\)\.font\.weight\("#, in: files, skip: skip)
        problems += hits(#"\.recipe\([^)]*\)\.fontWeight\("#, in: files, skip: skip)
        problems += hits(#"TextRecipe\.\w+\.font\)\.fontWeight\("#, in: files, skip: skip)
        check(problems, "Receta torcida con .weight: usa label, labelLarge, badge, groupLabel o stat")
    }

    // MARK: 4 · Sombras solo con DS.Elevation o DS.Glow

    func testShadowsComeFromElevationOrGlow() throws {
        let files = try sources()
        let problems = hits(#"\.shadow\(color:"#, in: files, skip: { self.isTokens($0) || $0.name == "Surfaces.swift" || self.isArt($0) || self.isPlayer($0) })
        check(problems, "Sombra a mano: usa .shadow(DS.Elevation.…) o .glow(color, .soft/.strong)")
    }

    // MARK: 5 · Botones nativos

    func testButtonsAreNative() throws {
        let files = try sources()
        // Sin exentar los archivos del control (`Remote*`): ahí se escondían dos cápsulas a mano (tanda 4).
        let own = { (f: Source) in f.name == "Buttons.swift" || f.name == "Surfaces.swift" || self.isPlayer(f) || self.isArt(f) }
        var problems = hits(#"\.buttonStyle\(\.glass\)"#, in: files, skip: own)
        problems += hits(#"buttonBorderShape\(\.circle\)"#, in: files, skip: own)
        // Un `.plain` que pinta su propia cápsula de color: eso es un botón nativo armado a mano.
        for file in files where !own(file) {
            for (i, line) in file.lines.enumerated() where line.contains(".buttonStyle(.plain)") && !line.contains("ds-exception:") {
                let window = file.lines[max(0, i - 8)...i].joined(separator: "\n")
                if window.range(ofRegex: #"\.background\([^)]*, in: Capsule\(\)\)"#) != nil {
                    problems.append("\(file.path):\(i + 1): botón .plain con cápsula de color")
                }
            }
        }
        check(problems, "Botón armado a mano: DSIconButton, dsPrimaryButton(size:), dsSecondaryButton, dsGlassButton")
    }

    /// A3 · BP-A (Fernando, 7 dic 2026): un solo botón principal, claro y sólido, igual en toda la app. Antes había cuatro
    /// recetas (vidrio, vidrio chico, sólido negro y `dsArtButton`, que pintaba con el color del arte, cosa que la TV prohíbe).
    /// Tope: una receta en el catálogo; nadie lo pinta con el color del arte ni le cambia el tinte encima.
    func testThereIsOnePrimaryButton() throws {
        let files = try sources()
        let catalog = try XCTUnwrap(files.first { $0.name == "Buttons.swift" })
        let recipes = catalog.lines.filter { $0.range(ofRegex: #"func ds\w*(Primary|Art)\w*Button\("#) != nil }
        XCTAssertEqual(recipes.count, 1, "Un solo botón principal (A3): \(recipes.count) recetas en Buttons.swift:\n" + recipes.joined(separator: "\n"))
        // El catálogo solo pinta lleno el principal y el botón de un aviso sólido (`dsOnSolidButton`).
        let prominent = catalog.lines.filter { $0.range(ofRegex: #"\.(borderedProminent|glassProminent)\b"#) != nil }
        XCTAssertLessThanOrEqual(prominent.count, 2, "Botón lleno nuevo en el catálogo: usa dsPrimaryButton")
        var problems = hits(#"dsArtButton|dsSolidPrimaryButton|\.glassProminent"#, in: files)
        problems += hits(#"dsPrimaryButton\([^)]*\)[^\n]*\.tint\("#, in: files)
        check(problems, "Un solo botón principal (A3): dsPrimaryButton, claro y sólido; nunca del color del arte ni con otro tinte")
    }

    // MARK: 6 · Una caja, una pieza

    /// También con ternario (`selected ? … : DS.surface`), `fillStrong`, esquinas desparejas, una forma guardada (`in: shape`)
    /// y la caja dibujada como forma (`RoundedRectangle(cornerRadius: DS.Radius.lg…).fill(DS.surface)`): antes solo veía la forma
    /// literal y se le escapaban (tanda 4). El relleno que cambia (elegida, la de ahora) va en `.dsCard(fill:)`.
    func testBoxesUseDSCard() throws {
        let files = try sources()
        let skip = { (f: Source) in f.name == "Surfaces.swift" || self.isTokens(f) || self.isPlayer(f) || self.isArt(f) }
        var problems = hits(#"\.background\([^\n]*DS\.(fill|fillStrong|surface|surfaceRaised)\b[^\n]*, in: (RoundedRectangle|UnevenRoundedRectangle|shape)\b"#, in: files, skip: skip)
        problems += hits(#"RoundedRectangle\(cornerRadius: DS\.Radius\.(lg|xl|xxl)[^)]*\)\.fill\(DS\.(fill|fillStrong|surface|surfaceRaised)\)"#, in: files, skip: skip)
        check(problems, "Caja armada a mano: .dsCard(.row / .card, fill:)")
    }

    // MARK: 7 · RoundedRectangle siempre continua

    func testRoundedRectanglesAreContinuous() throws {
        let files = try sources()
        let problems = hits(#"RoundedRectangle\(cornerRadius:"#, in: files, skip: isPlayer, unless: #"style:\s*\.continuous"#)
        check(problems, "RoundedRectangle sin style: .continuous")
    }

    // MARK: 8 · Movimiento con tokens

    func testMotionUsesTokens() throws {
        let files = try sources()
        var problems = hits(#"DS\.Motion\.\w+\(false\)"#, in: files)
        // Con o sin paréntesis (`.linear,` se escapaba; tanda 4). `CAMediaTimingFunction(name: .linear)` es de Core Animation.
        problems += hits(#"(?<![\w.]Motion)(?<![\w])\.(spring|snappy|bouncy|smooth|easeIn|easeOut|easeInOut|linear)\b"#, in: files,
                         skip: { self.isTokens($0) || self.isArt($0) }, unless: #"CAMediaTimingFunction"#)
        check(problems, "Movimiento a mano: DS.Motion.fade (también con «Reducir movimiento»), .snap, .reveal, .appear o los de siempre")
    }

    // MARK: 9 · Vacíos y cargas con su pieza

    func testEmptyAndLoadingStatesUsePieces() throws {
        let files = try sources()
        let own = { (f: Source) in ["Feedback.swift", "Surfaces.swift"].contains(f.name) || self.isPlayer(f) }
        var problems = hits(#"ProgressView\(\)"#, in: files, skip: own)
        problems += hits(#"ContentUnavailableView"#, in: files, skip: own)
        check(problems, "Carga o vacío a mano: DSLoadingState, DSInlineProgress, DSEmptyState o el esqueleto de su forma")
    }

    // MARK: 10 · Papel solo sobre arte

    /// El verde de «listo» se lee en los dos modos (`DesignTests.testBothAppearancesHaveReadableContrast`); el papel fijo
    /// (`DS.paper`, que no cambia con el modo) solo como fondo de algo que va sobre arte.
    func testPaperOnlyOverArt() throws {
        let files = try sources()
        let problems = hits(#"background\(DS\.paper"#, in: files, skip: { self.isTokens($0) || self.isArt($0) || self.isPlayer($0) })
        check(problems, "Fondo en papel fijo fuera del arte (no cambia con el modo): usa un papel (DS.primary, DS.surface…)")
    }

    // MARK: 11 · Ritmo de pantalla con DS.Layout

    /// El primer contenedor de cada pantalla que se desplaza (Screens/) separa lo suyo con `DS.Layout` (del título a lo suyo,
    /// entre subsecciones, entre secciones), como promete `DS.Layout` en Tokens.swift.
    func testScreensKeepTheLayoutRhythm() throws {
        let files = try sources(["Screens"])
        var problems: [String] = []
        for file in files where !isPlayer(file) && !isArt(file) {
            for (i, line) in file.lines.enumerated() where line.range(ofRegex: #"ScrollView(\(\.vertical[^)]*\)|\(\))?\s*\{"#) != nil {
                guard !line.contains("ds-exception:"), !line.contains(".horizontal") else { continue }
                // El primer stack de adentro (en los renglones que siguen).
                for next in file.lines[(i + 1)..<min(file.lines.count, i + 4)] {
                    guard next.range(ofRegex: #"^\s*(Lazy)?VStack\("#) != nil else { continue }
                    if next.contains("ds-exception:") { break }
                    if !next.contains("DS.Layout.") { problems.append("\(file.path):\(i + 1): \(next.trimmingCharacters(in: .whitespaces).prefix(110))") }
                    break
                }
            }
        }
        check(problems, "Primer stack de una pantalla sin DS.Layout (titleToContent, betweenSubsections, betweenSections)")
    }

    /// Entre secciones y entre listas el aire es siempre el mismo token, sin sumas a mano: todo stack que abre con un rótulo de
    /// sección (`DSSectionHead`, `DSChapterHead`) en sus primeros renglones separa con `DS.Layout`, en todas las pantallas y
    /// piezas, no solo el primero de la pantalla. Y ningún relleno vertical de una fila suma aire al hueco entre listas.
    func testEverySectionStackUsesTheLayoutRhythm() throws {
        let files = try sources()
        var problems: [String] = []
        for file in files where !isPlayer(file) && !isArt(file) {
            // También el que la pieza devuelve (`return VStack(`): «Estudios» y «Temporadas» se escapaban con `DS.Space.s2`.
            for (i, line) in file.lines.enumerated() where line.range(ofRegex: #"^\s*(return\s+)?(Lazy)?VStack\("#) != nil {
                // `DS.Space.s1`: el rótulo y su cuenta pegados (una sola pieza), no el aire entre listas.
                guard !line.contains("ds-exception:"), !line.contains("DS.Layout."), !line.contains("spacing: DS.Space.s1") else { continue }
                let next = file.lines[(i + 1)..<min(file.lines.count, i + 4)]
                if next.contains(where: { $0.contains("DSSectionHead(") || $0.contains("DSChapterHead(") }) {
                    problems.append("\(file.path):\(i + 1): \(line.trimmingCharacters(in: .whitespaces).prefix(110))")
                }
            }
        }
        // El aire de una tira con fondo no se suma al hueco (antes, «Descubre»: 24 entre tiras, 32 con fondo).
        problems += hits(#"\.padding\(\.vertical,\s*ambient\s*\?"#, in: files, skip: { self.isPlayer($0) })
        // Ni se resta el aire del stack para acomodar una fila (antes, Inicio: `betweenSubsections - betweenSections` bajo la
        // portada y `-betweenSections` sin saga): la fila va en un bloque sin aire propio y usa su token directo.
        problems += hits(#"-\s*DS\.Layout\.between(Sections|Subsections)\b"#, in: files, unless: "ds-exception:")
        problems += emptyHosts(in: files)
        check(problems, "Stack con rótulo de sección sin DS.Layout, aire sumado a mano entre listas, o pieza vacía que deja hueco")
    }

    // MARK: 12 · Hojas, cerrar y mayúsculas

    /// Toda hoja con encabezado propio usa `DSSheetHeader`; el ✕ de cerrar solo vive en `DSIconButton`; ningún texto se
    /// escribe en MAYÚSCULAS (las pone la pieza con `.textCase`, y así se traduce bien).
    func testSheetsCloseAndCase() throws {
        let files = try sources()
        var problems: [String] = []
        for file in files where file.lines.contains(where: { $0.contains(".dsSheetContent(") }) && !isPlayer(file) {
            problems += hits(#"\.recipe\(\.(title|section)\b"#, in: [file]).map { $0 + " (título de hoja: DSSheetHeader)" }
        }
        problems += hits(#"Image\(systemName:\s*"xmark"\)"#, in: files, skip: { ["Buttons.swift", "Surfaces.swift"].contains($0.name) || self.isPlayer($0) })
        problems += hits(#"Button\("Cerrar",[^)]*systemImage:\s*"xmark""#, in: files).map { $0 + " (cerrar: DSIconButton)" }
        // Las mayúsculas las pone una sola pieza (`dsCaps`, en CornerRibbon.swift), nunca el texto ni otra receta (D11).
        problems += hits(#"\.textCase\(\.uppercase\)|Text\([^)]*\.uppercased\(\)"#, in: files, skip: { $0.name == "CornerRibbon.swift" })
            .map { $0 + " (mayúsculas: .dsCaps())" }
        let acronyms = #"\b(IMDb|HDR|SDR|TMDB|IMDB|DTS|AAC|URL|PIN|VPN|API|MKV|HEVC|OK|DV|IPTV|UHD|FHD|LG|USB|QR|NYT|AFI|BAFTA|AI|HBO|ID|MB|GB|KB|FPS|DNS|IP|CAM|DVD|LocalDevVPN)\b"#   // CAM y DVD: ds-exception «siglas de calidad de video» (Fernando, 3 nov); LocalDevVPN es el nombre de una app
        problems += hits(#"Text\("[^"\\]*[A-ZÁÉÍÓÚÑ]{3,}"#, in: files, unless: nil).filter { hit in
            // Las siglas sí van en mayúsculas.
            let quoted = hit.components(separatedBy: "Text(\"").dropFirst().map { $0.components(separatedBy: "\"").first ?? "" }
            return quoted.contains { q in q.replacingOccurrences(of: acronyms, with: "", options: .regularExpression).range(ofRegex: "[A-ZÁÉÍÓÚÑ]{3,}") != nil }
        }
        check(problems, "Hojas, cerrar y mayúsculas")
    }

    // MARK: 13 · Tokens sin uso

    /// Todo token de `Tokens*.swift` se usa en algún lado (la app, el widget o otro token). Uno sin uso se borra.
    func testEveryTokenIsUsed() throws {
        let root = repo.appendingPathComponent("ios/App")
        let all = try ["Sources", "Widgets"].flatMap { folder -> [(String, String)] in
            let files = try XCTUnwrap(FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)).allObjects
            return try files.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.map { ($0.lastPathComponent, try SourceCache.text($0)) }
        }
        let corpus = all.map(\.1).joined(separator: "\n")
        // Cada `Dueño.token` que aparece en el código, como palabra completa (`portraitTop` no cuenta por `portraitTopClearance`).
        // Se junta una vez: buscar cada token en todo el código tardaba minutos.
        let pair = try NSRegularExpression(pattern: #"\b(\w+)\.(?=(\w+)\b)"#)   // encimados: `DS.Radius.lg` da `DS.Radius` y `Radius.lg`
        let corpusNS = corpus as NSString
        var used = Set<String>()
        for m in pair.matches(in: corpus, range: NSRange(location: 0, length: corpusNS.length)) {
            used.insert(corpusNS.substring(with: m.range(at: 1)) + "." + corpusNS.substring(with: m.range(at: 2)))
        }
        // También las declaraciones con tipo genérico (`portraitCenterRange: ClosedRange<CGFloat> = …`).
        let decl = try NSRegularExpression(pattern: #"static (?:let|var|func)\s+(\w+)|,\s*(\w+)\s*(?::\s*[A-Za-z]+(?:<[^>=]*>)?\s*)?=\s*(?![=])"#)
        var problems: [String] = []
        for (name, text) in all where name.hasPrefix("Tokens") {
            var scope: [String] = []
            var depth = 0, scopeDepth: [Int] = []
            for (i, line) in text.components(separatedBy: "\n").enumerated() {
                let code = line.trimmingCharacters(in: .whitespaces)
                if let m = line.range(ofRegex: #"^\s*(?:enum|struct)\s+\w+"#) {
                    scope.append(String(line[m].split(separator: " ").last ?? "")); scopeDepth.append(depth)
                }
                depth += line.filter { $0 == "{" }.count - line.filter { $0 == "}" }.count
                while let last = scopeDepth.last, depth <= last { scopeDepth.removeLast(); scope.removeLast() }
                guard code.hasPrefix("static"), !line.contains("ds-exception:"), let owner = scope.last else { continue }
                let ns = line as NSString
                for match in decl.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                    let range = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
                    guard range.location != NSNotFound else { continue }
                    let token = ns.substring(with: range)
                    // Usado como `Dueño.token`, o por su nombre en otro renglón del mismo archivo de tokens.
                    let qualified = used.contains("\(owner).\(token)") ? 1 : 0
                    let bare = (try? NSRegularExpression(pattern: "(?<![\\w.])\(token)\\b"))
                        .map { $0.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) > 1 } ?? false
                    if qualified == 0 && !bare { problems.append("\(name):\(i + 1): \(owner).\(token)") }
                }
            }
        }
        check(problems, "Tokens sin uso (bórralos)")
    }

    // MARK: 14 · Temporadas

    /// Decisión de Fernando (1 nov 2026): las cápsulas «T1, T2…» (`DSSeasonPicker`) van solo en el panel de episodios del
    /// reproductor; en la ficha, Mi media y la hoja de episodios, la lista desplegable (`DSSeasonMenu`).
    func testSeasonChipsOnlyInThePlayer() throws {
        let files = try sources()
        let problems = hits(#"DSSeasonPicker\("#, in: files, skip: { ["EpisodesPanel.swift", "Surfaces.swift"].contains($0.name) })
        check(problems, "Cápsulas de temporada fuera del reproductor: usa DSSeasonMenu (lista desplegable)")
    }

    // MARK: 14b · Una sola casilla de marcar

    /// Fernando, 7 dic 2026 (Tus plataformas): la palomita de lo marcado salía distinta en cada lista (una palomita suelta en
    /// Tus plataformas, el círculo en el color del texto en Decide por mí). Toda lista donde marcas varias usa `DSCheckMark`:
    /// el mismo círculo lleno en el color de lo marcado. Lo que se ve encima de un póster (`DSSelectMark`) es otra pieza.
    func testMarkedListsUseOneCheck() throws {
        let files = try sources()
        let problems = hits(#""checkmark\.circle\.fill" : "circle""#, in: files, skip: { $0.name == "DSRow.swift" || $0.name == "ListSelection.swift" })
        check(problems, "Casilla de marcar pintada a mano: usa DSCheckMark")
        // Y en la lista de un `Form` la palomita llega en los datos del `ForEach`: si la fila la lee del modelo, la lista no la
        // vuelve a pintar y sale un toque atrasada (Tus plataformas, 7 dic 2026).
        var stale: [String] = []
        for file in try sources() {
            for (i, line) in file.lines.enumerated() where line.contains("SettingsRow(") || line.contains("check: ") && line.contains("logo:") {
                guard line.contains("check:") || file.lines[i..<min(file.lines.count, i + 3)].contains(where: { $0.contains("check:") }) else { continue }
                let before = file.lines[max(0, i - 8)..<i]
                if let each = before.last(where: { $0.contains("ForEach(") }), !each.contains("on:") { stale.append("\(file.path):\(i + 1)") }
            }
        }
        check(stale, "Palomita leída del modelo dentro de la fila de una lista: pásala en los datos del ForEach (on:)")
    }

    // MARK: 15 · Confirmaciones que cancelan algo

    /// Pasada de Real-Debrid (3 nov 2026): si lo que confirma una pregunta es «Cancelar pedido» (o «Cancelar …»), iOS pone su
    /// propio «Cancelar» al lado: dos «cancelar» que hacen lo contrario. Esa pregunta nombra su salida («Seguir esperando»).
    func testCancellingSomethingNamesItsCancel() throws {
        var problems: [String] = []
        for file in try sources() {
            for (i, line) in file.lines.enumerated() where line.contains(".confirmationDialog(") || line.contains(".alert(") {
                let block = file.lines[i..<min(file.lines.count, i + 12)].joined(separator: "\n")
                let actions = block.components(separatedBy: "message").first ?? block
                if actions.range(ofRegex: #"Button\("Cancelar \w"#) != nil, !actions.contains("role: .cancel") {
                    problems.append("\(file.path):\(i + 1)")
                }
            }
        }
        check(problems, "Una pregunta que confirma «Cancelar …» lleva su botón de salida con nombre (role: .cancel)")
    }

    /// Decisiones del 3 nov 2026 (P3-B, P5-A, P6-A): un problema siempre trae su arreglo. «Avisos apagados» va con «Ajustes»
    /// (un botón, `actionTitle` o `opensNotificationSettings`); «Con esto no verías nada» y «Vuelve a conectar Real-Debrid» en
    /// una página son un `DSProblem` (sus arreglos son obligatorios).
    func testAProblemAlwaysBringsItsFix() throws {
        var problems: [String] = []
        for file in try sources() {
            for (i, line) in file.lines.enumerated() {
                let code = line.trimmingCharacters(in: .whitespaces)
                if code.hasPrefix("//") || line.contains("ds-exception:") { continue }
                let window = file.lines[i..<min(file.lines.count, i + 2)].joined(separator: "\n")
                if line.contains("\"Avisos apagados"), !["actionTitle", "opensNotificationSettings", "Label("].contains(where: window.contains) {
                    problems.append("\(file.path):\(i + 1): «Avisos apagados» sin «Ajustes»")
                }
                if line.contains("Text(\"Con esto no verías nada\")") || line.contains("UnavailableCause.reconnectDebrid.title"), !line.contains("DSProblem(") {
                    problems.append("\(file.path):\(i + 1): el problema va en un DSProblem, con su arreglo")
                }
            }
        }
        check(problems, "Un problema siempre trae su arreglo")
    }

    /// Volver a intentar algo que falló se dice igual en toda la app: «Reintentar» (9 dic 2026: había «Probar otra vez» e
    /// «Intentar otra vez» en la voz, el emparejamiento con PIN y el diagnóstico). Repetir una medición que salió bien
    /// (la prueba de velocidad) no es reintentar: lleva `ds-exception:` o queda fuera por su archivo.
    func testRetryIsAlwaysReintentar() throws {
        check(hits(#"Text\("(Volver a intentar|(Probar|Intentar) (otra vez|de nuevo))"\)"#, in: try sources()),
              "Volver a intentar se dice «Reintentar»")
    }

    /// Lo que dice la pantalla es verdad, también un botón: si se puede tocar, hace algo (3 dic 2026: «Botones» y «Ajustes» del
    /// juego de muestra no hacían nada). Una acción vacía (`) {}`) solo vale para salir de una pregunta (`role: .cancel`), el
    /// botón de cargando, un marcador apagado (`.disabled(true)` o `.allowsHitTesting(false)` justo debajo) y las muestras.
    func testATappableButtonAlwaysDoesSomething() throws {
        var problems: [String] = []
        for file in try sources() where file.name != "ComponentPreviews.swift" {
            for (i, line) in file.lines.enumerated() {
                let code = line.trimmingCharacters(in: .whitespaces)
                if code.hasPrefix("//") || code.hasPrefix("func ") || code.hasPrefix("init(") || line.contains("ds-exception:") { continue }
                guard line.range(ofRegex: #"\)\s*\{\s*\}\s*,?\s*$"#) != nil,
                      !line.contains("role: .cancel"), !line.contains("loading: true") else { continue }
                let below = file.lines[min(file.lines.count - 1, i + 1)..<min(file.lines.count, i + 4)].joined(separator: "\n")
                if below.contains(".disabled(true)") || below.contains(".allowsHitTesting(false)") { continue }
                problems.append("\(file.path):\(i + 1)")
            }
        }
        check(problems, "Un botón que se puede tocar hace algo; si no hay nada que hacer, no se pone")
    }

    /// P6-A: lo que dice la pantalla es verdad al abrirla. Tu cuenta de Real-Debrid le pregunta a Real-Debrid al abrirse
    /// (`recheck`) y solo dice «Conectada» con lo que se confirmó en esta visita.
    func testWhatTheScreenSaysIsTrueWhenItOpens() throws {
        let page = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "DebridAccountView.swift" })
        var problems: [String] = []
        // Una vez por visita (da8f60e3: al volver de «Tus pedidos» o «Cambiar clave» no se pregunta otra vez).
        if !page.lines.contains(where: { $0.contains(".task {") && $0.contains("await model.recheck() }") }) { problems.append("la página no revisa tu clave al abrirse") }
        for (i, line) in page.lines.enumerated() where line.contains("Text(\"Conectada\")") && !line.contains("case .confirmed") {
            problems.append("\(page.path):\(i + 1): «Conectada» sin confirmar en esta visita")
        }
        check(problems, "Lo que dice la pantalla es verdad al abrirla")
    }

    // MARK: Auditoría del iPhone (IOS-1…IOS-19, 3 nov 2026)

    /// IOS-1, IOS-2: «Conectada» solo con lo que contestó en esta visita (la TV: «✓ Conectado» si habló hace menos de 2 min).
    /// Tu Real-Debrid con `case .confirmed`, tu TV con `case .answered`; nunca con solo tener algo guardado (`isConfigured`).
    func testConnectedOnlyIfItAnswered() throws {
        var problems: [String] = []
        for file in try sources(["Screens"]) {
            for (i, line) in file.lines.enumerated() where line.contains("Text(\"Conectada") && !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                let before = file.lines[max(0, i - 2)...i].joined(separator: "\n")
                if !before.contains("case .confirmed") && !before.contains("case .answered") || line.contains("isConfigured") {
                    problems.append("\(file.path):\(i + 1): «Conectada» sin haber contestado")
                }
            }
        }
        check(problems, "Conectado solo si contestó")
    }

    /// IOS-7, como la TV: lo terminado no se cancela, se quita («Quitar de tu Real-Debrid»); y cancelar siempre pregunta
    /// antes, con la misma pregunta (`debridCancelConfirmation`) en la ficha, en la hoja y en la lista.
    func testFinishedIsRemovedNotCancelled() throws {
        var problems: [String] = []
        for file in try sources() {
            for (i, line) in file.lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                if line.contains("\"Cancelar pedido\""), line.contains("cancelRequest(") {
                    problems.append("\(file.path):\(i + 1): «Cancelar pedido» sin preguntar antes")
                }
                if line.contains("\"¿Cancelar el pedido?\""), file.name != "DebridRequests.swift" {
                    problems.append("\(file.path):\(i + 1): la pregunta de cancelar es `debridCancelConfirmation`")
                }
                // Juegos (30 nov 2026): quitar un juego del iPhone o cancelar su bajada borra GB; el botón pregunta antes
                // (`dsConfirm`) y nunca borra directo desde el botón ni desliza sin preguntar.
                let inDialog = file.lines[max(0, i - 3)..<i].contains { $0.contains("confirmationDialog(") || $0.contains("dsConfirm(") }
                if file.path.contains("Screens/Games/"), line.contains("Button("), line.contains("perform(.quitar") || line.contains("cancelDownload("), !inDialog {
                    problems.append("\(file.path):\(i + 1): quitar o cancelar un juego pregunta antes")
                }
                if file.name == "DebridRequestsView.swift" || file.name == "DebridRequests.swift",
                   line.contains("\"Cancelar pedido\""), !line.contains("finished ?"), !line.contains("role: .destructive, action: perform") {
                    problems.append("\(file.path):\(i + 1): lo terminado se quita («Quitar de tu Real-Debrid»), no se cancela")
                }
            }
        }
        check(problems, "Lo terminado no se cancela, se quita")
    }

    /// IOS-8: «Te aviso cuando esté listo» solo si este aparato va a avisar (con permiso y pedido desde aquí). Cada renglón de
    /// un pedido dice si avisa (`notifies:`).
    func testNoPromiseToNotifyWithoutPermission() throws {
        var problems = hits("DebridRequestWords\\.detail\\(", in: try sources(), unless: "notifies:")
        // Juegos: «te aviso al terminar» solo sale de `GameDetailView.downloadNote(…, notifies:)`.
        problems += hits("[Tt]e avisa al terminar", in: try sources(), unless: "notifies")
        check(problems, "Sin permiso no se promete avisar: DebridRequestWords.detail y downloadNote llevan `notifies:`")
    }

    /// Ningún nombre dos veces (30 nov 2026: en el destacado de Juegos, «Luigi's Mansion 3» salía encima de sí mismo). El
    /// arte de fondo sin imagen (`bleed`: destacados, encabezado de la ficha) no escribe el nombre: ya va encima.
    func testBleedStandInIsUnnamed() throws {
        let posters = try XCTUnwrap(try sources(["Design"]).first { $0.name == "Posters.swift" })
        let problems = posters.lines.enumerated()
            .filter { $0.element.contains("PosterStandIn(") && !$0.element.contains("struct ") && !$0.element.contains("named: !bleed") }
            .map { "\(posters.path):\($0.offset + 1)" }
        check(problems, "El arte de fondo sin imagen no repite el nombre (`PosterStandIn(…, named: !bleed)`)")
    }


    /// Lo nuevo de iOS 27 va tras `#if compiler(>=6.4)`: el Xcode de la CI (26.3) no lo conoce y la app dejaba de compilar
    /// en GitHub (1 dic 2026, `visibilityPriority` en la barra de Inicio).
    func testIOS27APIsCompileWithTheCIXcode() throws {
        var problems: [String] = []
        for file in try sources(["Design", "Screens", "Platform"]) {
            for (i, line) in file.lines.enumerated() where line.contains("#available(iOS 27") {
                let before = file.lines[max(0, i - 6)..<i]
                let guarded = before.lastIndex { $0.contains("#if compiler(>=6.4)") }
                let closed = before.lastIndex { $0.contains("#endif") || $0.contains("#else") }
                if guarded == nil || (closed ?? -1) > guarded! { problems.append("\(file.path):\(i + 1)") }
            }
        }
        check(problems, "API de iOS 27 sin `#if compiler(>=6.4)` (la CI compila con Xcode 26.3)")
    }


    // MARK: Pulido de la 1729 (Fernando, 3 nov 2026)

    /// Una pantalla no se suelta al final (Fernando, 26 nov 2026: en la ficha de Endgame «seguía para abajo» a un hueco y luego
    /// brincaba). Una pila perezosa adivina el alto de lo que no ha armado: solo vale para listas largas (`ForEach`) o los
    /// feeds de muchas filas que ya la usan; unos cuantos bloques grandes van en una pila normal.
    func testLazyStacksAreOnlyForLongLists() throws {
        let feeds: Set<String> = ["HomeView.swift", "ListsView.swift", "ListsView+Parts.swift", "MiMediaView.swift", "LibraryHome.swift"]
        var problems: [String] = []
        for file in try sources() where !feeds.contains(file.name) {
            for (i, line) in file.lines.enumerated() where line.contains("LazyVStack(") && !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                let window = file.lines[i..<min(file.lines.count, i + 4)].joined(separator: "\n")
                if !window.contains("ForEach") { problems.append("\(file.path):\(i + 1)") }
            }
        }
        check(problems, "Pila perezosa sin lista larga (se suelta al final)")
    }

    /// Una hoja mide lo que trae (`fittedSheet`, `fittedScrollSheet`): nunca media pantalla con un hueco abajo. Las de antes
    /// con `.medium` quedan en la lista y solo puede bajar; «¿Qué es esto?» se mide sola (quien la abre no le pone alturas).
    func testSheetsFitTheirContent() throws {
        let files = try sources()
        let before: Set<String> = ["SettingsView.swift", "PlayerScreen+Panel.swift", "RatingReminderHost.swift"]
        var problems = hits(#"presentationDetents\(\[\.medium"#, in: files, skip: { before.contains($0.name) }).map { $0 + " (usa fittedSheet o fittedScrollSheet)" }
        problems += hits(#"DebridExplainer\([^\n]*presentationDetents"#, in: files).map { $0 + " (DebridExplainer ya se mide sola)" }
        // Una hoja de la plantilla (`DSSheet`) sin medida abre a pantalla completa: «Cómo lo ves» dejaba media hoja vacía (26 nov).
        problems += files.filter { f in f.lines.contains { $0.contains("DSSheet(") } && !f.lines.contains { $0.contains("fittedSheet") || $0.contains("fittedScrollSheet") || $0.contains("presentationDetents") } }   // también «quien la abre la mide (`fittedSheet`)»
            .map { "\($0.path): DSSheet sin fittedSheet ni fittedScrollSheet" }
        check(problems, "Hoja con hueco abajo")
    }

    /// Una confirmación que hay que explicar («No se puede deshacer», qué pasa) va en su hoja con su botón (`DebridRedeemSheet`),
    /// no en una pregunta del sistema. Un sí/no corto y destructivo («¿Quitar?») sigue siendo la pregunta de iOS.
    func testImportantConfirmationsGoInTheirOwnSheet() throws {
        var problems: [String] = []
        for file in try sources() {
            for (i, line) in file.lines.enumerated() where line.contains("confirmationDialog(") {
                let window = file.lines[i..<min(file.lines.count, i + 8)].joined(separator: "\n")
                if window.contains("No se puede deshacer") { problems.append("\(file.path):\(i + 1): explícalo en su hoja") }
            }
        }
        check(problems, "Confirmación importante en una pregunta del sistema")
    }

    /// El ícono junto a su texto va en su columna, centrado y a la altura del primer renglón (`IconBeside`); las ideas de
    /// «¿Qué es esto?», en `DSExplainerCard` (su cuadro de color, centrado con el texto).
    func testIconsBesideTextAreCentered() throws {
        let files = try sources(["Design"])
        let beside = try XCTUnwrap(files.first { $0.name == "DebridRequests.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(beside.contains("HStackLayout(alignment: .firstTextBaseline"), "IconBeside: a la altura del primer renglón")
        let explainer = try XCTUnwrap(files.first { $0.name == "Explainer.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(explainer.contains("IconBeside("), "«¿Qué es esto?» usa DSExplainerCard")
        XCTAssertTrue(explainer.contains("accessibilityReduceMotion"), "la animación respeta «Reducir movimiento»")
    }

    // MARK: La 1774 (Fernando, 4 nov 2026)

    /// Una hoja con asa no lleva además una ✕ para cerrar: se jala hacia abajo (Fernando, 4 nov 2026: «tiene una X; quítala,
    /// ya tiene la barrita»). `DSSheetHeader` ya no la pone. La ✕ «Cerrar» solo va donde no se puede deslizar para cerrar:
    /// pantalla completa (el mazo, tu año, las historias), los paneles fijos (el control de la TV a la derecha, la ficha) y las tarjetas de
    /// la voz dentro del control. «Decide por mí» sí la lleva: lo pidió Fernando el 13 nov 2026 (DE1, «la hoja lleva ✕»).
    func testSheetsWithAGrabberHaveNoCloseButton() throws {
        let files = try sources()
        let noSwipe: Set<String> = ["MatchDeckScreen.swift", "WrappedView.swift", "Stories.swift", "RemoteSheet.swift", "RemoteSheet+Panel.swift", "TitlePanel.swift", "VoiceRow.swift",
                                    "DecideView.swift", "GameLaunchView.swift"]   // abrir un juego: pantalla completa, sin asa
        var problems = hits(#"DSSheetHeader\([^\n]*close:"#, in: files).map { $0 + " (la hoja se cierra jalándola)" }
        problems += hits(#"(DSIconButton\(symbol: "xmark", label: "Cerrar"|Button\("Cerrar", systemImage: "xmark")"#, in: files,
                         skip: { noSwipe.contains($0.name) }).map { $0 + " (una hoja con asa no lleva ✕)" }
        check(problems, "Hoja con asa y ✕ a la vez")
    }
}
