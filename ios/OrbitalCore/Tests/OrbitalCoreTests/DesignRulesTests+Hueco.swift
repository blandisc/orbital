import XCTest

/// La pieza vacía que deja hueco (regla 11, ritmo de pantalla): la usa `testEverySectionStackUsesTheLayoutRhythm`.
extension DesignRulesTests {
    /// Una pieza que se carga sola y puede quedar vacía no se queda como un bloque vacío (un `VStack` con solo un `if` y su
    /// `.task`): en una pila con aire, el bloque vacío también recibe su aire y el hueco sale doble (Fer, 14 dic 2026: «encima
    /// de "Para hoy" hay mucho espacio», era la saga vacía). Vacía no existe; su carga la pide la pantalla.
    func emptyHosts(in files: [Source]) -> [String] {
        var problems: [String] = []
        for file in files where !isPlayer(file) {
            let lines = file.lines
            for (i, line) in lines.enumerated() {
                guard let m = line.range(of: #"^\s*(Lazy)?VStack\([^{]*\{\s*(//.*)?$"#, options: .regularExpression), !line.contains("ds-exception:") else { continue }
                let indent = String(line[m].prefix { $0 == " " })
                var j = i + 1
                while j < lines.count, lines[j].trimmingCharacters(in: .whitespaces).hasPrefix("//") { j += 1 }
                guard j < lines.count, lines[j].hasPrefix(indent + "    if ") else { continue }
                // El `if` es lo único de adentro: su cierre (sin `else`) es el renglón antes del cierre del stack.
                guard let close = lines[(j + 1)...].firstIndex(where: { $0.hasPrefix(indent + "}") }),
                      lines[close - 1].trimmingCharacters(in: .whitespaces) == "}",
                      lines[close - 1].hasPrefix(indent + "    }"),
                      !lines[j..<close].contains(where: { $0.hasPrefix(indent + "    } else") }) else { continue }
                let modifiers = lines[(close + 1)...].prefix { $0.hasPrefix(indent + ".") || $0.hasPrefix(indent + "    .") }
                if modifiers.contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix(".task") }) {
                    problems.append("\(file.path):\(i + 1): \(line.trimmingCharacters(in: .whitespaces).prefix(110)) (vacía no existe: su carga, en la pantalla)")
                }
            }
        }
        return problems
    }
}
