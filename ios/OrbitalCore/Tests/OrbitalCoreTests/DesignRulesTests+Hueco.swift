import XCTest

/// La pieza vacía que deja hueco (regla 11, ritmo de pantalla): la usa `testEverySectionStackUsesTheLayoutRhythm`.
extension DesignRulesTests {
    /// Una pieza que se carga sola y puede quedar vacía no se queda como un bloque vacío (un `VStack`, `ZStack` o `Group` con
    /// solo un `if` y su `.task`): en una pila con aire, el bloque vacío también recibe su aire y el hueco sale doble (Fer, 14 dic
    /// 2026: «encima de "Para hoy" hay mucho espacio», era la saga vacía); y un `Group` vacío no existe, así que su `.task` nunca
    /// corre. Vacía no existe; su carga la pide la pantalla.
    func emptyHosts(in files: [Source]) -> [String] {
        var problems: [String] = []
        for file in files where !isPlayer(file) {
            let lines = file.lines
            func code(_ k: Int) -> String { lines[k].trimmingCharacters(in: .whitespaces) }
            func isComment(_ k: Int) -> Bool { code(k).hasPrefix("//") || code(k).isEmpty }
            for (i, line) in lines.enumerated() {
                guard let m = line.range(of: #"^\s*((Lazy)?[VHZ]Stack\([^{]*|Group\s*)\{\s*(//.*)?$"#, options: .regularExpression), !line.contains("ds-exception:") else { continue }
                let indent = String(line[m].prefix { $0 == " " })
                var j = i + 1
                while j < lines.count, isComment(j) { j += 1 }
                guard j < lines.count, lines[j].hasPrefix(indent + "    if ") else { continue }
                // El `if` es lo único de adentro: su cierre (sin `else`) es lo último antes del cierre del bloque (sin contar comentarios).
                guard let close = lines[(j + 1)...].firstIndex(where: { $0.hasPrefix(indent + "}") }) else { continue }
                var last = close - 1
                while last > j, isComment(last) { last -= 1 }
                guard code(last) == "}", lines[last].hasPrefix(indent + "    }"),
                      !lines[j..<close].contains(where: { $0.hasPrefix(indent + "    } else") }) else { continue }
                // Una sola cosa adentro: ningún otro renglón al nivel del `if` (salvo su cierre y comentarios).
                let level = indent + "    "
                guard !((j + 1)..<last).contains(where: { k in
                    lines[k].hasPrefix(level) && !lines[k].hasPrefix(level + " ") && !code(k).hasPrefix("}") && !isComment(k)
                }) else { continue }
                let modifiers = lines[(close + 1)...].prefix { $0.hasPrefix(indent + ".") || $0.hasPrefix(indent + "    .") || $0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
                // En un `Group` vacío solo importa la carga de lo que enseña (`if let …` y `.task {` sin `id`): la que reacciona a lo que
                // ya se ve, o la de algo que aparece por otra razón (`if model.linked`), no hace falta vacía.
                let group = line.contains("Group")
                if group, !lines[j].hasPrefix(indent + "    if let ") { continue }
                if modifiers.contains(where: { let t = $0.trimmingCharacters(in: .whitespaces); return group ? t.hasPrefix(".task {") : t.hasPrefix(".task") }) {
                    problems.append("\(file.path):\(i + 1): \(line.trimmingCharacters(in: .whitespaces).prefix(110)) (vacía no existe: su carga, en la pantalla)")
                }
            }
        }
        return problems
    }

    /// La regla atrapa lo que ya pasó: la saga vieja (un `VStack` con comentarios adentro) y el momento (`Group`).
    func testEmptyHostsCatchesTheOldSagaAndAGroup() {
        let saga = """
            var body: some View {
                // Un VStack (no un Group): vacío sigue existiendo y su `.task` corre.
                VStack(spacing: 0) {
                    if let saga = model.model.saga {
                        SagaRow(saga: saga)
                    }
                    // Sin saga no hay nada.
                }
                .task { await model.model.load() }
            }
        """
        let group = """
                Group {
                    // el momento
                    if let moment = moments.current {
                        Text(moment.heading)
                    }
                }
                .task { await moments.load() }
        """
        let fine = """
                VStack {
                    if ready { Text("a") }
                    Text("b")
                }
                .task { await load() }
        """
        let found = emptyHosts(in: [Source(path: "Saga.swift", lines: saga.components(separatedBy: "\n")),
                                    Source(path: "Moment.swift", lines: group.components(separatedBy: "\n")),
                                    Source(path: "Fine.swift", lines: fine.components(separatedBy: "\n"))])
        XCTAssertEqual(found.map { $0.components(separatedBy: ":")[0] }, ["Saga.swift", "Moment.swift"], found.joined(separator: "\n"))
    }
}
