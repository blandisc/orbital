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

    /// Rondas 5 a 8: las anteriores se toman de `anteriores` (sin la de ahora), nunca de `history`, en ninguna forma ni en
    /// ningún archivo de Partidas. Lo único que se vale es preguntar si la TV es de antes (`history == nil` o `!= nil`) y la
    /// etiqueta `history:` al armar una (tras `(`, `,` o al empezar la línea; `codigo` la cambia). Todo lo demás que nombre
    /// `history` se atrapa: `history?.first`, `ForEach(tv.history!, …)`, `let lista = tv.history`, dentro de `\( … )`…
    static var usoDeHistory: Regex<Substring> {
        #/(?:^|[^A-Za-z0-9_])history(?![A-Za-z0-9_])(?!\s*[=!]=\s*nil)/#
    }

    /// El código de una línea sin comentarios ni textos entre comillas (una nota que dice «history» no es leerla), pero con
    /// lo que va dentro de `\( … )` (eso sí es código), `//` solo fuera de los textos (`"https://…"` no es comentario) y la
    /// etiqueta `history:` cambiada por `etiqueta:` (un ternario `c ? tv.history: nil` no es etiqueta). Ronda 8.
    static func codigo(_ linea: Substring) -> String {
        var out = ""
        var interpolaciones: [Int] = []   // por cada `\(` abierto, cuántos paréntesis van abiertos dentro
        var enTexto = false
        var i = linea.startIndex
        while i < linea.endIndex {
            let c = linea[i], sig = linea.index(after: i)
            let siguiente: Character? = sig < linea.endIndex ? linea[sig] : nil
            if enTexto {
                if c == "\\", siguiente == "(" {
                    interpolaciones.append(0); enTexto = false; out += " "; i = linea.index(after: sig); continue
                }
                if c == "\\" { i = siguiente == nil ? sig : linea.index(after: sig); continue }
                if c == "\"" { enTexto = false; out += "\"\"" }
                i = sig; continue
            }
            if c == "/", siguiente == "/" { break }
            if c == "\"" { enTexto = true; i = sig; continue }
            if let abiertos = interpolaciones.last {
                if c == "(" { interpolaciones[interpolaciones.count - 1] += 1 }
                if c == ")" {
                    if abiertos == 0 { interpolaciones.removeLast(); enTexto = true; out += " "; i = sig; continue }
                    interpolaciones[interpolaciones.count - 1] -= 1
                }
            }
            out.append(c); i = sig
        }
        return out.replacing(#/(^|[(,])(\s*)history:/#) { "\($0.1)\($0.2)etiqueta:" }
    }

    @Test func theRuleCatchesEveryWayOfReadingHistory() {
        for malo in ["tv.history?.first", "tv.history!.first", "tv.history.first", "tv.history?[0]", "tv.history![0]",
                     "(tv.history ?? []).first", "tv.history ?.first", "tv.history?.count", "tv.history.map(\\.hash)",
                     "ForEach(tv.history!, id: \\.name) { a in", "Array(tv.history!)", "let lista = tv.history",
                     "let lista = tv.history ?? []", "guard let lista = tv.history else { return }", "f(tv.history)",
                     "x = cond ? tv.history : nil", "if let h = model.tv?.history {",
                     "Text(\"La de antes: \\(tv.history!.first!.name)\")", "Text(\"a \\(f(\"x\", g(tv.history)))\")",
                     "let u = URL(string: \"https://x\")!; let h = tv.history", "x = c ? tv.history: nil"] {
            #expect(Self.codigo(malo[...]).contains(Self.usoDeHistory), "debe atrapar \(malo)")
        }
        for bueno in ["if tv.history == nil {", "if tv.history != nil {", "tv.anteriores.first", "TVPartida(hash: h, history: lista)",
                      "Text(\"history\")", "// la history de antes", "myhistory.first", "historyLink",
                      "    history: previas)", "f(a, history: x)", "Text(\"https://history\") // tv.history",
                      "Text(\"\\(n) history\")"] {
            #expect(!Self.codigo(bueno[...]).contains(Self.usoDeHistory), "no debe atrapar \(bueno)")
        }
    }

    @Test func theEarlierSavesNeverIncludeTheCurrentOne() throws {
        let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let fm = FileManager.default
        let juegos = ios.appendingPathComponent("App/Sources/Screens/Games")
        let plataforma = ios.appendingPathComponent("App/Sources/Platform")
        let archivos = try fm.contentsOfDirectory(at: juegos, includingPropertiesForKeys: nil)
            + fm.contentsOfDirectory(at: plataforma, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("GameSaves") }
        let swift = archivos.filter { $0.pathExtension == "swift" }
        #expect(swift.contains { $0.lastPathComponent == "GameSavesView.swift" } && swift.count > 3, "se revisan los de Partidas")
        for archivo in swift {
            let texto = try String(contentsOf: archivo, encoding: .utf8)
            for (n, linea) in texto.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            where Self.codigo(linea).contains(Self.usoDeHistory) {
                Issue.record("\(archivo.lastPathComponent):\(n + 1) lee `history` (incluye la de ahora): usa `anteriores`")
            }
        }
    }
}
