import XCTest

/// Un ícono chico que se toca crece su zona con `dsGrowTouch()`, no a mano (11 dic 2026: tres pantallas copiaban el mismo
/// truco, cada una con su excepción al sistema).
extension DesignRulesTests {
    func testSmallIconsGrowTheirTouchWithTheRecipe() throws {
        let offenders = try sources(["Screens"]).filter { f in f.lines.contains { $0.contains(".contentShape(Rectangle()).padding(-") } }.map(\.name)
        XCTAssertEqual(offenders, [], "crece el toque con `dsGrowTouch()`")
    }
}

extension DesignRulesTests {
    /// «Desde el principio» se lee como volver a empezar, no como «atrás» (11 dic 2026, auditoría de la ficha).
    func testRestartLooksLikeStartingOver() throws {
        let icons = try XCTUnwrap(try sources(["Design"]).first { $0.name == "Icons.swift" })
        XCTAssertTrue(icons.lines.contains { $0.contains("static let restart = \"backward.end\"") })
    }
}
