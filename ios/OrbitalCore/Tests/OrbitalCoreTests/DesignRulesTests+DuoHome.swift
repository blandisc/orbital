import XCTest

/// El Inicio del Duo cerrado (Fernando, 27 nov 2026). Que se toque de verdad lo prueba `DuoHomeBarUITests`; esto cuida que el
/// código siga diciendo lo mismo.
extension DesignRulesTests {
    private func text(_ name: String, in files: [Source]) throws -> String {
        try XCTUnwrap(files.first { $0.name == name }, name).lines.joined(separator: "\n")
    }

    /// LD2-B: en el Duo el encabezado de Inicio va en el renglón de la hora, con el logo completo («orbital»). El control y tu
    /// foto (los ajustes) van a la derecha, como en toda app y en toda postura (Fernando, 1 dic 2026: «mantener el patrón que la
    /// gente sabe de que perfil, ajustes está a la derecha»), con prioridad alta para que iOS no los esconda en «…».
    func testDuoHomeSharesTheClockRow() throws {
        let files = try sources(["Screens"])
        let bar = try text("HomeView+BarHeader.swift", in: files)
        XCTAssertTrue(bar.contains("static var headerInBar: Bool { WindowMetrics.shortPhone || WindowMetrics.duoInner }"),
                      "solo en el Duo: cerrado y, desde el 30 nov 2026, también abierto (el 17 Pro no cambia)")
        // El logo (completo, o solo el planeta con algo en la TV): `testDuoHeaderKeepsItsMarkAndTheHeroHasNoEyebrow`.
        let right = try XCTUnwrap(bar.range(of: "ToolbarItem(placement: .orbitalHeaderActions)"), "tu foto y el control, a la derecha")
        XCTAssertTrue(bar[right.upperBound...].contains(".keepsVisible()") && bar.contains("visibilityPriority(.high)"), "tu foto y el control, siempre a la vista")
        XCTAssertFalse(bar.contains("ToolbarItem(placement: .topBarLeading) {\n            HStack"), "nunca a la izquierda")
        XCTAssertTrue(bar.contains("static var kindOnHero: Bool { headerInBar || WindowMetrics.phoneLayout }")
                      && bar.contains("if Self.kindOnHero {\n            DSKindFilter(kind: kindBinding, menu: true"),
                      "HB1-B: el filtro de Inicio va en la portada en todo acomodo de teléfono, también un iPad angosto (27 nov y 1 dic 2026)")
        let header = try text("HomeHeader.swift", in: files)
        XCTAssertTrue(header.contains("if !HomeView.kindOnHero {"), "y en el iPhone ya no se repite arriba")
    }

    func testDuoPinsTheSamePairOnEveryTab() throws {
        let files = try sources(["Platform", "Screens"])
        let system = try text("SystemPlacement.swift", in: files)
        let rule = try XCTUnwrap(system.components(separatedBy: "static var orbitalHeaderActions:").dropFirst().first)
            .components(separatedBy: "static var confirm:")[0]
        XCTAssertTrue(system.contains("pinsDuoHeaderActions: Bool { WindowMetrics.duoInner || WindowMetrics.titleBesideClock }"))
        XCTAssertTrue(rule.contains("SystemPlacement.pinsDuoHeaderActions"))
        XCTAssertTrue(rule.contains("return .topBarPinnedTrailing"))
        XCTAssertTrue(rule.contains("return .topBarTrailing"))
        XCTAssertTrue(system.contains("let inset = WindowMetrics.duoInner ? DS.Space.s2 + DS.Space.s1 : 0"))
        XCTAssertTrue(system.contains("padding(.trailing, -inset)"), "recupera el margen libre junto al reloj")
        for name in ["HomeView+BarHeader.swift", "Shared.swift"] {
            XCTAssertTrue(try text(name, in: files).contains(".duoHeaderEdge()"), name)
        }
        for file in files {
            for line in file.lines where line.contains("ToolbarItem(") && line.contains("HeaderTrailing()") {
                XCTAssertTrue(line.contains(".orbitalHeaderActions"), file.name)
            }
        }
    }

    /// 13 dic 2026 (Fer, Duo cerrado con algo en la TV: «se oculta el nombre de la aplicación… que solamente aparezca el logo o
    /// algo, pero que no desaparezca completamente»; y «podríamos quitar el letrerito… del carrusel principal»).
    func testDuoHeaderKeepsItsMarkAndTheHeroHasNoEyebrow() throws {
        let bar = try text("HomeView+BarHeader.swift", in: try sources(["Screens"]))
        XCTAssertTrue(bar.contains("AppMark(small: true, markOnly: WindowMetrics.titleBesideClock)"), "solo la pantalla exterior usa el símbolo para dejar sitio a las acciones")
        let homeBar = try text("HomeView.swift", in: try sources(["Screens"]))
        XCTAssertTrue(homeBar.contains("if Self.headerInBar { barHeader }"), "el encabezado se queda en la línea del sistema")
        XCTAssertTrue(bar.contains("openRemote != nil && (Self.headerInBar ||"), "el accesorio de TV no quita el mando de arriba")
        let leading = try XCTUnwrap(bar.range(of: "placement: .topBarLeading"))
        let trailing = try XCTUnwrap(bar.range(of: "placement: .orbitalHeaderActions"))
        XCTAssertTrue(bar[leading.upperBound..<trailing.lowerBound].contains(".keepsVisible()"), "y iOS no lo quita del renglón")
        let slide = try text("HomeHeroSlide.swift", in: try sources(["Screens"]))
        XCTAssertFalse(slide.contains("Eyebrow("), "la portada va sin el porqué en turquesa")
        // Y no reserva el aire de «Seguir viendo» si no hay nada a medias (el hueco bajo Clayface).
        let home = try text("HomeView.swift", in: try sources(["Screens"]))
        XCTAssertTrue(home.contains("!HomeBoard.duo && railRides ? DS.HomeHero.overlap : 0"), "el aire de lo encimado, solo si hay fila")
    }

    /// El carrusel de Inicio en un marco ancho (el Duo) recorta al centro, sin correrse hacia las caras: corrido se veía chueco.
    func testWideHomeCarouselIsCentered() throws {
        let slide = try text("HomeHeroSlide.swift", in: try sources(["Screens"]))
        XCTAssertTrue(slide.contains(".environment(\\.artCentered, Double(aspect) >= ArtFit.tallBelow)"), "el carrusel ancho va al centro")
        let posters = try text("Posters.swift", in: try sources(["Design"]))
        XCTAssertTrue(posters.contains("!centered && ArtFit.needsFocus"), "y el recorte respeta artCentered")
        // Fer, 11 dic 2026, con el Duo abierto: «no está bien centrado el póster y además sobra espacio debajo».
        XCTAssertTrue(posters.contains("alignment: fromTop && !needed ? .top : .center") && posters.contains("target: DS.HomeHero.subjectAt") && !posters.contains("artDrop")
                      && slide.contains(".environment(\\.artFromTop, Double(aspect) >= ArtFit.tallBelow)"),
                      "más ancho que la imagen, se recorta abajo (donde se funde y va el texto), no las cabezas, y llega entero arriba, sin hueco bajo la barra (13 dic 2026); la ficha sigue al centro")
        let home = try text("HomeView.swift", in: try sources(["Screens"]))
        // Y los puntos van dentro de la portada, a la altura de «Ver», sin su renglón (Fer, 11 dic 2026: «sin esos espacios muertos»).
        XCTAssertTrue(home.contains("if WindowMetrics.roomy && !dotsInHero {") && home.contains("if WindowMetrics.roomy && dotsInHero {"),
                      "en el Duo abierto los puntos no llevan renglón propio")
        XCTAssertTrue(home.contains("private var heroBleeds: Bool { scheme == .dark && !board && !WindowMetrics.roomy }")
                      && home.contains("heroBleeds && !duoStandHome && !HomeBoard.duo && railRides ? DS.HomeHero.overlap : 0"),
                      "con los puntos en su renglón nada se encima: sin el hueco que dejaba bajo «Ver»")
    }

    /// La ficha en el Duo cerrado: el arte cede (más bajito) hasta que «Guardar · Descargar · Vista · Tráiler» queden a la
    /// vista sobre las pestañas y sobre «¿Qué tal…?». Antes la pastilla los tapaba y tocar «Vista» no hacía nada.
    func testTitleActionsClearTheTabBarOnTheDuo() throws {
        let title = try text("TitleView.swift", in: try sources(["Screens"]))
        XCTAssertTrue(title.contains("WindowMetrics.shortPhone ? DS.TitleAction.heroAspectMaxShortPhone"), "en el Duo el arte puede ser más bajito")
        XCTAssertTrue(title.contains("(WindowMetrics.shortPhone ? env.ui.ratingReminderHeight : 0)"), "en el Duo le deja su lugar a «¿Qué tal…?»; en el 17 Pro el arte no cambia")
    }

    /// Una hoja no tapa la hora: en el Duo cerrado la cápsula de la hora baja junto a la cámara, así que el tope de toda hoja
    /// a la medida es uno solo (`DS.Sheet.maxShare`) y en el Duo es más bajo.
    func testSheetsClearTheClockOnTheDuo() throws {
        let tokens = try text("Tokens.swift", in: try sources(["Design"]))
        XCTAssertTrue(tokens.contains("WindowMetrics.shortPhone ? maxShareShortPhone"), "en el Duo la hoja no llega a la hora")
        for source in try sources(["Design", "Screens"]) where source.name != "Tokens.swift" {
            XCTAssertFalse(source.lines.joined().contains("height * 0.86"), "\(source.name): el tope de una hoja es DS.Sheet.maxShare")
            // El tope se pide con `DS.Sheet.maxHeight`, que resta lo que iOS suma abajo (29 nov 2026: «Versión» subía a la hora).
            XCTAssertFalse(source.lines.joined().contains("size.height * DS.Sheet.maxShare"), "\(source.name): usa DS.Sheet.maxHeight")
        }
        XCTAssertTrue(tokens.contains("static var maxHeight"))
        let design = try sources(["Design"])
        let projection = try text("Projection.swift", in: design) + text("SheetInsets.swift", in: design)   // `FittedScrollSheet` vive en SheetInsets
        XCTAssertEqual(projection.components(separatedBy: "min(height, DS.Sheet.maxHeight)").count - 1, 2, "las dos hojas a la medida topan")
        // `scrollDisabled` baja por el entorno: apagaba el carrusel de paneles del juego (30 nov 2026). Basta `.basedOnSize`.
        XCTAssertFalse(projection.contains(".scrollDisabled("), "una hoja a la medida no apaga el desplazamiento de lo de adentro")
        let tints = try text("Tokens+Tints.swift", in: try sources(["Design"]))
        XCTAssertTrue(tints.contains("isShortScreen && !WindowMetrics.shortPhone"), "el control solo llega arriba en el SE, no en el Duo")
    }

    /// En una pantalla bajita (el Duo cerrado) el dibujo de una página de la guía se achica: con los botones de abajo, el
    /// título quedaba tapado («Para ver aquí, conecta un servicio de nube», 29 nov 2026). Regla en docs/ios-interfaz.md.
    func testGuideArtShrinksOnShortPhones() throws {
        var problems: [String] = []
        for source in try sources(["Screens"]) where source.path.contains("Onboarding") {
            for (i, line) in source.lines.enumerated() where line.contains("Scene(") && !line.contains("GuideTraktScene(") {
                if line.range(ofRegex: #"\bGuide\w*Scene\("#) != nil, !line.contains(".guideArt()") {
                    problems.append("\(source.name):\(i + 1)")
                }
            }
        }
        XCTAssertEqual(problems, [], "Dibujo de la guía sin .guideArt()")
        let trakt = try text("BrandGuideTrakt.swift", in: try sources(["Design"]))
        XCTAssertTrue(trakt.contains("WindowMetrics.shortPhone ? min(Self.size.height, DS.Guide.artMaxShort)"), "el de Trakt topa igual")
    }

    /// Al retomar la guía a medias, «Atrás» sale y regresa por tus pasos de antes (30 nov 2026: el historial empezaba vacío).
    func testResumedGuideCanGoBack() throws {
        let view = try text("OnboardingView.swift", in: try sources(["Screens"]))
        XCTAssertTrue(view.contains("history = guide.model.steps(before: resume)"), "al retomar se arma el camino de «Atrás»")
    }

    /// Una hoja cuya raíz se desplaza (`ScrollView`, `List`) usa `fittedScrollSheet`: con `fittedSheet` su alto salía de un
    /// `fixedSize` y, si no cabía, lo de abajo quedaba fuera sin poder llegar («Guardar en…», 29 nov 2026).
    func testScrollingSheetsUseTheScrollRecipe() throws {
        let all = try sources(["Design", "Screens"])
        let call = try NSRegularExpression(pattern: #"(\w+)\([^()]*(?:\([^()]*\))?[^()]*\)\.fittedSheet\(\)"#)
        // Solo importan las vistas que se abren con fittedSheet: los archivos sin ninguna de ellas no se recorren con la expresión
        // larga (era de lo más lento de las reglas; el resultado es el mismo).
        var called: Set<String> = []
        for source in all {
            for line in source.lines where line.contains(".fittedSheet()") {
                for m in call.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                    if let r = Range(m.range(at: 1), in: line) { called.insert(String(line[r])) }
                }
            }
        }
        var roots: [String: String] = [:]
        for source in all {
            let joined = source.lines.joined(separator: "\n")
            guard called.contains(where: { joined.contains("struct \($0)") }) else { continue }
            let pattern = #"struct (\w+)[^{]*\{.*?var body: some View \{\s*(?:let [^\n]*\n\s*)*(\w+)"#
            let regex = try NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
            for m in regex.matches(in: joined, range: NSRange(joined.startIndex..., in: joined)) {
                if let name = Range(m.range(at: 1), in: joined), let root = Range(m.range(at: 2), in: joined) { roots[String(joined[name])] = String(joined[root]) }
            }
        }
        var problems: [String] = []
        for source in all {
            for (i, line) in source.lines.enumerated() where line.contains(".fittedSheet()") {
                for m in call.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                    guard let r = Range(m.range(at: 1), in: line) else { continue }
                    if ["ScrollView", "List"].contains(roots[String(line[r])] ?? "") { problems.append("\(source.name):\(i + 1)") }
                }
            }
        }
        XCTAssertEqual(problems, [], "Hoja que se desplaza con fittedSheet: usa fittedScrollSheet")
    }
}
