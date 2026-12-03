import XCTest

/// Ordenar y filtrar se ven y se usan igual en toda la app (Fernando, 2 dic 2026, en la página de una consola: «la de
/// ordenado se ve mal… hay que usar los mismos componentes… el icono para filtrar, el icono para ordenar… Crea una regla para
/// que eso no vuelva a pasar»). En una página, el renglón de lista (`ListControlsRow`): el orden a la izquierda
/// (`ListSortMenu` o `DSSortMenu`, «↕ Recientes») y los filtros a la derecha (`DSFiltersButton` o `DSFiltersMenu`, el círculo
/// ⊜). En la barra de arriba, el ícono de «Ordenar y filtrar» (`ListFilterGlyph`). Ninguna pantalla arma el suyo.
extension DesignRulesTests {
    func testSortAndFilterUseTheSameComponentsEverywhere() throws {
        // Solo los componentes dibujan los íconos de ordenar y filtrar.
        let owners: Set<String> = ["ListControls.swift", "Icons.swift"]
        var offenders: [String] = []
        for source in try sources() where !owners.contains(source.name) {
            for (i, line) in source.lines.enumerated() {
                let code = line.components(separatedBy: "//").first ?? line
                if code.contains("\"arrow.up.arrow.down\"") || code.contains("\"line.3.horizontal.decrease") {
                    offenders.append("\(source.name):\(i + 1) ícono de ordenar o filtrar a mano (usa DSSortMenu, DSFiltersMenu o ListFilterGlyph)")
                }
                // Un orden no va en un selector de partes: era la barra de la consola con seis nombres revueltos.
                if code.contains("DSSelector("), code.contains("Order") || code.contains("Sort") {
                    offenders.append("\(source.name):\(i + 1) un orden en un selector de partes (usa DSSortMenu en ListControlsRow)")
                }
                // Ni un botón que voltea el orden con su propio estilo (la repisa: «↕ Más recientes» en cápsula).
                if code.contains("newestFirst.toggle()") {
                    offenders.append("\(source.name):\(i + 1) un botón propio para el orden (usa DSSortMenu)")
                }
            }
        }
        XCTAssertEqual(offenders, [], "ordenar y filtrar, siempre con los mismos componentes")
    }
}
