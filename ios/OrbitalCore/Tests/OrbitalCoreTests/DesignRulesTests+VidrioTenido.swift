import XCTest

/// El color de un vidrio llega a su borde (Fer, 14 dic 2026, sobre el ×2: «en vez de que el vidrio sea el que agarre color,
/// hay un margen que queda del color del vidrio, como negro»). Un relleno metido dentro del vidrio (recortado o pintado de
/// fondo y luego `.glassEffect`) deja la orilla del vidrio oscura: un anillo entre el color y el borde. El relleno va encima
/// del vidrio, con su misma forma y sin margen (el vidrio sobre una forma vacía, atrás), o el vidrio se tiñe con `.tint`.
extension DesignRulesTests {
    /// Los renglones (desde 1) donde un `.glassEffect(` cae sobre algo que ya trae color recortado o pintado de fondo.
    static func glassOverPaint(_ raw: [String]) -> [Int] {
        let code = raw.map { line -> String in
            let t = line.trimmingCharacters(in: .whitespaces)
            return t.hasPrefix("//") ? "" : t
        }
        /// Pinta color: un degradado, un `.fill` que no es vacío, o un `.background(` de color (DS., Color, un brillo).
        func paints(_ s: String) -> Bool {
            if s.contains("Gradient(") { return true }
            if s.contains(".fill(") && !s.contains(".fill(.clear)") { return true }
            if let r = s.range(of: ".background(") {
                let rest = s[r.upperBound...]
                return !rest.hasPrefix(".clear") && !rest.hasPrefix("Color.clear") && !rest.hasPrefix(")")
            }
            return false
        }
        /// Lo que va antes del vidrio, en el mismo renglón o en el modificador de arriba, trae color dentro de él.
        func breaks(_ before: String) -> Bool {
            if before.contains(".clipShape(") { return true }
            if before.contains(".background("), paints(before) { return true }
            return false
        }
        var out: [Int] = []
        for (i, line) in code.enumerated() {
            guard let glass = line.range(of: ".glassEffect(") ?? line.range(of: "glassEffect(") else { continue }
            let before = String(line[..<glass.lowerBound])
            // Un vidrio sobre una forma vacía (`Capsule().fill(.clear).glassEffect(`) es el bueno.
            if before.contains(".fill(.clear)") || before.contains("Color.clear") { continue }
            if !before.isEmpty {
                if breaks(before) { out.append(i + 1) }
                continue
            }
            // El vidrio en su propio renglón: el modificador de arriba.
            var j = i - 1
            while j >= 0, code[j].isEmpty { j -= 1 }
            guard j >= 0 else { continue }
            let previous = code[j]
            if previous.hasSuffix(".fill(.clear)") || previous.hasSuffix("Color.clear") { continue }
            if previous == "}" || previous.hasPrefix("}") {
                // Un bloque `.background { … }` de varios renglones.
                var depth = 0, k = j, block: [String] = []
                while k >= 0 {
                    depth += code[k].filter { $0 == "}" }.count - code[k].filter { $0 == "{" }.count
                    block.append(code[k])
                    if depth <= 0 { break }
                    k -= 1
                }
                let opens = block.last ?? ""
                if opens.contains(".background"), block.contains(where: paints), !block.contains(where: { $0.contains("glassEffect(") }) {
                    out.append(i + 1)
                }
                continue
            }
            if breaks(previous) { out.append(i + 1) }
        }
        return out
    }

    func testGlassFillsReachTheGlassEdge() throws {
        // El detector ve las formas de romper la regla, en un renglón o en varios, con cualquier sangría.
        XCTAssertEqual(Self.glassOverPaint(["x.background(glow(a).clipShape(card)).glassEffect(.regular, in: card)"]), [1])
        XCTAssertEqual(Self.glassOverPaint(["  x", "      .background(glow(a).clipShape(card))", "  .glassEffect(.regular, in: card)"]), [3])
        XCTAssertEqual(Self.glassOverPaint(["x", ".background(DS.fill)", ".glassEffect(.regular, in: card)"]), [3])
        XCTAssertEqual(Self.glassOverPaint(["fill", "   .clipShape(Capsule())", "// por qué", "", ".glassEffect(.regular, in: Capsule())"]), [5])
        XCTAssertEqual(Self.glassOverPaint(["x", ".background(alignment: .leading) {", "LinearGradient(colors: [a, b], startPoint: .top, endPoint: .bottom)", "}", ".glassEffect(.regular, in: Capsule())"]), [5])
        XCTAssertEqual(Self.glassOverPaint(["Capsule().fill(.clear).glassEffect(.regular, in: Capsule())", "Capsule().fill(.clear)", "    .glassEffect(.regular, in: Capsule())",
                                            ".background { Capsule().fill(.clear).glassEffect(.regular, in: Capsule()) }", "Text(a)", ".glassEffect(.regular, in: Capsule())"]), [])

        // Heredados, con su motivo. Cada uno existe y de verdad rompe la regla: así la lista solo baja.
        let inherited: [String: String] = [
            "GamePauseStage.swift": "el brillo de color de la pausa va dentro del vidrio; se rehace con PV-A",
        ]
        let files = try sources(["Design", "Screens"])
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

        // El ×2: el vidrio atrás en una cápsula vacía, recortado a ella (su contorno oscuro asoma ~1 pt por fuera de su forma),
        // y nada de aro, borde ni sombra encima para tapar algo (un trazo dejó un aro doble, 14 dic 2026).
        let indicators = try XCTUnwrap(files.first { $0.name == "PlayerIndicators.swift" }).lines.map { $0.trimmingCharacters(in: .whitespaces) }
        let start = try XCTUnwrap(indicators.firstIndex { $0.hasPrefix("struct DSSpeedPill") })
        let end = try XCTUnwrap(indicators[start...].firstIndex { $0.hasPrefix("struct SpeedChevrons") })
        let pill = Array(indicators[start..<end]).filter { !$0.hasPrefix("//") && !$0.isEmpty }
        let glass = try XCTUnwrap(pill.firstIndex { $0.contains("glassEffect(") }, "el ×2 tiene su vidrio")
        XCTAssertTrue(pill[glass].contains("DS.scrimStrong.mix(with: DS.live"), "el vidrio del ×2 se tiñe al llenarse")
        XCTAssertTrue(glass > 0 && pill[glass - 1].hasSuffix(".fill(.clear)"), "el vidrio del ×2 va atrás, en una cápsula vacía")
        XCTAssertTrue(pill[glass + 1].hasPrefix(".clipShape("), "el vidrio del ×2 va recortado a su cápsula: sin contorno oscuro por fuera del color")
        for forbidden in [".stroke(", ".strokeBorder(", ".border(", ".shadow("] {
            XCTAssertFalse(pill.contains { $0.contains(forbidden) }, "el ×2 no lleva aro, borde ni sombra: el color termina en la orilla del vidrio (\(forbidden))")
        }
        // La columna de brillo y volumen: el vidrio atrás también (su orilla oscura es a propósito, para escenas blancas).
        let gauge = indicators.joined(separator: "\n")
        XCTAssertTrue(gauge.contains("style: .continuous).fill(.clear)\n.glassEffect(.regular.tint(DS.scrimStrong)"), "la columna de brillo y volumen: el vidrio atrás")
    }
}
