import XCTest

/// Un aviso arriba a la vez en el reproductor (Fernando, 23 nov 2026: al pellizcar, «Suelta para llenar la pantalla» chocaba
/// con otro aviso). Todos los avisos de texto de arriba pasan por `topNotice` (que elige uno) y se dibujan con `topPill` o en su
/// caso del `switch`; ninguno se pinta por su cuenta leyendo su estado. Regla en `docs/ios-interfaz.md` § «Un aviso arriba a la vez».
extension DesignRulesTests {
    func testPlayerTopNoticesShowOneAtATime() throws {
        let player = try sources(["Screens"]).filter { $0.name.hasPrefix("PlayerScreen") || $0.name == "PlayerTopNotice.swift" }
        XCTAssertFalse(player.isEmpty)
        var wrong: [String] = []
        var pills = 0
        for file in player {
            for (i, line) in file.lines.enumerated() {
                let code = line.components(separatedBy: "//").first ?? line
                if code.contains("DSToastPill(") {
                    pills += 1
                    if file.name != "PlayerTopNotice.swift" { wrong.append("\(file.name):\(i + 1) píldora fuera de `topPill`") }
                }
                // Dibujar un aviso porque su estado está puesto, sin pasar por `topNotice`, es lo que hacía chocar a dos.
                let drawsOnItsOwn = "(if let [a-zA-Z]+ = |if |else if )(notices\\.notice|notices\\.subtitleToast|framing\\.zoomToast|framing\\.framedToast|framing\\.pinching)\\b"
                if file.name != "PlayerTopNotice.swift", !code.contains("withAnimation"), code.range(of: drawsOnItsOwn, options: .regularExpression) != nil {
                    wrong.append("\(file.name):\(i + 1) aviso de arriba sin `topNotice`")
                }
            }
        }
        XCTAssertEqual(pills, 1, "Una sola píldora de arriba (`topPill`) para todos los avisos breves del reproductor")
        XCTAssertEqual(wrong, [], "Los avisos de arriba del reproductor salen de uno en uno por `topNotice`")
    }

    /// Regla (26 nov 2026): un aviso del reproductor nunca tapa un botón ni la carga. En vertical va abajo, en el espacio libre
    /// (`noticeSlot`); arriba caía sobre la ruedita de carga.
    func testPlayerNoticesNeverCoverTheLoadingButton() throws {
        let files = try sources(["Screens"])
        let slot = try XCTUnwrap(files.first { $0.name == "PlayerTopNotice.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(slot.contains("VStack { Spacer(); content }"), "en vertical, el aviso va abajo")
        XCTAssertTrue(slot.contains("noticeSlot(DSToastPill("), "las píldoras pasan por el mismo lugar")
        // Acostado con el panel abierto, el aviso va sobre el video, a la izquierda del panel (SU-A, 7 dic 2026: «Subtítulos
        // ajustados a tu copia» quedaba debajo del panel, cortado).
        XCTAssertTrue(slot.contains(".padding(.trailing, dockCover)") && slot.contains("guard landscape, dockState.subtitleDock") && slot.contains("sideDock(in: screen).panel.minX"),
                      "con el panel abierto, el aviso no queda debajo del panel")
        let controls = try XCTUnwrap(try sources(["Design"]).first { $0.name == "PlayerControls.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(controls.contains("title.recipe(.footnote, color: DS.text).fontWeight(DS.Weight.strong).lineLimit(titleLines)"),
                      "el título del aviso baja a un segundo renglón en vez de cortarse")
        // Regla (15 dic 2026): un aviso de varios renglones nunca va en cápsula (su curva recortaba las puntas del texto con letra
        // muy grande); acostado, menos renglones para no tapar media pantalla.
        let pill = try XCTUnwrap(try sources(["Design"]).first { $0.name == "PlayerIndicators.swift" }).lines.joined(separator: "\n")
        for (name, file) in [("Toast", controls), ("DSToastPill", pill)] {
            let from = try XCTUnwrap(file.range(of: "struct \(name): View")), to = try XCTUnwrap(file.range(of: "\n}\n", range: from.upperBound..<file.endIndex))
            let text = String(file[from.lowerBound..<to.lowerBound])
            XCTAssertTrue(text.contains("DS.Toast.shape(bigType: typeSize.isAccessibilitySize)"), "\(name): con letra muy grande, rectángulo redondeado")
            XCTAssertFalse(text.contains(".glassEffect(.regular, in: Capsule())") || text.contains(": .regular, in: Capsule())"), "\(name): el vidrio del aviso no va en cápsula fija")
        }
        XCTAssertTrue(controls.contains("vSize == .compact ? DS.Toast.bigTypeLinesLying : DS.Toast.bigTypeLines"), "acostado, menos renglones")
        let gestures = try XCTUnwrap(files.first { $0.name == "PlayerScreen+Gestos.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(gestures.contains("noticeSlot(\n                Toast("), "el aviso con botones pasa por el mismo lugar")
    }

    /// VX-C · PO-A (Fernando, 3 dic 2026: «que solamente dure un par de segundos y que no tape mucho tiempo»). El aviso del ×2
    /// también es de los de arriba: dice con ícono y número (sin instrucciones), se va solo en un par de segundos al fijarlo, en
    /// el Duo abierto no cae sobre el pliegue y, mientras sale, no sale otro aviso.
    func testSpeedNoticeIsShortIconOnlyAndAlone() throws {
        let design = try sources(["Design"])
        let indicators = try XCTUnwrap(design.first { $0.name == "PlayerIndicators.swift" }).lines
        let start = try XCTUnwrap(indicators.firstIndex { $0.contains("struct DSSpeedPill") })
        let end = try XCTUnwrap(indicators[(start + 1)...].firstIndex { $0.hasPrefix("struct ") || $0.hasPrefix("/// Un aviso breve") })
        let pill = indicators[start..<end].filter { !$0.contains("accessibility") && !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        let words = pill.filter { $0.range(of: #"Text\("[^"]*\p{L}"#, options: .regularExpression) != nil }
        XCTAssertEqual(words, [], "el aviso del ×2 no lleva instrucciones: ícono y número")

        let tokens = try XCTUnwrap(design.first { $0.name == "Tokens+Player.swift" }).lines.joined(separator: "\n")
        let millis = try XCTUnwrap(tokens.firstMatch(of: /fastForwardNoticeFor: Duration = \.(seconds|milliseconds)\((\d+)\)/)).output
        let shown = (Double(millis.2) ?? 99) * (millis.1 == "seconds" ? 1000 : 1)
        XCTAssertLessThanOrEqual(shown, 1000, "el aviso del ×2 fijo se va en cuanto sueltas (a lo más 1 s)")
        let unlock = try XCTUnwrap(tokens.firstMatch(of: /fastForwardUnlockAfter = ([0-9.]+)/)).1
        XCTAssertLessThanOrEqual(Double(unlock) ?? 99, 0.5, "quitar el ×2 fijo con el dedo es rápido")

        let screens = try sources(["Screens"])
        let gestures = try XCTUnwrap(screens.first { $0.name == "PlayerScreen+Rapido.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(gestures.contains("drag.fastForwardLinger || controlsVisible"), "fijo, se va solo y vuelve con los controles")
        XCTAssertTrue(gestures.contains("if wasHolding, drag.fastForwardLocked { lingerSpeedPill() }"), "al soltar fijo, se va solo")
        // PO-B (6 dic 2026): una sola regla de lugar para todas las pantallas y posturas, sin casos por aparato.
        XCTAssertTrue(gestures.contains("SpeedPillPlacement.frame("), "el ×2 se coloca con la regla común (SpeedPillPlacement)")
        XCTAssertTrue(gestures.contains("DS.Gesture.speedPillInset"), "la distancia del ×2 es un token")
        // La hilera cuenta si se midió en esta misma postura (la guarda la propia medida; antes, sin medir valía cualquiera).
        XCTAssertTrue(gestures.contains("let sameTurn = topRow.landscape == landscape"), "el ×2 ve la hilera de arriba medida en esta postura")
        // X2-D (15 dic 2026): de pie va bajo el video si ahí cabe; la decisión es `SpeedPillPlacement.under` (probada con valores).
        XCTAssertTrue(gestures.contains("under: speedPillUnder(visible: visible), gap: DS.Gesture.speedPillBelowVideo"), "X2-D: bajo el video con su aire con nombre")
        XCTAssertTrue(gestures.contains("SpeedPillPlacement.under("), "X2-D: la decisión de abajo o adentro es la función común")
        for special in ["WindowMetrics.halves", "if landscape", "guard !landscape", "isPad", "userInterfaceIdiom", "ThisDevice"] {
            let place = try XCTUnwrap(gestures.range(of: "func speedPillUnder")).lowerBound
            let end = try XCTUnwrap(gestures.range(of: "func speedPillInset")).lowerBound
            let body = gestures[place..<end]
            XCTAssertFalse(body.contains(special), "el lugar del ×2 no tiene casos por aparato ni postura: \(special)")
        }
        let top = try XCTUnwrap(screens.first { $0.name == "PlayerTopNotice.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(top.contains("drag.fastForwardHolding || drag.fastForwardLinger"), "mientras sale el ×2, ningún otro aviso")
    }

    /// X2-D (Fer, 15 dic 2026: «vamos con tus sugerencias»). Al salir o irse los controles, el ×2 cambia de lugar (bajo el video ↔
    /// adentro) sin viajar por encima de la imagen: fundido en un lugar y en el otro, también con «Reducir movimiento», y ya fijo
    /// no repite el «1×→2×». «Saltar intro» y «Siguiente episodio» solos usan la misma condición para dibujarse y para el ×2.
    func testSpeedPillSwapsPlacesWithoutTravelling() throws {
        let screens = try sources(["Screens"])
        let rapido = try XCTUnwrap(screens.first { $0.name == "PlayerScreen+Rapido.swift" }).lines.joined(separator: "\n")
        XCTAssertNil(rapido.range(of: #"\.animation\([^)]*\), value: frame\)"#, options: .regularExpression), "el ×2 no se desliza a su nuevo lugar")
        XCTAssertTrue(rapido.contains(".id(below).transition(.opacity)") && rapido.contains(".animation(DS.Gesture.speedPillSwap, value: below)"),
                      "el ×2 se desvanece en un lugar y aparece en el otro")
        let tokens = try XCTUnwrap(try sources(["Design"]).first { $0.name == "Tokens+Player.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(tokens.contains("static let speedPillSwap = Animation.easeInOut("), "el cambio de lugar es un fundido, también con «Reducir movimiento»")
        let indicators = try XCTUnwrap(try sources(["Design"]).first { $0.name == "PlayerIndicators.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(indicators.contains("guard !reduceMotion, !shown, !locked else { shown = true; return }"), "ya fijo, el ×2 aparece en «2×» sin rodar")
        XCTAssertTrue(indicators.contains(".onAppear { if bornLocked == nil { bornLocked = locked } }"), "ya fijo, el candado no cae otra vez")
        let player = try XCTUnwrap(screens.first { $0.name == "PlayerScreen.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(player.contains("            if skipIntroFloats(model) {") && player.contains("if let up = model.upNext, upNextFloats(model) {"),
                      "«Saltar intro» y «Siguiente episodio» solos se dibujan con la condición compartida, completa")
        XCTAssertTrue(player.contains("let controlsShown = controlsOn(model)") && player.contains("if dockOpen(model) {"),
                      "los controles y el panel se dibujan con la misma condición que lee el ×2")
        XCTAssertTrue(rapido.contains("floatsBelow: skipIntroFloats(model) || upNextFloats(model)"), "el ×2 les deja el lugar con la misma condición")
        // Revisión final: con el dedo puesto no cambia de lugar (cambiar rehace el aviso: «1×→2×» otra vez, el líquido lleno).
        XCTAssertTrue(rapido.contains("held: drag.fastForwardHolding ? drag.fastForwardPillBelow : nil")
                      && rapido.contains("drag.fastForwardPillBelow = holding ? below : nil"), "con el dedo puesto, el ×2 se queda donde estaba")
    }
}
