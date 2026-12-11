import XCTest

/// El replanteamiento de la Mac, como la app de escritorio de la tele (Fernando, 16 nov 2026: «hazlo de acuerdo a tus
/// sugerencias», RF2 · RI2 · RN2 · RP2 · RB2). Regla en `docs/ios-interfaz.md` § «La Mac con su propio acomodo».
extension DesignRulesTests {
    func testMacLooksLikeTheDesktop() throws {
        let files = try sources(["Design", "Screens", "App"])
        func code(_ name: String) throws -> String {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            return file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        }
        // RF2: la ficha en la Mac sin pestañas, todo en filas a lo ancho, y las reseñas en columnas de igual alto.
        let title = try code("TitleView.swift")
        XCTAssertTrue(title.contains("if ThisDevice.titleTabs { tabbedSections(model) } else { macSections(model) }"), "RF2: la ficha de la Mac (y del iPhone) va en filas, sin pestañas")
        XCTAssertTrue(title.contains("columns: DS.Mac.reviewColumns"), "RF2: las reseñas en columnas")
        let reviews = try code("Letterboxd.swift")
        XCTAssertTrue(reviews.contains("Grid(alignment: .topLeading") && !reviews.contains("LazyVGrid"), "RF2: las reseñas en `Grid` (con `LazyVGrid` cada tarjeta medía distinto)")
        // RI2: Inicio como la tele: la portada a lo ancho y lo que sigue encimado en su borde (ya no la portada partida).
        let home = try code("HomeView.swift")
        XCTAssertFalse(home.contains("splitTop("), "RI2: Inicio ya no se parte en dos columnas")
        XCTAssertTrue(home.contains("upNextRail(model)"), "RI2: sin nada a medias, lo que sigue va en la fila encimada")
        // RN2: las pestañas en una cápsula al centro (si cabe) y «Buscar» junto al logo, en el orden de ⌘1 ⌘2 ⌘3.
        let strip = try code("MacTabStrip.swift")
        XCTAssertTrue(strip.contains(".overlay { if MacTabStrip.centered { MacTabStrip() } }"), "RN2: la cápsula al centro del renglón de arriba")
        XCTAssertTrue(try code("HomeHeader.swift").contains(".overlay { if TopRow.tabsInLogoRow && MacTabStrip.centered { MacTabStrip() } }"), "RN2: la cápsula al centro en Inicio (y en el iPad con espacio, C1)")
        XCTAssertTrue(strip.contains("if !MacTabStrip.centered { MacTabStrip(compact: true)"), "RN2: en una ventana angosta la cápsula va junto al logo (al centro se encimaba)")
        XCTAssertTrue(strip.contains("struct MacSearchChip: View"), "RN2: «Buscar» junto al logo")
        let order = ["Text(\"Inicio\")", "Text(\"Explorar\")", "Text(\"Biblioteca\")"].compactMap { strip.range(of: $0)?.lowerBound }
        XCTAssertEqual(order.count, 3); XCTAssertEqual(order, order.sorted(), "RN2: la cápsula en el orden del menú «Ir»")
        XCTAssertFalse(strip.contains("fill(DS.paper)"), "RN2: la elegida con el color del texto (crema fijo no se distinguía en modo claro)")
        // RP2: todo enlace con póster responde al puntero en la Mac; el marco y ▶ ＋ van sobre el póster, no sobre la tarjeta.
        XCTAssertTrue(try code("TitlePanel.swift").contains(".macPosterHover(route)"), "RP2: los pósters responden al puntero")
        XCTAssertTrue(try code("RichTitle.swift").contains(".macPosterHover(nil)"), "RP2: también los pósters de TMDB")
        XCTAssertTrue(try code("Posters.swift").contains(".macPosterBounds()"), "RP2: el póster dice dónde está, para su marco y ▶ ＋")
        let hover = try code("MacPosterHover.swift")
        XCTAssertTrue(hover.contains("struct PosterQuick: Equatable"), "RP2: ▶ ＋ comparables (si no, cada pasada de la raíz repinta cada póster)")
        XCTAssertTrue(hover.contains("DS.Mac.quickMinWidth") && hover.contains("accessibilityAction(named:"), "RP2: ▶ ＋ solo en pósters grandes y también en VoiceOver")
        XCTAssertTrue(try code("RootView.swift").contains(".environment(\\.posterQuick, ThisDevice.isMac ? .app(env) : nil)"), "RP2: ▶ y ＋ conectados en la raíz")
        XCTAssertTrue(try code("AppEnvironment+Titles.swift").contains("inList == true { return notify(\"Ya está en Mi lista\") }"), "RP2: ＋ sobre algo guardado no ofrece «Deshacer» (lo sacaba de Mi lista)")
        // RB2: en la Mac un aviso vacío ocupa casi todo el alto de lo que lo contiene, no de la ventana.
        let feedback = try code("Feedback.swift")
        XCTAssertTrue(feedback.contains("containerRelativeFrame(.vertical) { length, _ in length * DS.Mac.emptyShare }"), "RB2: el aviso vacío al centro de su lugar en la Mac")
        XCTAssertFalse(feedback.contains("WindowMetrics.size.height * DS.Mac.emptyShare"), "RB2: no con el alto de la ventana (en una hoja se salía)")
    }

    /// Cambiar de pestaña en la Mac no rearma la pantalla (23 nov 2026, Fernando: «le pico explorar y se tarda como 2 segundos»).
    /// Con las pestañas del sistema cada clic desarmaba y rearmaba la pantalla (0.5–0.8 s congelada, medido en la app
    /// instalada); la baraja (`MacTabDeck`) solo esconde. Lo escondido no cambia el entorno (volvería a resolver cada texto),
    /// sus atajos no cuentan y lo que se detenía al desaparecer se detiene al esconderse. Regla en `docs/ios-interfaz.md`
    /// § «Cambiar de pestaña en la Mac».
    func testMacTabsStayBuilt() throws {
        let files = try sources(["Design", "Screens", "App"])
        func code(_ name: String) throws -> String {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            return file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        }
        let root = try code("RootView.swift")
        XCTAssertTrue(root.contains("MacTabDeck(home:"), "las pestañas de la Mac van en la baraja")
        // Cambiar de pestaña no vuelve a armar la raíz: la pestaña vive en `macTabs` y solo la baraja la lee (24 nov 2026: cada
        // clic congelaba ~0.5 s porque la raíz se recalculaba y con ella las letras y colores de las cuatro pantallas).
        XCTAssertTrue(root.contains("if deck { macTabs.current = new }") && root.contains("{ [macTabs] in macTabs.current = $0 }"),
                      "en la Mac la tira y `setTab` cambian `macTabs`, no el estado de la raíz")
        // La descarga vuela a la pestaña Biblioteca de verdad (arriba, en la cápsula), no a la barra de abajo del iPhone.
        XCTAssertTrue(try code("MacTabStrip.swift").contains("tabs.libraryMoved($0)") && root.contains("libraryCenter: { [ui] in ui.libraryTabCenter }"),
                      "en la Mac el póster de una descarga aterriza en la pestaña Biblioteca de arriba")
        // Las pestañas se arman escondidas: un consejo de Aprende espera a que la suya esté a la vista.
        XCTAssertTrue(try code("LearnCoach.swift").contains(".task(id: active && !hidden)"), "un consejo no sale en una pestaña escondida")
        let deck = try code("MacTabDeck.swift")
        XCTAssertTrue(deck.contains("@Environment(\\.macTabs) private var tabs") && !deck.contains("let current: Int"), "la baraja lee la pestaña ella misma")
        XCTAssertTrue(deck.contains(".opacity(on ? 1 : 0)") && deck.contains(".allowsHitTesting(on)"), "la escondida solo se esconde")
        // Y queda debajo: sin `zIndex` las escondidas iban encima de la que ves y la rueda del mouse les llegaba a ellas (Inicio
        // trabada al bajar y Biblioteca sin cargar, 24 nov 2026, en la 2534).
        XCTAssertTrue(deck.contains(".zIndex(on ? 1 : 0)"), "la pestaña que ves va encima de las escondidas")
        let perCard = deck.components(separatedBy: "\n").filter { $0.contains(".environment(") }
        XCTAssertEqual(perCard.map { $0.trimmingCharacters(in: .whitespaces) }, [".environment(\\.macTabID, id)   // fijo: la carta siempre es la misma pestaña"],
                       "en la baraja ningún valor del entorno cambia con la pestaña: SwiftUI volvería a resolver cada texto y color (~0.4 s)")
        // Atajos: dentro de una pestaña, solo si se ve (la barra de menús, el panel de la ficha y las hojas van aparte).
        let outside: Set<String> = ["AppCommands.swift", "TitlePanel.swift", "Projection.swift", "MacTabDeck.swift"]
        for file in files where !outside.contains(file.name) {
            let text = file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            XCTAssertFalse(text.replacingOccurrences(of: "shownKeyboardShortcut(", with: "").contains(".keyboardShortcut("),
                           "\(file.name): un atajo dentro de una pestaña va con `shownKeyboardShortcut` (escondida en la baraja, su ⌘N le ganaba al de la pestaña que ves)")
        }
        // Lo que se apagaba al desaparecer, en las pantallas de arriba de cada pestaña, también se apaga al esconderse.
        for name in ["HomeView.swift", "ParaTiView.swift", "DownloadsView.swift", "BrowseView.swift"] {
            XCTAssertTrue(try code(name).contains(".onTabHidden {"), "\(name): en la baraja no vuelve a correr `.task` ni `onDisappear`: `.onTabHidden`")
        }
        XCTAssertTrue(try code("Sky.swift").contains("@TabHidden private var tabHidden"), "el cielo de una pestaña escondida no se mueve")
        // Con una ficha abierta, el renglón de las pestañas sigue tomando clics (Fernando, 23 nov 2026: «le pico varias veces a
        // inicio y no cambia»: el velo de la ficha se comía el primer clic) y cambiar de pestaña cierra la ficha.
        let side = try code("RootView+Parts.swift")
        XCTAssertTrue(side.contains("host.stripBottom = tabs?.stripBottom") && side.contains(".onChange(of: tabs?.current)"), "SideTitle deja libre el renglón de las pestañas")
        // La ficha de la Mac vive en su propia capa (`MacTitleHost`), nunca encima de la pantalla de SwiftUI: como `overlay` de
        // la raíz, abrirla o cerrarla congelaba 200–550 ms aunque estuviera vacía (24 nov 2026, medido con Instruments).
        let opensPanel = files.filter { $0.name != "MacTitleHost.swift" && $0.name != "TitlePanel.swift" }
            .filter { $0.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined().contains("TitlePanel(") }
        XCTAssertEqual(opensPanel.map(\.name), [], "la ficha de la Mac se abre con `MacTitleHost`, no encima de la pantalla")
        let host = try code("MacTitleHost.swift")
        XCTAssertTrue(host.contains("layer.install(in: root.view)"), "la ficha va en su propia capa")
        XCTAssertFalse(host.contains("environment(\\.self") || side.contains("environment(\\.self"), "el entorno se pasa uno por uno: entero escondía la ficha a VoiceOver")
        let strip = try code("MacTabStrip.swift")
        XCTAssertTrue(strip.contains("tabs.stripBottom = bottom"), "la tira dice dónde termina")
        // Cada pantalla marca su propia pestaña: con `tabs.current` la primera vez en Explorar la tira marcaba «Inicio».
        XCTAssertEqual(strip.components(separatedBy: "cardID ?? tabs.current").count - 1, 2, "la tira y «Buscar» marcan la pestaña de su pantalla")
    }

    /// La Mac no tiene sensor de movimiento: crear un `CMMotionManager` ahí y soltarlo al salir de una pantalla con cielo
    /// (Ajustes) trababa la app para siempre (17 nov 2026). Todo sensor de CoreMotion se pide solo fuera de la Mac.
    func testNoMotionSensorOnTheMac() throws {
        for file in try sources(["Design", "Screens", "App", "Platform"]) {
            let text = file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            for sensor in ["CMMotionManager()", "CMAltimeter()", "CMPedometer()", "CMHeadphoneMotionManager()"] {
                guard let use = text.range(of: sensor) else { continue }
                let before = text[text.startIndex..<use.lowerBound].suffix(400)
                XCTAssertTrue(before.contains("guard !ProcessInfo.onMac"),
                              "\(file.name): \(sensor) sin «guard !ProcessInfo.onMac» justo antes: en la Mac traba la app")
            }
        }
    }

    /// MA2 (17 nov 2026): en la Mac, lo que se abre desde una página de Ajustes se queda a la derecha, junto a la lista
    /// (`PaneLink`). Con un `NavigationLink` se empujaba a toda la ventana: una columna angosta sola, sin la lista. Y una sola
    /// pantalla de código para conectar cuentas (`DeviceCodeCard`).
    func testSettingsPagesOpenBesideTheList() throws {
        let pages = ["SettingsView.swift", "SettingsView+Cuentas.swift", "SettingsView+Idiomas.swift", "DebridAccountView.swift",
                     "TorrentioSettings.swift", "TorrentioSettings+Opciones.swift", "AddonsSettings.swift", "AddonDetail.swift",
                     "VoiceGuideView.swift", "YourLanguagesView.swift"]
        let files = try sources(["Design", "Screens"])
        for name in pages {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            let text = file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            XCTAssertFalse(text.contains("NavigationLink {"), "\(name): en Ajustes, `PaneLink` (en la Mac abre a la derecha), no `NavigationLink`")
        }
        // El código de Real-Debrid va en una fila: una fila «desaparece» al desplazarte, así que lo cancela la página al salir.
        let code = try XCTUnwrap(files.first { $0.name == "OnboardingDebrid.swift" }).lines.joined(separator: "\n")
        let row = code.components(separatedBy: "struct DebridCodeConnect").last ?? ""
        XCTAssertFalse(row.contains(".onDisappear {"), "la fila del código no se cancela al desplazarte")
        let account = try XCTUnwrap(files.first { $0.name == "DebridAccountView.swift" }).lines.joined(separator: "\n")
        XCTAssertEqual(account.components(separatedBy: "model.cancelCode()").count - 1, 2, "las dos páginas que lo muestran lo cancelan al salir")
        for file in files where file.name != "Guide.swift" {
            let text = file.lines.joined(separator: "\n")
            XCTAssertFalse(text.contains("Escribe este código en \\("), "\(file.name): el código para conectar una cuenta va en `DeviceCodeCard`")
            // Cancelar (o cerrar la hoja) deja de esperar el código: en la hoja de Trakt solo se cerraba (30 nov 2026).
            if text.contains("DeviceCodeCard("), file.name != "OnboardingDebrid.swift" {   // `DebridCodeConnect`: lo cancela su página
                XCTAssertTrue(text.contains("cancelLinking()") || text.contains("cancelCode()"), "\(file.name): el código se deja de esperar al cancelar")
            }
        }
    }
    /// Rendimiento y tamaños de la Mac (17 nov 2026: «muchos problemas de performance… un monitor ultrawide y no funciona»).
    /// Regla en `docs/ios-interfaz.md` § «Rendimiento de la Mac».
    func testMacPerformanceAndWideWindows() throws {
        let files = try sources(["Design", "Screens", "Platform"])
        func code(_ name: String) throws -> String {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            return file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        }
        // Una animación larga de fondo no va con `withAnimation` ni `TimelineView`: dejan el reloj de pantalla de SwiftUI
        // corriendo a 165 Hz aunque ya terminaron (Inicio quieto gastaba ~48 % de CPU). La respiración va con `Breathing`.
        let art = try code("Art.swift")
        XCTAssertTrue(art.contains("struct Breathing<Content: View>: View") && art.contains("Breathing(from: breathFrom)"), "la portada respira con `Breathing` (una tarea que se detiene)")
        XCTAssertFalse(art.contains("TimelineView"), "Art.swift: sin `TimelineView` (no suelta el reloj de pantalla)")
        XCTAssertFalse(try code("Tokens.swift").contains("static let breathe"), "sin la animación larga `DS.Motion.breathe`")
        // El cielo en la Mac a 2 cuadros por segundo (era ~9 de 10 % de la CPU en reposo).
        XCTAssertTrue(try code("Tokens+Sky.swift").contains("onMac ? 1.0 / 2"), "el cielo de la Mac, lento")
        // Ultrawide: la portada de Inicio sin tope de ancho en la Mac y el arte a la derecha, fundido (no un cuadro al centro).
        XCTAssertTrue(try code("Tokens+Home.swift").contains("onMac ? fitted : min(aspectWideMax, fitted)"), "Inicio: en la Mac la portada no se topa a lo ancho")
        XCTAssertTrue(try code("Posters.swift").contains("ZStack(alignment: side ? .trailing : .center)"), "arte de portada en ventana muy ancha: a la derecha, fundido (P4: solo en marco ancho)")
        // Las tarjetas a lo ancho llenan la fila como las demás (con tope unas seguían y otras no; Fernando, 17 nov 2026):
        // «Porque viste…» pone el encabezado al lado en ventanas anchas y «Decide por mí» llena su tira.
        XCTAssertFalse(try code("ParaTiB.swift").contains(".macCardWidth()"), "«Decide por mí» a todo lo ancho, como las otras filas")
        XCTAssertTrue(try code("Collections.swift").contains("becauseSideFrom"), "«Porque viste…»: encabezado al lado en ventana ancha")
        // Abrir pantallas rápido: estantes perezosos, pósters de adorno ligeros y Ajustes sin tipos gigantes.
        XCTAssertTrue(try code("ListsView.swift").contains("ShelfStack(lazy:"), "Explorar arma sus estantes al llegar a ellos")
        XCTAssertTrue(try code("ParaTiB.swift").contains("decorative: true"), "el muro y la tira de Explorar con pósters de adorno")
        XCTAssertTrue(try code("SettingsView.swift").contains("-> AnyView"), "Ajustes: el destino borrado de tipo (abría lento)")
        // La ficha ancha (iPad, Mac): el margen crece con la ventana; con 40 pt fijos «Ver» quedaba clavado a la izquierda.
        XCTAssertTrue(try code("TitleView+Detalles.swift").contains("wideStage.leading"), "ficha ancha: el margen sale de la receta `WideStage`")
        XCTAssertTrue(try code("TitleView.swift").contains("StageSides(") && code("TitleView.swift").contains("StageEdges("), "ficha ancha: escenario centrado con arte a los lados")
        // M2 · I1 · A1 (Fernando, 18 nov 2026): banda a dos columnas en ventanas anchas y acostadas (Mac, iPad acostado),
        // con el arte más bajo; en la Mac las acciones son círculos con su nombre siempre visible.
        let title = try code("TitleView.swift")
        XCTAssertTrue(title.contains("if wideBand {") && title.contains("DS.TitleAction.bandHeroShare"), "M2: la banda a dos columnas con el arte más bajo")
        XCTAssertTrue(title.contains(".environment(\\.roundActionTiles, roundTiles)") && title.contains("roundTiles: Bool { false }"), "Fernando, 10 dic 2026: la Mac usa las tarjetas del iPhone (F1), no los círculos de A1")
        XCTAssertTrue(try code("TitleActions.swift").contains("private var roundBody"), "A1: la pieza del círculo vive en el catálogo")
        // «más» solo si el texto de verdad se corta: nada de contar letras.
        XCTAssertTrue(try code("TitleView+Detalles.swift").contains("FoldingText("), "la sinopsis usa `FoldingText`")
        for file in files where file.lines.joined().contains("\"más\"") || file.lines.joined().contains("\"Más\"") {
            let text = file.lines.joined(separator: "\n")
            XCTAssertFalse(text.range(of: #"\.count > DS\.[A-Za-z.]*Fold"#, options: .regularExpression) != nil, "\(file.name): «más» por número de letras; usa `FoldingText`")
        }
        XCTAssertFalse(try code("TitleView+Detalles.swift").contains("? DS.TitleAction.wideSide :"), "ficha ancha: sin el margen fijo de 40 pt")
        // La ventana más chica de la Mac: 560 (a 420 la barra de arriba se salía).
        XCTAssertTrue(try code("WindowMetrics.swift").contains("onMac ? 560 : 375"), "la ventana mínima de la Mac, 560")
    }
}
