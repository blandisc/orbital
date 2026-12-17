import XCTest

/// El control de la TV (Fernando, 26 nov 2026): el teclado no se va solo al moverte por los resultados, un juego que se abre
/// se puede cerrar desde el control, y «Buscar» no sale dos veces seguidas (la TV abrió un juego con dos).
extension DesignRulesTests {
    func testTVTitleScrollsWithinItsOwnSpace() throws {
        let files = try sources(["Design"])
        func source(_ name: String) throws -> String {
            try XCTUnwrap(files.first { $0.name == name }).lines.joined(separator: "\n")
        }
        let labels = try source("Labels.swift")
        let marquee = try XCTUnwrap(labels.components(separatedBy: "struct MarqueeText:").last)
        XCTAssertTrue(marquee.contains(".overlay(alignment: .leading)"))
        XCTAssertTrue(marquee.contains(".clipped()"))
        XCTAssertTrue(marquee.contains("if reduceMotion"))
        XCTAssertTrue(marquee.contains("accessibilityLabel(Text(verbatim: title))"))
        let projection = try source("Projection.swift")
        XCTAssertTrue(projection.contains(".frame(width: artWidth, height: DS.Size.accessoryArt)"))
        XCTAssertTrue(projection.contains("MarqueeText(title:"))
        let panel = try source("RemotePanel.swift")
        XCTAssertTrue(panel.contains("if WindowMetrics.duoBook"))
        XCTAssertTrue(panel.contains("MarqueeText(title: currentTitle"))
    }


    func testRemoteKeepsTheKeyboardAndCanCloseAGame() throws {
        let files = try sources(["Design", "Screens"])
        func text(_ name: String) throws -> String { try XCTUnwrap(files.first { $0.name == name }).lines.joined(separator: "\n") }
        let field = try text("Remote.swift")
        XCTAssertFalse(field.contains("focused = wants"), "que la TV deje el campo no esconde el teclado")
        // La hoja y sus modos (CT-C, 14 dic 2026: RemoteSheet+Modes.swift).
        let sheet = try text("RemoteSheet.swift") + "\n" + text("RemoteSheet+Modes.swift")
        XCTAssertTrue(sheet.contains("model.mode.shown(editing: editing)"), "con el teclado arriba, el control no cambia de forma")
        XCTAssertTrue(sheet.contains("remote-close-game") && sheet.contains("model.game(\"close\")"), "el control cierra un juego")
        XCTAssertTrue(sheet.contains("RemoteRules.sendsSearch(last: submittedAt"), "un «Buscar» repetido al instante no sale")
        // Fer (11 dic 2026): el teclado se baja con un botón, y el control no se queda en «escribir» si la TV deja la búsqueda.
        XCTAssertTrue(field.contains("if !now { focused = false }"), "el teclado del control no baja cuando la TV deja la búsqueda")
        // Fer (14 dic 2026: «cuando le piques el iconito del teclado, oculte el teclado o lo muestre»): el ícono del campo es un
        // solo botón que alterna, cambia de ícono con el estado y VoiceOver dice cuál hará; no hay un segundo botón para bajarlo.
        XCTAssertTrue(field.contains("Button { focused.toggle() }") && field.contains("remote-keyboard-toggle"), "el ícono del teclado del control ya no lo muestra y lo oculta")
        XCTAssertTrue(field.contains("focused ? DS.Symbol.keyboardHide : DS.Symbol.keyboardShow"), "el ícono del teclado no dice si está arriba o abajo")
        XCTAssertTrue(field.contains("focused ? Text(\"Ocultar teclado\") : Text(\"Mostrar teclado\")"), "VoiceOver no dice «Mostrar teclado» u «Ocultar teclado»")
        // Fer (14 dic 2026: «quítalo del control, ya está en Inicio»): la hoja del control no repite «Seguir viendo».
        XCTAssertFalse(sheet.contains("RemotePanelIdle("), "«Seguir viendo» volvió a la hoja del control; ya está en Inicio")
        XCTAssertFalse(field.contains("remote-keyboard-down") || field.contains("Image(systemName: \"keyboard"), "dos maneras de bajar el teclado, o un ícono de teclado suelto")
        XCTAssertTrue(sheet.contains("if editing, model.context != .typing { editing = false }"), "el control se atora en «escribir» con la TV en otra pantalla")
    }

    /// Las teclas de saltar dicen lo que la TV dice que hacen en esa pantalla (su leyenda `page`, o `pageleft`/`pageright`:
    /// en Inicio cambian de fila, en Juegos de consola…), y sin leyenda «5 atrás» y «5 adelante» (CF-A, Fer, 14 dic 2026: «Vamos con tus
    /// sugerencias»; con su sentido desde el 15 dic). VoiceOver lee esa misma leyenda con el sentido. Antes «−5 en la fila», y antes de la ronda 2 siempre
    /// «5 títulos» aunque en Inicio cambiaran de fila. Qué nombre toca en cada caso lo prueba `TVNowRefusalLineTests`.
    func testTheRowJumpKeysSayWhatTheTVSays() throws {
        let modes = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "RemoteSheet+Modes.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(modes.contains("jumpKey(model, DS.Symbol.rowBack, .pageleft)") && modes.contains("jumpKey(model, DS.Symbol.rowForward, .pageright)"),
                      "las teclas de saltar no pasan por `jumpKey`")
        XCTAssertTrue(modes.contains("let named = RefusalWords.legendName(action, in: model.legend)"), "las teclas de saltar no leen la leyenda de la TV")
        // Sin leyenda, cada una con su sentido: las dos decían «5 títulos» y no se sabía cuál era atrás (capturas del 15 dic 2026).
        XCTAssertTrue(modes.contains("Self.jumpTitle(named, action, ownName: model.legend[action.rawValue] != nil)"),
                      "las teclas de saltar no pasan por `jumpTitle`")
        XCTAssertTrue(modes.contains("return left ? Text(\"5 atrás\") : Text(\"5 adelante\")"), "sin leyenda propia, «5 atrás» y «5 adelante»")
        XCTAssertTrue(modes.contains("Text(tv: left ? \"‹ \" + named : named + \" ›\")"), "una leyenda común sin sentido en las dos teclas")
        XCTAssertTrue(modes.contains(".accessibilityLabel(Self.jumpLabel(named, action))"), "VoiceOver lee un texto fijo y no la leyenda")
        XCTAssertTrue(modes.contains("Text(\"5 títulos a la izquierda\")") && modes.contains("Text(\"5 títulos a la derecha\")"), "VoiceOver dice hacia dónde")
        XCTAssertFalse(modes.contains("nil, Text(\"5 títulos\"), .page"), "una tecla de saltar volvió a ignorar la leyenda de la TV")
        XCTAssertFalse(modes.contains("en la fila\")"), "volvió «−5 / +5 en la fila», que no se entendía")
        // El aviso de una tecla que no entró la nombra igual que el control (la leyenda, o en el reproductor «Episodio anterior»).
        XCTAssertTrue(modes.contains("key: model.refusedKey, legend: model.legend,"), "el aviso nombra la tecla distinto que el control")
        XCTAssertTrue(modes.contains("episodes: model.context == .player && model.now?.kind == \"series\""),
                      "«Episodio anterior» solo viendo una serie: con una película la tecla dice «5 títulos»")
    }

    /// Quitar la pausa dice «Seguir viendo» en todas partes (ronda 2, 14 dic 2026; SB-1 prohíbe «Continuar» a secas): la tecla
    /// del control, su botón grande, la tarjeta de la TV, el reproductor del iPhone y la Actividad en vivo (isla y pantalla
    /// bloqueada, en Widgets).
    func testResumeAlwaysSaysKeepWatching() throws {
        let files = try sources(["Design", "Screens", "../Widgets"])
        XCTAssertTrue(files.contains { $0.path.hasSuffix("TVActivityWidget.swift") }, "la prueba ya no lee los widgets")
        let code = files.map { $0.lines.joined(separator: "\n") }.joined(separator: "\n")
        for old in ["? \"Continuar\" : \"Pausa\"", "Text(\"Continuar\") : Text(\"Pausa\")", ": Text(\"Continuar\"))", "\"play.fill\": \"Continuar\""] {
            XCTAssertFalse(code.contains(old), "quitar la pausa volvió a decir «Continuar»: \(old)")
        }
        XCTAssertTrue(code.contains("now.paused ? \"Seguir viendo\" : \"Pausa\""), "el botón grande del control")
        XCTAssertTrue(code.contains("playing ? Text(\"Pausa\") : Text(\"Seguir viendo\")"), "el reproductor del iPhone")
        XCTAssertTrue(code.contains("state.paused ? Text(\"Seguir viendo\") : Text(\"Pausa\")"), "la Actividad en vivo")
    }

    /// Arrastrar la línea de tiempo del control no hace brincar la tarjeta (26 nov 2026): el minuto de arriba ya ocupa su
    /// lugar, la barra gana sobre la hoja y, al soltar, el punto espera a la TV en vez de regresar.
    func testScrubbingTheRemoteDoesNotMoveTheCard() throws {
        let remote = try XCTUnwrap(try sources(["Design"]).first { $0.name == "Remote.swift" }).lines.joined(separator: "\n")
        let scrubber = try XCTUnwrap(remote.range(of: "struct RemoteScrubber").map { String(remote[$0.lowerBound...].prefix(3000)) })
        XCTAssertLessThanOrEqual(scrubber.components(separatedBy: "if let target {").count - 1, 1, "el minuto no aparece de la nada: ocupa su lugar siempre")
        XCTAssertTrue(scrubber.contains(".opacity(target == nil ? 0 : 1)"))
        XCTAssertTrue(scrubber.contains(".highPriorityGesture(DragGesture"), "la barra gana sobre la hoja")
        XCTAssertTrue(scrubber.contains("landing"), "al soltar, el punto espera a la TV")
    }

    /// TC-B e IS-B (26 nov 2026): la tarjeta corta y la isla usan las teclas del control completo (anchas, mate, pegadas),
    /// no círculos ni cápsulas de vidrio.
    func testShortCardAndIslandUseTheRemoteKeys() throws {
        let card = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "TVCards.swift" }).lines.joined(separator: "\n")
        let now = try XCTUnwrap(card.range(of: "struct NowPlayingCard").map { String(card[$0.lowerBound...].prefix(9000)) })
        XCTAssertTrue(now.contains("RemoteKey(symbol: symbol"), "la tarjeta corta usa `RemoteKey`")
        XCTAssertFalse(now.contains("DSIconButton(symbol: symbol"), "sin círculos de vidrio en la tarjeta")
        XCTAssertTrue(now.contains("DSMoreMenu(key:"), "«Más» es otra tecla")
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../App/Widgets/TVActivityWidget.swift").standardized
        let widget = try SourceCache.text(url)
        XCTAssertFalse(widget.contains("if wide { Capsule()"), "la isla usa la forma de las teclas, no cápsulas")
    }
}

extension DesignRulesTests {
    /// El control entero cabe en su hoja con el Duo cerrado (466×678): las teclas acuestan su nombre a 44 pt, la fila de cinco
    /// queda en íconos, el pad y la voz se aprietan, el campo de escribir sale solo cuando la TV tiene dónde escribir, y abrir
    /// o cerrar el Duo pasa de una forma a la otra con una animación (Fer, 11 dic 2026: «que todo quepa… que los botones de
    /// arriba y abajo se compriman un poquito y se abra con una animación elegante»).
    func testRemoteFitsTheClosedDuoAndAnimatesBetweenShapes() throws {
        let screens = try sources(["Screens"]), design = try sources(["Design"])
        let sheet = try ["RemoteSheet.swift", "RemoteSheet+Modes.swift"].map { name in
            try XCTUnwrap(screens.first { $0.name == name }).lines.joined(separator: "\n")
        }.joined(separator: "\n")
        let tokens = try XCTUnwrap(design.first { $0.name == "Tokens+Tints.swift" }).lines.joined(separator: "\n")
        let key = try XCTUnwrap(design.first { $0.name == "Remote.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(tokens.contains("static var tight: Bool { maxHeightFitted < roomyHeight }"), "se aprieta cuando la hoja no da el alto (el Duo cerrado), por el espacio y no por el aparato")
        XCTAssertTrue(tokens.contains("tight ? DS.Size.touchTarget"), "apretadas, las teclas y la voz no bajan de 44 pt")
        XCTAssertTrue(key.contains("crowded && (DS.Remote.tight || typeSize >= .xxxLarge) ? .icon : (DS.Remote.tight ? .inline : .stacked)"), "las teclas acuestan su nombre; las de cinco, solo ícono")
        XCTAssertTrue(sheet.contains("if !DS.Remote.tight || model.textField == true { typing("), "el campo de escribir no ocupa lugar si la TV no lo pide")
        XCTAssertTrue(sheet.contains(".animation(DS.Motion.smooth(reduceMotion), value: DS.Remote.tight)"), "abrir o cerrar el Duo se anima")
        XCTAssertGreaterThanOrEqual(sheet.components(separatedBy: "crowded: true").count - 1, 10, "las filas de cinco teclas (navegar y reproducir) van en íconos")
    }
}
