import XCTest

/// El aire de una tarjeta, una hoja o un panel, medido en sus píxeles: desde cada orilla hasta lo primero que se ve (texto,
/// íconos, filas). Regla (Fernando, 30 nov 2026: «en la tarjeta de versión hay un espacio vacío abajo»): el aire de abajo no
/// pasa del de los lados más un respiro. Sirve para cualquier pieza con identificador: se fotografía sola y se mide.
enum EvenAir {
    struct Air { let top, bottom, left, right: CGFloat }

    /// Mide el aire en puntos. El fondo es el color a media altura, a unos puntos de la orilla izquierda.
    static func measure(_ element: XCUIElement) -> Air? {
        let shot = element.screenshot()
        guard let cg = shot.image.cgImage else { return nil }
        let w = cg.width, h = cg.height
        guard let data = cg.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return nil }
        let bpr = cg.bytesPerRow, bpp = cg.bitsPerPixel / 8
        func px(_ x: Int, _ y: Int) -> (Int, Int, Int) {
            let i = y * bpr + x * bpp
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
        }
        // Con el Duo acostado la foto llega de lado (sus pixeles, girados 90°): las orillas de arriba y abajo son las de los lados
        // de la foto. Si arriba y abajo quedan al revés no importa: se revisan los dos.
        let turned = (w > h) != (element.frame.width > element.frame.height)
        let scale = CGFloat(w) / (turned ? element.frame.height : element.frame.width)
        let edge = Int(4 * scale)
        let bg = turned ? px(w / 2, edge) : px(edge, h / 2)
        func ink(_ x: Int, _ y: Int) -> Bool {
            let p = px(x, y)
            return abs(p.0 - bg.0) + abs(p.1 - bg.1) + abs(p.2 - bg.2) > 40
        }
        // Sin las esquinas redondas (lo de afuera de la curva se ve como «tinta»): ni la orilla ni el cuadro de cada esquina.
        let corner = Int(32 * scale)
        func inCorner(_ x: Int, _ y: Int) -> Bool { (x < corner || x > w - corner) && (y < corner || y > h - corner) }
        var minX = w, maxX = 0, minY = h, maxY = 0
        for y in stride(from: edge, to: h - edge, by: 2) {
            for x in stride(from: edge, to: w - edge, by: 2) where !inCorner(x, y) && ink(x, y) {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX > minX, maxY > minY else { return nil }
        let air = Air(top: CGFloat(minY) / scale, bottom: CGFloat(h - maxY) / scale,
                      left: CGFloat(minX) / scale, right: CGFloat(w - maxX) / scale)
        return turned ? Air(top: air.left, bottom: air.right, left: air.top, right: air.bottom) : air
    }

    /// Falla si abajo sobra aire: más que el de los lados más `slack` (un renglón de toque centrado deja unos puntos).
    static func assertEven(_ element: XCUIElement, slack: CGFloat = 12, file: StaticString = #filePath, line: UInt = #line) {
        guard let air = measure(element) else { return XCTFail("no se pudo medir el aire", file: file, line: line) }
        let side = min(air.left, air.right)
        XCTAssertLessThanOrEqual(air.bottom, side + slack, "hueco abajo: \(Int(air.bottom)) pt contra \(Int(side)) a los lados", file: file, line: line)
        XCTAssertLessThanOrEqual(air.top, side + slack, "hueco arriba: \(Int(air.top)) pt contra \(Int(side)) a los lados", file: file, line: line)
    }
}
