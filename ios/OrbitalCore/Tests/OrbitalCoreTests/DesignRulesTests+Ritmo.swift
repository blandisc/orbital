import XCTest

/// Ritmo de Inicio (Fernando, 4 dic 2026, en la TV: «que no haya 2 entradas tuyas una tras otra»; en el iPhone el 7 dic): entre
/// dos entradas especiales (la saga, «Decide por mí», el momento, «Para esta noche») siempre va otra fila. Se revisa el orden
/// en que `HomeView` pinta las filas de la portada «Cine» (`cinema`) y las de abajo (`lowerRows`).
extension DesignRulesTests {
    static let entradasEspeciales = ["HomeSaga(", "DecideHomeRow(", "HomeMoment(", "TonightBand("]
    /// Filas que pueden no pintarse: no separan dos entradas (`HomeGamesSection` solo sale si jugaste estas dos semanas).
    static let filasQuePuedenFaltar = ["HomeGamesSection("]

    /// Las piezas de Inicio en el orden en que se pintan, desde `cinema(` hasta el final de `lowerRows(`.
    func homeOrder(_ lines: [String]) -> [String] {
        let known = Self.entradasEspeciales + Self.filasQuePuedenFaltar + ["ReleaseTimeline(", "Rail(", "HomeTopTen(", "HomeBecause(", "HomeChannels(", "watchlist(", "lowerRows(", "HomeDecideSlot("]
        func body(_ name: String) -> [String] {
            guard let start = lines.firstIndex(where: { $0.contains("func \(name)(") }) else { return [] }
            var depth = 0, out: [String] = []
            for line in lines[start...] {
                out.append(line)
                depth += line.filter { $0 == "{" }.count - line.filter { $0 == "}" }.count
                if depth <= 0, out.count > 1 { break }
            }
            return out.dropFirst().map { $0 }
        }
        var order: [String] = []
        for line in body("cinema") + body("lowerRows") {
            let code = line.trimmingCharacters(in: .whitespaces)
            if code.hasPrefix("//") { continue }
            let found = known.compactMap { k in line.range(of: k).map { (k, $0.lowerBound) } }.sorted { $0.1 < $1.1 }
            order += found.map(\.0)
        }
        return order
    }

    func testHomeNeverTwoSpecialEntriesInARow() throws {
        let home = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "HomeView.swift" })
        let order = homeOrder(home.lines).filter { !Self.filasQuePuedenFaltar.contains($0) }
            .map { $0 == "HomeDecideSlot(" ? "DecideHomeRow(" : $0 }
        // SG-E (Fer, 9 dic 2026): Inicio es lo tuyo (Seguir viendo, Seguir jugando, lo nuevo, «Decide por mí», «Sugerencias
        // para ti»); la saga vive en Explorar.
        XCTAssertFalse(order.contains("HomeSaga("), "la saga vive en Explorar, no en Inicio")
        let explore = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "ListsView.swift" })
        XCTAssertTrue(explore.lines.contains { $0.contains("HomeSaga(") }, "Explorar pinta la saga")
        for (a, b) in zip(order, order.dropFirst()) {
            XCTAssertFalse(Self.entradasEspeciales.contains(a) && Self.entradasEspeciales.contains(b),
                           "en Inicio, «\(a.dropLast())» va seguida de «\(b.dropLast())»: entre dos entradas especiales siempre va otra fila (orden: \(order))")
        }
    }
}
