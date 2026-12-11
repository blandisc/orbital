import XCTest

/// Sin la barrita de desplazamiento (Fer, 11 dic 2026: «la barrita que sale a la derecha cuando subes y bajas, en esta
/// aplicación no es útil»). Regla en `docs/ios-interfaz.md` § «Sin barrita al deslizar».
extension DesignRulesTests {
    /// La raíz la apaga para toda la app (se hereda a cada lista y hoja) y ninguna pantalla la vuelve a prender.
    func testNoScrollBar() throws {
        let files = try sources()
        let app = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/OrbitalApp.swift"), encoding: .utf8)
        XCTAssertTrue(app.contains(".scrollIndicators(ProcessInfo.onMac ? .automatic : .hidden)"), "La raíz apaga la barrita (en la Mac se queda)")
        check(hits(#"\.scrollIndicators\([^)]*\.visible"#, in: files), "Ninguna pantalla vuelve a prender la barrita de desplazamiento")
    }
}
