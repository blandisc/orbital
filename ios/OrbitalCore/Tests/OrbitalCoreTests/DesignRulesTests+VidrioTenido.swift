import XCTest

/// El color de un vidrio llega a su borde (Fer, 14 dic 2026, sobre el ×2: «en vez de que el vidrio sea el que agarre color,
/// hay un margen que queda del color del vidrio, como negro»). Un relleno pintado dentro del vidrio (un color recortado o de
/// fondo y luego `.glassEffect`) deja la orilla del vidrio oscura: un anillo entre el color y el borde. El relleno va encima
/// del vidrio, con su misma forma y sin margen (el vidrio sobre una forma vacía, atrás), o el vidrio se tiñe con `.tint`.
/// «Pintado» es color: un degradado, un `.fill` que no es vacío, un `Color`, un color de `DS`. Un texto o un ícono recortado,
/// o un material, no pintan.
extension DesignRulesTests {
    /// Pinta color.
    static func paintsColor(_ s: String) -> Bool {
        if s.contains("Gradient(") || s.contains("glow(") { return true }
        if s.range(of: #"\.fill\((?!(Color)?\.clear\)|\.?[a-zA-Z]*Material\b)"#, options: .regularExpression) != nil { return true }
        if s.range(of: #"Color(\.(?!clear\b)[a-z]|\()"#, options: .regularExpression) != nil { return true }
        // Un color de `DS` o de `Color` como vista (`DS.live`, `Color.teal`), en cualquier parte donde empieza una vista: al
        // principio, tras una llave (`ZStack { DS.live }`), tras `in` (`GeometryReader { p in DS.live… }`) o en su renglón.
        if s.range(of: #"(^|\{|\n|\bin)\s*(DS|Color)\.(?!clear\b)[a-z]"#, options: .regularExpression) != nil { return true }
        // Una forma pintada con `.foregroundStyle(color)`, en cualquier parte (en un texto o un ícono no es relleno).
        let shape = #"\b(Rectangle|Capsule|Circle|Ellipse|RoundedRectangle|UnevenRoundedRectangle|ContainerRelativeShape)\([^()]*(\([^()]*\))?[^()]*\)"#
        // El `.foregroundStyle` sigue a la forma solo con modificadores encadenados (sin `;`, llaves ni otra vista en medio).
        if s.range(of: shape + #"(\s*\.[a-zA-Z]+\([^;{}\n]*?\))*?\s*\.foregroundStyle\((?!(Color)?\.clear\))"#, options: .regularExpression) != nil { return true }
        return false
    }

    /// Lo que va dentro de cada `.background(…)`, `.background { … }` o `.background(alignment: …) { … }` del texto.
    static func backgroundContents(_ text: String) -> [String] {
        let chars = Array(text)
        var out: [String] = []
        func group(from start: Int) -> (String, Int)? {   // del `(` o `{` en `start` a su cierre
            var depth = 0, j = start
            while j < chars.count {
                if chars[j] == "(" || chars[j] == "{" { depth += 1 }
                if chars[j] == ")" || chars[j] == "}" { depth -= 1; if depth == 0 { return (String(chars[(start + 1)..<j]), j) } }
                j += 1
            }
            return (String(chars[min(start + 1, chars.count)...]), chars.count)
        }
        var search = text.startIndex
        while let r = text.range(of: ".background", range: search..<text.endIndex) {
            search = r.upperBound
            var i = text.distance(from: text.startIndex, to: r.upperBound)
            var parts: [String] = []
            while true {
                while i < chars.count, chars[i] == " " || chars[i] == "\n" { i += 1 }
                guard i < chars.count, chars[i] == "(" || chars[i] == "{", let (inner, end) = group(from: i) else { break }
                parts.append(inner)
                i = end + 1
                if chars[i - 1] == "}" { break }   // tras las llaves ya no sigue nada del fondo
            }
            out.append(parts.joined(separator: "\n"))
        }
        return out
    }

    /// Un fondo pinta color, salvo que sea vacío, un material o un vidrio (`.background { Capsule().fill(.clear).glassEffect… }`).
    static func backgroundPaints(_ content: String) -> Bool {
        var c = content.replacingOccurrences(of: #"alignment:\s*\.[a-zA-Z]+,?"#, with: "", options: .regularExpression)
        c = c.replacingOccurrences(of: #",\s*in:[\s\S]*$"#, with: "", options: .regularExpression)   // `.background(.clear, in: Capsule())`
        c = c.trimmingCharacters(in: .whitespacesAndNewlines)
        if c.isEmpty || c == ".clear" || c == "Color.clear" || c.contains("glassEffect(") { return false }
        // Un lector de tamaño (`GeometryReader { p in Color.clear.preference(…) }`) no pinta nada.
        if c.hasPrefix("GeometryReader"), !paintsColor(c) { return false }
        // Una forma vacía (`Capsule().fill(Color.clear)`) o un `Color.clear` con lo suyo encadenado (`.contentShape(…)`).
        // Solo si no lleva ningún color ni trazo: un aro (`.stroke(DS.live)`) o un color encima (`.overlay(DS.live)`) sí pintan.
        if c.hasPrefix("Color.clear") || c.range(of: #"^(Rectangle|Capsule|Circle|Ellipse|RoundedRectangle|UnevenRoundedRectangle|ContainerRelativeShape)\("#, options: .regularExpression) != nil,
           !paintsColor(c), c.range(of: #"(DS|Color)\.(?!clear\b)[a-z]"#, options: .regularExpression) == nil,
           !paintsOver(c) { return false }
        if c.contains("Material") && !paintsColor(c) && !paintsOver(c) { return false }   // un material con aro o color encima sí pinta
        // Un contenedor pinta si algo suyo pinta, o si un aro o un color van encima de algo suyo
        // (`ZStack { Capsule().fill(.clear); Capsule().strokeBorder(DS.live) }`); un ícono de color adentro no es relleno.
        if c.range(of: #"^(ZStack|HStack|VStack|Group)\b"#, options: .regularExpression) != nil { return paintsColor(c) || paintsOver(c) }
        return true
    }

    /// Un aro (`.stroke(`, `.strokeBorder(`) o un color encima o atrás (`.overlay(DS.live)`, `.border(.teal)`): pinta aunque la
    /// forma de abajo vaya vacía. El color abreviado (`.overlay(.teal)`) cuenta igual; `.clear` no.
    static func paintsOver(_ c: String) -> Bool {
        c.contains(".stroke(") || c.contains(".strokeBorder(")
            || c.range(of: #"\.(overlay|background|border)\(\s*(DS|Color)\.(?!clear\b)"#, options: .regularExpression) != nil
            || c.range(of: #"\.(overlay|background|border|stroke|strokeBorder|fill)\(\s*\.(?!clear\b|[a-zA-Z]*Material\b)[a-z]"#, options: .regularExpression) != nil
    }

    /// Los renglones (desde 1) donde un `.glassEffect(` cae sobre color pintado: un fondo de color, o algo pintado y recortado
    /// en la vista misma que lleva el vidrio. Lo de adentro de esa vista (un renglón con su fondo, una marca con margen) no.
    static func glassOverPaint(_ raw: [String]) -> [Int] {
        let code = raw.map { line -> String in
            let t = line.trimmingCharacters(in: .whitespaces)
            return t.hasPrefix("//") ? "" : t
        }
        func count(_ l: String, _ set: Set<Character>) -> Int { l.filter { set.contains($0) }.count }
        var out: [Int] = []
        for (i, line) in code.enumerated() {
            guard let glass = line.range(of: "glassEffect(") else { continue }
            let before = String(line[..<glass.lowerBound]).trimmingCharacters(in: .whitespaces)
            // Lo inmediato antes del vidrio: si es una forma vacía, el vidrio va atrás y es el bueno.
            var j = i - 1
            while j >= 0, code[j].isEmpty { j -= 1 }
            let same = before.hasSuffix(".") ? String(before.dropLast()) : before
            let immediate = same.isEmpty ? (j >= 0 ? code[j] : "") : same
            if immediate.hasSuffix(".fill(.clear)") || immediate.hasSuffix("Color.clear") { continue }
            // La cadena de la vista que lleva el vidrio, hacia arriba: sus modificadores, sus fondos (con su bloque) y su raíz.
            var modifiers = [same], backgrounds = backgroundContents(same), root = same.hasPrefix(".") || same.isEmpty ? "" : same
            if root.isEmpty {
                var depth = 0, pending: [String] = [], k = i - 1
                while k >= 0, i - k < 80 {
                    let l = code[k]; k -= 1
                    if l.isEmpty { continue }
                    depth += count(l, [")", "}"]) - count(l, ["(", "{"])
                    if depth > 0 { pending.insert(l, at: 0); continue }
                    if depth < 0 { break }   // salimos del bloque que contiene a la vista
                    let block = ([l] + pending).joined(separator: "\n")
                    pending = []
                    if l.hasPrefix(".") || l.hasPrefix("}") || l.hasPrefix(")") {
                        if l.hasPrefix(".background") { backgrounds += backgroundContents(block) } else { modifiers.append(l) }
                    } else {
                        root = block
                        break
                    }
                }
            }
            if backgrounds.contains(where: backgroundPaints) { out.append(i + 1); continue }
            let mods = modifiers.joined(separator: "\n")
            if mods.contains(".clipShape("), paintsColor(root) || paintsColor(mods.replacingOccurrences(of: ".fill(.clear)", with: ""))
                || (root.range(of: #"^(Rectangle|Capsule|Circle|Ellipse|RoundedRectangle|UnevenRoundedRectangle|ContainerRelativeShape)\("#, options: .regularExpression) != nil
                    && mods.range(of: #"\.foregroundStyle\((?!(Color)?\.clear\))"#, options: .regularExpression) != nil) {
                out.append(i + 1)
            }
        }
        return out
    }

    /// Los archivos que entran en la regla: el catálogo, las pantallas y las piezas de la pausa de los motores.
    func glassRuleFiles() throws -> [Source] {
        var files = try sources(["Design", "Screens"])
        let engines = repo.appendingPathComponent("ios/Engines/OrbitalPartidas/Sources/OrbitalPartidas")
        for name in ["PausaOrbital.swift", "BotonOrbitalVista.swift"] {
            let text = try String(contentsOf: engines.appendingPathComponent(name), encoding: .utf8)
            files.append(Source(path: "Engines/OrbitalPartidas/\(name)", lines: text.components(separatedBy: "\n")))
        }
        return files
    }

    func testGlassFillsReachTheGlassEdge() throws {
        // El detector ve las formas de romper la regla, en un renglón o en varios, con cualquier sangría.
        let bad: [[String]] = [
            ["x.background(glow(a).clipShape(card)).glassEffect(.regular, in: card)"],
            ["  x", "      .background(glow(a).clipShape(card))", "  .glassEffect(.regular, in: card)"],
            ["x", ".background(DS.fill)", ".glassEffect(.regular, in: card)"],
            ["LinearGradient(colors: [a, b], startPoint: .top, endPoint: .bottom)", "   .clipShape(Capsule())", "// por qué", "", ".glassEffect(.regular, in: Capsule())"],
            ["x", ".background(alignment: .leading) {", "LinearGradient(colors: [a, b], startPoint: .top, endPoint: .bottom)", "}", ".glassEffect(.regular, in: Capsule())"],
            // Las cuatro de la revisión del 14 dic: fondo de color de un renglón con llaves, en el renglón del vidrio, de varios
            // renglones con paréntesis, y un `Color.clear` que no es lo inmediato antes del vidrio.
            ["Text(a)", ".background { DS.live }", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a).background { Color.teal }.glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background(", "    LinearGradient(colors: [a, b], startPoint: .top, endPoint: .bottom)", ")", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a).overlay(Color.clear).background(DS.fill).glassEffect(.regular, in: Capsule())"],
            // Revisión de e3457f4e2: un color de `DS` como vista, y una forma pintada con `.foregroundStyle`, recortados.
            ["DS.live", ".clipShape(Capsule())", ".glassEffect(.regular, in: Capsule())"],
            ["Color.teal.clipShape(Capsule()).glassEffect(.regular, in: Capsule())"],
            ["Rectangle().foregroundStyle(DS.live).clipShape(Capsule()).glassEffect(.regular, in: Capsule())"],
            ["Capsule()", ".foregroundStyle(DS.live)", ".clipShape(Capsule())", ".glassEffect(.regular, in: Capsule())"],
            // Revisión de 93ccba782: el color o la forma pintada dentro de un lector de tamaño o de un contenedor.
            ["Text(a)", ".background(GeometryReader { p in DS.live.frame(width: p.size.width * 0.5) })", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background { GeometryReader { p in Capsule().foregroundStyle(DS.live) } }", ".glassEffect(.regular, in: Capsule())"],
            ["ZStack { DS.live }", ".clipShape(Capsule())", ".glassEffect(.regular, in: Capsule())"],
            // Revisión de 6cd5cd2d3: una forma vacía o un `Color.clear` con un aro o un color encima.
            ["Text(a)", ".background(Capsule().stroke(DS.live))", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background(RoundedRectangle(cornerRadius: 4).strokeBorder(DS.live, lineWidth: 2))", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background(Capsule().fill(.clear).overlay(DS.live))", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background(Color.clear.overlay(DS.live))", ".glassEffect(.regular, in: Capsule())"],
            // Revisión de 40610ebf4: el aro o el color encima dentro de un contenedor, y el color abreviado (`.teal`).
            ["Text(a)", ".background { ZStack { Capsule().stroke(DS.live) } }", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background { ZStack { Capsule().fill(.clear); Capsule().strokeBorder(DS.live, lineWidth: 2) } }", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background { ZStack { Capsule().fill(.clear).overlay(DS.live) } }", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background { Group { Circle().stroke(DS.live, lineWidth: 2) } }", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background(Capsule().fill(.clear).overlay(.teal))", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background(Color.clear.border(.teal))", ".glassEffect(.regular, in: Capsule())"],
            // Revisión de 502c9b37c: un material con un aro o un color encima.
            ["Text(a)", ".background(Capsule().fill(.ultraThinMaterial).overlay(DS.live))", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background(Capsule().fill(.ultraThinMaterial).overlay(.teal))", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background { ZStack { Capsule().fill(.thinMaterial); Capsule().strokeBorder(DS.live, lineWidth: 2) } }", ".glassEffect(.regular, in: Capsule())"],
            ["Text(a)", ".background(Capsule().fill(.ultraThinMaterial).overlay(Capsule().stroke(DS.live)))", ".glassEffect(.regular, in: Capsule())"],
        ]
        for (n, sample) in bad.enumerated() {
            XCTAssertEqual(Self.glassOverPaint(sample).count, 1, "el detector ve la forma \(n + 1): \(sample)")
        }
        let good: [String] = [
            "Capsule().fill(.clear).glassEffect(.regular, in: Capsule())", "Capsule().fill(.clear)", "    .glassEffect(.regular, in: Capsule())",
            ".background { Capsule().fill(.clear).glassEffect(.regular, in: Capsule()) }", "Text(a)", ".glassEffect(.regular, in: Capsule())",
            // Lo que no pinta: un texto recortado y un material (revisión del 14 dic: se marcaban de más).
            "Text(a)", ".clipShape(Capsule())", ".glassEffect(.regular, in: Capsule())",
            "Text(a)", ".background(.ultraThinMaterial)", ".glassEffect(.regular, in: Capsule())",
            // Los gemelos limpios de las cuatro formas nuevas: vacío con llaves, en el mismo renglón, material de varios
            // renglones y un `Color.clear` de fondo detrás de otro modificador.
            "Text(a)", ".background { Color.clear }", ".glassEffect(.regular, in: Capsule())",
            "Text(a).background { Color.clear }.glassEffect(.regular, in: Capsule())",
            "Text(a)", ".background(", "    .ultraThinMaterial", ")", ".glassEffect(.regular, in: Capsule())",
            "Text(a).overlay(Color.clear).background(Color.clear).glassEffect(.regular, in: Capsule())",
            // Revisión de e3457f4e2: se marcaban de más un lector de tamaño, un fondo vacío con forma y un texto de color.
            "Text(a)", ".background(GeometryReader { p in Color.clear.preference(key: K.self, value: p.size) })", ".glassEffect(.regular, in: Capsule())",
            "Text(a)", ".background(.clear, in: Capsule())", ".glassEffect(.regular, in: Capsule())",
            "Text(a).foregroundStyle(DS.live).clipShape(Capsule()).glassEffect(.regular, in: Capsule())",
            "Rectangle().foregroundStyle(.clear).clipShape(Capsule()).glassEffect(.regular, in: Capsule())",
            // Revisión de 93ccba782: una forma con `Color.clear` y un `Color.clear` con su forma de toque no pintan.
            "Text(a)", ".background(Capsule().fill(Color.clear))", ".glassEffect(.regular, in: Capsule())",
            "Text(a)", ".background(Color.clear.contentShape(Rectangle()))", ".glassEffect(.regular, in: Capsule())",
            // Revisión de 6cd5cd2d3: un `.foregroundStyle` que no es de la forma, o vacío.
            "HStack { Circle().frame(width: 4); Text(a).foregroundStyle(DS.text) }", ".clipShape(Capsule())", ".glassEffect(.regular, in: Capsule())",
            "Text(a)", ".background { ZStack { Capsule().fill(.clear); Image(b).foregroundStyle(DS.live) } }", ".glassEffect(.regular, in: Capsule())",
            "Rectangle().foregroundStyle(Color.clear).clipShape(Capsule()).glassEffect(.regular, in: Capsule())",
            // Revisión de 40610ebf4: lo abreviado vacío o de material no pinta.
            "Text(a)", ".background(Capsule().fill(.clear).overlay(.clear))", ".glassEffect(.regular, in: Capsule())",
            "Text(a)", ".background(Capsule().fill(.ultraThinMaterial))", ".glassEffect(.regular, in: Capsule())",
        ]
        XCTAssertEqual(Self.glassOverPaint(good), [], "el detector no marca lo que no pinta")

        // Heredados, con su motivo. Cada uno existe y de verdad rompe la regla: así la lista solo baja.
        // A propósito: una marca con su margen dentro del vidrio no es un relleno que deba llegar a la orilla.
        let inherited: [String: String] = [
            "Filters.swift": "a propósito: el círculo blanco de lo elegido lleva su margen (`DS.KindPill.markInset`), nunca toca la orilla",
        ]
        let files = try glassRuleFiles()
        var offenders: [String] = []
        for file in files {
            let hits = Self.glassOverPaint(file.lines)
            if let reason = inherited[file.name] {
                XCTAssertFalse(hits.isEmpty, "\(file.name) ya cumple (\(reason)): quítalo de los heredados")
                continue
            }
            offenders += hits.map { "\(file.name):\($0)" }
        }
        for name in inherited.keys { XCTAssertTrue(files.contains { $0.name == name }, "\(name) ya no existe: quítalo de los heredados") }
        XCTAssertEqual(offenders, [], "el color de un vidrio llega a su borde: el relleno va encima del vidrio (vidrio atrás en una forma vacía) o el vidrio se tiñe con .tint, no recortado ni pintado dentro de él")

        // La regla escrita dice lo mismo que la lista: sin heredados que ya salieron (la pausa salió con PV-A).
        let doc = try String(contentsOf: repo.appendingPathComponent("docs/ios-interfaz.md"), encoding: .utf8)
        let rule = try XCTUnwrap(doc.range(of: "**El color de un vidrio llega a su borde**").map { String(doc[$0.lowerBound...].prefix(1400)) })
        XCTAssertFalse(rule.contains("heredado"), "la regla no nombra heredados: la lista de la prueba está vacía de ellos")
        XCTAssertTrue(rule.contains("PausaOrbital"), "la regla dice que también vigila la pausa de los juegos")

        // El ×2: el vidrio atrás en una cápsula vacía, recortado a ella (su contorno oscuro asoma ~1 pt por fuera de su forma),
        // y nada de aro, borde ni sombra encima para tapar algo (un trazo dejó un aro doble, 14 dic 2026): ni en la cápsula,
        // ni en su candado, ni donde el reproductor la pone.
        let indicators = try XCTUnwrap(files.first { $0.name == "PlayerIndicators.swift" }).lines.map { $0.trimmingCharacters(in: .whitespaces) }
        func block(_ lines: [String], from: String, to: String) throws -> [String] {
            let start = try XCTUnwrap(lines.firstIndex { $0.hasPrefix(from) }, from)
            let end = try XCTUnwrap(lines[(start + 1)...].firstIndex { $0.hasPrefix(to) }, to)
            return Array(lines[start..<end]).filter { !$0.hasPrefix("//") && !$0.isEmpty }
        }
        let pill = try block(indicators, from: "struct DSSpeedPill", to: "struct SpeedChevrons")
        let lock = try block(indicators, from: "struct SpeedLock", to: "/// Un aviso breve")
        let rapido = try XCTUnwrap(files.first { $0.name == "PlayerScreen+Rapido.swift" }).lines.map { $0.trimmingCharacters(in: .whitespaces) }
        let host = try block(rapido, from: "var speedPill: some View", to: "/// Sale de arriba")
        let glass = try XCTUnwrap(pill.firstIndex { $0.contains("glassEffect(") }, "el ×2 tiene su vidrio")
        XCTAssertTrue(pill[glass].contains("DS.scrimStrong.mix(with: DS.live"), "el vidrio del ×2 se tiñe al llenarse")
        XCTAssertTrue(glass > 0 && pill[glass - 1].hasSuffix(".fill(.clear)"), "el vidrio del ×2 va atrás, en una cápsula vacía")
        XCTAssertTrue(pill[glass + 1].hasPrefix(".clipShape("), "el vidrio del ×2 va recortado a su cápsula: sin contorno oscuro por fuera del color")
        for (name, part) in [("la cápsula", pill), ("el candado", lock), ("donde se pone", host)] {
            for forbidden in [".stroke(", ".strokeBorder(", ".border(", ".shadow("] {
                XCTAssertFalse(part.contains { $0.contains(forbidden) }, "el ×2 (\(name)) no lleva aro, borde ni sombra: el color termina en la orilla del vidrio (\(forbidden))")
            }
            XCTAssertFalse(part.contains { $0.contains(".overlay") && $0.contains("stroke") }, "el ×2 (\(name)) no lleva un aro encima")
        }
        // La columna de brillo y volumen: el vidrio atrás también (su orilla gris es a propósito, para escenas blancas).
        let gauge = indicators.joined(separator: "\n")
        XCTAssertTrue(gauge.contains("style: .continuous).fill(.clear)\n.glassEffect(.regular.tint(DS.scrimStrong)"), "la columna de brillo y volumen: el vidrio atrás")
    }

    /// Lo que se ve lleno queda fijo (revisión del 14 dic 2026): el líquido llega a la orilla en `speedLiquidFullAt` y el
    /// candado cae en ese mismo punto; la línea de luz del líquido se apaga con lo que se ve, no con lo que lleva el dedo.
    func testSpeedPillLooksFullWhereItLocks() throws {
        let files = try sources(["Design", "Screens"])
        let tokens = try XCTUnwrap(files.first { $0.name == "Tokens+Player.swift" }).lines.joined(separator: "\n")
        let match = try XCTUnwrap(tokens.range(of: #"speedLiquidFullAt: Double = [0-9.]+"#, options: .regularExpression), "el umbral tiene nombre")
        let value = try XCTUnwrap(Double(tokens[match].split(separator: "=").last!.trimmingCharacters(in: .whitespaces)))
        XCTAssertTrue(value >= 0.8 && value < 1, "lleno un poco antes del final, nunca tan pronto que se vea lleno con el dedo a medio camino: \(value)")
        let indicators = try XCTUnwrap(files.first { $0.name == "PlayerIndicators.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(indicators.contains("static func reach(_ level: Double) -> Double { min(1, max(0, level) / DS.PlayerPanel.speedLiquidFullAt) }"), "lo que se ve se mide contra el umbral, sin pasarse de vacío ni de lleno")
        // El nivel se anima cuadro a cuadro (pasa por `reach`), y el resorte del candado no mueve el vaciado.
        XCTAssertTrue(indicators.contains("struct SpeedLiquid: View, Animatable") && indicators.contains("var animatableData: Double"), "el líquido se anima por nivel, no por ancho")
        // Anima lo que se ve (no el nivel): de lleno a vacío ya baja desde la orilla, aunque los dos cambios lleguen juntos.
        XCTAssertTrue(indicators.contains("SpeedLiquid(reach: visibleReach)") && indicators.contains("get { reach }"), "el líquido anima lo que se ve")
        XCTAssertTrue(indicators.contains(".animation(unlocking ? DS.Motion.unlockRing(reduceMotion) : DS.Motion.speedMorph(reduceMotion), value: unlocking)"), "al quitarlo se vacía con su propio tiempo, no con el resorte del candado")
        // Y la lleva el fondo entero (vidrio y líquido): con ella solo en el líquido, el tinte se apagaba con el resorte
        // (revisión de 40610ebf4).
        XCTAssertNotNil(indicators.range(of: #"SpeedLiquid\(reach: visibleReach\)\s*\}(\s*//[^\n]*)*\s*\.animation\(unlocking \? DS\.Motion\.unlockRing"#, options: .regularExpression), "el tinte del vidrio y el líquido se vacían con el mismo tiempo")
        // Lo que se ve al nacer lo decide una función probada con valores (`FastForwardRingTests.testThePillIsBornFullWhileUnlocking`).
        XCTAssertTrue(indicators.contains("private var visibleReach: Double { FastForwardRing.visible(startsFull: startsFull, reach: reach) }"), "nace lleno si lo estás quitando")
        // El candado ocupa siempre lo del abierto: al abrirse, la cápsula no se ensancha (revisión de 40610ebf4).
        XCTAssertTrue(indicators.contains(#"Image(systemName: "lock.open.fill").font(DS.TextRecipe.label.font).hidden().overlay { lock }"#), "el candado reserva el ancho del abierto")
        // El aviso que nace mientras lo quitas: lleno el primer cuadro y se vacía desde ahí (con el dedo real nacía vacío).
        XCTAssertTrue(indicators.contains("_startsFull = State(initialValue: unlocking)") && indicators.contains("withAnimation(DS.Motion.unlockRing(reduceMotion)) { startsFull = false }"), "nace lleno si lo estás quitando")
        XCTAssertTrue(indicators.contains("by: visibleReach * DS.PlayerPanel.speedGlassTint"), "el vidrio se tiñe con lo que se ve: al verse lleno ya es el tinte de fijo")
        XCTAssertFalse(indicators.contains("level * DS.PlayerPanel.speedGlassTint"), "el tinte no sigue al dedo")
        XCTAssertTrue(indicators.contains("(box.size.width - box.size.height) * reach"), "el ancho del líquido sigue a lo que se ve")
        XCTAssertTrue(indicators.contains("DS.PlayerPanel.speedLiquidEdge * (1 - reach)"), "la línea de luz se apaga cuando se ve lleno (sin trazo sobre la orilla)")
        XCTAssertFalse(indicators.contains("speedLiquidEdge * (1 - level)"), "la línea de luz no sigue al dedo")
        let rapido = try XCTUnwrap(files.first { $0.name == "PlayerScreen+Rapido.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(rapido.contains("full: DS.PlayerPanel.speedLiquidFullAt, deadZone:"), "el candado cae en el mismo umbral en que se ve lleno")
        // Al quitarlo, el dedo y el tiempo lo vacían a la vez: el dedo solo cancela el tiempo cuando ya va adelante.
        XCTAssertTrue(rapido.contains("FastForwardRing.draining(") && rapido.contains("guard drain.fingerLeads else { break }") && rapido.contains("reduceMotion: reduceMotion)"), "mover el dedo poco no cancela el candado ni lo vuelve a llenar")
        // Soltarlo con el dedo cancela el tiempo: con «Reducir movimiento» el dedo nunca va adelante y la tarea seguía viva,
        // así que quitaba el candado que volvías a poner (revisión de 87ab9a48c).
        let unlockCase = try XCTUnwrap(rapido.range(of: "case .unlock:").map { String(rapido[$0.upperBound...].prefix(while: { $0 != "}" }).prefix(400)) })
        XCTAssertTrue(unlockCase.contains("drag.fastForwardLockTask?.cancel()") && unlockCase.contains("drag.fastForwardDrainStart = nil"), "soltarlo con el dedo cancela la tarea del tiempo")
        // Quitarlo no depende del orden en que dibuja SwiftUI: la pantalla solo dice «vacío», y el aviso se vacía solo desde
        // lleno (revisión de 6cd5cd2d3).
        let empty = try XCTUnwrap(rapido.range(of: "func emptyLockRing").map { String(rapido[$0.lowerBound...].prefix(700)) })
        XCTAssertFalse(empty.contains("DispatchQueue.main.async") || empty.contains("withTransaction"), "quitarlo no espera a un dibujo")
        XCTAssertTrue(empty.contains("fastForwardProgress = 0\n"), "la pantalla solo pide vacío")
        // Un temblor del dedo al quitarlo no cuenta.
        XCTAssertTrue(rapido.contains("deadZone: Double(DS.Gesture.axisThreshold)"), "al quitarlo, un temblor del dedo no lo vuelve a llenar")
        // La guía dice el mismo umbral que el token.
        let doc = try String(contentsOf: repo.appendingPathComponent("docs/ios-interfaz.md"), encoding: .utf8)
        XCTAssertTrue(doc.contains("llega a su orilla al \(Int((value * 100).rounded())) %"), "la guía del ×2 dice el umbral del token")
    }
}
