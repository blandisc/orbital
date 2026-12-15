import XCTest

/// El pellizco del video acostado se queda en el modo que eliges, sin rebotar (Fernando, 1 dic 2026, en su Duo: «dice suelta para
/// llenar pantalla y como que ya está la imagen llenando la pantalla y se vuelve a hacer chica y se vuelve a hacer grande»).
/// Se mide la imagen en capturas seguidas al soltar: su ancho nunca baja al llenar ni sube al volver a «Completa».
/// Con `ORBITAL_PINCH_SHOTS=<carpeta>` también deja las capturas ahí para revisarlas a ojo.
final class PlayerPinchUITests: XCTestCase {
    private func launch(_ orientation: UIDeviceOrientation) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-appearance", "dark", "-demo-no-idle", "-demo-title", "series:tt0386676", "-demo-open", "play",
                               "-player-ipod", ""]   // sin el modo iPod que haya quedado de otra prueba
        XCUIDevice.shared.orientation = orientation
        app.launch()
        // Que arranque el video (se va la carga) y se escondan los controles.
        waitUntil(30) { !app.descendants(matching: .any)["player-loading"].exists && !app.buttons["Cargando"].exists }
        app.buttons["player-close"].waitForDisappearance(timeout: 10)
        return app
    }

    /// El ancho de lo que no es negro de verdad en un renglón (la imagen; el fondo del video de muestra es casi negro), en pixeles.
    private func pictureWidth(_ shot: XCUIScreenshot) -> Int {
        guard let image = shot.image.cgImage else { return 0 }
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return 0 }
        // Un renglón a un cuarto de alto: ahí no hay controles ni el reloj del video de muestra.
        let row = h / 4
        var first = -1, last = -1
        for x in 0..<w {
            let i = (row * w + x) * 4
            if Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2]) > 24 { if first < 0 { first = x }; last = x }
        }
        return first < 0 ? 0 : last - first
    }

    private func burst(_ name: String) -> [Int] {
        var widths: [Int] = []
        let folder = ProcessInfo.processInfo.environment["ORBITAL_PINCH_SHOTS"]
        for i in 0..<14 {
            let shot = XCUIScreen.main.screenshot()
            widths.append(pictureWidth(shot))
            if let folder { try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name)-\(i).png")) }
            usleep(60_000)   // espera-fija: ritmo de la ráfaga de capturas (mide cómo se mueve la imagen en el tiempo)
        }
        return widths
    }

    private func pinchStaysPut(_ orientation: UIDeviceOrientation) throws {
        let app = launch(orientation)
        // El Duo cerrado del simulador no gira con `XCUIDevice` (parado no hay zoom): ahí se prueba a mano.
        let window = app.windows.firstMatch.frame
        try XCTSkipIf(window.width < window.height, "el simulador no se acostó")
        let rawFit = burst("\(orientation.rawValue)-completa")
        app.pinch(withScale: 2.5, velocity: 1.5)
        let rawOpened = burst("\(orientation.rawValue)-llenar")
        // Que se asiente el «llenar»: el mismo ancho en dos capturas seguidas.
        var lastWidth = -1
        waitUntil(3) { let w = pictureWidth(XCUIScreen.main.screenshot()); defer { lastWidth = w }; return w == lastWidth }
        app.pinch(withScale: 0.4, velocity: -0.6)
        let rawClosed = burst("\(orientation.rawValue)-volver")
        print("pellizco \(orientation.rawValue): completa \(rawFit) · llenar \(rawOpened) · volver \(rawClosed)")
        // El video de muestra tiene cuadros oscuros sueltos: se mira la mediana de cada tres (un rebote dura varios cuadros).
        func steady(_ w: [Int]) -> [Int] { w.indices.map { i in i == 0 || i == w.count - 1 ? w[i] : [w[i - 1], w[i], w[i + 1]].sorted()[1] } }
        // Sin la primera ni la última (la mediana no las cubre).
        let fit = Array(steady(rawFit).dropFirst().dropLast()), opened = Array(steady(rawOpened).dropFirst().dropLast()),
            closed = Array(steady(rawClosed).dropFirst().dropLast())
        let tolerance = 6
        for (a, b) in zip(opened, opened.dropFirst()) { XCTAssertGreaterThanOrEqual(b + tolerance, a, "al llenar, la imagen no se vuelve a hacer chica: \(opened)") }
        for (a, b) in zip(closed, closed.dropFirst()) { XCTAssertLessThanOrEqual(b, a + tolerance, "al volver a completa, no vuelve a crecer: \(closed)") }
        XCTAssertGreaterThan(opened.last ?? 0, fit.last ?? 0, "abrir los dedos llena la pantalla")
        XCTAssertLessThan(abs((closed.last ?? 0) - (fit.last ?? 0)), tolerance * 2, "cerrarlos regresa a completa")
    }

    func testPinchSettlesLandscapeLeft() throws { try pinchStaysPut(.landscapeLeft) }
    func testPinchSettlesLandscapeRight() throws { try pinchStaysPut(.landscapeRight) }
}
