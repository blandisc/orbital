import Foundation
import Testing

/// Partidas en el iPhone (ronda 3, 14 dic 2026): «La TV guarda las últimas 10…» va con las anteriores de la TV y solo cuando
/// hay anteriores. Suelta tenía el aire de una sección y dejaba un hueco, y sin anteriores repetía «Todavía no hay…».
struct PartidasPantallaTests {
    @Test func theLastTenNoteLivesWithTheEarlierSaves() throws {
        let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let texto = try String(contentsOf: ios.appendingPathComponent("App/Sources/Screens/Games/GameSavesView.swift"), encoding: .utf8)
        let nota = try #require(texto.range(of: "La TV guarda las últimas 10"))
        let enLaTV = try #require(texto.range(of: "private func onTV("))
        #expect(nota.lowerBound > enLaTV.lowerBound, "dentro de onTV, no como sección suelta")
        // Justo en el `else` que sigue a «Todavía no hay anteriores» (la rama de cuando sí hay), y en ninguna otra parte.
        let rama = #/Todavía no hay anteriores[^\n]*\n\s*\} else \{\n(?:\s*//[^\n]*\n)*\s*Text\("La TV guarda las últimas 10/#
        #expect(texto.contains(rama), "en la rama de cuando sí hay anteriores")
        #expect(texto.components(separatedBy: "La TV guarda las últimas 10").count == 2, "una sola vez")
    }

    /// Ronda 5: las anteriores se toman de `anteriores` (sin la de ahora), nunca de `history` a secas.
    @Test func theEarlierSavesNeverIncludeTheCurrentOne() throws {
        let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let texto = try String(contentsOf: ios.appendingPathComponent("App/Sources/Screens/Games/GameSavesView.swift"), encoding: .utf8)
        #expect(!texto.contains("history?.first") && !texto.contains("history ?? []"))
    }
}
