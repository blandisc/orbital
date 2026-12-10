import XCTest

/// «Lo que quita o borra se ve rojo» (`docs/ios-interfaz.md`, 4 dic 2026): el tinte de la app deja blanco el botón que sale al
/// deslizar una fila, así que cada deslizable lleva `role: .destructive` y `.tint(DS.danger)` (Ajustes › Juegos › «Quitar»).
extension DesignRulesTests {
    func testEverySwipeThatRemovesIsRed() throws {
        var found = 0
        var missing: [String] = []
        for file in try sources(["Design", "Screens"]) {
            let text = file.lines.joined(separator: "\n")
            var from = text.startIndex
            while let hit = text.range(of: ".swipeActions", range: from..<text.endIndex) {
                from = hit.upperBound
                guard let open = text[hit.upperBound...].firstIndex(of: "{") else { break }
                var depth = 0, end = open
                for i in text[open...].indices {
                    if text[i] == "{" { depth += 1 } else if text[i] == "}" { depth -= 1; if depth == 0 { end = i; break } }
                }
                let block = String(text[open...end])
                guard block.contains("Button") else { continue }
                found += 1
                if !(block.contains("role: .destructive") && block.contains(".tint(DS.danger)")) { missing.append("\(file.path): \(block.prefix(60))") }
            }
        }
        XCTAssertGreaterThanOrEqual(found, 8, "se leyeron los deslizables de ios/App/Sources")
        XCTAssertEqual(missing, [], "deslizable que quita o borra sin `role: .destructive` y `.tint(DS.danger)` (sale blanco)")
    }

    /// «Deshacer lo recuperable, confirmar solo lo que no vuelve» (`docs/ios-interfaz.md`, 9 dic 2026): lo que no se regresa con
    /// un toque (tu clave de TMDB, Torrentio a lo recomendado) pide confirmación antes; quitar tu clave ya no es inmediato.
    func testIrrecoverableRemovalsAskFirst() throws {
        let files = try sources(["Screens"])
        func text(_ name: String) -> String { files.first { $0.path.hasSuffix(name) }?.lines.joined(separator: "\n") ?? "" }
        let cuentas = text("SettingsView+Cuentas.swift")
        XCTAssertTrue(cuentas.contains("confirmRemoveTMDB = true"), "«Quitar mi clave» abre su confirmación")
        XCTAssertFalse(cuentas.contains("role: .destructive) { model.setTMDBKey(\"\") }\n            }"), "no la quita sin preguntar")
        XCTAssertTrue(cuentas.contains("dsConfirm(Text(\"¿Quitar tu clave de TMDB?\")"), "la confirmación de la clave")
        XCTAssertTrue(text("TorrentioSettings.swift").contains("dsConfirm(Text(\"¿Volver a lo recomendado?\")"), "Torrentio pregunta antes de volver a lo recomendado")
    }
}
