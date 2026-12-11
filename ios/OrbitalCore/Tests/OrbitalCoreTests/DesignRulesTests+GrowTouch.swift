import XCTest

/// Un ícono chico que se toca crece su zona con `dsGrowTouch()`, no a mano (11 dic 2026: tres pantallas copiaban el mismo
/// truco, cada una con su excepción al sistema).
extension DesignRulesTests {
    func testSmallIconsGrowTheirTouchWithTheRecipe() throws {
        let offenders = try sources(["Screens"]).filter { f in f.lines.contains { $0.contains(".contentShape(Rectangle()).padding(-") } }.map(\.name)
        XCTAssertEqual(offenders, [], "crece el toque con `dsGrowTouch()`")
    }
}
