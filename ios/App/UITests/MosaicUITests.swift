import XCTest

/// El mosaico de «Para ti» con gestos de verdad (como un dedo en el iPhone), en el modo demo: arrastrar lo baja (también
/// con una pieza elegida y con un deslizamiento corto, por la inercia) y quieto se mueve solo. Mide dónde quedó una pieza
/// concreta, no el modelo.
final class MosaicUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// Con `idle: false` el mosaico no se mueve solo: lo que se mida es solo del dedo.
    private func launch(idle: Bool = false) {
        app.launchArguments = ["-demo", "-demo-mute", "-demo-tab", "1", "-demo-mode", "mosaic", "-demo-appearance", "dark"] + (idle ? [] : ["-demo-no-idle"])
        app.launch()
        XCTAssertTrue(mosaic.waitForExistence(timeout: 20), "el mosaico aparece")
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 20), "con piezas")
        if !idle { waitForStill() }   // con el vaivén nunca se queda quieto
    }

    /// Espera a que el mosaico se quede quieto: la misma pieza en el mismo lugar en dos vistazos seguidos.
    private func waitForStill(_ timeout: TimeInterval = 5) {
        var last = CGRect.null
        waitUntil(timeout) {
            let now = tiles.firstMatch.frame
            defer { last = now }
            return now == last
        }
    }

    /// El pie de la pieza elegida ya salió y el mosaico dejó de moverse.
    private func waitForChosen() {
        _ = app.descendants(matching: .any).matching(identifier: "mosaic-caption-open").firstMatch.waitForExistence(timeout: 3)
        waitForStill()
    }

    private var mosaic: XCUIElement { app.otherElements["mosaic"] }
    private var tiles: XCUIElementQuery { app.buttons.matching(identifier: "mosaic-tile") }

    /// Una pieza a media pantalla de la columna del centro, y dónde está.
    private func probe() -> (label: String, x: CGFloat, y: CGFloat) {
        let area = mosaic.frame
        let middle = tiles.allElementsBoundByIndex
            .filter { $0.frame.midY > area.minY + area.height * 0.3 && $0.frame.midY < area.maxY - area.height * 0.2 }
            .min { abs($0.frame.midX - area.midX) < abs($1.frame.midX - area.midX) }
        let tile = middle ?? tiles.firstMatch
        return (tile.label, tile.frame.midX, tile.frame.midY)
    }

    /// Cuánto subió esa pieza (la de la misma columna con ese nombre); si ya no está, subió más que la pantalla.
    private func rise(of p: (label: String, x: CGFloat, y: CGFloat)) -> CGFloat {
        let same = tiles.allElementsBoundByIndex.filter { $0.label == p.label && abs($0.frame.midX - p.x) < 20 }
        guard let now = same.min(by: { abs($0.frame.midY - p.y) < abs($1.frame.midY - p.y) }) else { return .infinity }
        return p.y - now.frame.midY
    }

    private func drag(fromY: CGFloat, toY: CGFloat, hold: TimeInterval = 0.05, velocity: XCUIGestureVelocity = .default) {
        let start = mosaic.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: fromY))
        let end = mosaic.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: toY))
        start.press(forDuration: hold, thenDragTo: end, withVelocity: velocity, thenHoldForDuration: 0)
    }

    /// La demo invoca la acción de la portada justo cuando empieza a enderezarse.
    /// Al volver, la pista no debe volver a abrir el mosaico por su cuenta.
    func testWalkDuringWelcome() throws {
        app.launchArguments = ["-demo", "-demo-mute", "-demo-tab", "1", "-demo-mode", "lists",
                               "-demo-door-hint", "-demo-walk-during-hint", "-demo-no-idle"]
        app.launch()
        let probe = app.otherElements["paraTi-cover-wall"]
        if probe.waitForExistence(timeout: 3) {
            try XCTSkipIf(probe.value as? String == "reduced", "Reducir movimiento omite la bienvenida")
        }
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 30))
        app.buttons["paraTi-back"].tap()
        let cover = app.buttons["paraTi-walk-mosaic"]
        XCTAssertTrue(cover.waitForExistence(timeout: 10))
        XCTAssertFalse(mosaic.waitForExistence(timeout: 3), "una sola apertura por toque")
        XCTAssertTrue(cover.isHittable)
    }

    /// «Pasear por el mosaico» desde Listas, volver a Listas y entrar otra vez: el mosaico vuelve a tener piezas (el error
    /// del 31 oct 2026: la segunda vez ya no cargaba).
    func testWalkTheMosaicTwice() {
        app.launchArguments = ["-demo", "-demo-mute", "-demo-tab", "1", "-demo-mode", "lists", "-demo-appearance", "dark", "-demo-no-idle"]
        app.launch()
        let walk = app.buttons["paraTi-walk-mosaic"]
        for round in 1...2 {
            XCTAssertTrue(walk.waitForExistence(timeout: 20), "el botón de pasear (vuelta \(round))")
            let motion = app.otherElements["paraTi-cover-wall"].value as? String
            print("Movimiento de la portada: \(motion ?? "desconocido")")
            walk.tap()
            XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 20), "el mosaico tiene piezas (vuelta \(round))")
            let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "mosaico-\(round)"; shot.lifetime = .keepAlways; add(shot)
            app.buttons["paraTi-back"].tap()
        }
    }

    /// Fernando, 31 oct 2026: «entras y sales y se queda negro». Con la animación de reposo (como en su iPhone): entrar,
    /// esperar a que se ponga en reposo, salir (a las listas, a otra pestaña, a una ficha) y volver.
    func testMosaicComesBackAfterLeaving() {
        app.launchArguments = ["-demo", "-demo-mute", "-demo-tab", "1", "-demo-mode", "lists", "-demo-appearance", "dark"]
        app.launch()
        let walk = app.buttons["paraTi-walk-mosaic"]
        func snap(_ name: String) { let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
        XCTAssertTrue(walk.waitForExistence(timeout: 20)); walk.tap()
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 20)); sleep(9); snap("1-reposo")   // espera-fija: el reposo empieza tras unos segundos quieto, eso es lo que se prueba
        app.buttons["paraTi-back"].tap()
        XCTAssertTrue(walk.waitForExistence(timeout: 10)); walk.tap()
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 10)); snap("2-vuelta-listas")
        app.tabBars.buttons.element(boundBy: 0).tap()
        waitUntil(5) { app.tabBars.buttons.element(boundBy: 0).isSelected }
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 10)); snap("3-vuelta-pestana")
        if let tile = tiles.allElementsBoundByIndex.first(where: \.isHittable) {
            tile.tap(); waitForChosen(); tile.tap()
            let back = app.navigationBars.buttons.element(boundBy: 0)
            _ = back.waitForExistence(timeout: 5)
            back.tap()
            XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 10)); snap("4-vuelta-ficha") }
    }

    /// El muro de pósters detrás de «Para ti» está ahí en cuanto vuelves del mosaico o de otra pestaña, y es el mismo de antes
    /// (Fernando, 31 oct 2026: «cuando entras se sigue; si sales, desaparece»). Con el vaivén encendido, como en su iPhone.
    /// Se mide en la captura: la franja del muro varía mucho de brillo con pósters y casi nada si está negra.
    func testCoverWallAfterWalking() {
        app.launchArguments = ["-demo", "-demo-mute", "-demo-trakt", "-demo-tmdb", "-demo-tab", "1", "-demo-mode", "lists", "-demo-appearance", "dark"]
        app.launch()
        let walk = app.buttons["paraTi-walk-mosaic"], probe = app.otherElements["paraTi-cover-wall"]
        func snap(_ name: String) -> XCUIScreenshot {
            let shot = app.screenshot(); let a = XCTAttachment(screenshot: shot); a.name = name; a.lifetime = .keepAlways; add(a); return shot
        }
        /// El muro: hoy la puerta del mosaico es la portada misma (el muro entero se toca), así que se mide dentro de ella.
        func wall(_ shot: XCUIScreenshot) -> Double {
            texture(shot, top: walk.frame.minY + 8, bottom: walk.frame.maxY - 8)
        }
        XCTAssertTrue(walk.waitForExistence(timeout: 30))
        // Con los pósters ya bajados (la primera vez llegan de la red).
        var before = 0.0
        waitUntil(20) { before = wall(app.screenshot()); return before > 0.12 }
        // Que lleguen todos los pósters: si llegan más distintos, el muro se arma otra vez con todos (es a propósito, ver
        // `CoverWall`). En el Duo tardan más y la prueba tomaba el muro de antes de que llegaran.
        var wallBefore = probe.label
        for _ in 0..<10 { sleep(2); if probe.label == wallBefore { break }; wallBefore = probe.label }   // espera-fija: el muro se da por armado cuando no cambia en 2 s
        _ = snap("a-listas")
        XCTAssertGreaterThan(before, 0.12, "el muro se ve antes de entrar al mosaico")

        walk.tap(); XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 20)); app.waitForSettled(timeout: 5)
        app.buttons["paraTi-back"].tap()
        XCTAssertTrue(walk.waitForExistence(timeout: 5))
        let back = wall(snap("b-de-vuelta"))
        XCTAssertGreaterThan(back, before * 0.6, "al volver del mosaico el muro ya está (antes: \(before), al volver: \(back))")
        XCTAssertEqual(probe.label, wallBefore, "y es el mismo muro, sin revolver")

        app.tabBars.buttons.element(boundBy: 0).tap()
        waitUntil(5) { app.tabBars.buttons.element(boundBy: 0).isSelected }
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(walk.waitForExistence(timeout: 5))
        let tab = wall(snap("c-vuelta-pestana"))
        XCTAssertGreaterThan(tab, before * 0.6, "al volver de otra pestaña también (antes: \(before), al volver: \(tab))")
        XCTAssertEqual(probe.label, wallBefore, "el mismo muro tras cambiar de pestaña")
        print("muro (variación de brillo): antes \(before), de vuelta del mosaico \(back), de vuelta de otra pestaña \(tab)")
        _ = snap("d-despues")
    }

    /// Qué tan variado es el brillo de una franja de la captura (de `top` a `bottom`, en puntos): un muro de pósters da
    /// ~0.2, el fondo negro con estrellas casi 0.
    private func texture(_ shot: XCUIScreenshot, top: CGFloat, bottom: CGFloat) -> Double {
        guard let image = shot.image.cgImage else { return 0 }
        let (w, h) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return 0 }
        let scale = CGFloat(h) / app.frame.height
        let (low, high) = (max(0, Int(top * scale)), min(h, Int(bottom * scale)))
        guard low < high else { return 0 }   // la franja quedó fuera de la pantalla: sin textura (antes el Range tiraba la prueba)
        let rows = low..<high
        var values: [Double] = []
        for y in stride(from: rows.lowerBound, to: rows.upperBound, by: 6) {
            for x in stride(from: 0, to: w, by: 6) {
                let i = (y * w + x) * 4
                values.append((0.299 * Double(pixels[i]) + 0.587 * Double(pixels[i + 1]) + 0.114 * Double(pixels[i + 2])) / 255)
            }
        }
        guard !values.isEmpty else { return 0 }
        let mean = values.reduce(0, +) / Double(values.count)
        return (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)).squareRoot()
    }

    func testDraggingUpScrollsTheMosaicDown() {
        launch()
        let p = probe()
        drag(fromY: 0.8, toY: 0.3)
        waitUntil(3) { rise(of: p) > 150 }
        XCTAssertGreaterThan(rise(of: p), 150, "al arrastrar hacia arriba el mosaico baja")
        let q = probe()
        drag(fromY: 0.8, toY: 0.3)
        waitUntil(3) { rise(of: q) > 150 }
        XCTAssertGreaterThan(rise(of: q), 150, "y sigue bajando (no se atora tras el primer arrastre)")
    }

    func testAfterChoosingATileTheMosaicStillScrolls() {
        launch()
        // Una pieza a media pantalla: las de arriba quedan bajo la barra (tocarlas no elige nada) y en un SE la tercera puede
        // quedar fuera de la pantalla.
        let screen = app.windows.firstMatch.frame
        guard let tile = tiles.allElementsBoundByIndex.first(where: { $0.isHittable && $0.frame.midY > screen.height * 0.3 && $0.frame.midY < screen.height * 0.55 }) else {
            return XCTFail("ninguna pieza a la vista")
        }
        tile.tap()   // la elige (un segundo toque la abriría)
        waitForChosen()
        let p = probe()
        // Desde arriba del pie de la elegida (va de ~0.7 a ~0.85 del mosaico, con «Más» y ▶): un arrastre que empieza en el
        // pie es del pie.
        drag(fromY: 0.62, toY: 0.12)
        waitUntil(3) { rise(of: p) > 150 }
        XCTAssertGreaterThan(rise(of: p), 150, "con una pieza elegida, arrastrar también baja el mosaico (no se queda pegado)")
        XCTAssertTrue(mosaic.exists, "y no abrió la ficha")
    }

    func testDraggingThatStartsOnTheChosenTileScrolls() {
        launch()
        // Una pieza a media pantalla (las piezas van por columnas: un índice fijo puede quedar fuera de la vista).
        let screen = app.windows.firstMatch.frame
        guard let tile = tiles.allElementsBoundByIndex.first(where: { $0.frame.midY > screen.height * 0.35 && $0.frame.midY < screen.height * 0.6 }) else {
            return XCTFail("no hay una pieza a media pantalla")
        }
        tile.tap()
        waitForChosen()
        let p = probe()
        let from = tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -300)))
        waitUntil(3) { rise(of: p) > 150 }
        XCTAssertGreaterThan(rise(of: p), 150, "arrastrar desde la pieza elegida baja el mosaico")
        XCTAssertTrue(mosaic.exists, "y no la abre")
    }

    func testAQuickFlickKeepsGoing() {
        launch()
        let p = probe()
        let finger = mosaic.frame.height * 0.15
        drag(fromY: 0.7, toY: 0.55, hold: 0.01, velocity: .fast)
        waitUntil(3) { rise(of: p) > finger * 1.4 }
        XCTAssertGreaterThan(rise(of: p), finger * 1.4, "un deslizamiento corto y rápido sigue con inercia, más allá de lo que movió el dedo")
    }

    func testIdleTheMosaicMovesByItself() {
        launch(idle: true)
        let p = probe()
        waitUntil(10) { abs(rise(of: p)) > 20 }
        // Una columna sube y la de junto baja («Marea lenta», 1 nov 2026): cuenta que se mueva, no hacia dónde.
        XCTAssertGreaterThan(abs(rise(of: p)), 20, "quieto unos segundos, el mosaico se mueve solo")
    }

    func testTheTVConfirmationOpensControlAtOneHeight() {
        launch()
        guard let tile = tiles.allElementsBoundByIndex.dropFirst().first(where: \.isHittable) else { return XCTFail("ninguna pieza a la vista") }
        tile.tap()
        let caption = app.descendants(matching: .any)["mosaic-caption-open"].firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5))
        app.buttons["Más"].firstMatch.tap()
        let send = app.buttons["Ver en la TV"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        send.tap()
        let control = app.buttons["Control"].firstMatch
        XCTAssertTrue(control.waitForHittable(timeout: 8))
        control.tap()
        let sheet = app.descendants(matching: .any)["remote-sheet"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 12))
        let openingY = sheet.frame.minY
        app.waitForSettled(timeout: 5)
        XCTAssertEqual(sheet.frame.minY, openingY, accuracy: 2)
    }

    /// Elegida una pieza, su pie dice cómo abrir la ficha («Más › Ver la ficha», y tocar su nombre); «Ver en la TV» avisa al
    /// tocar y confirma, y el aviso sale encima del pie (antes lo tapaba).
    func testTheChosenTileOpensItsPageAndSendsToTheTV() {
        launch()
        guard let tile = tiles.allElementsBoundByIndex.dropFirst().first(where: \.isHittable) else { return XCTFail("ninguna pieza a la vista") }
        tile.tap()
        let caption = app.descendants(matching: .any).matching(identifier: "mosaic-caption-open").firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "el pie de la elegida")
        app.buttons["Más"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Ver la ficha"].waitForExistence(timeout: 5), "«Más» trae la ficha")
        XCTAssertTrue(app.buttons["Ver en la TV"].exists)
        app.buttons["Ver en la TV"].tap()
        let sent = app.staticTexts["En la TV"]
        XCTAssertTrue(sent.waitForExistence(timeout: 8), "confirma que llegó a la TV")
        shot("mosaico-aviso")
        XCTAssertLessThan(sent.frame.maxY, caption.frame.minY, "el aviso va encima del pie, no sobre sus botones")
        app.buttons["Más"].firstMatch.tap()
        app.buttons["Ver la ficha"].tap()
        XCTAssertTrue(mosaic.waitForNonExistence(timeout: 5), "abrió la ficha")
        shot("mosaico-ficha")
    }

    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["ORBITAL_SHOTS"] else { return }
        try? app.windows.firstMatch.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
}
