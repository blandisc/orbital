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
        XCTAssertTrue(buttons.contains("DS.IconButton.steadyGlyph"), "DSIconButton(steady:) enmarca el símbolo en un tamaño fijo")
        XCTAssertTrue(buttons.contains("buttonRepeatBehavior"), "Mantener presionado «−»/«+» repite")
    }

    /// SI-A (Fer, 14 dic 2026: «Implementa la nueva tarjeta de acuerdo a tus recomendaciones») con el estilo OL-A (Fer, 14 dic
    /// 2026: «se ve cruda»): arriba las pestañas «Audio» y «Subtítulos» con lo que tienes puesto debajo; el audio se elige ahí
    /// mismo (no en otra hoja encima); los carteles se llaman «Solo carteles» (no «Español · forzados»); y los ajustes son
    /// círculos de vidrio del reproductor al pie.
    func testSubtitleDockSaysWhatYouHearAndRead() throws {
        let files = try sources(["Design", "Screens"])
        let dock = try XCTUnwrap(files.first { $0.name == "SubtitlePanel+Dock.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(dock.contains(#"label: "Audio", detail: heard.value"#) && dock.contains(#"label: "Subtítulos", detail: read.value"#),
                      "Las pestañas «Audio» y «Subtítulos», con lo que tienes puesto debajo")
        XCTAssertEqual(dock.components(separatedBy: "DockTabs(").count - 1, 1, "Las pestañas, con la pieza del catálogo (DockTabs)")
        XCTAssertTrue(dock.contains(#"Text("Solo carteles")"#), "Los carteles con su nombre, como un renglón con palomita")
        XCTAssertTrue(dock.contains("heardList") && dock.contains("pickAudio"), "El audio se elige dentro de la tarjeta")
        XCTAssertFalse(dock.contains("PanelGroupTitle(title: \"Ajustes\")"), "Sin el grupo «Ajustes» de diez renglones: botones al pie")
        XCTAssertTrue(dock.contains("ToolButton("), "Tiempo, Tamaño, Una línea y Versión: botones del catálogo")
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
        // «Tiempo» se abre solo mientras oye o una vez al no poder decidir; nunca cada vez que abres la tarjeta, y si lo cerraste
        // se queda cerrado (punto 5).
        XCTAssertTrue(dock.contains("onChange(of: listenAgain != nil) {") && dock.contains("timeClosedByYou"), "«Tiempo» no se reabre solo")
        XCTAssertFalse(dock.contains("listenAgain != nil, initial: true"), "Un «Acomodar solo» viejo no reabre «Tiempo» al abrir la tarjeta")
        // «Tiempo» dice cuánto va recorrido, también a VoiceOver (punto 6).
        XCTAssertTrue(dock.contains(#"value: delay == 0 ? Strings.tr("A tiempo", language: language) : SubtitleSyncWords.amount(delay, language)"#),
                      "VoiceOver de «Tiempo» dice «A tiempo» o cuánto va recorrido")
        let data = try XCTUnwrap(files.first { $0.name == "PlayerScreen+DockData.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(data.contains("chooseFullLanguage") && data.contains("fullSubtitleVersions"), "Un idioma tocado pone sus subtítulos completos, no los carteles")
        // El idioma a mitad de frase, como lo escribe el idioma de la app (punto 7).
        XCTAssertTrue(data.contains("SubtitleLanguage.nameInSentence(") && !data.contains(#"hasPrefix("es")"#), "«Tu audio ya va en …» sin adivinar por el prefijo")
        check(hits(#"dockAudio\b|func audioSheet"#, in: files), "El audio ya no abre otra hoja encima de la tarjeta (SI-A)")
        let rows = try XCTUnwrap(files.first { $0.name == "SubtitlePanel+Rows.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(rows.contains("PlayerCircleGlyph(symbol: symbol)"), "Los botones del pie son el círculo de vidrio del reproductor")
        // Acostado, una sola barra de tres pestañas (sin pestañas dentro de pestañas).
        XCTAssertTrue(data.contains(#"label: "Versión", identifier: "subtitle-dock-version-tab""#) && !data.contains("DSTextTabs("),
                      "Acostado: «Audio | Subtítulos | Versión» en una barra")
    }

    /// OL-A (Fer, 14 dic 2026: «se ve cruda»): «Audio y subtítulos» es una sola superficie. Sin fichas ni cajas por dentro
    /// (la lista va sobre la tarjeta, con una raya fina entre renglones), sin contorno blanco de lo elegido, y turquesa solo
    /// la palomita y la raya de la pestaña.
    func testSubtitleDockIsOneSurface() throws {
        let files = try sources(["Design"])
        let dock = try XCTUnwrap(files.first { $0.name == "SubtitlePanel+Dock.swift" }).lines.joined(separator: "\n")
        let rows = try XCTUnwrap(files.first { $0.name == "SubtitlePanel+Rows.swift" }).lines.joined(separator: "\n")
        let tabs = rows.components(separatedBy: "struct DockTabs").last ?? ""
        XCTAssertTrue(rows.contains("struct DockTabs") && tabs.contains("struct ToolButton"), "Las pestañas y los botones del pie viven ahí")
        XCTAssertEqual(Self.oneSurfaceProblems(dock: dock, tabs: tabs), [])
    }

    /// La regla de OL-A sabe ver una caja, un contorno y un turquesa de más (autoprueba: si no los viera, la de arriba pasaría
    /// siempre).
    func testSubtitleDockOneSurfaceCheckSeesABox() {
        let clean = "VersionGroup(inset: DSListRow.textInset, boxed: false) { rows }"
        let tab = "if on { RoundedRectangle(cornerRadius: 1).fill(DS.brandMoon) }"
        XCTAssertEqual(Self.oneSurfaceProblems(dock: clean, tabs: tab), [], "lo limpio pasa")
        let broken: [(dock: String, tabs: String, why: String)] = [
            (clean + " .dsCard(translucent: true)", tab, "una tarjeta dentro de la tarjeta"),
            (clean, tab + " .dsSelectionRing(on, radius: 12)", "el anillo de lo elegido"),
            (clean, tab + " RoundedRectangle(cornerRadius: 8).strokeBorder(.white)", "un contorno"),
            (clean, tab + " Circle().stroke(DS.text, lineWidth: 1)", "un trazo"),
            (clean + " .border(.white)", tab, "un borde"),
            (clean, tab + " .background(DS.fillStrong)", "una ficha teñida"),
            ("VersionGroup(inset: DSListRow.textInset) { rows }", tab, "una lista con su caja"),
            (clean + " SummaryTile(", tab, "las fichas de antes"),
            (clean, tab + " ActionTileLabel(", "un botón en caja"),
            (clean + " .foregroundStyle(DS.brandMoon)", tab, "turquesa fuera de la palomita y la raya"),
            (clean, tab + " Text(x).foregroundStyle(DS.brandMoon)", "una pestaña pintada de turquesa"),
        ]
        for c in broken {
            XCTAssertFalse(Self.oneSurfaceProblems(dock: c.dock, tabs: c.tabs).isEmpty, "la regla ve \(c.why)")
        }
    }

    /// Lo que rompe la superficie única de «Audio y subtítulos» en el código de la tarjeta (`dock`) y de sus pestañas y
    /// botones (`tabs`).
    static func oneSurfaceProblems(dock: String, tabs: String) -> [String] {
        var found: [String] = []
        for (name, text) in [("tarjeta", dock), ("pestañas y botones", tabs)] {
            for box in ["dsCard(", "dsSelectionRing(", "fillStrong", "ActionTileLabel(", "SummaryTile(", "strokeBorder(", ".stroke(", ".border("]
            where text.contains(box) { found.append("\(name): \(box)") }
        }
        let groups = dock.components(separatedBy: "VersionGroup(").count - 1
        let open = dock.components(separatedBy: "VersionGroup(inset: DSListRow.textInset, boxed: false)").count - 1
        if groups != open { found.append("tarjeta: una lista con caja propia") }
        if dock.contains("DS.brandMoon") || tabs.replacingOccurrences(of: #"\).fill\(DS\.brandMoon\)\.matchedGeometryEffect|\).fill\(DS\.brandMoon\) \}"#, with: "", options: .regularExpression).contains("DS.brandMoon") {
            found.append("turquesa fuera de la palomita y la raya")
        }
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
