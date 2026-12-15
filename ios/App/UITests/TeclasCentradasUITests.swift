import XCTest

/// B1 (como la TV): la tinta de cada glifo (el número, el ícono) cae al centro de su placa o su círculo ±0,5 pt, y junto a su
/// ícono el texto comparte centro. Se mide cada glifo solo, en la galería `-ds-galeria-glifos` (`DSGlyphGallery`).
final class TeclasCentradasUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testLaTintaDeCadaGlifoVaAlCentro() throws {
        let app = DesignProbe.launch(["-demo-tab", "0", "-ds-galeria-glifos"])
        app.waitForSettled()
        let names = ["count", "count-2", "rank-1", "rank-10", "player-circle", "mosaic-door"]
        var bad: [String] = []
        guard let p = DesignProbe.screen(app) else { return XCTFail("sin captura") }
        for name in names {
            let el = app.descendants(matching: .any).matching(identifier: "glyph-\(name)").firstMatch
            guard el.waitForExistence(timeout: 10) else { bad.append("\(name): no está en la galería"); continue }
            let cell = el.frame.insetBy(dx: -16, dy: -16)
            let (xs, ys) = p.box(cell)
            let page = p.rgb(xs.lowerBound + 1, ys.lowerBound + 1)
            guard let plate = DesignProbe.inkBox(p, in: cell, bg: page, threshold: 24) else { bad.append("\(name): no se ve su placa"); continue }
            let (px, py) = p.box(plate)
            let fill = p.rgb(px.lowerBound + Int(4 * p.scale), (py.lowerBound + py.upperBound) / 2)
            guard let ink = DesignProbe.inkBox(p, in: plate.insetBy(dx: 2, dy: 2), bg: fill) else { bad.append("\(name): no se ve su tinta"); continue }
            let dx = ink.midX - plate.midX, dy = ink.midY - plate.midY
            if abs(dx) > 0.5 || abs(dy) > 0.5 {
                bad.append(String(format: "%@: la tinta está %.1f pt a lo ancho y %.1f pt a lo alto del centro de su placa (%.0f×%.0f)", name, dx, dy, plate.width, plate.height))
            }
        }
        XCTAssertEqual(bad, [], "glifos descentrados (\(DesignProbe.variant)); centra el glifo en su placa (ajusta su `padding` o su `alignmentGuide`):\n" + bad.joined(separator: "\n"))
    }
}
