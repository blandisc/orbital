import XCTest

/// VoiceOver dice cada cosa una vez (30 nov 2026): un póster junto a su nombre escrito se esconde de VoiceOver (el póster ya
/// lleva el título como etiqueta y el botón juntaba las dos: «Dune, Dune, 1080p»).
extension DesignRulesTests {
    func testAPosterNextToItsNameIsNotReadTwice() throws {
        var problems: [String] = []
        for file in try sources() {
            for (i, line) in file.lines.enumerated() {
                guard let r = line.range(of: #"PosterView\(url: [^,]+, title: ([^,)]+)"#, options: .regularExpression) else { continue }
                let call = String(line[r])
                guard let t = call.range(of: "title: ") else { continue }
                let title = String(call[t.upperBound...]).trimmingCharacters(in: .whitespaces)
                let after = file.lines[(i + 1)..<min(file.lines.count, i + 12)]
                let named = after.contains { $0.contains("Text(\(title))") || $0.contains("Text(verbatim: \(title))") }
                let near = file.lines[max(0, i - 3)..<min(file.lines.count, i + 3)].joined(separator: "\n")
                if named && !near.contains("accessibilityHidden(true)") && !near.contains("accessibilityElement(children: .ignore)") {
                    problems.append("\(file.name):\(i + 1) \(title)")
                }
            }
        }
        check(problems, "Un póster junto a su nombre escrito lleva .accessibilityHidden(true) (VoiceOver lo leía dos veces)")
    }
}

extension DesignRulesTests {
    /// Lo que solo oye VoiceOver también dice «1 susto», no «1 sustos» (30 nov 2026; la regla «Un número dice todo y en
    /// singular cuando es uno» no tenía quién la recorriera en las etiquetas).
    func testSpokenCountsSaySingularForOne() throws {
        let plural = #"accessibility(?:Label|Value)\(.*Text\("\\\((?:[^()]|\([^()]*\))+\) [a-záéíóúñ]+s\b"#
        var problems: [String] = []
        for file in try sources() {
            for (i, line) in file.lines.enumerated() where line.range(of: plural, options: .regularExpression) != nil {
                let near = file.lines[max(0, i - 2)...i].joined(separator: "\n")
                if !near.contains("== 1") && !near.contains("ds-exception") { problems.append("\(file.name):\(i + 1)") }
            }
        }
        check(problems, "Un conteo que dice VoiceOver lleva su rama de uno («1 susto por delante»)")
    }

    /// Y lo que se lee, igual: un conteo armado con `String(format:)` lleva su rama de uno («1 descarga», «1 semilla», «1
    /// temporada»; en «Más opciones» decía «1 descargas», 30 nov 2026).
    func testWrittenCountsSaySingularForOne() throws {
        let plural = #"String\(format: [^"]*"%(?:@|lld|d) [a-záéíóúñ]+s\b"#
        var problems: [String] = []
        for file in try sources() {
            for (i, line) in file.lines.enumerated() where line.range(of: plural, options: .regularExpression) != nil {
                let near = file.lines[max(0, i - 3)...i].joined(separator: "\n")
                if !near.contains("== 1") && !near.contains("ds-exception") { problems.append("\(file.name):\(i + 1)") }
            }
        }
        check(problems, "Un conteo escrito lleva su rama de uno («1 descarga», no «1 descargas»)")
    }
}
