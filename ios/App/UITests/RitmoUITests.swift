import XCTest

/// B3 y B7 (como la TV): del título de una fila (`row-head`) a lo primero de la fila (`row-body`) hay lo mismo en todas (≤1 pt),
/// y lo primero empieza en el margen del título (±0,5 pt).
final class RitmoUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    /// Recorre la pantalla de arriba abajo y junta cada fila una vez.
    private func collect(_ args: [String]) -> [(title: String, head: CGRect, first: CGRect)] {
        let app = DesignProbe.launch(args)
        app.waitForSettled()
        var seen: [String: (String, CGRect, CGRect)] = [:]
        for _ in 0..<8 {
            for r in DesignProbe.rows(app) where seen[r.title] == nil { seen[r.title] = r }
            app.swipeUp(velocity: .slow)
            app.waitForSettled(timeout: 5)
        }
        app.terminate()
        return seen.values.sorted { $0.0 < $1.0 }
    }

    private let screens: [(String, [String])] = [("Inicio", ["-demo-tab", "0", "-demo-trakt", "-demo-because", "-demo-airings"])]
    // Para ti y Explorar arman sus filas con otras piezas (sin `Rail`): todavía sin `row-body` (pendiente en docs/ios-entrega.md §9).

    func testDelTituloALoPrimeroLoMismoEnTodas() {
        for (screen, args) in screens {
            let rows = collect(args)
            XCTAssertGreaterThan(rows.count, 0, "\(screen): no se encontraron filas con `row-head` y `row-body`")
            let gaps = rows.map { ($0.title, $0.first.minY - $0.head.maxY) }
            guard let lo = gaps.map(\.1).min(), let hi = gaps.map(\.1).max() else { continue }
            XCTAssertLessThanOrEqual(hi - lo, 1, "\(screen) (\(DesignProbe.variant)): del título a lo primero de la fila no es lo mismo en todas (usa `DS.Layout.titleToContent`):\n"
                + gaps.map { String(format: "«%@» %.1f pt", String($0.0.prefix(40)), $0.1) }.joined(separator: "\n"))
        }
    }

    func testLoPrimeroEmpiezaEnElMargen() {
        for (screen, args) in screens {
            let bad = collect(args).filter { abs($0.first.minX - $0.head.minX) > 0.5 }
                .map { String(format: "«%@»: lo primero en x %.1f y el título en x %.1f", String($0.title.prefix(40)), $0.first.minX, $0.head.minX) }
            XCTAssertEqual(bad, [], "\(screen) (\(DesignProbe.variant)): lo primero de la fila no empieza en el margen del título (`DS.Space.gutter`):\n" + bad.joined(separator: "\n"))
        }
    }
}
