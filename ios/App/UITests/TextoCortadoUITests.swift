import XCTest

/// A2 (7 dic 2026): ningún texto se corta. El medidor de la app (`-ds-medir-cortes`, `DSCutMeter`) compara el alto que cada
/// texto pide a su ancho contra el que le dieron y publica los cortes en `ds-cortes`.
final class TextoCortadoUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private struct Cut: Decodable { let x, y, w, h, falta: Double; var frame: CGRect { CGRect(x: x, y: y, width: w, height: h) } }

    private func cuts(_ app: XCUIApplication) throws -> [Cut] {
        let probe = app.descendants(matching: .any).matching(identifier: "ds-cortes").firstMatch
        XCTAssertTrue(probe.waitForExistence(timeout: 20), "el medidor de cortes no está (¿falta `DSCutProbe` en la ventana?)")
        let json = (probe.value as? String) ?? "[]"
        return try JSONDecoder().decode([Cut].self, from: Data(json.utf8))
    }

    func testElMedidorEncuentraTresCortesConocidos() throws {
        let app = DesignProbe.launch(["-demo-tab", "0", "-ds-autoprueba-cortes"])
        sleep(4)
        let panel = app.descendants(matching: .any).matching(identifier: "ds-cortes-autoprueba").firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 15))
        let inside = try cuts(app).filter { panel.frame.insetBy(dx: -1, dy: -1).contains($0.frame) }
        XCTAssertEqual(inside.count, 3, "la autoprueba pinta tres cortes y uno que cabe; el medidor vio \(inside.count)")
    }

    private func check(_ screen: String, _ args: [String]) throws {
        let app = DesignProbe.launch(args + ["-ds-medir-cortes"])
        sleep(6)
        let found = try cuts(app).filter { app.frame.intersects($0.frame) }
        let labels = app.staticTexts.allElementsBoundByIndex.map { ($0.label, $0.frame) }
        let named = found.map { c -> String in
            let label = labels.first { $0.1.insetBy(dx: -2, dy: -2).contains(c.frame) || c.frame.insetBy(dx: -2, dy: -2).contains($0.1) }?.0 ?? "(sin nombre)"
            return String(format: "«%@» le faltan %.0f pt de alto (ancho %.0f, en x %.0f y %.0f)", String(label.prefix(50)), c.falta, c.w, c.x, c.y)
        }
        XCTAssertEqual(named, [], "\(screen) (\(DesignProbe.variant)): texto cortado; deja que se achique (`minimumScaleFactor`), dale otro renglón o acórtalo:\n" + named.joined(separator: "\n"))
    }

    func testInicio() throws { try check("Inicio", ["-demo-tab", "0"]) }
    func testParaTi() throws { try check("Para ti", ["-demo-tab", "1", "-demo-mode", "lists"]) }
    func testExplorar() throws { try check("Pestaña 2", ["-demo-tab", "2"]) }
    func testBiblioteca() throws { try check("Pestaña 3", ["-demo-tab", "3"]) }
    func testJuegos() throws { try check("Juegos", ["-demo-games", "-demo-tab", "4"]) }
    func testFicha() throws { try check("Ficha", ["-demo-title", "series:tt0386676"]) }
}
