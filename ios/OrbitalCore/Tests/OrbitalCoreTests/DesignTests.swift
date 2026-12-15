import XCTest
@testable import OrbitalCore

/// La regla «nada se crea suelto» (como `tests/web/design-system.test.mjs` en la TV): la paleta es la misma que la de
/// Orbital y las pantallas no escriben colores, tamaños de letra ni duraciones a mano.
final class DesignTests: XCTestCase {
    var repo: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url
    }

    /// Ritmo (Fernando, 5 nov 2026): una esquina chica, una de tarjeta y la cápsula, como la TV.
    /// Una cápsula que se queda con una sola pieza lleva el mismo aire a los dos lados (Fernando, 25 nov 2026: con la TV
    /// reproduciendo, la de Inicio quedaba solo con tu foto y le sobraba aire a la izquierda, el del control que ya no estaba).
    func testCapsuleWithOnePieceHasEvenAir() throws {
        let code = try SourceCache.text(repo.appendingPathComponent("ios/App/Sources/Screens/HomeHeader.swift"))
        XCTAssertTrue(code.contains("remote ? DS.Space.s4 : DS.Space.s1"), "sin el control, el aire de la izquierda debe ser el de la derecha (s1)")
        XCTAssertTrue(code.contains(".padding(.leading, Self.leadingAir(remote: showsRemote && !kindOpen)).padding(.trailing, DS.Space.s1)"),
                      "la cápsula de Inicio debe pedir su aire izquierdo según si lleva el control")
    }

    func testRadiiFollowTheRhythm() {
        let radii: Set<Double> = [DesignTokens.Radius.xs, DesignTokens.Radius.sm, DesignTokens.Radius.md,
                                  DesignTokens.Radius.lg, DesignTokens.Radius.xl, DesignTokens.Radius.xxl]
        XCTAssertEqual(radii, [8, 16])
        XCTAssertEqual(DesignTokens.Radius.pill, 999)
    }

    func testPaletteMatchesOrbitalsPaletteJSON() throws {
        let data = try Data(contentsOf: repo.appendingPathComponent("orbital/web/styles/palette.json"))
        let json = try XCTUnwrap(JSON.parse(data)?.object)
        for (name, hex) in DesignTokens.palette {
            XCTAssertEqual(json[name]?.string?.lowercased(), hex.lowercased(), "el color \(name) cambió en Orbital: actualiza DesignTokens")
        }
        let known = Set(DesignTokens.palette.keys)
        for key in json.keys where key != "_" { XCTAssertTrue(known.contains(key), "Orbital tiene un color nuevo («\(key)») que falta en DesignTokens") }
    }

    /// Una sola experiencia: espacios, radios, duraciones, opacidades y papeles iguales a `design/tokens.json`, el archivo que
    /// también vigila la TV (`tests/web/design-parity.test.mjs`, que además lee este código en CI).
    func testTokensMatchSharedJSON() throws {
        let data = try Data(contentsOf: repo.appendingPathComponent("design/tokens.json"))
        let json = try XCTUnwrap(JSON.parse(data)?.object)
        func num(_ value: JSON?) -> Double? {
            switch value { case .int(let i)?: Double(i); case .double(let d)?: d; default: nil }
        }
        func group(_ name: String) throws -> [String: JSON] { try XCTUnwrap(json[name]?.object, "falta «\(name)» en tokens.json") }

        let space = try group("space")
        // Siete pasos y nada más (D3-B, 20 nov 2026): tokens.json no tiene otros.
        let spaces: [String: Double] = ["1": DesignTokens.Space.s1, "2": DesignTokens.Space.s2, "4": DesignTokens.Space.s4, "6": DesignTokens.Space.s6,
                                        "8": DesignTokens.Space.s8, "12": DesignTokens.Space.s12, "16": DesignTokens.Space.s16]
        for (key, value) in spaces { XCTAssertEqual(num(space[key]), value, "Space.s\(key)") }
        XCTAssertEqual(Set(space.keys.filter { $0 != "_" }), Set(spaces.keys), "la escala de espacios es de siete pasos (D3-B)")

        let radius = try group("radius")
        let radii: [String: Double] = ["xs": DesignTokens.Radius.xs, "sm": DesignTokens.Radius.sm, "md": DesignTokens.Radius.md,
                                       "lg": DesignTokens.Radius.lg, "xl": DesignTokens.Radius.xl, "xxl": DesignTokens.Radius.xxl]
        for (key, value) in radii { XCTAssertEqual(num(radius[key]?.object?["value"]), value, "Radius.\(key)") }

        let duration = try group("duration")
        let motion: [String: Double] = ["fast": DesignTokens.Motion.fast, "base": DesignTokens.Motion.base, "slow": DesignTokens.Motion.slow,
                                        "enter": DesignTokens.Motion.enter, "tint": DesignTokens.Motion.tint]
        for (key, seconds) in motion { XCTAssertEqual(num(duration[key]), (seconds * 1000).rounded(), "Motion.\(key) (la TV manda)") }

        let opacity = try group("opacity")
        let opacities: [String: Double] = ["hairline": DesignTokens.Opacity.hairline, "fill": DesignTokens.Opacity.fill, "fillStrong": DesignTokens.Opacity.fillStrong,
                                           "faint": DesignTokens.Opacity.faint, "track": DesignTokens.Opacity.track, "scrim": DesignTokens.Opacity.scrim,
                                           "badge": DesignTokens.Opacity.badge, "onArtSecondary": DesignTokens.Opacity.onArtSecondary]
        for (key, value) in opacities { XCTAssertEqual(num(opacity[key]?.object?["value"]), value, "Opacity.\(key)") }

        let platforms = try group("platforms")
        for (brand, hex) in DesignTokens.Platform.hex { XCTAssertEqual(platforms[brand]?.string, hex, "Platform.\(brand)") }

        // Los papeles en oscuro: el color de la paleta (o el del iPhone, si la diferencia está explicada).
        let roles = try group("roles")
        for role in DesignTokens.Role.allCases {
            let spec = try XCTUnwrap(roles[role.rawValue]?.object, "tokens.json no tiene el papel «\(role.rawValue)»")
            guard let name = spec["ios"]?.string ?? spec["color"]?.string else { continue }   // `overlay`: lo revisa la prueba de la TV
            XCTAssertEqual(role.hex.dark.lowercased(), DesignTokens.palette[name], "Role.\(role.rawValue) (oscuro)")
        }
    }

    /// Revisión del 11 nov: «0 de 22 vistos» daba 3,15:1 sobre el fondo teñido de la serie. El texto atenuado y el tenue del
    /// iPhone se leen (AA, 4.5:1) sobre cualquier tono que el arte le dé al fondo, en los dos modos y con «Aumentar contraste».
    func testMutedTextIsReadableOnEveryArtTint() {
        typealias P = DesignTokens.PhoneRole
        for light in [false, true] {
            let backs = DesignTokens.artBackdrops(light: light) + [light ? DesignTokens.Role.background.hex.light : DesignTokens.Role.background.hex.dark,
                                                                   light ? DesignTokens.Role.surface.hex.light : DesignTokens.Role.surface.hex.dark]
            for role in [P.mutedOnArt, .faintOnArt] {
                for high in [false, true] {
                    let pair = high ? role.highContrastHex : role.hex
                    let worst = backs.map { DesignTokens.contrast(light ? pair.light : pair.dark, $0) }.min() ?? 0
                    XCTAssertGreaterThanOrEqual(worst, 4.5, "\(role) en \(light ? "claro" : "oscuro")\(high ? " con alto contraste" : ""): \(worst)")
                }
            }
        }
        // El de la TV (ink-250) no alcanza sobre el arte: por eso el iPhone tiene el suyo.
        let tv = DesignTokens.artBackdrops(light: false).map { DesignTokens.contrast(DesignTokens.Role.secondaryLabel.hex.dark, $0) }.min() ?? 0
        XCTAssertLessThan(tv, 4.5)
        // Y ninguna pantalla vuelve al de la TV para el texto atenuado (`DS.textMuted` es el que se lee sobre el arte).
        let tokens = (try? SourceCache.text(repo.appendingPathComponent("ios/App/Sources/Design/Tokens.swift"))) ?? ""
        XCTAssertTrue(tokens.contains("static let textMuted = role(DesignTokens.PhoneRole.mutedOnArt)"))
        XCTAssertTrue(tokens.contains("static let textFaint = role(DesignTokens.PhoneRole.faintOnArt)"))
    }

    /// Modo claro y oscuro: el texto se lee en los dos (WCAG AA), y el acento y la acción principal se distinguen del fondo.
    func testBothAppearancesHaveReadableContrast() {
        typealias R = DesignTokens.Role
        for mode in ["dark", "light"] {
            func hex(_ role: R) -> String { mode == "dark" ? role.hex.dark : role.hex.light }
            for background in [R.background, .surface] {
                XCTAssertGreaterThanOrEqual(DesignTokens.contrast(hex(.label), hex(background)), 7, "\(mode): texto sobre \(background)")
                XCTAssertGreaterThanOrEqual(DesignTokens.contrast(hex(.secondaryLabel), hex(background)), 4.5, "\(mode): texto secundario sobre \(background)")
                XCTAssertGreaterThanOrEqual(DesignTokens.contrast(hex(.accent), hex(background)), 4.5, "\(mode): el acento se lee sobre \(background)")
                XCTAssertGreaterThanOrEqual(DesignTokens.contrast(hex(.live), hex(background)), 4.5, "\(mode): «En vivo» se lee sobre \(background)")
                XCTAssertGreaterThanOrEqual(DesignTokens.contrast(hex(.danger), hex(background)), 4.5, "\(mode): el error se lee sobre \(background)")
            }
            XCTAssertGreaterThanOrEqual(DesignTokens.contrast(hex(.onPrimary), hex(.primary)), 7, "\(mode): texto del botón principal")
            // Los papeles solo del iPhone (`PhoneRole`, fuera de tokens.json): el verde de «listo» se lee sobre el fondo y la
            // superficie, y «Hoy» y el listón «Nuevo» (texto chico) sobre el verde (antes ≈ 2:1 en claro). Con «Aumentar
            // contraste», más.
            typealias P = DesignTokens.PhoneRole
            func phone(_ role: P) -> String { mode == "dark" ? role.hex.dark : role.hex.light }
            func phoneHigh(_ role: P) -> String { mode == "dark" ? role.highContrastHex.dark : role.highContrastHex.light }
            for background in [R.background, .surface] {
                XCTAssertGreaterThanOrEqual(DesignTokens.contrast(phone(.success), hex(background)), 4.5, "\(mode): el verde de «listo» se lee sobre \(background)")
            }
            XCTAssertGreaterThanOrEqual(DesignTokens.contrast(phone(.onSuccess), phone(.success)), 4.5, "\(mode): texto sobre el verde de «listo»")
            // El turquesa de lo nuevo («Hoy», «Nuevo»): se lee sobre el fondo y la superficie, y el listón sobre él.
            for background in [R.background, .surface] {
                XCTAssertGreaterThanOrEqual(DesignTokens.contrast(phone(.fresh), hex(background)), 4.5, "\(mode): el turquesa de lo nuevo se lee sobre \(background)")
            }
            XCTAssertGreaterThanOrEqual(DesignTokens.contrast(phone(.onFresh), phone(.fresh)), 4.5, "\(mode): texto sobre el turquesa de lo nuevo")
            // «Aumentar contraste»: cada texto contrasta más que en el modo normal y el fondo se separa más de la superficie.
            func high(_ role: R) -> String { mode == "dark" ? role.highContrastHex.dark : role.highContrastHex.light }
            for background in [R.background, .surface] {
                for role in [R.label, .secondaryLabel, .tertiaryLabel, .accent, .live, .warning, .danger] {
                    XCTAssertGreaterThan(DesignTokens.contrast(high(role), high(background)), DesignTokens.contrast(hex(role), hex(background)),
                                         "\(mode) con alto contraste: \(role) sobre \(background)")
                }
                XCTAssertGreaterThanOrEqual(DesignTokens.contrast(high(.secondaryLabel), high(background)), 7, "\(mode) con alto contraste: texto secundario sobre \(background)")
            }
            XCTAssertGreaterThan(DesignTokens.contrast(high(.background), high(.surface)), DesignTokens.contrast(hex(.background), hex(.surface)),
                                 "\(mode) con alto contraste: el fondo se separa más de la superficie")
            XCTAssertGreaterThanOrEqual(DesignTokens.contrast(high(.onPrimary), high(.primary)), 7, "\(mode) con alto contraste: texto del botón principal")
            XCTAssertGreaterThan(DesignTokens.contrast(phoneHigh(.onSuccess), phoneHigh(.success)), DesignTokens.contrast(phone(.onSuccess), phone(.success)),
                                 "\(mode) con alto contraste: texto sobre el verde de «listo»")
            for background in [R.background, .surface] {
                XCTAssertGreaterThan(DesignTokens.contrast(phoneHigh(.success), high(background)), DesignTokens.contrast(phone(.success), hex(background)),
                                     "\(mode) con alto contraste: el verde de «listo» sobre \(background)")
            }
            // Los íconos de las listas (no son texto: 3:1).
            for (name, tint) in DesignTokens.ListTint.hex {
                for background in [R.background, .surface] {
                    let color = mode == "dark" ? tint.dark : tint.light
                    XCTAssertGreaterThanOrEqual(DesignTokens.contrast(color, hex(background)), 3, "\(mode): el color de la lista «\(name)» sobre \(background)")
                }
            }
        }
    }

    func testHexParsing() throws {
        let c = try XCTUnwrap(rgb(hex: "#f5f4f0"))
        XCTAssertEqual(c.r, 245.0 / 255, accuracy: 1e-9)
        XCTAssertNil(rgb(hex: "#12345")); XCTAssertNil(rgb(hex: "zzzzzz"))
        for (_, hex) in DesignTokens.palette { XCTAssertNotNil(rgb(hex: hex)) }
    }

    /// Los encabezados en dos niveles (30 oct 2026; regla A del 31 oct): una sección (`level: .section`, el rótulo) va sola,
    /// sin porqué; una subsección (toda fila o estante: `DSSectionHead`, `Shelf`, `Rail`) lleva su porqué solo si ayuda.
    func testSectionsHaveNoReasonAndSubsectionsAlwaysDo() throws {
        let screens = repo.appendingPathComponent("ios/App/Sources/Screens")
        let files = try FileManager.default.contentsOfDirectory(at: screens, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        var problems: [String] = []
        for file in files {
            let text = try SourceCache.text(file)
            let chars = Array(text)
            for name in ["DSSectionHead(", "Shelf(", "Rail("] {
                var search = text.startIndex
                while let found = text.range(of: name, range: search..<text.endIndex) {
                    search = found.upperBound
                    let start = text.distance(from: text.startIndex, to: found.lowerBound)
                    // Solo la pieza misma (no `HomeShelf(` ni `struct Rail(`).
                    if start > 0, chars[start - 1].isLetter || chars[start - 1].isNumber { continue }
                    var depth = 1, end = start + name.count
                    while depth > 0, end < chars.count { if chars[end] == "(" { depth += 1 } else if chars[end] == ")" { depth -= 1 }; end += 1 }
                    let call = String(chars[start..<end])
                    let line = chars[..<start].filter { $0 == "\n" }.count + 1
                    // Una excepción marcada en su renglón (`ds-exception: motivo`) se respeta.
                    let lineEnd = chars[end...].firstIndex(of: "\n") ?? chars.count
                    if String(chars[end..<lineEnd]).contains("ds-exception:") { continue }
                    let section = call.contains("level: .section"), reason = call.contains("eyebrow:") || call.contains("meta:")
                    if section && reason { problems.append("\(file.lastPathComponent):\(line): una sección no lleva porqué (lo que explica va en el cuerpo)") }
                }
            }
        }
        XCTAssertTrue(problems.isEmpty, "Encabezados fuera de la regla:\n" + problems.joined(separator: "\n"))
    }

    /// El porqué de una subsección cabe en un renglón en un iPhone SE (≤ 38 letras) y no promete cifras que pueden cambiar
    /// (lenguaje de diseño, regla 3: «Más de 50 formas» mentía si había menos).
    func testReasonsFitOneLineAndPromiseNoNumbers() throws {
        let roots = ["ios/App/Sources/Screens", "ios/App/Sources/Design"].map { repo.appendingPathComponent($0) }
        let files = roots.compactMap { FileManager.default.enumerator(at: $0, includingPropertiesForKeys: nil) }.flatMap { $0.allObjects }
        let pattern = try NSRegularExpression(pattern: #"(?:eyebrow:|Eyebrow\(text:)\s*Text\("([^"\\]*)"\)"#)
        var problems: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try SourceCache.text(file)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(match.range(at: 1), in: text) else { continue }
                let reason = String(text[range])
                if reason.count > 38 { problems.append("\(file.lastPathComponent): «\(reason)» (\(reason.count) letras, máximo 38)") }
                if reason.range(ofRegex: #"\d"#) != nil { problems.append("\(file.lastPathComponent): «\(reason)» promete una cifra") }
            }
        }
        XCTAssertTrue(problems.isEmpty, "Porqués fuera de la regla:\n" + problems.joined(separator: "\n"))
    }

    /// Un contenedor con identificador no tapa los de adentro (lenguaje de diseño, regla 8): SwiftUI le pone el id del
    /// contenedor a cada hijo si no se declara `.accessibilityElement(children: .contain)`, y VoiceOver y las pruebas de
    /// interfaz ya no encuentran sus botones (pasó en el mazo, el Wrapped, el filtro, la repisa, la ficha y Ajustes).
    func testContainersWithAnIdentifierKeepTheirChildren() throws {
        let roots = ["ios/App/Sources/Screens", "ios/App/Sources/Design"].map { repo.appendingPathComponent($0) }
        let files = roots.compactMap { FileManager.default.enumerator(at: $0, includingPropertiesForKeys: nil) }.flatMap { $0.allObjects }
        // `Group` no cuenta: no es un contenedor, le pasa el id a su único hijo.
        let containers = #"^(VStack|HStack|ZStack|LazyVStack|LazyHStack|LazyVGrid|LazyHGrid|ScrollView|GeometryReader|List|Form)\b"#
        var problems: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            let lines = try SourceCache.lines(file)
            for (index, line) in lines.enumerated() where line.contains(".accessibilityIdentifier(") && !line.contains("ds-exception:") {
                // Sube por la cadena de modificadores hasta lo que los recibe, saltando los cierres y argumentos de cada
                // modificador (`.task { … }`, `.gesture(…)`): 19 nov 2026, la lección se escondía detrás de su `.task`.
                guard line.trimmingCharacters(in: .whitespaces).hasPrefix("."), !line.contains(".accessibilityElement(") else { continue }
                var balance = 0, opener = index - 1, contained = false
                while opener >= 0 {
                    let l = lines[opener]
                    balance += l.filter { $0 == "}" || $0 == ")" }.count - l.filter { $0 == "{" || $0 == "(" }.count
                    let trimmed = l.trimmingCharacters(in: .whitespaces)
                    if balance <= 0 {
                        if !trimmed.hasPrefix(".") { break }
                        if trimmed.hasPrefix(".accessibilityElement(") { contained = true }
                    }
                    opener -= 1
                }
                guard opener >= 0, !contained else { continue }
                let start = lines[opener].trimmingCharacters(in: .whitespaces)
                if start.range(ofRegex: containers) != nil {
                    problems.append("\(file.lastPathComponent):\(index + 1): \(start.prefix(40))… lleva id sin .accessibilityElement(children: .contain)")
                }
            }
        }
        XCTAssertTrue(problems.isEmpty, "Contenedores que tapan los ids de adentro:\n" + problems.joined(separator: "\n"))
    }

    /// Los archivos de pantalla (todo lo que no es el sistema de diseño) no pintan nada «suelto».
    /// Lo que una escena animada sí puede escribir a mano: sus medidas y su movimiento (los colores y la letra, nunca).
    static let sceneFree: Set<String> = ["espacio a mano", "separación a mano", "radio a mano", "trazo a mano", "desplazamiento a mano",
                                         "escala a mano", "sombra a mano", "medida a mano", "opacidad a mano"]

    func testScreensUseOnlyDesignSystemTokens() throws {
        // Las pantallas y la extensión de widgets (que usa los mismos tokens: `Sources/Design/Tokens.swift`).
        let sources = repo.appendingPathComponent("ios/App")
        let roots = ["ios/App/Sources", "ios/App/Widgets"].map { repo.appendingPathComponent($0) }
        let files = roots.compactMap { FileManager.default.enumerator(at: $0, includingPropertiesForKeys: nil) }.flatMap { $0.allObjects }
        XCTAssertEqual(files.isEmpty, false, "faltan ios/App/Sources y ios/App/Widgets")
        let forbidden: [(String, String)] = [
            (#"Color\(\s*(red|white|hue|\.sRGB)"#, "color escrito a mano"), (#"Color\(\s*""#, "color por nombre (usa un token)"),
            (#"UIColor\(\s*(red|white|hue|named)"#, "UIColor a mano"), (#"#colorLiteral"#, "color literal"), (#"\.foregroundColor\(\.(red|blue|green|white|black|gray|yellow|orange|pink|purple)"#, "color del sistema"),
            (#"\.(red|blue|green|yellow|orange|pink|purple)\b(?!\w)"#, "color del sistema"),
            (#"\.font\(\.system\(size:"#, "tamaño de letra a mano"), (#"\.animation\(\.[a-zA-Z]+\(duration:\s*[0-9.]+"#, "duración a mano"),
            (#"withAnimation\(\.[a-zA-Z]+\(duration:\s*[0-9.]+"#, "duración a mano"), (#"\.cornerRadius\(\s*[0-9]"#, "radio a mano"),
            (#"\.padding\(\s*[0-9]"#, "espacio a mano"), (#"\.zIndex\(\s*[0-9]"#, "capa a mano"),
            (#"\.frame\([^)]*\b(width|height|minHeight|maxWidth|minWidth|maxHeight):\s*[0-9]"#, "medida a mano"),
            (#"\.opacity\(\s*[0-9]"#, "opacidad a mano"), (#"sleep\(nanoseconds:\s*[0-9]"#, "espera a mano"),
            (#"(struct|class)\s+\w+\s*:\s*[^{]*\b(ButtonStyle|PrimitiveButtonStyle|ToggleStyle|PickerStyle|TabViewStyle|LabelStyle|MenuStyle)\b"#, "estilo de control propio: usa el nativo de Apple (HIG)"),
            (#"\.presentationBackground\s*[({]"#, "fondo de hoja propio: deja el vidrio nativo (Liquid Glass)"),
            // Lo que se colaba (revisión del 29 oct 2026): animar sin token (sin «Reducir movimiento»), resortes y letras a mano.
            (#"withAnimation\s*\{"#, "animación sin token: usa DS.Motion.…(reduceMotion)"), (#"\.spring\(response:\s*[0-9]"#, "resorte a mano"),
            (#"\.font\(\.system\("#, "letra a mano: usa una receta"),
            (#"\.listRowBackground\(DS\.fill\)"#, "renglón con relleno translúcido: los renglones van en DS.surface (blancos en claro)"),
            (#"\.aspectRatio\(\s*[0-9]"#, "relación de aspecto a mano"), (#"\.minimumScaleFactor\(\s*[0-9]"#, "escala a mano"),
            // Lenguaje de diseño (30 oct 2026): el velo bajo el texto sobre arte es una pieza; lo que se mueve solo se pausa.
            (#"LinearGradient\(.*(scrim|backdropDeep)"#, "velo armado a mano: ArtVeil"),
            (#"TimelineView\(\.animation\)"#, "animación continua sin pausa: TimelineView(.animation(paused: reduceMotion…))"),
            // SD1-A (26 nov 2026): los números que se colaban por la forma de escribirlos. Ninguna pantalla nueva trae medidas propias.
            (#"\.padding\(\.[a-zA-Z]+,\s*-?[0-9]"#, "espacio a mano"),
            (#"\b(VStack|HStack|LazyVStack|LazyHStack|LazyVGrid|LazyHGrid|Grid|GridItem)\([^)]*spacing:\s*[1-9]"#, "separación a mano"),
            (#"cornerRadius:\s*[0-9]"#, "radio a mano"), (#"lineWidth:\s*[0-9]"#, "trazo a mano"),
            (#"\.offset\((x|y):\s*-?[0-9]*\.?[0-9]*[1-9]|\.offset\(x:[^)]*\by:\s*-?[0-9]*\.?[0-9]*[1-9]"#, "desplazamiento a mano"),
            (#"\.scaleEffect\([^)]*\b[0-9]*\.[0-9]+"#, "escala a mano"), (#"\.shadow\([^)]*radius:\s*[1-9]"#, "sombra a mano"),
            (#"\.font\(\.(largeTitle|title|title2|title3|headline|subheadline|body|callout|footnote|caption|caption2)\b"#, "letra del sistema: usa una receta"),
            (#"\.fontWeight\(\.|\.weight\(\.(semibold|bold|medium|regular|heavy|light)"#, "peso a mano: DS.Weight o una receta"),
        ]
        var problems: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            let relative = file.path.replacingOccurrences(of: sources.path + "/", with: "")
            if relative.hasPrefix("Sources/Design/Tokens") { continue }   // aquí se convierten los tokens a SwiftUI; el resto, también del diseño, los usa
            // Las escenas animadas de la guía y las lecciones son coreografía (dibujos que se mueven), no pantallas: sus números
            // son la animación. Toda escena nueva va en un archivo BrandGuide*, LessonScenes* o StoryScenes* (SD1-A).
            let scene = ["BrandGuide", "LessonScenes", "StoryScenes"].contains { file.lastPathComponent.hasPrefix($0) }
            let text = try SourceCache.text(file)
            for (index, line) in text.components(separatedBy: "\n").enumerated() where !line.contains("ds-exception:") && !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                for (pattern, what) in forbidden where line.range(ofRegex: pattern) != nil && !(scene && Self.sceneFree.contains(what)) {
                    problems.append("\(relative):\(index + 1): \(what): \(line.trimmingCharacters(in: .whitespaces))")
                }
                // La app (no el widget, que tiene sus propios tamaños) solo escribe texto con las recetas de Proyección.
                if relative.hasPrefix("Sources/"), line.contains("DS.font(") {
                    problems.append("\(relative):\(index + 1): tamaño de letra suelto (usa una receta: DS.TextRecipe / .recipe(…)): \(line.trimmingCharacters(in: .whitespaces))")
                }
                // Las esperas de las pantallas son tokens (las de las capturas del modo demo, no).
                if relative.hasPrefix("Sources/Screens/") || relative.hasPrefix("Sources/Design/"), !line.contains("Demo"),
                   line.range(ofRegex: #"Task\.sleep\(for:\s*\.(seconds|milliseconds)\(\s*[0-9]"#) != nil {
                    problems.append("\(relative):\(index + 1): espera a mano: \(line.trimmingCharacters(in: .whitespaces))")
                }
                // Una sola pieza por papel en las pantallas (lenguaje de diseño, 30 oct 2026): los botones, los selectores, los
                // vacíos y el porqué salen del catálogo, no se arman en cada pantalla.
                if relative.hasPrefix("Sources/Screens/") {
                    let pieces: [(String, String)] = [
                        (#"\.buttonStyle\(\.(borderedProminent|bordered|glassProminent)\)"#, "botón armado a mano: dsPrimaryButton o dsSecondaryButton"),
                        (#"\.pickerStyle\(\.segmented\)"#, "selector armado a mano: DSSelector (o DSKindFilter para el tipo)"),
                        (#"ContentUnavailableView\("#, "vacío armado a mano: DSEmptyState"),
                        (#"\.recipe\(\.eyebrow, color: (?!DS\.eyebrow\))"#, "porqué de otro color: el porqué va en turquesa (Eyebrow(reason: true) o DS.eyebrow)"),
                        (#"ProgressView\(\)\.frame\(maxWidth: \.infinity"#, "área cargando armada a mano: DSLoadingState (o el esqueleto de su forma)"),
                        (#"format: \.dateTime|\.formatted\(\)|DateFormatter\(\)|NumberFormatter\(\)"#, "número o fecha con el formato del teléfono: Strings.count / Strings.date (en el idioma de la app)"),
                        // Un nombre por cosa (glosario en docs/sistema-de-diseno.md).
                        (#"(?i)"[^"]*\btu watchlist\b[^"]*""#, "«tu watchlist»: en el iPhone se llama «Mi lista»"),
                        (#""¿Qué vemos\?""#, "«¿Qué vemos?»: es «Decide por mí» (y el mazo, «Desliza y guarda»)"),
                        (#""Intentar de nuevo""#, "«Intentar de nuevo»: el botón es «Reintentar»"),
                        (#"(?i)"[^"]*\btu repisa\b[^"]*""#, "«tu repisa»: la pantalla se llama «Colecciones»"),
                    ]
                    for (pattern, what) in pieces where line.range(ofRegex: pattern) != nil {
                        problems.append("\(relative):\(index + 1): \(what): \(line.trimmingCharacters(in: .whitespaces))")
                    }
                }
                // Los colores fijos no cambian con el modo claro u oscuro: van los papeles (`DS.text`, `DS.bg`…).
                if relative.hasPrefix("Sources/Screens/"), line.range(ofRegex: #"Color\.(white|black)|\.foregroundStyle\(\.(white|black)\)"#) != nil {
                    problems.append("\(relative):\(index + 1): color fijo (no cambia con el modo): \(line.trimmingCharacters(in: .whitespaces))")
                }
            }
        }
        XCTAssertTrue(problems.isEmpty, "Valores sueltos en las pantallas (usa un token o márcalo con «ds-exception: motivo»):\n" + problems.joined(separator: "\n"))
    }

    /// Toda hoja que arma su propio encabezado (sin barra de navegación) arranca a la misma distancia del asa:
    /// `dsSheetContent()` (`DS.Space.sheetTop`), en su archivo o donde se presenta (Fernando, 30 oct 2026: el calendario
    /// tenía el título pegado arriba y cada hoja usaba otro aire).
    /// Los avisos de abajo (`Toast`, la pastilla de calificar) se colocan con `dsNoticePlacement(lift:)`: siempre a
    /// `DS.Toast.gap` de lo que tengan debajo, nunca con un margen a ojo (antes uno quedaba a 28 pt de la barra y otro a 9).
    /// El reproductor pone los suyos arriba, sobre el video, y no cuenta.
    func testBottomNoticesKeepTheSameGap() throws {
        let root = repo.appendingPathComponent("ios/App/Sources")
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "swift" && !$0.lastPathComponent.hasPrefix("PlayerScreen") }
        var problems: [String] = []
        for file in files {
            let text = try SourceCache.text(file)
            let places = text.components(separatedBy: "\n").filter {
                ($0.contains("Toast(tone:") || $0.contains("RatingReminderHost()")) && !$0.contains("struct ")
            }
            if !places.isEmpty, !text.contains("dsNoticePlacement(") { problems.append(file.lastPathComponent) }
            for line in text.components(separatedBy: "\n") where line.contains("RatingReminderHost()") && line.contains(".padding(") {
                problems.append("\(file.lastPathComponent): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        XCTAssertTrue(problems.isEmpty, "Un aviso de abajo va con dsNoticePlacement (DS.Toast.gap de lo que tenga debajo):\n" + problems.joined(separator: "\n"))
    }

    /// Fernando (11 nov 2026): «la pastilla de qué tal el contenido, sí, la dejas como estaba antes». «¿Qué tal …?» flota sobre
    /// la barra de pestañas (`FloatingRatingReminder` en `RootView`, con `dsNoticePlacement`), nunca como tarjeta en una pantalla.
    func testRatingReminderFloatsOverTheTabBar() throws {
        let root = repo.appendingPathComponent("ios/App/Sources")
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "swift" }
        var users: [String] = []
        for file in files {
            let text = try SourceCache.text(file)
            // `RatingReminderHost(covered: …)` desde el 14 dic 2026 (c467310c8): tapada por otro aviso, se funde y espera.
            let lines = text.components(separatedBy: "\n")
            if let i = lines.firstIndex(where: { $0.contains("RatingReminderHost(") && !$0.contains("struct ") }) {
                users.append(file.lastPathComponent)
                let call = lines[i...min(i + 1, lines.count - 1)].joined()
                XCTAssertTrue(call.contains(".dsNoticePlacement("), "\(file.lastPathComponent): calificar flota como aviso")
            }
        }
        XCTAssertEqual(users, ["RatingReminderHost.swift"], "«¿Qué tal …?» es la pastilla de la raíz, no una tarjeta de Inicio")
        let rootView = try SourceCache.text(root.appendingPathComponent("Screens/RootView.swift"))
        XCTAssertTrue(rootView.contains("FloatingRatingReminder("), "La pastilla flota en la raíz, sobre todas las pestañas")
    }

    /// SD2-A (26 nov 2026): catálogo cerrado. Ninguna pantalla crea su propia fila, tarjeta, encabezado, chip, mosaico u hoja:
    /// salen de las piezas DS*. Las que ya existían están en «heredadas» de design/catalogo-iphone.json y solo pueden salir de
    /// la lista (al pasarse a una pieza DS*); una nueva falla aquí.
    func testNoNewRowsCardsOrSheetsOutsideTheCatalog() throws {
        let data = try Data(contentsOf: repo.appendingPathComponent("design/catalogo-iphone.json"))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let allowed = Set((json["piezas"] as? [String] ?? []) + (json["heredadas"] as? [String] ?? []))
        let root = repo.appendingPathComponent("ios/App/Sources")
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
        let pattern = try NSRegularExpression(pattern: #"^\s*(?:private |fileprivate )?struct ([A-Za-z0-9]*(?:Row|Card|Header|Head|Chip|Tile|Sheet))\b"#, options: .anchorsMatchLines)
        var found = Set<String>()
        for file in files {
            let text = try SourceCache.text(file)
            for m in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                let name = String(text[Range(m.range(at: 1), in: text)!])
                found.insert(name)
                XCTAssertTrue(allowed.contains(name), "\(file.lastPathComponent): «\(name)» es una pieza nueva fuera del catálogo: usa DSRow, DSCard, DSSectionHead, DSSheetHeader o FittedSheet")
            }
        }
        let gone = allowed.subtracting(found).sorted()
        XCTAssertTrue(gone.isEmpty, "Quita de design/catalogo-iphone.json lo que ya no existe: \(gone)")
    }

    /// SD3-A (26 nov 2026): toda hoja con su propio título usa la plantilla `DSSheet` (título, subtítulo y el contenido siempre a
    /// la misma distancia). Las de esta lista aún arman el suyo con `DSSheetHeader` suelto: se van pasando y se quitan; nunca
    /// se agrega una.
    func testSheetsUseTheSheetTemplate() throws {
        let pending: Set<String> = ["DebridCloudViews.swift","DebridRequests.swift","DecideSheet.swift","DecideView.swift","LearnView.swift","OnboardingTrakt.swift","RemoteSheet+Panel.swift","SaveView.swift","SourcesSheet.swift","TitleActions.swift","TitleView+Aparece.swift","TitleView+TusVistas.swift"]
        let root = repo.appendingPathComponent("ios/App/Sources")
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
        var still = Set<String>()
        for file in files where file.lastPathComponent != "Surfaces.swift" {
            guard try SourceCache.text(file).contains("DSSheetHeader(") else { continue }
            still.insert(file.lastPathComponent)
            XCTAssertTrue(pending.contains(file.lastPathComponent), "\(file.lastPathComponent): hoja con DSSheetHeader suelto; usa DSSheet(title:…) { … }")
        }
        XCTAssertTrue(pending.subtracting(still).isEmpty, "Ya usan DSSheet; quítalas de la lista: \(pending.subtracting(still).sorted())")
    }

    /// Regla «Las barras fijas no se salen con letra grande» (26 nov 2026: con letra de accesibilidad el dock del iPad se salía
    /// de la pantalla y el control perdía sus nombres). Cada barra fija lleva `dsChromeType()`, y el tope vive solo en el token.
    func testFixedBarsStopGrowingWithTheText() throws {
        let root = repo.appendingPathComponent("ios/App/Sources")
        for file in ["Screens/HomeHeader.swift", "Design/MacTabStrip.swift", "Screens/RemoteSheet.swift"] {
            let text = try SourceCache.text(root.appendingPathComponent(file))
            XCTAssertTrue(text.contains(".dsChromeType()"), "\(file): barra fija sin tope de letra")
        }
        // Lo que topa o esconde la letra (las teclas del control, las pestañas que con letra muy grande quedan en íconos) se
        // amplía al mantener el dedo (30 nov 2026).
        for file in ["Design/Remote.swift", "Design/Filters.swift", "Screens/HomeHeroSlide.swift"] {
            let text = try SourceCache.text(root.appendingPathComponent(file))
            XCTAssertTrue(text.contains(".accessibilityShowsLargeContentViewer()"), "\(file): con letra muy grande, mantener el dedo no amplía nada")
        }
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
        for file in files where file.lastPathComponent != "Tokens.swift" {
            for (i, line) in try SourceCache.lines(file).enumerated()
            where line.contains(".dynamicTypeSize(...") && !line.contains("ds-exception") && !line.contains("DS.") {
                XCTFail("\(file.lastPathComponent):\(i + 1): el tope de letra va con un token (DS.chromeTypeMax) o dsChromeType()")
            }
        }
    }

    /// Revisión del 11 nov: «12:47 AM» en Historial y «8:00 p.m.» en Inicio. Una sola manera de escribir la hora, en el idioma
    /// de la app (`Strings.date(_, .time, language:)`), no la del teléfono.
    func testOneClockFormatterInTheAppLanguage() throws {
        let roots = ["ios/App/Sources", "ios/App/Shared"].map { repo.appendingPathComponent($0) }
        var problems: [String] = []
        for root in roots {
            let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
            for file in files where file.lastPathComponent != "Strings.swift" {
                for (i, line) in try SourceCache.lines(file).enumerated() {
                    if line.contains("time: .shortened") || line.contains("timeStyle") || line.range(ofRegex: #"\.dateTime\.hour\("#) != nil {
                        problems.append("\(file.lastPathComponent):\(i + 1)")
                    }
                }
            }
        }
        XCTAssertEqual(problems, [], "la hora se escribe con Strings.date(_, .time, language:)")
    }

    /// Revisión del 11 nov: la bandera sola a 16 pt (sobre todo la de mitad España y mitad México) parecía un ícono roto. La
    /// bandera va siempre con su idioma escrito: ninguna pantalla usa `LanguageFlags.flagOnly`.
    func testFlagsNeverStandAlone() throws {
        let root = repo.appendingPathComponent("ios/App/Sources")
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
        let users = try files.filter { try SourceCache.text($0).contains("LanguageFlags.flagOnly(") }.map(\.lastPathComponent)
        XCTAssertEqual(users, [], "la bandera con su idioma: LanguageFlags.flagged")
    }

    /// Revisión 2 del 11 nov: un ícono por idea. Cada símbolo de `DS.Symbol` está en la tabla de `docs/ios-interfaz.md`, y
    /// ningún texto usa un carácter como ícono («✓ En la TV», «▲ 2»): va el símbolo del sistema.
    func testOneIconPerIdea() throws {
        let icons = try SourceCache.text(repo.appendingPathComponent("ios/App/Sources/Design/Icons.swift"))
        let doc = try SourceCache.text(repo.appendingPathComponent("docs/ios-interfaz.md"))
        let block = icons.components(separatedBy: "enum Symbol").last ?? ""
        let names = block.matches(of: /static let ([a-zA-Z]+) =|, ([a-zA-Z]+) =/).compactMap { m in (m.output.1 ?? m.output.2).map(String.init) }
        XCTAssertGreaterThan(names.count, 8, "se leyeron los símbolos de DS.Symbol")
        let table = doc.components(separatedBy: "### Íconos").dropFirst().first ?? ""
        let missing = names.filter { !table.contains($0) }
        XCTAssertTrue(missing.isEmpty, "Símbolos de DS.Symbol sin fila en docs/ios-interfaz.md § Íconos: \(missing)")

        let root = repo.appendingPathComponent("ios/App/Sources")
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
        var found: [String] = []
        for file in files {
            for (i, line) in try SourceCache.lines(file).enumerated() {
                let code = line.components(separatedBy: "//").first ?? ""
                // En toda la app: una letra-ícono dentro de un texto («✓», «↻», «☰», «✕», «△»…). Las estrellas de Letterboxd
                // («★4», «½») son su forma de escribir la calificación, y «Ajustes › Ver» es un camino, no un ícono.
                let glyph = code.range(ofRegex: #""[^"]*[✓✔↻☰⧉✕✖○□△▲▼▶◀⚡✦⇄]"#) != nil
                if glyph || code.contains(#"Text("›"#) || code.contains(#""★ "#) {
                    found.append("\(file.lastPathComponent):\(i + 1)")
                }
            }
        }
        XCTAssertTrue(found.isEmpty, "Caracteres de texto usados como ícono (usa el símbolo de DS.Symbol): \(found)")

        // JP-1A y JL-B (Fer, 15 dic 2026): la palomita en círculo decía «Vista», «tu partida al día» y «ya en el iPhone». Cada
        // idea con su ícono: al día con la TV, la TV con palomita (propia); en el iPhone, el iPhone con palomita; y cada estado de
        // tu partida, el suyo (no un puntito de color).
        XCTAssertTrue(block.contains(#"syncedWithTV = "tv.checkmark""#) && block.contains(#"onPhone = "iphone.badge.checkmark""#),
                      "«al día con la TV» y «en el iPhone» con su propio ícono")
        let own = repo.appendingPathComponent("ios/App/Resources/Assets.xcassets/tv.checkmark.symbolset/tv.checkmark.svg")
        XCTAssertTrue(FileManager.default.fileExists(atPath: own.path), "falta el símbolo de la TV con palomita (scripts/tv_check_symbol.py)")
        XCTAssertTrue(icons.contains(#"ownSymbols: Set<String> = ["simpsons.donut", "tv.checkmark"]"#), "`Image(ds:)` conoce los símbolos propios")
        for name in ["GameDetailView.swift", "GameDetailPieces.swift", "GameSavesView.swift", "GameLaunchView.swift"] {
            let text = try SourceCache.text(root.appendingPathComponent("Screens/Games/\(name)"))
            XCTAssertFalse(text.contains(#""checkmark.circle"#), "\(name): la palomita en círculo es «Vista»; tu partida y el juego en el iPhone llevan el suyo")
            XCTAssertFalse(text.contains("Circle().fill(dot)"), "\(name): la línea de tu partida lleva el ícono de su estado, no un puntito")
        }
    }

    func testSheetsWithTheirOwnHeaderUseTheSameTop() throws {
        let root = repo.appendingPathComponent("ios/App/Sources")
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "swift" }
        let texts = try Dictionary(uniqueKeysWithValues: files.map { ($0.lastPathComponent, try SourceCache.text($0)) })
        let declared = { (name: String) in texts.first { $0.value.range(ofRegex: "struct \(name)\\b") != nil } }
        var problems: [String] = []
        var checked = Set<String>()
        for (file, text) in texts {
            let lines = text.components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where line.contains(".sheet(") {
                // La vista que se presenta: la primera `Nombre(` en ese renglón o los dos de abajo.
                let window = lines[i..<min(lines.count, i + 3)].joined(separator: "\n")
                let after = window[window.range(of: ".sheet(")!.upperBound...]
                guard let match = after.range(ofRegex: #"\{[^A-Z]*([A-Z][A-Za-z]+)\("#) else { continue }
                let name = String(after[match].drop { $0 != "{" }.dropFirst().drop { !$0.isUppercase }.prefix { $0.isLetter })
                guard let (home, body) = declared(name), !checked.contains(name) else { continue }
                if body.contains("NavigationStack") || body.contains("navigationTitle") { continue }   // la barra pone su aire
                if body.contains("dsSheetContent") || window.contains("dsSheetContent") || body.contains("ds-exception: sheet") { checked.insert(name); continue }
                problems.append("\(name) (\(home), presentada en \(file)): hoja sin barra y sin dsSheetContent()")
                checked.insert(name)
            }
        }
        XCTAssertTrue(problems.isEmpty, "El aire de arriba de una hoja es uno solo (dsSheetContent / DS.Space.sheetTop):\n" + problems.joined(separator: "\n"))
    }

    /// Cada estreno de la línea de Inicio dice cuándo sale (Fernando, 25 nov 2026: el de El Señor de los Anillos salía sin
    /// fecha): sin hora conocida dice «Hoy», nunca un rótulo en blanco.
    func testEveryUpcomingCardSaysWhen() throws {
        let text = try SourceCache.text(repo.appendingPathComponent("ios/App/Sources/Screens/HomeTimeline.swift"))
        XCTAssertFalse(text.contains("return Text(verbatim: \" \")"), "Una tarjeta de la línea de estrenos quedó sin fecha")
    }

    /// Toda lista de títulos abierta trae el filtro de la app (Fernando, 25 nov 2026: «en todo lugar donde hay una lista le
    /// pongas filtro»): una cuadrícula de pósters va dentro de `SortableGrid` (ordena y filtra), `FilteredRanking` (un ranking:
    /// filtra sin perder el puesto) o junto a un `ListFilterMenu`. Las filas de lado no cuentan: su «Ver todo» ya filtra.
    func testEveryTitleListHasTheFilter() throws {
        let root = repo.appendingPathComponent("ios/App/Sources/Screens")
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "swift" }
        var problems: [String] = []
        for url in files {
            let text = try SourceCache.text(url)
            let isList = text.contains("DSPosterGrid(") || (text.contains("LazyVGrid(") && text.contains("RankedPosterCard("))
            let filtered = ["SortableGrid(", "FilteredRanking(", "ListFilterMenu(", "ds-exception: filtro propio"].contains { text.contains($0) }
            if isList && !filtered { problems.append(url.lastPathComponent) }
        }
        XCTAssertTrue(problems.isEmpty, "Una lista de títulos sin el filtro de la app:\n" + problems.sorted().joined(separator: "\n"))
    }

    /// Los premios del iPhone son los de design/awards.json (los mismos que lee la TV): si cambia uno, se regenera con
    /// scripts/ios_awards.py.
    func testAwardsMatchTheSharedJSON() throws {
        let data = try Data(contentsOf: repo.appendingPathComponent("design/awards.json"))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let awards = try XCTUnwrap(json["awards"] as? [[String: Any]])
        XCTAssertEqual(awards.map { $0["id"] as? String }, Awards.all.map(\.id), "corre python3 scripts/ios_awards.py")
        for (shared, mine) in zip(awards, Awards.all) {
            let winners = (shared["winners"] as? [[String: Any]]) ?? []
            XCTAssertEqual(winners.map { $0["imdb"] as? String }, mine.winners.map(\.imdb), "\(mine.id): corre python3 scripts/ios_awards.py")
            XCTAssertEqual(winners.map { $0["award_year"] as? Int }, mine.winners.map(\.awardYear), mine.id)
        }
    }
}
