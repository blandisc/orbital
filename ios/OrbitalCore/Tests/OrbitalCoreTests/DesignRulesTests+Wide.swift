import XCTest

/// iPad y Mac tienen su propio tamaño (MAC-A, Fernando, 16 nov 2026: «crea otro mini sistema de diseño para iPad y Mac con
/// nuevos tamaños»). Regla en `docs/ios-interfaz.md` § «iPad y Mac: su propio tamaño»: macOS dibuja la app al 77 %, así que en
/// la Mac la letra va por `DS.styled` (sin Dynamic Type en la Mac), las pestañas van en el renglón del logo y no en un carril
/// aparte, y el arte grande se pide al ancho de la ventana.
extension DesignRulesTests {
    func testMacHasItsOwnSizes() throws {
        let design = try sources(["Design"])
        let tokens = try XCTUnwrap(design.first { $0.name == "Tokens.swift" })
        let imagery = try XCTUnwrap(design.first { $0.name == "Tokens+Imagery.swift" }, "DS.Image y DS.Poster viven en Tokens+Imagery.swift")
        let mac = try XCTUnwrap(design.first { $0.name == "Tokens+Mac.swift" }, "El mini sistema de la Mac vive en Tokens+Mac.swift")
        let code = (tokens.lines + imagery.lines + mac.lines).filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        // Toda receta de letra pasa por `DS.styled`: un `.system(.estilo, …)` suelto en la Mac sale al 77 % (de 13 en vez de 16).
        let loose = code.filter { $0.contains(".system(.") || $0.contains(".system(face.style") }
            .filter { !$0.contains("guard ProcessInfo.onMac else { return .system(style") }
        XCTAssertEqual(loose, [], "Las letras de los tokens van por DS.styled(…) para tener su tamaño de Mac")
        let joined = code.joined(separator: "\n")
        XCTAssertTrue(joined.contains("enum Mac {"), "Los tamaños de la Mac viven en DS.Mac")
        XCTAssertTrue(joined.contains("static let typeScale"), "DS.Mac.typeScale: cuánto crece la letra en la Mac")
        // Un control de tamaño fijo con ícono crece como la letra en la Mac: el selector Todo · Películas · Series se veía con
        // el ícono llenando su círculo (Fernando, 16 nov 2026: «dale una pulida a los selectores»).
        let learn = try XCTUnwrap(design.first { $0.name == "Tokens+Learn.swift" }).lines.joined(separator: "\n")
        for size in ["cell"] {   // SZ1: un solo tamaño
            XCTAssertTrue(learn.contains("static var \(size): CGFloat { Mac.sized("), "DS.KindPill.\(size) crece en la Mac")
        }
        // El arte a sangre se pide al ancho de la ventana solo en la Mac (si no, la portada se ve pixeleada); en iPhone y iPad,
        // 800 (más era casi el triple de memoria por imagen en el iPad).
        for token in ["static var bleed: CGFloat {", "static var wide: CGFloat {"] {
            let line = try XCTUnwrap(code.first { $0.contains(token) }, token)
            XCTAssertTrue(line.contains("ProcessInfo.onMac ?") && line.contains("WindowMetrics.column.width"),
                          "\(token) crece con la ventana solo en la Mac")
        }
    }

    func testMacTabsLiveInTheLogoRow() throws {
        let files = try sources(["Design", "Screens"])
        func code(_ name: String) throws -> String {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            return file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        }
        // Cada pantalla de arriba lleva las pestañas de la Mac en su renglón (si falta una, en la Mac esa pantalla queda sin pestañas).
        XCTAssertTrue(try code("HomeHeader.swift").contains("MacTabStrip()"), "Inicio: las pestañas en el renglón del logo")
        for screen in ["ParaTiView.swift", "ListsView.swift", "DownloadsView.swift", "BrowseView.swift"] {
            XCTAssertTrue(try code(screen).contains(".macOwnTopRow {"), "\(screen): el logo y las pestañas de la Mac en su renglón")
        }
        // «Las pestañas de la Mac no dependen de la barra del sistema» (17 nov 2026): en `.toolbar` UIKit las soltaba al entrar a
        // Buscar, al regresar de una ficha o al volver a Explorar. Ni la cápsula ni «Buscar» van dentro de una barra.
        for file in files where file.name.hasSuffix(".swift") {
            let text = file.lines.joined(separator: "\n")
            var search = text.startIndex
            while let found = text.range(of: ".toolbar {", range: search..<text.endIndex) {
                search = found.upperBound
                let block = text[found.upperBound...].prefix(800)
                let end = block.range(of: "\n        }")?.lowerBound ?? block.endIndex
                let body = block[..<end]
                XCTAssertFalse(body.contains("MacTabStrip(") || body.contains("MacSearchChip("),
                               "\(file.name): las pestañas de la Mac en la barra del sistema (se pierden); usa `.macOwnTopRow`")
            }
        }
        XCTAssertTrue(try code("MacTabStrip.swift").contains("toolbarVisibility(.hidden, for: .navigationBar)"), "El renglón propio de la Mac esconde la barra del sistema")
        let root = try code("RootView.swift")
        XCTAssertEqual(root.components(separatedBy: ".macHidesTabBar(").count - 1, 5, "Las cuatro pestañas y la baraja de la Mac (`MacTabDeck`) esconden la barra del sistema")
        let mac = try code("MacTabStrip.swift")
        XCTAssertTrue(root.contains(".modifier(TabStyle())") && mac.contains("content.tabViewStyle(.tabBarOnly)"),
                      "En la Mac no hay barra lateral (salía vacía y tapaba el contenido)")
        // Solo el logo de Inicio dice dónde está: dos que lo dijeran se pelean y la app se traba redibujando.
        XCTAssertTrue(try code("MacTabStrip.swift").contains("AppMark(small: true, reportsFrame: false)"), "El logo de la barra de la Mac no reporta su lugar")
        // Con el título del sistema, las pestañas de la barra se iban a «More»; en la barra la Mac reporta letra de accesibilidad.
        for (screen, title, mac) in [("DownloadsView.swift", "Biblioteca", "ThisDevice.isMac"), ("BrowseView.swift", "Buscar", "TopRow.tabsInLogoRow")] {
            XCTAssertTrue(try code(screen).contains(".dsTabTitle(\(mac) ? \"\" : \"\(title)\")"), "\(screen): sin título en la Mac")
        }
        XCTAssertTrue(try code("Filters.swift").contains("tabs(titles: ThisDevice.isMac ||"), "En la Mac las pestañas llevan nombre")
        // La barra le ofrece poco ancho a lo de la izquierda: sin su tamaño propio, los nombres se recortaban hasta desaparecer.
        XCTAssertTrue(try code("MacTabStrip.swift").contains(".fixedSize()"), "Las pestañas de la barra de la Mac conservan su nombre")
        XCTAssertTrue(root.contains(".macDefaults()"), "En la Mac los botones del sistema van en grande")   // qué pone `macDefaults`: testMacSizesAreDecidedOnce
    }

    /// En la Mac lo de Inicio y Explorar llena la ventana (Fernando, 16 nov 2026: «en plataformas… no se extiende completamente
    /// a la derecha, tampoco premios», «en lo que sigue meterle una fila más», «Top 10 pasa del 4 al 6»).
    /// La pasada del 17 nov 2026 (Fernando: «está lentísimo», «los botones estén centrados», «quítale la cajita gris»): el muro
    /// de Explorar no pasa de `coverMaxColumns` (se ensancha en vez de sumar columnas), los botones de la bienvenida y la guía
    /// van al centro con su ancho tope, «Añadir canal» sin caja y los modelos no redibujan con lo mismo.
    func testWidePassOfNov17() throws {
        let files = try sources(["Design", "Screens"])
        func code(_ name: String) throws -> String {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            return file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        }
        XCTAssertTrue(try code("ParaTiB.swift").contains("private var columns: Int { min(needed, DS.ParaTiB.coverMaxColumns) }"),
                      "El muro de Explorar tiene tope de columnas (en la Mac eran ~340 pósters y el cambio de pestaña se trababa)")
        let guide = try code("Guide.swift"), welcome = try code("OnboardingWelcome.swift")
        XCTAssertTrue(guide.contains(".frame(maxWidth: DS.Welcome.buttonWidth)") && guide.contains(".frame(maxWidth: .infinity)"),
                      "Los botones de la guía van al centro de la ventana")
        XCTAssertTrue(welcome.contains(".frame(maxWidth: DS.Welcome.buttonWidth)") && welcome.contains(".multilineTextAlignment(.center)"),
                      "La bienvenida: texto y «Empezar» al centro")
        let channels = try code("HomeChannels.swift")
        let add = try XCTUnwrap(channels.range(of: "private var addCard: some View {")).upperBound
        XCTAssertFalse(channels[add...].prefix(900).contains("dsCard("), "«Añadir canal» va sin caja detrás")
        let collections = try SourceCache.text(repo.appendingPathComponent("ios/OrbitalCore/Sources/OrbitalModels/CollectionsModel.swift"))
        XCTAssertTrue(collections.contains("{ put(&studioItems, id, found) }"), "Lo mismo no vuelve a pintar Explorar entero: cada llave se guarda con `put`, que no avisa si no cambió")
        let tmdb = try SourceCache.text(repo.appendingPathComponent("ios/OrbitalCore/Sources/OrbitalCore/Tmdb.swift"))
        XCTAssertTrue(tmdb.contains("return try await details(kind: kind, tmdbID: id, urgent: true).imdb"),
                      "Un ranking que ves no hace fila detrás de los detalles de fondo")
    }

    /// Lo que en la Mac crece con la ventana crece igual en el iPad ancho (`WindowMetrics.roomy`); lo de puntero y ventana de la
    /// Mac sigue siendo solo de la Mac. Y una tira de carteles junto a un texto nunca le quita el ancho al texto (17 nov 2026: en
    /// el iPad la tira de «Decide por mí» dejaba el título a una letra por renglón).
    func testWideRoomFollowsTheWindowNotTheMac() throws {
        let files = try sources(["Design", "Screens", "Platform"])
        func code(_ name: String) throws -> String {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            return file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        }
        XCTAssertTrue(try code("WindowMetrics.swift").contains("static var roomy: Bool { column.width >= roomyWidth }"))
        let tokens = try code("Tokens.swift"), home = try code("Tokens+Home.swift")
        // El arte a sangre no: en el iPad se queda en 800 por memoria (`testMacHasItsOwnSizes`).
        XCTAssertFalse(tokens.contains("static var bleed: CGFloat { WindowMetrics.roomy"))
        for (text, line) in [(home, "guard WindowMetrics.roomy, count > 0 else { return width }"),
                             (home, "static var doorFan: Int { matchFan + (WindowMetrics.roomy ? stripCount : 0) }")] {
            XCTAssertTrue(text.contains(line), "Crece con la ventana, no solo en la Mac: \(line)")
        }
        XCTAssertTrue(try code("HomeView.swift").contains("} else if WindowMetrics.roomy, spotlightItems(model).count > 1 {"))
        XCTAssertTrue(try code("Collections.swift").contains("if posters.count > DS.ParaTiB.matchFan, WindowMetrics.roomy {"))
        let paraTi = try code("DecideDoor.swift"), collections = try code("Collections.swift")
        let strip = try XCTUnwrap(paraTi.range(of: "struct DecideStrip: View {")).upperBound
        XCTAssertTrue(paraTi[strip...].prefix(900).contains("posters.suffix(fits)"), "La tira muestra solo los carteles que caben (los cuenta con su ancho)")
        for (name, text) in [("DecideDoor.swift", paraTi), ("Collections.swift", collections)] {
            XCTAssertTrue(text.contains(".fixedSize(horizontal: false, vertical: true)\n                .layoutPriority(1)")
                          || text.contains(".fixedSize(horizontal: false, vertical: true)\n            .layoutPriority(1)")
                          // La temporada (0f6ed9c0e, 15 dic 2026): el texto (`words`) ya trae su alto fijo y toma la prioridad junto al
                          // abanico; con poco ancho va en dos pisos y no hay nada a su lado.
                          || text.contains("words.layoutPriority(1)") && text.contains("var words: some View") && text.contains(".fixedSize(horizontal: false, vertical: true)"),
                          "\(name): el texto junto a la tira tiene prioridad")
        }
    }

    func testMacRowsFillTheWindow() throws {
        let files = try sources(["Design", "Screens"])
        func code(_ name: String) throws -> String {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            return file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        }
        let screens = try code("Tokens+Screens.swift") + code("Tokens+Guide.swift"), home = try code("Tokens+Home.swift")
        XCTAssertTrue(home.contains("static var scale: CGFloat {") && home.contains("static var maxWidth: CGFloat { baseWidth * scale }"),
                      "Plataformas, Premios y Estudios crecen hasta llenar el renglón en la Mac")
        XCTAssertTrue(screens.contains("static var emblem: CGFloat { 70 * PlatformFan.scale }"), "El emblema crece con su tarjeta")
        XCTAssertTrue(try code("ListsView.swift").contains("await model.loadRankings(hub)"), "Cada plataforma pide su ranking si llega vacía (Prime Video salía en blanco)")
        XCTAssertTrue(home.contains("static func width(count: Int) -> CGFloat {"), "Canales llena el renglón en la Mac")
        // EN-6A (7 dic 2026): el puesto oficial de Netflix (por tipo) no se renumera; uno mezclado se cuenta (HomeModel.officialRanks).
        XCTAssertTrue(try code("HomeTopTen.swift").contains("RankedPosterCard(rank: ranks[i],"), "El Top 10 lleva el puesto de HomeModel.officialRanks")
        XCTAssertTrue(try code("DecideDoor.swift").contains("struct DecideStrip: View"), "La entrada de «Decide por mí» se asoma en la Mac")
        // La repisa de Colecciones cuenta los lugares a lo ancho y no se desliza (Fernando, 22 nov 2026); las demás, con la flecha
        // del título «Colecciones» (sin tarjeta «Ver todas» desde el 15 dic 2026).
        let repisa = try code("Repisa.swift")
        let showcase = try XCTUnwrap(repisa.range(of: "struct CollectionsShowcase<")).upperBound
        XCTAssertTrue(repisa[showcase...].prefix(2000).contains("entries.prefix(slots)"), "La repisa de Colecciones enseña las que caben")
        XCTAssertFalse(repisa[showcase...].prefix(2000).contains("ScrollView(.horizontal"), "La repisa de Colecciones no se desliza: caben las que caben")
        // Un solo «+» de crear algo en toda la app (`DSAddTile`): nadie más dibuja su círculo con el +.
        let plusCircles = files.filter { $0.name != "Buttons.swift" }.filter { f in
            f.lines.indices.contains { i in f.lines[i].contains("systemName: \"plus\"") && f.lines[i...min(i + 2, f.lines.count - 1)].contains { $0.contains("Circle()") } }
        }.map(\.name)
        XCTAssertEqual(plusCircles, [], "El «+» de crear es `DSAddTile`")
        let channels = try code("HomeChannels.swift"), savedTabs = try code("SavedTabs.swift")
        XCTAssertTrue(channels.contains("DSAddTile(label: \"Añadir canal\")") && savedTabs.contains("DSAddTile(label: \"Nueva lista\""),
                      "«Añadir canal» y «Nueva lista» usan el mismo «+»")
        XCTAssertTrue(try code("BrowseView.swift").contains("if !model.popular.isEmpty { popularWall(model) }"), "Buscar vacío: un muro de lo popular (en la Mac, el iPad ancho y, desde PU6-A, también el iPhone)")
        // Sobre el mosaico de Explorar las pestañas se perdían entre los pósters.
        XCTAssertTrue(try code("MacTabStrip.swift").contains(".frame(height: DS.Mac.topScrim)"), "Una sombra bajo la barra de la Mac")
        // Segunda pasada (16 nov): el muro de Buscar llena lo alto, Inicio lleva la sombra bajo la barra, una sola pestaña no
        // se dibuja y lo que se lee en la ficha va a un ancho de lectura.
        XCTAssertTrue(try code("BrowseView.swift").contains("private static func wallRows(posterWidth: CGFloat) -> Int {"), "El muro de Buscar llena lo alto")
        XCTAssertTrue(try code("HomeView.swift").contains(".macTopShade()"), "Inicio también lleva la sombra bajo la barra")
        XCTAssertTrue(try code("Filters.swift").contains("if options.count < 2 { EmptyView() }"), "Una sola pestaña no se dibuja")
        XCTAssertTrue(try code("TitleView.swift").contains(".frame(maxWidth: DS.TitleAction.wideReading, alignment: .leading)"), "Las reseñas a ancho de lectura")
        // Cuarta pasada (16 nov, MB1 · MA1 · MS1 · MC1): la Mac con su propio acomodo.
        // BI-A (22 nov 2026) reemplazó la columna de MB1: Biblioteca en la Mac son filas como Inicio, sin columna a la izquierda.
        XCTAssertTrue(try code("DownloadsView.swift").contains("LibraryHome(saved: saved"), "Biblioteca en la Mac: filas como Inicio (BI-A)")
        XCTAssertTrue(try code("SettingsView+Mac.swift").contains(".environment(\\.settingsPane, SettingsPane("), "Ajustes en la Mac: lista y detalle")
        XCTAssertTrue(try code("BrowseView.swift").contains("if TopRow.tabsInLogoRow { MacSearchField(text: $query, focused: $typing)"), "Buscar en la Mac (y el iPad con espacio, C1): el campo grande")
        // BU-A (22 nov 2026) puso un renglón de cápsulas en la Mac; el 26 nov Fernando pidió «que quede como en el iPhone»: la
        // misma tarjeta callada (R1) en las tres, y debajo, con espacio, lo más popular hoy (arriba en este mismo test).
        XCTAssertTrue(try code("BrowseView.swift").contains("return FilterDoorQuiet(context: context"), "Buscar: la misma búsqueda avanzada en el iPhone, el iPad y la Mac")
        XCTAssertFalse(files.contains { $0.lines.contains { $0.contains("struct FilterDoor:") } }, "Sin otra puerta de búsqueda avanzada solo para la Mac")
        XCTAssertTrue(try code("MacTabStrip.swift").contains(".frame(maxWidth: .infinity, minHeight: DS.Mac.searchFieldHeight)"), "El campo de Buscar en la Mac va a lo ancho (BU-A)")
        XCTAssertTrue(try code("MacTabStrip.swift").contains(".textFieldStyle(.plain).font(DS.Mac.searchFieldText.font)"), "El campo de Buscar en la Mac lleva la letra de su token (un paso arriba de las puertas)")
        XCTAssertTrue(try code("MacTabStrip.swift").contains("UIView.setAnimationsEnabled(false)"), "En la Mac la pestaña cambia al momento")
        // La ficha y los tutoriales crecen como la letra (si no, los botones grandes de la Mac iban apretados).
        for token in ["static var wideColumn: CGFloat { Mac.sized(", "static var wideLogoWidth: CGFloat { Mac.sized(", "static var readable: CGFloat { Mac.sized("] {
            XCTAssertTrue(screens.contains(token), token)
        }
        let learn = try code("Tokens+Learn.swift")
        for token in ["static var bubble: CGFloat { Mac.sized(", "static var maxHeight: CGFloat { Mac.sized("] {
            XCTAssertTrue(learn.contains(token), token)
        }
    }

    /// En la Mac el vidrio casi no se ve sobre el fondo oscuro: los controles de vidrio de las pantallas (no los del
    /// reproductor, que van sobre el video) llevan `macPillBase` (Fernando, 16 nov 2026: «el selector de series, películas o
    /// todo se ve medio feo»). Y en la Mac los íconos del tipo van de línea (el rollo relleno se veía como bloque).
    func testMacGlassControlsHaveABase() throws {
        let files = try sources(["Design", "Screens"])
        let player = ["PlayerControls.swift", "SubtitlePanel.swift", "PlayerIndicators.swift"]   // ↺ del aviso de la imagen: va sobre el video
        // PV-A: en la pausa de un juego, solo los renglones marcados (van sobre el juego, como los del reproductor), no el archivo.
        let overGame = "// sobre el juego, como el reproductor"
        for file in files where !player.contains(file.name) {
            for (i, line) in file.lines.enumerated() where line.contains(".glassEffect(.regular.interactive(), in: Capsule())") || line.contains(".glassEffect(.regular.interactive(), in: Circle())") {
                if file.name == "GamePause.swift", line.contains(overGame) { continue }
                let next = i + 1 < file.lines.count ? file.lines[i + 1] : ""
                XCTAssertTrue(next.contains(".macPillBase("), "\(file.name):\(i + 1): un control de vidrio sin su base en la Mac")
            }
        }
        // El renglón de arriba (pestañas, «Buscar», tu foto, el campo de Buscar) es de vidrio con tinte en vez de base (24 nov 2026).
        let strip = try XCTUnwrap(files.first { $0.name == "MacTabStrip.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(strip.contains(".regular.tint(DS.Mac.topGlassTint)"), "el vidrio de arriba lleva su tinte en la Mac")
        let actions = try XCTUnwrap(files.first { $0.name == "Shared.swift" }).lines.joined(separator: "\n")
        XCTAssertGreaterThanOrEqual(strip.components(separatedBy: ".macTopGlass(Capsule())").count - 1, 3, "pestañas y ambas entradas de buscar van de vidrio")
        XCTAssertTrue(actions.contains(".macTopGlass(Capsule())"), "los controles comparten el mismo vidrio")
        let filters = try XCTUnwrap(files.first { $0.name == "Filters.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(filters.contains("static var variant: SymbolVariants { ThisDevice.isMac ? .none : .fill }"), "En la Mac los íconos del tipo van de línea")
    }

    /// Los íconos de un mismo renglón de una lista van del mismo tamaño (Fernando, 25 nov 2026: en Guardado, ordenar se veía
    /// más chico que filtrar y seleccionar). El de ordenar lleva la letra de `ListBarIcon`.
    func testListRowIconsShareOneSize() throws {
        let files = try sources(["Design"])
        let bar = try XCTUnwrap(files.first { $0.name == "ListSelection.swift" }).lines.joined(separator: "\n")
        let controls = try XCTUnwrap(files.first { $0.name == "ListControls.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(bar.contains(".font(DS.TextRecipe.section.font)"), "ListBarIcon con la letra de sección")
        XCTAssertTrue(controls.contains("Image(systemName: DS.Symbol.sort).font(DS.TextRecipe.section.font)"), "ordenar del tamaño de los otros íconos")
    }

    /// La ficha a la derecha de la Mac (460–680 pt) lleva su propio margen, no el de la ventana entera (5 %, ~78 pt): con ese
    /// el contenido quedaba apretado al centro de la columna (Fernando, 26 nov 2026). Todo margen de la ficha pasa por `side`.
    func testTitlePanelUsesItsOwnSide() throws {
        let files = try sources(["Screens"])
        let title = files.filter { $0.name.hasPrefix("TitleView") && $0.name != "TitleView+TusVistas.swift" }
        XCTAssertFalse(title.isEmpty)
        for file in title {
            for line in file.lines where line.contains("DS.Space.gutter") {
                XCTAssertTrue(line.contains("var side: CGFloat") && line.contains("inPanel ? DS.TitleAction.sidePanelSide"),
                              "\(file.name): el margen de la ficha va por `side` (en el panel, `sidePanelSide`): \(line)")
            }
        }
    }
}
