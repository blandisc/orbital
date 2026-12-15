import XCTest

/// A1 (como tests/smoke/test_contrast.py de la TV): todo texto sobre arte se lee. Se mide contra el 5 % más claro del arte que
/// queda debajo con el texto escondido (`-ds-sin-texto`); el texto pasa con 4,5:1 o más.
final class ContrasteSobreArteUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    /// Defectos heredados (7 dic 2026), «pantalla · pieza»: no hacen fallar la prueba mientras se arreglan; la lista solo baja.
    /// Al arreglar uno, se quita de aquí. Nunca se agrega uno nuevo para callar la prueba.
    /// - Mosaico y Juegos: medición dudosa (el mosaico se mueve entre las dos aperturas y «Pasea por tus 96» no usa receta, así
    ///   que no se esconde); hay que darle a esas piezas `-ds-sin-texto` antes de juzgarlas.
    static let heredados: Set<String> = [
        "Para ti · puerta del mosaico · Explorar", "Para ti · puerta del mosaico · Pasea por tus 96",
        "Juegos · portada · Lo último que jugaste, Luigi's Mansion 3",
    ]

    /// Espera a que la pantalla se quede quieta: el árbol ya no cambia y la imagen es la misma durante ~1,5 s (el arte ya
    /// llegó y nada se mueve), para medir el contraste sobre lo que de verdad se ve.
    private func waitForStillScreen(_ app: XCUIApplication, timeout: TimeInterval = 15) {
        app.waitForSettled(timeout: timeout)
        var last = Data(), since = Date()
        waitUntil(timeout) {
            let now = app.screenshot().pngRepresentation
            if now != last { last = now; since = Date() }
            return Date().timeIntervalSince(since) >= 1.5
        }
    }

    /// Una pantalla: cómo se abre, qué pieza tiene el arte (o la parte de arriba de la pantalla) y su nombre para la falla.
    private func check(_ screen: String, _ args: [String], piece: String? = nil, top: CGFloat = 0.55) throws {
        var app = DesignProbe.launch(args)
        waitForStillScreen(app)
        let region: CGRect
        if let piece {
            let el = app.descendants(matching: .any).matching(identifier: piece).firstMatch
            guard el.waitForExistence(timeout: 15) else { return XCTFail("\(screen): no apareció «\(piece)» para medir su contraste") }
            region = el.frame
        } else {
            region = CGRect(x: 0, y: 0, width: app.frame.width, height: app.frame.height * top)
        }
        let texts = app.staticTexts.allElementsBoundByIndex.compactMap { t -> (String, CGRect)? in
            let r = t.frame
            return r.width > 6 && r.height > 6 && region.intersects(r) && app.frame.contains(r) ? (t.label, r) : nil
        }
        guard let normal = DesignProbe.screen(app) else { return XCTFail("sin captura") }
        app.terminate()
        app = DesignProbe.launch(args + ["-ds-sin-texto"])
        waitForStillScreen(app)
        guard let hidden = DesignProbe.screen(app) else { return XCTFail("sin captura") }
        app.terminate()
        var bad: [String] = []
        for (label, r) in texts {
            guard let ratio = DesignProbe.contrast(r, normal: normal, hidden: hidden), ratio < 4.5 else { continue }
            let key = "\(screen) · \(label)".prefix(screen.count + 23)   // el principio basta (VoiceOver junta espacios raros)
            if Self.heredados.contains(where: { $0.prefix(key.count) == key }) { continue }
            bad.append(String(format: "«%@» %.2f:1 (pide 4,5:1) en x %.0f y %.0f", String(label.prefix(40)), ratio, r.minX, r.minY))
        }
        XCTAssertEqual(bad, [], "\(screen) (\(DesignProbe.variant)): texto que no se lee sobre el arte; oscurece el velo bajo el texto o dale sombra (`ArtVeil`):\n" + bad.joined(separator: "\n"))
    }

    func testPortadaDeInicio() throws { try check("Inicio · portada", ["-demo-tab", "0"]) }
    func testParaEstaNoche() throws { try check("Para ti · «Para esta noche»", ["-demo-tab", "1", "-demo-mode", "lists"], piece: "band-hero") }
    func testPuertaDelMosaico() throws { try check("Para ti · puerta del mosaico", ["-demo-tab", "1"]) }
    func testFicha() throws { try check("Ficha", ["-demo-title", "series:tt0386676"]) }
    func testPortadaDeJuegos() throws { try check("Juegos · portada", ["-demo-games", "-demo-tab", "4"], piece: "games-hero") }
}
