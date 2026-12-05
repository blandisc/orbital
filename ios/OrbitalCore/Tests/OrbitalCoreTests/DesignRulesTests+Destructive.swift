import XCTest

/// «Lo que quita o borra se ve rojo» (`docs/ios-interfaz.md`, 4 dic 2026): el tinte de la app deja blanco el botón que sale al
/// deslizar una fila, así que cada deslizable lleva `role: .destructive` y `.tint(DS.danger)` (Ajustes › Juegos › «Quitar»).
extension DesignRulesTests {
    /// Archivos de otra sesión que aún lo arreglan (4 dic 2026); vaciar la lista cuando entren.
    static let pendingRedSwipes: Set<String> = ["GamesSettings.swift", "GameSkinsSettings.swift"]

    func testEverySwipeThatRemovesIsRed() throws {
        var found = 0
        var missing: [String] = []
        for file in try sources(["Design", "Screens"]) where !Self.pendingRedSwipes.contains(file.name) {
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
}
