import XCTest

/// Las medidas de las pruebas de diseño estrictas del iPhone (A1–B7, 7 dic 2026), las mismas que corre la TV en
/// tests/smoke/. Cada falla dice en español qué arreglar: la pieza, la pantalla y la medida.
///
/// Variantes (docs/ios-entrega.md): el simulador lo elige `-destination` (17 Pro iOS 27, SE, «Orbital QA Duo» cerrado); la letra y
/// el modo, variables del corredor: `TEST_RUNNER_DS_LETRA=L|XXXL|AX-XL` y `TEST_RUNNER_DS_MODO=light|dark` (sin ellas, letra del
/// sistema y oscuro).
enum DesignProbe {
    static var extra: [String] {
        let env = ProcessInfo.processInfo.environment
        var args = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-appearance", env["DS_MODO"] ?? "dark"]
        let sizes = ["L": "UICTContentSizeCategoryL", "XXXL": "UICTContentSizeCategoryXXXL", "AX-XL": "UICTContentSizeCategoryAccessibilityXL"]
        if let size = env["DS_LETRA"].flatMap({ sizes[$0] }) { args += ["-UIPreferredContentSizeCategoryName", size] }
        return args
    }

    static func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = extra + args
        app.launch()
        return app
    }

    static var variant: String {
        let env = ProcessInfo.processInfo.environment
        return "\(UIScreen.main.bounds.width)×\(UIScreen.main.bounds.height), letra \(env["DS_LETRA"] ?? "del sistema"), \(env["DS_MODO"] ?? "dark")"
    }

    // MARK: Píxeles

    struct Pixels {
        let w: Int, h: Int, scale: CGFloat, bpr: Int, bpp: Int, data: CFData
        init?(_ shot: XCUIScreenshot, points width: CGFloat) {
            guard let cg = shot.image.cgImage, let data = cg.dataProvider?.data else { return nil }
            w = cg.width; h = cg.height; bpr = cg.bytesPerRow; bpp = cg.bitsPerPixel / 8; self.data = data
            scale = CGFloat(w) / width
        }
        func rgb(_ x: Int, _ y: Int) -> (Double, Double, Double) {
            let b = CFDataGetBytePtr(data)!, i = min(max(y, 0), h - 1) * bpr + min(max(x, 0), w - 1) * bpp
            return (Double(b[i]), Double(b[i + 1]), Double(b[i + 2]))
        }
        /// Los píxeles (x, y) de un cuadro en puntos.
        func box(_ r: CGRect) -> (x: Range<Int>, y: Range<Int>) {
            let x0 = max(0, Int(r.minX * scale)), x1 = min(w, Int(r.maxX * scale)), y0 = max(0, Int(r.minY * scale)), y1 = min(h, Int(r.maxY * scale))
            return (x0..<max(x0, x1), y0..<max(y0, y1))
        }
    }

    static func screen(_ app: XCUIApplication) -> Pixels? { Pixels(XCUIScreen.main.screenshot(), points: app.frame.width) }

    /// Luminancia relativa (WCAG).
    static func luminance(_ c: (Double, Double, Double)) -> Double {
        func ch(_ v: Double) -> Double { let v = v / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * ch(c.0) + 0.7152 * ch(c.1) + 0.0722 * ch(c.2)
    }

    static func distance(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double { abs(a.0 - b.0) + abs(a.1 - b.1) + abs(a.2 - b.2) }

    // MARK: A1 · contraste sobre el arte

    /// Contraste del texto (de `normal`) contra el 5 % más claro (o más oscuro, si el texto es oscuro) de lo que queda debajo
    /// con el texto escondido (`hidden`, `-ds-sin-texto`), como tests/smoke/test_contrast.py. nil si no hay tinta del texto.
    static func contrast(_ r: CGRect, normal: Pixels, hidden: Pixels) -> Double? {
        let (xs, ys) = normal.box(r)
        var under: [Double] = [], ink: [Double] = []
        for y in stride(from: ys.lowerBound, to: ys.upperBound, by: 1) {
            for x in stride(from: xs.lowerBound, to: xs.upperBound, by: 1) {
                let a = normal.rgb(x, y), b = hidden.rgb(x, y)
                under.append(luminance(b))
                if distance(a, b) > 90 { ink.append(luminance(a)) }
            }
        }
        // Si más de la mitad cambió, no es el texto: el arte de abajo cambió entre las dos aperturas (el mosaico, otra portada).
        guard under.count > 20, ink.count > 6, Double(ink.count) < Double(under.count) * 0.5 else { return nil }
        under.sort(); ink.sort()
        let text = ink[ink.count / 2]
        let bright = under[Int(Double(under.count - 1) * 0.95)], dark = under[Int(Double(under.count - 1) * 0.05)]
        return text >= bright ? (text + 0.05) / (bright + 0.05) : (dark + 0.05) / (text + 0.05)
    }

    // MARK: B1 · la tinta de un glifo

    /// La caja de lo que se ve distinto de `bg` dentro de `r` (en puntos de la ventana).
    static func inkBox(_ p: Pixels, in r: CGRect, bg: (Double, Double, Double), threshold: Double = 60) -> CGRect? {
        let (xs, ys) = p.box(r)
        var minX = Int.max, maxX = Int.min, minY = Int.max, maxY = Int.min
        for y in ys { for x in xs where distance(p.rgb(x, y), bg) > threshold { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) } }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: CGFloat(minX) / p.scale, y: CGFloat(minY) / p.scale, width: CGFloat(maxX - minX + 1) / p.scale, height: CGFloat(maxY - minY + 1) / p.scale)
    }

    // MARK: B6 · encimados

    /// Port de tests/smoke/overlaps.js sobre `app.snapshot()`: dos piezas que se tocan (botones, campos, interruptores) que se
    /// enciman a medias (ni una dentro de la otra ni una de ellas tapada entera) y no son una dentro de la otra en el árbol.
    static func overlaps(_ app: XCUIApplication) throws -> [String] {
        let snap = try app.snapshot()
        let screen = app.frame
        var touchables: [(String, CGRect, [Int])] = []
        // Las barras (pestañas abajo, la de arriba) son una capa: lo que pasa por debajo al recorrer no está encimado, y los
        // botones de la barra de pestañas del sistema se tocan entre sí a propósito.
        let bars = chrome(app)
        func walk(_ s: XCUIElementSnapshot, _ path: [Int]) {
            if s.elementType == .tabBar { return }
            if [.button, .textField, .searchField, .switch, .slider, .link].contains(s.elementType) {
                let r = s.frame.intersection(screen)
                if r.width > 8, r.height > 8 { touchables.append((s.identifier.isEmpty ? s.label : s.identifier, r, path)) }
            }
            for (i, c) in s.children.enumerated() { walk(c, path + [i]) }
        }
        walk(snap, [])
        var found: [String] = []
        for (i, a) in touchables.enumerated() {
            for b in touchables[(i + 1)...] {
                if a.2.starts(with: b.2) || b.2.starts(with: a.2) { continue }   // una dentro de la otra
                let x = a.1.intersection(b.1)
                guard x.width > 2, x.height > 2, x != a.1, x != b.1 else { continue }   // tapada entera: a propósito (un menú)
                if bars.contains(where: { $0.intersects(x) }) { continue }
                found.append("«\(a.0.prefix(40))» y «\(b.0.prefix(40))» se enciman \(Int(x.width))×\(Int(x.height)) pt")
            }
        }
        return found
    }

    /// Las capas fijas de la ventana: la barra de pestañas y la franja de arriba (la isla y los botones de la barra de arriba,
    /// hasta 110 pt), donde el contenido pasa por debajo al recorrer.
    static func chrome(_ app: XCUIApplication) -> [CGRect] {
        var out = app.tabBars.allElementsBoundByIndex.map(\.frame)
        out.append(CGRect(x: 0, y: 0, width: app.frame.width, height: 110))
        return out
    }

    // MARK: B3/B7 · filas

    /// Cada fila a la vista: su título (`row-head`) y lo primero de la fila (el primer elemento dentro del `row-body` que sigue).
    static func rows(_ app: XCUIApplication) -> [(title: String, head: CGRect, first: CGRect)] {
        let screen = app.frame.insetBy(dx: 0, dy: 60)
        let heads = app.descendants(matching: .any).matching(identifier: "row-head").allElementsBoundByIndex
            .map { ($0.label, $0.frame) }.filter { screen.contains($0.1) }
        let bodies = app.scrollViews.matching(identifier: "row-body").allElementsBoundByIndex.map { $0 }
        var out: [(String, CGRect, CGRect)] = []
        for (label, head) in heads {
            guard let body = bodies.filter({ $0.frame.minY >= head.maxY - 1 }).min(by: { $0.frame.minY < $1.frame.minY }),
                  body.frame.minY - head.maxY < 60 else { continue }
            let kids: [XCUIElement] = body.children(matching: .any).allElementsBoundByIndex
            var frames: [CGRect] = kids.map { $0.frame }
            frames = frames.filter { (r: CGRect) -> Bool in r.width > 4 && r.height > 4 && r.maxX > 0 }
            let first: CGRect? = frames.min { (a: CGRect, b: CGRect) -> Bool in a.minX < b.minX }
            if let first { out.append((label, head, first)) }
        }
        return out
    }
}
