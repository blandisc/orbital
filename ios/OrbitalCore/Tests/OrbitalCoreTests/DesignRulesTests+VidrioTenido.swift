import XCTest

/// El color de un vidrio llega a su borde (Fer, 14 dic 2026, sobre el ×2: «en vez de que el vidrio sea el que agarre color,
/// hay un margen que queda del color del vidrio, como negro»). Un relleno metido dentro del vidrio (recortado y luego
/// `.glassEffect`) deja la orilla del vidrio oscura: un anillo negro entre el color y el borde. El relleno va encima del
/// vidrio, con su misma forma y sin margen (el vidrio sobre una forma vacía, atrás), o el vidrio se tiñe con `.tint`.
extension DesignRulesTests {
    func testGlassFillsReachTheGlassEdge() throws {
        // Heredado: la pausa de los juegos (su brillo de color va dentro del vidrio). Esta lista solo baja.
        let inherited: Set<String> = ["GamePauseStage.swift"]
        var offenders: [String] = []
        for file in try sources(["Design", "Screens"]) where !inherited.contains(file.name) {
            let code = file.lines.map { $0.trimmingCharacters(in: .whitespaces) }
            for (i, line) in code.enumerated() where line.hasPrefix(".glassEffect(") {
                // El modificador anterior (sin comentarios ni renglones vacíos).
                var j = i - 1
                while j >= 0, code[j].isEmpty || code[j].hasPrefix("//") { j -= 1 }
                guard j >= 0 else { continue }
                let previous = code[j]
                // 1) Un relleno recortado y, encima, el vidrio.
                if previous.hasPrefix(".clipShape(") { offenders.append("\(file.name):\(i + 1)"); continue }
                // 2) Un `.background { … }` con color y, encima, el vidrio.
                if previous == "}" {
                    var depth = 0, k = j, block: [String] = []
                    while k >= 0 {
                        depth += code[k].filter { $0 == "}" }.count - code[k].filter { $0 == "{" }.count
                        block.append(code[k])
                        if depth <= 0 { break }
                        k -= 1
                    }
                    let opens = block.last ?? ""
                    let paints = block.contains { $0.contains("Gradient(") || ($0.contains(".fill(") && !$0.contains(".fill(.clear)")) }
                    if opens.hasPrefix(".background"), paints, !block.contains(where: { $0.contains(".glassEffect(") }) {
                        offenders.append("\(file.name):\(i + 1)")
                    }
                }
            }
        }
        XCTAssertEqual(offenders, [], "el color de un vidrio llega a su borde: el relleno va encima del vidrio (vidrio atrás en una forma vacía) o el vidrio se tiñe con .tint, no recortado dentro de él")
        // El ×2 y la columna de brillo y volumen: el vidrio atrás, en una forma vacía, y el color encima.
        let indicators = try XCTUnwrap(try sources(["Design"]).first { $0.name == "PlayerIndicators.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(indicators.contains("Capsule().fill(.clear)\n                    .glassEffect(.regular.tint(DS.scrimStrong.mix(with: DS.live"), "el vidrio del ×2 va atrás y se tiñe al llenarse")
        XCTAssertTrue(indicators.contains("style: .continuous).fill(.clear)\n                .glassEffect(.regular.tint(DS.scrimStrong)"), "la columna de brillo y volumen: el vidrio atrás")
        // Una sola orilla (coordinador, 14 dic 2026): el vidrio dibuja su contorno oscuro por fuera de su forma; se recorta a
        // su cápsula, y nada de un trazo encima para taparlo (dejaba un aro doble: claro por dentro, oscuro por fuera).
        let start = try XCTUnwrap(indicators.range(of: "struct DSSpeedPill"))
        let end = try XCTUnwrap(indicators.range(of: "struct SpeedChevrons", range: start.upperBound..<indicators.endIndex))
        let pill = String(indicators[start.lowerBound..<end.lowerBound])
        let glass = try XCTUnwrap(pill.range(of: ".glassEffect("))
        let after = pill[glass.upperBound...].split(separator: "\n").dropFirst().first { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        XCTAssertEqual(after?.trimmingCharacters(in: .whitespaces), ".clipShape(Capsule())", "el vidrio del ×2 va recortado a su cápsula: sin contorno oscuro por fuera del color")
        XCTAssertFalse(pill.contains(".stroke(") || pill.contains(".strokeBorder("), "el ×2 no lleva aro: el color termina en la orilla del vidrio")
    }
}
