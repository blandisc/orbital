import XCTest

/// «Una ficha abre otra por la pila» (`docs/ios-interfaz.md`, Fer 5 dic 2026): con la ficha A abierta por
/// `navigationDestination(item:)`, tocar la sugerencia B ponía A otra vez encima y «Atrás» enseñaba B. Ninguna ficha se abre
/// así: `openingTitles` la manda a la pila de la pestaña (`AppUI.pushTitle`).
extension DesignRulesTests {
    func testNoTitleOpensThroughAnItemDestination() throws {
        var bad: [String] = []
        for file in try sources(["Design", "Screens"]) {
            for (n, line) in file.lines.enumerated() where line.contains("navigationDestination(item:") && line.contains("TitleView(") {
                bad.append("\(file.name):\(n + 1)")
            }
        }
        XCTAssertTrue(bad.isEmpty, "una ficha por navigationDestination(item:) se cruza con las sugerencias: \(bad)")
    }
}
