import XCTest

/// B4 (como la TV): lo que está diseñado centrado va al centro de la ventana ±1 pt (en el Duo cerrado, la ventana es su
/// pantalla). «Diseñado centrado» = un texto o un botón con aire a los dos lados que casi coincide (menos de 12 pt de
/// diferencia y más de 24 pt de cada lado): si casi está al centro, debe estarlo.
final class CentradoUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func check(_ screen: String, _ args: [String]) {
        let app = DesignProbe.launch(args)
        app.waitForSettled()
        let width = app.frame.width
        let pieces = (app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex).map { ($0.label, $0.frame) }
            .filter { $0.1.width > 8 && $0.1.height > 8 && app.frame.contains($0.1) }
            .filter { p in !DesignProbe.chrome(app).dropLast().contains { $0.intersects(p.1) } }   // la barra de pestañas es del sistema
        let bad = pieces.compactMap { label, r -> String? in
            let left = r.minX, right = width - r.maxX
            guard left > 24, right > 24, abs(left - right) < 12, abs(left - right) > 1 else { return nil }
            return String(format: "«%@» %.1f pt fuera del centro (aire %.1f y %.1f)", String(label.prefix(40)), (left - right) / 2, left, right)
        }
        app.terminate()
        XCTAssertEqual(bad, [], "\(screen) (\(DesignProbe.variant)): casi centrado no es centrado:\n" + bad.joined(separator: "\n"))
    }

    func testInicio() { check("Inicio", ["-demo-tab", "0"]) }
    func testParaTi() { check("Para ti", ["-demo-tab", "1"]) }
    func testJuegos() { check("Juegos", ["-demo-games", "-demo-tab", "4"]) }
    func testFicha() { check("Ficha", ["-demo-title", "series:tt0386676"]) }
}
