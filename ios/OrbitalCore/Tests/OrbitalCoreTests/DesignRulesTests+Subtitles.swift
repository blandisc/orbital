import XCTest

/// Opciones que se eligen: renglones con palomita (S1, Fernando, 11 nov 2026: «Me gusta tu propuesta S1»). Regla en
/// `docs/ios-interfaz.md` § «Opciones que se eligen».
extension DesignRulesTests {
    /// «Audio y subtítulos» elige con renglones: nada de cápsulas, acordeones ni `Capsule()`.
    func testSubtitlePanelChoosesWithRows() throws {
        // También «Cómo lo ves» del control (SB2-B, 30 nov 2026): los subtítulos de la TV se eligen con los mismos renglones.
        let panel = try sources(["Design", "Screens"]).filter {
            $0.name.hasPrefix("SubtitlePanel") || $0.name == "PlayerScreen+DockData.swift" || $0.name.hasPrefix("RemoteWatch")
        }
        XCTAssertGreaterThanOrEqual(panel.count, 5, "se leyeron las piezas del panel y de «Cómo lo ves»")
        check(hits(#"FlowChips\(|PanelChip\(|DisclosureGroup|Capsule\(|\.capsule\b"#, in: panel),
              "«Audio y subtítulos» elige con renglones con palomita (DSListRow), no con cápsulas ni acordeones")
        // La bandera de un renglón: una sola forma, en la columna del ícono.
        check(hits(#"Text\(verbatim: LanguageFlags\.flagged|LanguageFlags\.flagOnly"#, in: panel),
              "La bandera de un renglón va con Text.flagMark/Text.flag, no pegada al nombre como texto")
    }

    /// Los botones en pareja («−» «+», ‹ ›) miden lo mismo: marco fijo del símbolo. Un «+» solo (agregar) no va en pareja.
    func testPairedIconButtonsAreSteady() throws {
        let files = try sources()
        check(hits(#"DSIconButton\(symbol: "(minus|chevron\.left|chevron\.right)""#, in: files, skip: { $0.name == "ComponentPreviews.swift" }, unless: "steady: true"),
              "Un «−» o ‹ › de DSIconButton va con `steady: true` (los dos del mismo tamaño)")
        let rows = try XCTUnwrap(files.first { $0.name == "SubtitlePanel+Rows.swift" }).lines.joined(separator: "\n")
        XCTAssertEqual(rows.components(separatedBy: "steady: true").count - 1, 2, "SubtitleSteps arma sus dos botones con marco fijo")
        let buttons = try XCTUnwrap(files.first { $0.name == "Buttons.swift" }).lines.joined(separator: "\n")
        let code = buttons.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        let icon = code.components(separatedBy: "struct DSIconButton").last?.components(separatedBy: "\nstruct ").first ?? ""
        XCTAssertTrue(icon.contains("DS.IconButton.steadyGlyph"), "DSIconButton(steady:) enmarca el símbolo en un tamaño fijo")   // el de «···»: testRoundButtonsInARowMatch
        XCTAssertTrue(buttons.contains("buttonRepeatBehavior"), "Mantener presionado «−»/«+» repite")
    }

    /// SI-A (Fer, 14 dic 2026: «Implementa la nueva tarjeta de acuerdo a tus recomendaciones») con el estilo OL-A (Fer, 14 dic
    /// 2026: «se ve cruda»): arriba las pestañas «Audio» y «Subtítulos» con lo que tienes puesto debajo; el audio se elige ahí
    /// mismo (no en otra hoja encima); los carteles se llaman «Solo carteles» (no «Español · forzados»); y los ajustes de cómo
    /// se ven van tras «Aa», en la misma tarjeta (PF-B).
    func testSubtitleDockSaysWhatYouHearAndRead() throws {
        let files = try sources(["Design", "Screens"])
        let dock = try XCTUnwrap(files.first { $0.name == "SubtitlePanel+Dock.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(dock.contains(#"label: "Audio", detail: heard.value"#) && dock.contains(#"label: "Subtítulos", detail: read.value"#),
                      "Las pestañas «Audio» y «Subtítulos», con lo que tienes puesto debajo")
        XCTAssertEqual(dock.components(separatedBy: "DockTabs(").count - 1, 1, "Las pestañas, con la pieza del catálogo (DockTabs)")
        XCTAssertTrue(dock.contains(#"Text("Solo carteles")"#), "Los carteles con su nombre, como un renglón con palomita")
        XCTAssertTrue(dock.contains("heardList") && dock.contains("pickAudio"), "El audio se elige dentro de la tarjeta")
        XCTAssertFalse(dock.contains("PanelGroupTitle(title: \"Ajustes\")"), "Sin el grupo «Ajustes» de diez renglones")
        // PF-B (Fer, 14 dic 2026): sin circulitos al pie. «Aa» junto al «?» abre «Cómo se ven» (Tamaño, Tiempo y Una línea en
        // renglones) en el lugar de la lista, con «‹» para volver; la tarjeta queda para elegir idioma.
        XCTAssertFalse(dock.contains("ToolButton(") || dock.contains("PlayerCircleGlyph("), "Sin circulitos al pie")
        XCTAssertTrue(dock.contains(#".accessibilityIdentifier("subtitle-dock-looks")"#) && dock.contains(#""subtitle-dock-looks-back""#),
                      "«Aa» abre «Cómo se ven» y «‹» vuelve a la lista")
        XCTAssertTrue(dock.contains("if looks { looksList } else {"), "«Cómo se ven» va en el lugar de la lista, en la misma tarjeta")
        let looks = dock.components(separatedBy: "private var looksList: some View {").last?.components(separatedBy: "// MARK:").first ?? ""
        XCTAssertTrue(looks.contains("sizeRow") && looks.contains("syncRow(delay)") && looks.contains(#""subtitle-dock-sync""#),
                      "«Cómo se ven»: Tamaño, Tiempo y Una línea")
        XCTAssertTrue(dock.contains(".dsChromeType()"), "La fila de arriba crece hasta el tope de las barras: cabe con letra grande")
        // «Aa» solo con subtítulos elegidos (con «Apagados» no hay qué ajustar), sin parpadear mientras carga la versión y con
        // su lugar guardado (la fila de arriba no cambia de alto); «Cómo se ven» se cierra solo si quitas los subtítulos, y con
        // VoiceOver el foco no queda huérfano y frotar con dos dedos vuelve a la lista (revisión final de subtítulos, 3 y 5).
        let aa = dock.components(separatedBy: "private var looksButton: some View {").last?.components(separatedBy: "private func setLooks").first ?? ""
        XCTAssertTrue(aa.contains(".opacity(languageChosen ? 1 : 0)") && aa.contains(".accessibilityHidden(!languageChosen)") && !aa.contains("if "),
                      "«Aa» se esconde sin subtítulos pero guarda su lugar")
        XCTAssertFalse(aa.contains("version"), "«Aa» no depende de la versión que carga (parpadeaba)")
        XCTAssertTrue(dock.contains(".onChange(of: languageChosen) { _, chosen in if !chosen { looks = false } }"), "Sin subtítulos, «Cómo se ven» se cierra")
        XCTAssertTrue(dock.contains(".accessibilityFocused($looksFocus, equals: .open)") && dock.contains(".accessibilityFocused($looksFocus, equals: .back)"),
                      "VoiceOver: el foco pasa de «Aa» a «‹» y de vuelta")
        XCTAssertTrue(dock.contains(".accessibilityAction(.escape) { if looks { setLooks(false) } else { done() } }"),
                      "Frotar con dos dedos en «Cómo se ven» vuelve a la lista (no cierra el reproductor)")
        // SI-D1 + SI-D3 (Fer, 14 dic 2026): si no cabe (el Duo cerrado), sin título y con las tarjetas más bajitas.
        // La cuenta es la pura de `PlayerLayout` (probada en PlayerLayoutTests), con la letra de quien la ve y congelada al abrir;
        // el reproductor le pasa la pantalla (revisión de f4d32c4c7, puntos 2, 3 y 8).
        XCTAssertTrue(dock.contains("PlayerLayout.app.compactSubtitleDock(") && dock.contains("if !compact, tabs == nil, let why = read.detail"), "Compacta solo cuando no cabe")
        XCTAssertTrue(dock.contains("@ScaledMetric(relativeTo: .body) private var fullHeight = DS.PlayerPanel.dockCompactBelow"),
                      "El alto de la tarjeta completa crece con la letra")
        XCTAssertTrue(dock.contains("openedCompact"), "El modo no cambia con la tarjeta abierta")
        XCTAssertFalse(dock.contains("!typeSize.isAccessibilitySize }"), "Con letra de accesibilidad también va compacta si no cabe")
        let panel = try XCTUnwrap(files.first { $0.name == "PlayerScreen+Panel.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(panel.contains(".environment(\\.subtitleDockSpace, geo.size)"), "El reproductor le dice a la tarjeta su pantalla")
        // «Cómo se ven» se abre solo mientras oye o una vez al no poder decidir; nunca cada vez que abres la tarjeta, y si lo
        // cerraste se queda cerrado (punto 5).
        XCTAssertTrue(dock.contains("onChange(of: listenAgain != nil) {") && dock.contains("looksClosedByYou"), "«Cómo se ven» no se reabre solo")
        XCTAssertFalse(dock.contains("listenAgain != nil, initial: true"), "Un «Acomodar solo» viejo no lo reabre al abrir la tarjeta")
        // «Sincronía» dice cuánto va recorrido, también a VoiceOver (punto 6).
        XCTAssertTrue(dock.contains(#"spoken: value == 0 ? Strings.tr("A tiempo", language: language) : amount"#),
                      "VoiceOver de «Sincronía» dice «A tiempo» o cuánto va recorrido")
        let data = try XCTUnwrap(files.first { $0.name == "PlayerScreen+DockData.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(data.contains("chooseFullLanguage") && data.contains("fullSubtitleVersions"), "Un idioma tocado pone sus subtítulos completos, no los carteles")
        // El idioma a mitad de frase, como lo escribe el idioma de la app (punto 7).
        XCTAssertTrue(data.contains("SubtitleLanguage.nameInSentence(") && !data.contains(#"hasPrefix("es")"#), "«Tu audio ya va en …» sin adivinar por el prefijo")
        check(hits(#"dockAudio\b|func audioSheet"#, in: files), "El audio ya no abre otra hoja encima de la tarjeta (SI-A)")
        // Acostado, una sola barra de tres pestañas (sin pestañas dentro de pestañas).
        XCTAssertTrue(data.contains(#"label: "Versión", identifier: "subtitle-dock-version-tab""#) && !data.contains("DSTextTabs("),
                      "Acostado: «Audio | Subtítulos | Versión» en una barra")
        // Revisión de 2ab239464: acostado, «Versión» una sola vez (pestaña, sin el círculo) y solo si hay otra a la cual cambiar
        // (punto 2); la página «Versión» acostada con la misma fila de arriba, «?» incluido, y lo puesto para VoiceOver (punto 3);
        // la pestaña «Audio» nunca vacía (punto 5).
        XCTAssertTrue(dock.contains("if !videoVersion.isEmpty, tabs == nil {"), "Acostado, sin el renglón «Versión» repetido")
        XCTAssertTrue(data.contains("if dockHasVersions(model) || dockState.dockPage == .version { tabs.append(") && data.contains("openVersion: dockHasVersions(model) ?"),
                      "La pestaña «Versión» con la misma condición que abrirla, y siempre con su página abierta")
        // Revisión de 70e2a953b, punto 2: «No está en latino al instante · Versión» abre la página con una sola fuente; cuenta
        // también la de tu idioma para pedir (o rechazada), y si no queda nada que enseñar se vuelve a «Audio y subtítulos».
        XCTAssertTrue(data.contains("model.sourceChoices.count > 1 || model.yoursToRequest != nil || model.yoursRefused != nil"),
                      "«Versión» tiene qué enseñar también con la de tu idioma por pedir")
        XCTAssertTrue(panel.contains(".task(id: empty) { if empty {") && panel.contains("dockState.dockPage = .media"),
                      "La página «Versión» vacía se cierra sola")
        XCTAssertTrue(panel.contains("DockTopBar(tabs: AnyView(dockTabs(model)), help: AnyView(LessonHelpButton(") && dock.contains("DockTopBar(tabs:"),
                      "La página «Versión» acostada usa la fila de arriba de la tarjeta, con «?»")
        XCTAssertFalse(panel.contains("dockTabs()"), "Las pestañas siempre con lo puesto (VoiceOver)")
        // Sin pie no hay nada fijo bajo la lista que la deje sin sitio, ni lista que baje sola (rondas 943617024 a 105580d57).
        XCTAssertFalse(dock.contains("footerScrolls") || dock.contains("scrollTo("), "Sin pie fijo ni deslizable")
        // Revisión de 70e2a953b, punto 3: cuentan solo las pistas de este archivo, no las de otra versión.
        XCTAssertTrue(dock.contains(#"if mine.isEmpty {"#) && dock.contains(#""subtitle-dock-audio-video""#) && !dock.contains("if audio.isEmpty"),
                      "«Audio» sin pistas propias dice «Del video ✓», aunque haya idiomas en otra versión")
    }

    /// OL-A (Fer, 14 dic 2026: «se ve cruda»): «Audio y subtítulos» es una sola superficie. Sin fichas ni cajas por dentro
    /// (la lista va sobre la tarjeta, con una raya fina entre renglones), sin contorno ni anillo de lo elegido, un solo vidrio
    /// (el de la tarjeta), y turquesa solo la palomita y la raya de la pestaña. Se lee todo `SubtitlePanel+Rows.swift`
    /// (renglones, pasos, pestañas, y la fila de arriba), no solo las pestañas (revisión de 2ab239464).
    func testSubtitleDockIsOneSurface() throws {
        let files = try sources(["Design"])
        let dock = try XCTUnwrap(files.first { $0.name == "SubtitlePanel+Dock.swift" }).lines.joined(separator: "\n")
        let rows = try XCTUnwrap(files.first { $0.name == "SubtitlePanel+Rows.swift" }).lines.joined(separator: "\n")
        for piece in ["struct DSListRow", "struct SubtitleSteps", "struct DockTabs", "struct DockTopBar"] {
            XCTAssertTrue(rows.contains(piece), "\(piece) vive en SubtitlePanel+Rows.swift (la regla lo lee)")
        }
        XCTAssertEqual(Self.oneSurfaceProblems(dock: dock, rows: rows), [])
    }

    /// La regla de OL-A sabe ver una caja, un contorno, un vidrio y un turquesa de más (autoprueba: si no los viera, la de
    /// arriba pasaría siempre).
    func testSubtitleDockOneSurfaceCheckSeesABox() {
        let clean = "VersionGroup(inset: DSListRow.textInset, boxed: false) { rows }\n.playerSheetGlass(in: RoundedRectangle(cornerRadius: 24))"
        let rows = "case .check: Image(systemName: DS.Symbol.done).font(f).foregroundStyle(DS.brandMoon)\n"
            + "if on { RoundedRectangle(cornerRadius: 1).fill(DS.brandMoon).matchedGeometryEffect(id: x, in: s) }"
        XCTAssertEqual(Self.oneSurfaceProblems(dock: clean, rows: rows), [], "lo limpio pasa")
        let broken: [(dock: String, rows: String, why: String)] = [
            (clean + " .dsCard(translucent: true)", rows, "una tarjeta dentro de la tarjeta"),
            (clean, rows + " .dsSelectionRing(on, radius: 12)", "el anillo de lo elegido"),
            (clean, rows + " RoundedRectangle(cornerRadius: 8).strokeBorder(.white)", "un contorno"),
            (clean, rows + " Circle().stroke(DS.text, lineWidth: 1)", "un trazo"),
            (clean + " .border(.white)", rows, "un borde"),
            (clean, rows + " .background(DS.fillStrong)", "una ficha teñida"),
            (clean, rows + " .background(Color.white.opacity(0.1))", "un renglón con fondo de otro color"),
            (clean + " .background(.thinMaterial)", rows, "un fondo de material"),
            (clean, rows + " .overlay(RoundedRectangle(cornerRadius: 8).fill(.white))", "una caja encima"),
            (clean + " .glassEffect(.regular, in: Capsule())", rows, "un segundo vidrio en la tarjeta"),
            (clean + " .playerSheetGlass(in: Capsule())", rows, "un segundo vidrio teñido en la tarjeta"),
            (clean, rows + " .glassEffect(.regular.interactive(), in: Circle())", "un vidrio en un renglón"),
            ("VersionGroup(inset: DSListRow.textInset) { rows }", rows, "una lista con su caja"),
            (clean + " SummaryTile(", rows, "las fichas de antes"),
            (clean, rows + " ActionTileLabel(", "un botón en caja"),
            (clean + " .foregroundStyle(DS.brandMoon)", rows, "turquesa fuera de la palomita y la raya"),
            (clean, rows + " Text(x).foregroundStyle(DS.brandMoon)", "una pestaña pintada de turquesa"),
            // Revisión de 70e2a953b, punto 4: cualquier fondo o capa, con paréntesis o con llaves.
            (clean, rows + " Button(\"Listo\") {}.background { RoundedRectangle(cornerRadius: 8).fill(.white) }", "un fondo con llaves"),
            (clean + " .overlay { Capsule().fill(.white) }", rows, "una capa con llaves"),
            (clean, rows + " .overlay(Color.white.opacity(0.1))", "una capa de color"),
            (clean + " .overlay(alignment: .top) { Rectangle() }", rows, "una capa alineada"),
            (clean, rows + " .background (DS.fill)", "un fondo con espacio antes del paréntesis"),
        ]
        for c in broken {
            XCTAssertFalse(Self.oneSurfaceProblems(dock: c.dock, rows: c.rows).isEmpty, "la regla ve \(c.why)")
        }
    }

    /// Lo que rompe la superficie única de «Audio y subtítulos» en el código de la tarjeta (`dock`) y de sus piezas
    /// (`rows`: renglones, pasos, pestañas, y la fila de arriba).
    static func oneSurfaceProblems(dock: String, rows: String) -> [String] {
        var found: [String] = []
        let boxes = ["dsCard(", "dsSelectionRing(", "fillStrong", "ActionTileLabel(", "SummaryTile(", "strokeBorder(", ".stroke(", ".border("]
        for (name, text) in [("tarjeta", dock), ("piezas", rows)] {
            for box in boxes where text.contains(box) { found.append("\(name): \(box)") }
            // Cualquier fondo o capa, con paréntesis o con llaves (`.background { … }`, `.overlay(alignment:) { … }`): la tarjeta
            // no tiene ninguno hoy (revisión de 70e2a953b, punto 4).
            if text.range(ofRegex: #"\.(background|overlay)\s*[({]"#) != nil { found.append("\(name): un fondo o una capa") }
        }
        // Un solo vidrio, el de la tarjeta, teñido del color de lo que ves (CL-C, `playerSheetGlass`).
        if dock.components(separatedBy: ".playerSheetGlass(").count - 1 != 1 || dock.contains(".glassEffect(") {
            found.append("tarjeta: un solo vidrio, el de la tarjeta")
        }
        if rows.contains(".glassEffect(") { found.append("piezas: sin vidrio propio (los círculos son PlayerCircleGlyph)") }
        let groups = dock.components(separatedBy: "VersionGroup(").count - 1
        let open = dock.components(separatedBy: "VersionGroup(inset: DSListRow.textInset, boxed: false)").count - 1
        if groups != open { found.append("tarjeta: una lista con caja propia") }
        // Turquesa solo en la palomita (`DS.Symbol.done`) y en la raya de la pestaña.
        let allowed = #"Image\(systemName: DS\.Symbol\.done\)[^\n]*\.foregroundStyle\(DS\.brandMoon\)|\)\.fill\(DS\.brandMoon\)\.matchedGeometryEffect"#
        let rest = rows.replacingOccurrences(of: allowed, with: "", options: .regularExpression)
        if dock.contains("DS.brandMoon") || rest.contains("DS.brandMoon") { found.append("turquesa fuera de la palomita y la raya") }
        return found
    }

    /// Ningún aviso vibra en el panel: el reproductor no vibra mientras ves.
    func testSubtitlePanelNeverVibrates() throws {
        let panel = try sources(["Design"]).filter { $0.name.hasPrefix("SubtitlePanel+") }
        XCTAssertEqual(panel.count, 2)
        check(hits(#"dsFeedback|sensoryFeedback"#, in: panel), "El panel de subtítulos no vibra")
    }

    /// Donde quedan cápsulas, las de una fila miden lo mismo: `FlowChips` da a cada una el alto de su línea, `PanelChip` lo
    /// llena, y el selector de temporada usa un solo tamaño y forma para la elegida y las demás.
    func testChipsInALineMeasureTheSame() throws {
        let files = try sources(["Design"])
        let controls = try XCTUnwrap(files.first { $0.name == "PlayerControls.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(controls.contains("anchor: .leading, proposal: ProposedViewSize(width: width, height: height)"),
                      "FlowChips coloca cada cápsula con el alto de su línea")
        let chip = controls.components(separatedBy: "struct PanelChip").last ?? ""
        XCTAssertTrue(chip.contains(".frame(maxHeight: .infinity)"), "PanelChip llena el alto que le da su línea")
        let surfaces = try XCTUnwrap(files.first { $0.name == "Surfaces.swift" }).lines.joined(separator: "\n")
        let picker = surfaces.components(separatedBy: "struct DSSeasonPicker").last?.components(separatedBy: "\nstruct ").first ?? ""
        XCTAssertEqual(picker.components(separatedBy: ".dsControlSize(").count - 1, 1, "Temporadas: un solo tamaño para todas")
        XCTAssertEqual(picker.components(separatedBy: ".buttonBorderShape(").count - 1, 1, "Temporadas: una sola forma para todas")
    }
}

extension DesignRulesTests {
    /// Poner subtítulos (los de internet también) no recarga el video: el motor los dibuja encima y sigue donde iba. Solo
    /// volver de segundo plano con el motor suelto puede rearmar la sesión (Fer, 5 dic 2026).
    func testAddingSubtitlesNeverReloadsTheEngine() throws {
        let file = try XCTUnwrap(try sources(["Platform"]).first { $0.name == "AetherEnginePlayer.swift" })
        let text = file.lines.joined(separator: "\n")
        let start = try XCTUnwrap(text.range(of: "func addSubtitle(url:"))
        let body = String(text[start.lowerBound...].prefix(400))
        XCTAssertFalse(body.contains("reloadAtCurrentPosition") || body.contains("scheduleNative"), "addSubtitle no rearma la sesión")
        XCTAssertFalse(text.contains("scheduleNativeSubtitleReload"), "ningún temporizador recarga el video por los subtítulos")
    }
}
