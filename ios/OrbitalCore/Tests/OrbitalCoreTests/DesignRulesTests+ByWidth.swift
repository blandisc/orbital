import XCTest

/// El acomodo lo decide el ancho, no el aparato: un iPad angosto (Split View, Slide Over) se ve como el iPhone (30 nov 2026:
/// Explorar preguntaba `ThisDevice.platform == "iphone"` y en el iPad angosto el muro volvía a la tira repetida). Lo que de
/// verdad es del aparato (los juegos, que solo emula el iPhone) va en `ThisDevice.capabilities`.
extension DesignRulesTests {
    func testLayoutAsksForTheWidthNotTheDevice() throws {
        let files = try sources()
        check(hits(#"ThisDevice\.platform == "iphone""#, in: files, skip: { $0.name == "GamesView.swift" }),
              "Pregunta por el ancho (horizontalSizeClass, TopRow.tabsInLogoRow, WindowMetrics), no por el aparato")
    }
}
