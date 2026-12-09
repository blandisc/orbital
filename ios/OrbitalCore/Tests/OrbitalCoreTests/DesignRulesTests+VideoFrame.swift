import XCTest

/// El recuadro del video sigue a la imagen de verdad y parado no hay zoom (Fernando, 21 nov 2026: *It's Always Sunny* con rayas
/// negras pintadas a los lados y «hacia arriba… hace como un zoom raro»). Regla en `docs/ios-interfaz.md` § «El video, del
/// tamaño de su imagen».
extension DesignRulesTests {
    func testTheEngineGetsTheFrameZoomAndPortraitHasNoZoom() throws {
        var wrong: [String] = []
        for file in try sources(["Screens"]) {
            for (i, line) in file.lines.enumerated() {
                // Al motor siempre `engineZoom` (el que quita las rayas pintadas), nunca el zoom del botón.
                if line.contains("engine.setZoom("), !line.contains("engine.setZoom(engineZoom)") { wrong.append("\(file.name):\(i + 1) motor sin engineZoom") }
                // Parado no se guarda ni se pone otro zoom.
                if line.contains("portraitZoom") || line.contains("fillsPortrait") { wrong.append("\(file.name):\(i + 1) zoom en vertical") }
                if line.contains("var zoom: VideoZoom"), !line.contains(": .fit }") { wrong.append("\(file.name):\(i + 1) el zoom parado no es .fit") }
                if line.contains("var portraitAspect: Double"), !line.contains("pictureAspect ??") { wrong.append("\(file.name):\(i + 1) recuadro sin pictureAspect") }
            }
        }
        XCTAssertEqual(wrong, [], "El video: al motor `engineZoom`, parado sin zoom y el recuadro con la imagen de verdad")
        // Acostado con «Completa», las rayas pintadas también quedan fuera (el Duo cerrado las enseñaba con la imagen chica).
        let all = try sources(["Screens"])
        let screen = try XCTUnwrap(all.first { $0.name == "PlayerScreen.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(screen.contains("var engineZoom: VideoZoom { pictureAspect != nil && (!landscape || (zoom == .fit"),
                      "acostado, el motor no quita las rayas pintadas con «Completa»")
        let life = try XCTUnwrap(all.first { $0.name == "PlayerScreen+CicloDeVida.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(life.contains("guard let picture = pictureAspect"), "acostado, el recuadro no toma la forma de la imagen de verdad")
        XCTAssertTrue(screen.contains("surface.ignoresSafeArea(edges: landscape && rect.size == geo.size ? .all : [])"),
                      "un recuadro más chico que la pantalla se estira bajo las orillas y el motor lo llena de más (sale cortado)")
        // El iPod: la rueda aparta un tope fijo, no la mitad de una pantalla ancha (el 4:3 quedaba con columnas en el Duo abierto).
        let ipod = try XCTUnwrap(try sources(["Design"]).first { $0.name == "IPod.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(ipod.contains("min(size.width * DS.IPod.wheelMinShare, DS.IPod.wheelMinMax)"), "la rueda del iPod se come el video")
        // Un aviso en el iPod va sobre el video, bajo la barra «Reproduciendo» (9 dic 2026: tapaba la barra del aparato).
        let notice = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "PlayerTopNotice.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(notice.contains(".padding(.top, IPodLayout.videoTop"), "un aviso tapa la barra del iPod")
        // «Audio y subtítulos» se abre solo y fijo únicamente en el iPad de pie: el Duo abierto de pie también tiene ancho regular.
        XCTAssertTrue(life.contains("var dockPinned: Bool { horizontalSize == .regular && !landscape && ipod == nil && !WindowMetrics.phoneLayout && !ThisDevice.isMac }"),
                      "en el iPhone Duo abierto, «Audio y subtítulos» se abre solo cada vez")
    }
}
