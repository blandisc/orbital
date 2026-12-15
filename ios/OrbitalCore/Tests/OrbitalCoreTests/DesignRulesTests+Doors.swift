import XCTest

/// MO1 y X1 (Fernando, 13 nov 2026). «La puerta de algo grande es grande y tiene nombre: nada importante vive solo como un
/// ícono en una barra» y «el control de una sección va en el renglón de su rótulo». Reglas en `docs/ios-interfaz.md`.
extension DesignRulesTests {
    private func file(_ name: String, in files: [Source]) throws -> String {
        try XCTUnwrap(files.first { $0.name == name }, "falta \(name)").lines.joined(separator: "\n")
    }

    /// Lo que va entre `.toolbar {` y su cierre (contando llaves): los botones de la barra de arriba de una pantalla.
    private func toolbars(_ text: String) -> [String] {
        var out: [String] = []
        var rest = Substring(text)
        while let start = rest.range(of: ".toolbar {") {
            var depth = 0
            var end = start.upperBound
            for i in rest[start.lowerBound...].indices {
                if rest[i] == "{" { depth += 1 }
                if rest[i] == "}" { depth -= 1; if depth == 0 { end = i; break } }
            }
            out.append(String(rest[start.lowerBound..<end]))
            rest = rest[end...]
        }
        return out
    }

    /// El mosaico no vive en la barra de Explorar: su puerta es la portada, con su chapa (ícono y nombre), se toca entera y se
    /// hunde al tocarla. Ninguna barra de arriba lleva un botón que cambie al mosaico.
    /// El mosaico se abre con su botón y jalar hacia abajo solo actualiza (Fer, 14 dic 2026: «lo que quiero que dejes apagado es
    /// que le das hacia abajo y que transiciona al mosaico, pero quiero que dejes el botón»).
    func testTheMosaicOpensWithItsButtonNotByPulling() throws {
        let cover = try file("ParaTiB.swift", in: try sources(["Design"]))
        XCTAssertTrue(cover.contains("static let pullOpens = false"), "jalar hacia abajo no abre el mosaico")
        XCTAssertFalse(cover.contains("doorEnabled"), "la puerta (botón) no tiene apagador: está prendida")
        let lists = try file("ListsView.swift", in: try sources(["Screens"]))
        XCTAssertTrue(lists.contains("count: model.mosaic.count,"), "la chapa y el toque, prendidos")
        XCTAssertTrue(lists.contains("beyond: !MosaicCover.pullOpens ||"), "jalar solo actualiza")
    }

    func testTheMosaicDoorIsTheCoverWithAName() throws {
        let files = try sources()
        for source in files {
            for bar in toolbars(source.lines.joined(separator: "\n")) {
                XCTAssertFalse(bar.contains("mode = .mosaic") || bar.contains("DS.Symbol.mosaic") || bar.contains("square.grid.3x3"),
                               "\(source.name): el mosaico no vive como un ícono en la barra de arriba; su puerta es la portada (MO1)")
            }
        }
        let cover = try file("ParaTiB.swift", in: files)
        XCTAssertTrue(cover.contains("MosaicDoorBadge(count: count, action: walk)"), "La portada lleva su chapa con cuántas piezas trae")
        // BM-1 (Fer, 15 dic 2026: «hay un botón y ese botón no lo veo»): la chapa es un botón propio que se ve sobre los
        // pósters (vidrio oscuro, cuadrícula rellena, sombra) y VoiceOver lo nombra; no una calcomanía escondida en el muro.
        let badge = try XCTUnwrap(cover.range(of: "struct MosaicDoorBadge").map { String(cover[$0.lowerBound...].prefix(1400)) })
        XCTAssertTrue(badge.contains("Button(action: action)") && badge.contains(".accessibilityLabel(Text(\"Abrir el mosaico\"))"),
                      "la chapa del mosaico es un botón con nombre para VoiceOver")
        XCTAssertTrue(badge.contains(".glassEffect(.regular.tint(DS.scrimStrong)") && badge.contains(".symbolVariant(.fill)") && badge.contains(".shadow("),
                      "la chapa se distingue de los pósters: vidrio oscuro, ícono relleno y sombra")
        XCTAssertFalse(badge.contains("accessibilityHidden(true)"), "la chapa no se esconde de VoiceOver")
        // PU4-A (Fernando, 10 dic 2026): la chapa es un círculo con la cuadrícula, como en Inicio; el nombre lo dice VoiceOver.
        XCTAssertTrue(cover.contains("Image(systemName: DS.Symbol.mosaic)") && cover.contains("in: Circle()")
                      && cover.contains(".accessibilityLabel(Text(\"Pasea por tus \\(count)\"))"),
                      "La puerta del mosaico es un círculo con su ícono (no una cápsula de texto) y VoiceOver dice su nombre")
        XCTAssertTrue(cover.contains("Button(action: walk)") && cover.contains("DS.ParaTiB.doorPressed") && cover.contains("DS.Motion.press"),
                      "Toda la portada se toca y se hunde al tocarla (DS.Motion.press)")
        XCTAssertTrue(cover.contains("private var isDoor: Bool { count > 0 }"), "Sin piezas, la portada no promete un muro vacío (F8)")
        let lists = try file("ListsView.swift", in: files)
        XCTAssertTrue(lists.contains("count: model.mosaic.count,"), "La chapa cuenta las piezas del mosaico de verdad")
        XCTAssertTrue(lists.contains("model.mosaic.isEmpty ? nil : DS.ParaTiB.doorPull"), "Sin piezas tampoco se abre al jalar")
    }

    /// La primera vez la portada se endereza sola una sola vez (recordado), nunca con «Reducir movimiento»; se mueve con
    /// `DS.Motion.grow` (abrir) y `DS.Motion.fold` (cerrar), y jalar solo abre con el dedo puesto, más allá de «actualizar».
    func testTheMosaicDoorMovesWithTokensAndTheRefreshStaysShort() throws {
        let files = try sources()
        let cover = try file("ParaTiB.swift", in: files)
        XCTAssertTrue(cover.contains("@AppStorage(MosaicCover.hintKey)") && cover.contains("hintSeen = true"), "El aviso sale una sola vez")
        XCTAssertTrue(cover.contains("quiet = reduceMotion") && cover.contains("guard isDoor, settled, !quiet"), "Nunca con «Reducir movimiento»")
        XCTAssertTrue(cover.contains("DS.Motion.grow(reduceMotion)") && cover.contains("DS.Motion.fold(reduceMotion)"),
                      "Abre con DS.Motion.grow y se recoge con DS.Motion.fold")
        XCTAssertNil(cover.range(of: #"DS\.Motion\.(pop|spring|toastPop|toastGrow)\b|\.bouncy\b"#, options: .regularExpression),
                     "La portada no rebota: resorte sobrio")
        let refresh = try file("RefreshOrbit.swift", in: files)
        XCTAssertTrue(refresh.contains("if interacting, let beyond { state.door = distance >= beyond }"),
                      "La puerta solo cuenta con el dedo puesto (la inercia no abre nada)")
        XCTAssertTrue(refresh.contains("guard let beyond, beyond > DS.Refresh.threshold"), "La puerta va más allá de «actualizar»")
        let tokens = try file("Tokens+Home.swift", in: try sources(["Design"]))
        let pull = try XCTUnwrap(tokens.range(of: #"doorPull: CGFloat = ([0-9.]+)"#, options: .regularExpression).map { Double(tokens[$0].split(separator: "=").last!.trimmingCharacters(in: .whitespaces)) ?? 0 })
        // 1.4 y no 1.5 (11 dic 2026): con 150 en el iPhone Duo cerrado la lista no se estiraba tanto (148 jalando rápido, 118
        // despacio) y la puerta nunca abría.
        XCTAssertGreaterThanOrEqual(pull, 80 * 1.4, "Para entrar hay que jalar bastante más que para actualizar (DS.Refresh.threshold = 80)")
    }

    /// Fer, 11 dic 2026: «cuando le bajas, te transfiere seamlessly a una pantalla completa de todos los pósters, donde el único
    /// botón es para darle para atrás». El muro abierto termina igual que el mosaico (mismos pósters, mismo lugar, mismas
    /// orillas) y el mosaico del iPhone es pantalla completa con solo ‹.
    func testTheOpenWallIsTheFullScreenMosaic() throws {
        let files = try sources()
        let cover = try file("ParaTiB.swift", in: files)
        XCTAssertTrue(cover.contains("(layer.presentation() ?? layer).frame.minY"),
                      "Se mide dónde quedó de verdad cada tira (no solo su traslado): si no, el mosaico arranca con otros pósters")
        XCTAssertTrue(cover.contains(".frame(width: columnWidth, height: loop * 2, alignment: .top)"),
                      "La tira del muro, pegada arriba: más corta, la centraban y brincaba unos puntos al cambiar")
        XCTAssertTrue(cover.contains("DS.ParaTiB.coverUnderBar + (1 - DS.ParaTiB.coverUnderBar) * Double(reach)"),
                      "Abierto, el muro ya no se oscurece bajo la barra (el mosaico no tiene barra encima)")
        let lists = try file("ListsView.swift", in: files)
        XCTAssertTrue(lists.contains("pull?.doorProgress"), "La sombra de arriba de Explorar se apaga al abrir la puerta")
        let view = try file("ParaTiView.swift", in: files)
        XCTAssertTrue(view.contains(".ignoresSafeArea(edges: immersive(m) ? .all : [])"), "En el iPhone el mosaico va de orilla a orilla")
        XCTAssertTrue(view.contains("if m.mode == .mosaic, !immersive(m) {") && view.contains("!TopRow.tabsInLogoRow, !immersive(m) { ToolbarItem"),
                      "En pantalla completa no hay «Actualizar» ni perfil: solo ‹")
        let root = try file("RootView.swift", in: files)
        XCTAssertTrue(root.contains("macHidesTabBar(hidden: env.ui.mosaicFullScreen"), "En pantalla completa no hay barra de pestañas")
        // «Que no se note nada» (Fer, 11 dic 2026): el muro abierto pinta cada póster con la pieza del mosaico y con su alto entero,
        // lo de abajo y las barras se apagan con la puerta (no de golpe al cambiar).
        XCTAssertTrue(cover.contains("MosaicFace(url:") && cover.contains("MosaicFace.height(width: columnWidth)"),
                      "En la puerta, cada póster del muro es la pieza del mosaico, con su mismo alto (si no, las filas se corren al cambiar)")
        let mosaic = try file("Mosaic.swift", in: files)
        XCTAssertTrue(mosaic.contains("let pitch = MosaicFace.height(width: CGFloat(f.width)) + DS.Space.s2"),
                      "El mosaico acomoda lo que tomó del muro con el paso exacto de sus filas, no con el medido en pantalla")
        XCTAssertTrue(cover.contains("guard isDoor else { return nil }"),
                      "En toda ventana (también el Duo abierto y el iPad) el muro tiene las columnas del mosaico: si no, abre con otros pósters")
        XCTAssertTrue(view.contains("m.mode == .mosaic && !TopRow.tabsInLogoRow }"),
                      "El mosaico es pantalla completa con solo ‹ en todo lo que lleva las pestañas abajo, no solo en el iPhone angosto")
        XCTAssertTrue(lists.contains(".modifier(DoorFade())"), "«Decide por mí» y lo de abajo se apagan con la puerta")
        XCTAssertTrue(lists.contains("DoorBars.set(1 - now)") && view.contains("DoorBars.restore"),
                      "Las barras se desvanecen con la puerta y vuelven al regresar")
    }

    /// Abrir o cerrar el Duo con el mosaico en pantalla lo reacomoda completo (Fer, 11 dic 2026): cada pieza vuelve a empezar
    /// arriba en su columna nueva; antes guardaba la altura de la vieja y salían columnas escalonadas y con huecos.
    func testTheMosaicRefillsWhenTheWindowChanges() throws {
        let runtime = try file("MosaicRuntime.swift", in: try sources())
        XCTAssertTrue(runtime.contains("var t = tile; t.top = 0; columns[i % count].tiles.append(t)"),
                      "Al cambiar el número de columnas, cada pieza vuelve a empezar arriba (sin huecos)")
    }

    /// F1: del mosaico siempre se sale con un botón a la vista, en iPhone, iPad y Mac (no solo deslizando de lado).
    func testTheMosaicAlwaysHasAVisibleWayOut() throws {
        let view = try file("ParaTiView.swift", in: try sources())
        XCTAssertTrue(view.contains("accessibilityIdentifier(\"paraTi-back\")"), "El mosaico tiene su flecha para regresar")
        XCTAssertEqual(view.components(separatedBy: "{ mosaicBack(m) }").count - 1, 2,
                       "La salida va a la izquierda en el iPhone y a la derecha en el iPad y la Mac (allá lo de la izquierda se va a «⋯»)")
        XCTAssertTrue(view.contains("DS.Symbol.close"), "En el iPad y la Mac la salida es ✕ (DS.Symbol.close)")
    }

    /// X1: el selector de tipo de Explorar va en el renglón de su rótulo (el accesorio de `DSChapterHead`), que baja entero a su
    /// propio renglón si no cabe; nunca suelto debajo del rótulo.
    func testTheSectionControlSitsInItsHeadRow() throws {
        let files = try sources()
        let lists = try file("ListsView.swift", in: files)
        let lines = lists.components(separatedBy: "\n")
        let filter = try XCTUnwrap(lines.firstIndex { $0.contains("DSKindFilter(") })
        XCTAssertTrue(lines[max(0, filter - 2)..<filter].contains { $0.contains("DSChapterHead(") && $0.hasSuffix("{") },
                      "El selector de «Lo que se ve hoy» es el accesorio de su DSChapterHead (en su renglón, a la derecha)")
        let head = try file("Collections.swift", in: files)
        XCTAssertTrue(head.contains("ViewThatFits(in: .horizontal)"),
                      "DSChapterHead pone el control en lugar de la línea y, si no cabe, lo baja entero (ViewThatFits)")
    }
}
