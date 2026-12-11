import SwiftUI
import OrbitalCore
import OrbitalModels

/// «Para ti › Listas» (Para ti B, docs/producto/inicio-benchmark/para-ti/): la portada del mosaico, un círculo por cada
/// parte, «Decide por mí», el filtro Todo · Series · Películas y los grupos de estantes (cada uno dice de dónde viene).
struct ListsView: View {
    @Environment(\.titleName) var titleName
    var observer: ModelObserver<ParaTiModel>
    /// «Decide por mí»: su puerta, bajo la portada (adentro, «Elige entre tres» y «Desliza y guarda»).
    var onDecide: () -> Void = {}
    /// Abrir una ficha desde una entrada (la saga).
    var onOpen: (TitleRoute) -> Void = { _ in }
    @Environment(AppEnvironment.self) private var env
    /// Premios, tus listas de Trakt, los años y Lo que ves.
    /// Uno para toda la app: cambiar entre mosaico y listas ya no lo vuelve a pedir todo (Mi lista, años, estudios).
    @State private var collections = ModelObserver(AppEnvironment.shared.collections)
    /// «Lo más popular hoy» (el Top 10 de Trakt): el mismo catálogo de toda la app, que se pide al abrirla (RootView); aquí
    /// solo se lee, sin otra petición.
    @State private var catalog = ModelObserver(AppEnvironment.shared.catalog)
    /// El grupo que estás viendo (el índice de arriba lo marca).
    /// La sección que cruza la parte de arriba: vive en su caja y solo la lee el menú (`SectionMenu`). Como estado de la
    /// pantalla, cada vez que cambiaba se volvía a armar todo Explorar, lo de abajo se recorría, otra sección cruzaba la línea
    /// y así sin parar: la Mac al 98 % y la app sin responder al desplazarse (22 nov 2026).
    @State private var activeSection = SectionTracker()
    /// Para saltar a un grupo desde el índice: con la lista perezosa, `ScrollViewReader.scrollTo` no encontraba uno que aún
    /// no se armaba (el menú no bajaba a «Temporadas»); la posición del `ScrollView` sí lo encuentra.
    @State private var jump = ScrollJump()
    /// Arriba del todo: la barra no pone su desvanecido (el mosaico sigue detrás del título sin un corte).
    /// Si la página está arriba de todo. En su propia caja (`ScrollTop`) y no en un `@State` de Explorar: al cambiar (en
    /// cuanto empiezas a deslizar) se volvía a calcular toda la pantalla, con la banda de «Para ti» y sus filas, y el
    /// deslizamiento se atoraba ~0.3 s (Fer, 11 dic 2026: «le das scroll para abajo y se atora»). Ahora solo la sombra de arriba
    /// y la orilla del sistema lo leen.
    @State private var top = ScrollTop()
    /// Saltos elegidos en el índice (el toque háptico es de esos, no de cada sección que pasa al deslizar).
    @State private var jumps = 0
    /// Modo demostración (`-demo-collection`): la lista que se abre sola para las capturas.
    @State private var demoCollection: CollectionRoute?
    @State private var openSaga: TitleRoute?   // una parte de la saga (SG-E)
    /// Lo de abajo (plataformas, colecciones, premios, años, tus listas) se arma cuando ya se ve lo de arriba, al deslizar o
    /// al saltar a una sección: armarlo todo de golpe con la primera pantalla ocupaba el hilo principal (y pedía sus
    /// estantes y pósters) justo cuando Para ti debía aparecer (Fernando, 31 oct 2026: tardaba ~5 s en verse).
    @State private var restReady = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// «Crear una lista»: el nombre que se escribe.
    @State private var naming = false
    @State private var newListName = ""
    private var model: ParaTiModel { observer.model }

    /// Lo general: todo lo que no es una lista tuya ni una plataforma.
    private var generalShelves: [ShelfPlan] {
        // Tus recomendaciones de Trakt viven en Inicio («Sugerencias para ti»): aquí no se repiten.
        model.visibleShelves.filter { $0.list.group != .platforms && listSource($0) == nil && $0.id != "recs" }
    }

    /// Las filas de arriba: las generales menos la que se volvió la banda (EN8), para no salir dos veces.
    private var rowShelves: [ShelfPlan] {
        let band = ForYouBand.items(model, plans: generalShelves).count >= 2 ? ForYouBand.source(generalShelves)?.id : nil
        return generalShelves.filter { $0.id != band }
    }

    /// Si un estante es una lista tuya, de dónde: tu watchlist, tus series y tus listas son de Trakt; los catálogos de tus
    /// complementos, de cada complemento.
    private func listSource(_ plan: ShelfPlan) -> ListSource? {
        // Tus listas de Letterboxd van con las tuyas de Trakt, en «Tus listas».
        if ["watchlist", ForYou.favoritesList, "mine"].contains(plan.id) || plan.id.hasPrefix("list:") || plan.id.hasPrefix("lb:") { return .trakt }
        if plan.id.hasPrefix("addon:") { return .addon }
        return nil
    }

    /// Una tarjeta del grupo de listas: el nombre, su pila de pósters y adónde lleva.
    struct ListCardItem: Identifiable {
        let id: String, name: String, posters: [String], count: Int?
        /// Abre su lista completa.
        var shelf: ShelfRoute?
    }

    /// «Tuyo»: Mi lista, Favoritos, Tus series y luego tus listas de Trakt, en ese orden.
    private var traktLists: [ListCardItem] {
        let first = ["watchlist", ForYou.favoritesList, "mine"]
        return model.visibleShelves.filter { listSource($0) == .trakt }
            .sorted { (first.firstIndex(of: $0.id) ?? first.count) < (first.firstIndex(of: $1.id) ?? first.count) }
            .map(card)
    }

    /// Los catálogos de tus complementos. «Mi lista» ya no va aquí: vive en Inicio y en tu watchlist de Trakt.
    private var addonCards: [ListCardItem] {
        model.visibleShelves.filter { listSource($0) == .addon }.map(card)
    }

    private func card(_ plan: ShelfPlan) -> ListCardItem {
        let items = model.items(for: plan)
        let language = env.services.appSettings.uiLanguage
        let name: String = switch plan.id {
        case "watchlist": Strings.tr("Mi lista", language: language)
        case ForYou.favoritesList: Strings.tr("Favoritos", language: language)
        case "mine": Strings.tr("Tus series", language: language)
        default: plan.title.isEmpty ? plan.id : plan.title
        }
        return ListCardItem(id: plan.id, name: name, posters: Array(items.lazy.map(\.poster).filter { !$0.isEmpty }.prefix(DS.Saved.coverPosters)), count: items.isEmpty ? nil : items.count, shelf: ShelfRoute(id: plan.id))
    }

    var body: some View {
        ScrollViewReader { proxy in scroller(proxy).task { await demoScroll(proxy) } }
            .onAppear { Perf.mark("xtab.appear") }   // con `-perf`: de tocar Explorar a verla
            .dsNamePrompt("Nueva lista", isPresented: $naming) {
                TextField("Nombre", text: $newListName)
                Button("Crear") { createList() }
                    .disabled(newListName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Ahora no", role: .cancel) { newListName = "" }
            } message: { Text("Se crea en Trakt (privada). Agrégale títulos desde su ficha, con «Guardar en…».") }
    }

    private func createList() {
        let name = newListName.trimmingCharacters(in: .whitespacesAndNewlines)
        newListName = ""
        Task {
            if let problem = await model.createTraktList(named: name) { env.notify(problem, tone: .error) }
            else { env.notify("Lista creada en Trakt", detail: name, tone: .success) }
        }
    }

    /// Modo demostración (`-demo-shelf id`): baja hasta ese estante al abrir, para las capturas. `-demo-section seasons|genres`
    /// baja hasta ese grupo de colecciones y `-demo-collection genre:accion` (o `season:halloween`) abre esa lista.
    private func demoScroll(_ proxy: ScrollViewProxy) async {
        #if DEBUG
        guard Demo.isOn else { return }
        if let id = Demo.shelf {
            _ = await Task.nap(for: .seconds(3))   // Demo: espera a que carguen las capturas
            proxy.scrollTo(id, anchor: .top)
        }
        if let name = Demo.section, let section = CollectionSection.allCases.first(where: { "\($0)" == name }) {
            _ = await Task.nap(for: .seconds(3))   // Demo: espera a que carguen las capturas
            jump.go(section)
        }
        if let open = Demo.collection?.split(separator: ":"), open.count == 2 {
            _ = await Task.nap(for: .seconds(2))   // Demo: espera a que carguen las capturas
            demoCollection = CollectionRoute(kind: open[0] == "genre" ? .genre : .season, id: String(open[1]))
        }
        #endif
    }

    /// Las filas de «Lo que se ve hoy», perezosas (en las pruebas de la Mac, `off lazy` las arma todas para comparar).
    private static var lazyShelves: Bool {
        #if DEBUG
        if MacSelfCheck.off.contains("lazy") { return false }
        #endif
        #if MAC_DRIVE
        if MacDrive.eager { return false }
        #endif
        return true
    }

    private func scroller(_ proxy: ScrollViewProxy) -> some View {
        // La posición vive en `JumpingScroll` (Mac, 9 dic 2026): atada aquí, cambiaba con cada grupo que pasaba y volvía a armar
        // toda Explorar mientras deslizabas (22–133 tirones por segundo).
        JumpingScroll(jump: jump) {
            // Perezoso (Fernando, 1 nov 2026: «Explorar cambia lento»): al volver a la pestaña solo se acomoda lo que se ve;
            // antes un `VStack` volvía a acomodar todos los grupos (plataformas, colecciones, años, listas) en cada cambio.
            // El índice de arriba sigue saltando a cualquiera (cada grupo tiene su `id`).
            ShelfStack(lazy: Self.lazyShelves, spacing: DS.Layout.betweenSections) {
                // Para ti B (docs/producto/inicio-benchmark/para-ti/): el mosaico como portada, un círculo por cada parte y
                // «Decide por mí». El destacado, «Porque viste» y los estrenos viven en Inicio.
                VStack(alignment: .leading, spacing: DS.Layout.betweenSections) {
                    // Los del mosaico primero y luego los de los estantes, sin repetir: la lista solo crece mientras carga (antes
                    // pasaba de los estantes a 3 del mosaico y luego a 48, y el muro se revolvía dos veces al abrir).
                    let walls = Self.distinct((model.mosaic.isEmpty ? generalShelves.flatMap { model.items(for: $0) } : model.mosaic).map(\.poster))   // MT4-A: con mosaico, solo sus pósters (el muro se vuelve el mosaico)
                    // MO1: la portada es la puerta del mosaico (su chapa dice cuántas piezas trae); sin piezas no promete nada.
                    if !walls.isEmpty, !Self.hide("mosaic") { MosaicCover(posters: walls, memory: model.coverWall, count: MosaicCover.doorEnabled ? model.mosaic.count : 0, settled: !model.isLoading) { model.mode = .mosaic }.perfTag("paraTi.hero").zIndex(1) }   // ds-exception: MT3, al abrirse el mosaico tapa lo de abajo
                    // QV-A (Fernando, 9 dic 2026): «Decide por mí» solo aquí; Inicio es lo tuyo, Explorar lo nuevo (como la TV, D5-A).
                    // DP-C (Fernando, 11 dic 2026: «no arriba perdido»): la primera fila debajo del mosaico, como estaba antes.
                    // «Decide por mí», la única puerta (DE2: antes el dado de la barra y «¿Qué vemos hoy?»). Sin pósters (sin red)
                    // la tarjeta sigue y lo dice (F8); adentro, «Sin conexión · Reintentar».
                    // El mismo abanico que en Inicio (`decideFan`, de lo que alimenta la hoja): una sola puerta, igual en las dos.
                    let fan = model.decideFan(count: DS.ParaTiB.doorFan)
                    if !Self.hide("door"), !fan.isEmpty || !model.showsFirstSkeleton {
                        DecideDoor(posters: Array(fan.prefix(DS.ParaTiB.matchFan)), offline: !env.isOnline, more: Array(fan.dropFirst(DS.ParaTiB.matchFan)), onOpen: onDecide)
                            .modifier(DoorFade())
                    }
                    // «Lo que se ve hoy» (antes «Ahora», que no decía qué era): su flama, qué trae, y el tipo con palabras debajo
                    // (los tres íconos solos no se entendían). Fernando, 30 oct 2026. Sus estantes son subsecciones: a 24 entre sí.
                    VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                    if !generalShelves.isEmpty || model.showsFirstSkeleton {
                        // X1 (Fernando, 13 nov 2026: «está ahí como volando»): el selector en el renglón de su rótulo, a la derecha.
                        Group {
                            if model.hasKindSplit {
                                DSChapterHead(label: CollectionSection.forYou.title, symbol: CollectionSection.forYou.symbol) {
                                    DSKindFilter(kind: Binding(get: { model.kind == KindFilter.all.rawValue ? "" : model.kind },
                                                               set: { new in Task { await model.setKind(new.isEmpty ? KindFilter.all.rawValue : new) } }), chapter: true)
                                }
                            } else {
                                DSChapterHead(label: CollectionSection.forYou.title, symbol: CollectionSection.forYou.symbol)
                            }
                        }
                        .id("ahora")   // `-demo-shelf ahora` baja hasta aquí
                    }
                    if walls.isEmpty, generalShelves.isEmpty, model.showsFirstSkeleton { HeroSkeleton() }   // desde el primer cuadro, mientras llega
                    // Perezosa también por dentro (17 nov 2026): con `VStack` se armaban de golpe todas las filas y sus ~170 pósters
                    // al entrar la primera vez (665 ms trabado); ahora solo las que se ven.
                    ShelfStack(lazy: Self.lazyShelves, spacing: DS.Layout.betweenSubsections) {
                    ForEach(Array(rowShelves.enumerated()), id: \.element.id) { i, plan in
                        if !Self.hide("rows") { shelf(plan, index: i).entrance("shelf:" + plan.id, order: i).id(plan.id).perfTag("paraTi.shelf") }   // entran escalonados
                        if i == 0, !Self.hide("band") { ForYouBand(model: model, plans: generalShelves) }   // EN8: una banda con atmósfera, una por pantalla
                        // «Lo más popular hoy», una franja más (BX, Fernando, 9 nov 2026): después de la segunda, no arriba.
                        // La saga va antes de «Lo más popular hoy» si les toca el mismo estante: así el Top 10 queda entre la saga
                        // y «Llega pronto» (crítica del 4 dic 2026: con pocas filas salían pegadas).
                        if i == min(Self.popularAfter, rowShelves.count) - 1, !Self.hide("popular") { popularToday }
                        if i == min(Self.popularAfter + 1, rowShelves.count - 1), i != min(Self.popularAfter, rowShelves.count) - 1 { HomeRetoma() }   // RU-1: entre filas, nunca pegada a otra entrada
                        // Las entradas de Inicio también aquí (Fernando, 4 dic 2026: «todas en Explorar»), cada una entre filas
                        // normales: nunca dos entradas seguidas.
                    }
                    if generalShelves.isEmpty { popularToday }
                    // Lo nuevo en tus plataformas (TMDB): series con episodios recientes y películas recién llegadas.
                    if !model.newOnPlatforms.isEmpty {
                        // En panorámicas (otro formato: se reconoce sin leerla), con la plataforma en la esquina.
                        Shelf(title: Text("Nuevo en tus plataformas"), eyebrow: Text("Episodios y películas recién llegados")) {
                            ForEach(model.newOnPlatforms) { s in
                                TitleNavigationLink(route: s.route) {
                                    WideCard(art: s.wide, logo: titleName.logo(s.logo, for: s.title, id: s.imdb, kind: s.kind), title: titleName(s.title, id: s.imdb, kind: s.kind), badge: Text(badgeKey(s.reason)),
                                             caption: Self.newCaption(s, reason: Text(badgeKey(s.reason))), platform: s.platformName)   // NM-A: el nombre va sobre el arte; abajo, el dato
                                }
                                .buttonStyle(.plain)
                                .contextMenu { SuggestionActions(suggestion: s) { dismissed in Task { await model.dismiss(dismissed) } } }
                            }
                        }
                        .id("new-on-platforms")   // `-demo-shelf new-on-platforms` baja hasta aquí
                    }
                    }
                    }
                    .modifier(DoorFade())   // lo de abajo del muro se apaga con la puerta (el mosaico solo tiene fondo detrás)
                    if model.needsSources { sourcesFallback }
                }
                .modifier(SectionSpy(section: .forYou, tracker: activeSection))
                // Las colecciones (con su carácter: en carrusel y con peso), justo después de lo general.
                // Plataformas, Estudios, Premios y Por año, juntas y con el mismo aire entre ellas.
                // Cada colección es una sección: 40 entre rótulos (decisión 2, 31 oct 2026).
                if restReady, !Self.hide("rest") { rest }
            }
            .scrollTargetLayout()   // los grupos son destinos de la posición (sin `scrollTargetBehavior`, no cambia cómo se desliza)
            .refreshOrbitHost()   // la luna de tirar para actualizar
            .padding(.top, DS.Layout.screenTop)   // el aire bajo el título (antes `ParaTiView` lo ponía afuera)
            .padding(.bottom, DS.Layout.screenBottom)   // aire bajo la última fila: la barra de pestañas no la tapa
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < DS.Size.barScrollHide } action: { _, top in
            if self.top.value != top { self.top.value = top }
            if !top, !restReady { restReady = true }   // deslizaste: lo de abajo ya hace falta
        }
        // Tirar para actualizar, con la luna de Orbital. MO1: jalar más (desde la portada, arriba del todo) y soltar abre el mosaico.
        // UX1-B (Fer, 11 dic 2026): arriba de todo el borde del sistema no se ve y el título y los botones quedaban sobre pósters
        // claros; una sombra suave los hace legibles sin tapar el muro. Va antes de `orbitalRefreshable` para saber cuánto se
        // jala: al abrir la puerta se apaga, porque el mosaico a pantalla completa no la tiene (si no, la fila de arriba se
        // prendía de golpe al cambiar).
        .overlay(alignment: .top) {
            if !ThisDevice.isMac { TopVeil(top: top) }
        }
        .orbitalRefreshable(beyond: !MosaicCover.doorEnabled || model.mosaic.isEmpty ? nil : DS.ParaTiB.doorPull, onBeyond: { [model] in
            MosaicCover.cameFromMosaic = true
            MosaicHandoff.capture()   // MT4-A
            model.mode = .mosaic
        }) { [model] in await model.refresh() }
        // Lo de arriba ya se ve (o ya no va a llegar): entonces lo de abajo. Al volver del mosaico, de una vez.
        .onChange(of: !generalShelves.isEmpty || (!model.isLoading && !model.lists.isEmpty), initial: true) { _, ready in
            if ready { restReady = true }
        }
        .modifier(TopEdge(top: top))
        // Brincar a una sección: un menú en la barra (marca en cuál estás).
        .toolbar {
            // DE2 (13 nov 2026): sin dado; «Decide por mí» es la tarjeta de Explorar (`DecideDoor`).
            // MO1 (13 nov 2026): el mosaico ya no vive en la barra; su puerta es la portada (`MosaicCover`, con su chapa).
            ToolbarItem(placement: .topBarTrailing) { sectionMenu(proxy) }
            ToolbarItem(placement: .topBarTrailing) { HeaderTrailing() }
        }
        // La Mac: el logo y las pestañas en su renglón, con el índice de secciones y tu perfil (MAC-A).
        .macOwnTopRow { HStack(spacing: DS.Space.s1) { sectionMenu(proxy); ProfileButton() } }   // el menú ya trae su aire (44)

        .navigationDestination(for: PlatformRoute.self) { route in
            if let hub = model.platformHubs.first(where: { $0.brand == route.brand }) { PlatformRankingsView(observer: observer, hub: hub) }
        }
        .navigationDestination(for: CollectionRoute.self) { route in CollectionGridView(collections: collections, route: route) }
        .navigationDestination(item: $demoCollection) { route in CollectionGridView(collections: collections, route: route) }
        .openingTitles(item: $openSaga)
        .task { await collections.model.loadMyList() }
        .holdsMacFocus().task { await env.repisa.loadWeekly() }   // Mac: sin tirones al bajar (`holdsMacFocus`) · «Esta semana» (la tabla, una vez al día)
        // El cambio de turno con Explorar abierto (12:00 y 19:00): Temporada, Para hoy y Descubre traen las del turno nuevo sin
        // salir. Fuera de la lista perezosa, para que corra aunque no se vea ninguna de ellas.
        .task(id: env.repisa.turn?.number) {
            guard env.repisa.turn != nil else { return }
            do { try await Task.sleep(for: .seconds(env.repisa.secondsToTurnEnd + 1)) } catch { return }
            await env.repisa.turnOver()
        }
        .navigationDestination(for: PopularRoute.self) { _ in PopularGridView(model: catalog.model) }
        .task { if catalog.model.popular.isEmpty, !catalog.model.isLoading { await catalog.model.load() } }   // casi siempre ya llegó
        .navigationDestination(for: WeeklyListRoute.self) { route in WeeklyListView(id: route.id) }
        .navigationDestination(for: AllListsRoute.self) { _ in AllListsView() }   // LR-A: «Ver todas las listas»   // «Descubre» por dentro: una lista normal
        .navigationDestination(for: ShelfRoute.self) { route in
            ListGridView(observer: observer, collections: collections, shelfID: route.id)
        }
    }

    /// `-macHide mosaic,door,rows,band,popular,rest` (solo con `-DMAC_DRIVE`): quita partes para buscar qué atrasa al deslizar.
    private static func hide(_ part: String) -> Bool {
        #if MAC_DRIVE
        return (UserDefaults.standard.string(forKey: "macHide") ?? "").split(separator: ",").contains { $0 == part }
        #else
        return false
        #endif
    }

    /// Tras cuántos estantes de «Lo que se ve hoy» va «Lo más popular hoy».
    private static let popularAfter = 2
    /// Tras cuál estante va la saga (el momento va después de «Descubre»).

    /// «Lo más popular hoy» si ya llegó (sin él, la franja no se dibuja vacía).
    @ViewBuilder private var popularToday: some View {
        if !catalog.model.popular.isEmpty { PopularTodayShelf(items: catalog.model.popular).id("popular-today") }   // `-demo-shelf popular-today`
        ComingSoonShelf().id("coming-soon")   // EN5: lo que llega pronto, con «Avísame»
    }

    /// Las tres portadas de cada tarjeta de una fila, sin repetir las de las tarjetas de antes (`CoverSpread`).
    private static func spread<Key: Hashable>(_ keys: [Key], from items: [Key: [Suggestion]]) -> [Key: [String?]] {
        let picked = CoverSpread.pick(keys.map { items[$0] ?? [] }, count: DS.Collections.coversPerCard, id: \.imdb)
        return Dictionary(zip(keys, picked.map { $0.map { Optional($0.poster) } }), uniquingKeysWith: { a, _ in a })
    }

    /// Sin repetir, en el mismo orden.
    private static func distinct(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }

    /// Plataformas, colecciones, premios, años, «Lo que ves» y tus listas: lo de abajo de la portada y lo general. Sin caja
    /// propia: cada grupo es hijo directo de la lista perezosa (el mismo aire entre ellos), para que el índice de arriba salte a
    /// uno que aún no se ha armado (dentro de una caja, `scrollTo` no lo encontraba y «Temporadas» no bajaba).
    @ViewBuilder private var rest: some View {
                    // «Esta semana»: listas famosas que rotan y especiales de temporada (ED-B y ED-C, Fernando, 23 nov 2026).
                    // OE-A (Fernando, 8 dic 2026), igual en la TV: Temporada, Para hoy, Descubre, el momento, «Ver todas las
                    // listas» y Colecciones (con su avance). Ninguna película se repite entre ellas (`RepisaModel.exploreEntries`).
                    ExploreWeekly(section: .season)
                    // SG-E (Fer, 9 dic 2026): la saga salió de Inicio y vive aquí, entre dos listas y lejos del momento.
                    HomeSaga(lead: 0, onOpen: { openSaga = $0 }).id("saga")   // `-demo-shelf saga` baja hasta aquí
                    ExploreWeekly(section: .today)
                    ExploreWeekly(section: .discover).modifier(SectionSpy(section: .weekly, tracker: activeSection))
                    HomeMoment(onShown: { model.noteShown("moment", ids: $0) })   // el momento, después de «Descubre»: lejos de la saga (entre ellas, filas normales)
                    AllListsLink()
                    if collections.model.traktLinked {
                        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                            DSChapterHead(label: Text("Colecciones"), symbol: "books.vertical")
                            CollectionsCardLoader()   // su fila trae su margen: con otro aquí, empezaba más adentro que todo lo demás (22 nov 2026)
                        }
                    }
                    if !model.platformHubs.isEmpty { platforms.modifier(SectionSpy(section: .platforms, tracker: activeSection)) }
                    if collections.model.tmdbReady {
                        studiosSection.modifier(SectionSpy(section: .studios, tracker: activeSection))
                        seasonsSection.modifier(SectionSpy(section: .seasons, tracker: activeSection))
                        genresSection.modifier(SectionSpy(section: .genres, tracker: activeSection))
                    }
                    awards.modifier(SectionSpy(section: .awards, tracker: activeSection))
                    if collections.model.traktLinked { yearsSection.modifier(SectionSpy(section: .years, tracker: activeSection)) }
                    // La puerta de «Lo que ves», al final, justo antes de tus listas (Fernando, 31 oct 2026).
                    if collections.model.traktLinked {
                        WatchingCardLoader().accessibilityIdentifier("paraTi-your-year")
                            .padding(.horizontal, DS.Space.gutter)
                            .modifier(SectionSpy(section: .yourYear, tracker: activeSection))
                    }
                    // Las listas: las tuyas de Trakt y las de tus complementos, con el mismo rótulo.
                    if !traktLists.isEmpty || collections.model.traktLinked {
                        listRows(label: CollectionSection.trakt.title, symbol: CollectionSection.trakt.symbol, cards: traktLists,
                                 create: collections.model.traktLinked ? { naming = true } : nil)
                            .modifier(SectionSpy(section: .trakt, tracker: activeSection))
                            .id("your-lists")   // `-demo-shelf your-lists` baja hasta aquí
                    }
                    if !addonCards.isEmpty {
                        listRows(label: CollectionSection.addons.title, symbol: CollectionSection.addons.symbol, cards: addonCards)
                            .modifier(SectionSpy(section: .addons, tracker: activeSection))
                    }
    }

    // MARK: tus plataformas
    /// Cada plataforma, una tarjeta con su top 3 en abanico; tocarla abre sus rankings.
    private var platforms: some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSChapterHead(label: Text("Plataformas"), symbol: CollectionSection.platforms.symbol)
            CenteredCarousel(items: model.platformHubs, id: \.id, cardWidth: DS.PlatformFan.width) { hub in
                NavigationLink(value: PlatformRoute(brand: hub.brand)) {
                    PlatformFanCard(name: hub.name, logo: hub.logo, posters: model.cover(of: hub).map { Optional($0.poster) },
                                    tint: DS.PlatformTint.color(hub.brand))
                        .cardWeight(DS.PlatformTint.color(hub.brand))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("platform-\(hub.brand)")
                // Su top 3 sale de un estante ya cargado; si no hay (Prime Video salía vacía, 16 nov 2026), pide su ranking.
                .task(id: hub.id) { if model.cover(of: hub).isEmpty { await model.loadRankings(hub) } }
            }
        }
    }

    // MARK: colecciones
    /// Un estudio para la tira (con su id para `ForEach`).
    struct StudioItem { let id: Int; let name: String }

    /// El índice de arriba: salta a cada grupo.
    /// Ir a una sección (el filtro Todo · Películas · Series va arriba de la lista, el mismo de toda la app).
    private func sectionMenu(_ proxy: ScrollViewProxy) -> some View {
        SectionMenu(tracker: activeSection, sections: CollectionSection.allCases.filter(isShown)) { section in
            activeSection.active = section
            jumps += 1
            if restReady { jump.go(section, animation: DS.Motion.base(reduceMotion)) }
            else {
                // Lo de abajo aún no estaba armado: primero se arma y en el siguiente cuadro se salta.
                restReady = true
                Task { @MainActor in jump.go(section, animation: DS.Motion.base(reduceMotion)) }
            }
        }
        .dsFeedback(.selection, trigger: jumps)   // solo al elegir una sección (no en cada una al deslizar)
    }

    private func isShown(_ section: CollectionSection) -> Bool {
        switch section {
        case .forYou: true
        case .weekly: !env.repisa.weekly.isEmpty
        case .trakt: !traktLists.isEmpty || collections.model.traktLinked
        case .addons: !addonCards.isEmpty
        case .platforms: !model.platformHubs.isEmpty
        case .awards: !collections.model.awards.isEmpty
        case .studios, .seasons, .genres: collections.model.tmdbReady
        case .years: collections.model.traktLinked
        case .yourYear: collections.model.traktLinked
        }
    }

    /// Premios: cada uno con su estatuilla al frente, sobre sus tres ganadores más recientes.
    @ViewBuilder private var awards: some View {
        // El mismo orden que la repisa de Colecciones (Óscar, Palma, Ariel…), para que las dos no se contradigan.
        let order = Canon.awardOrder
        let all = collections.model.awards.sorted { (order.firstIndex(of: $0.id) ?? order.count) < (order.firstIndex(of: $1.id) ?? order.count) }
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                DSChapterHead(label: Text("Premios"), symbol: CollectionSection.awards.symbol)
                CenteredCarousel(items: all, id: \.id, cardWidth: DS.PlatformFan.width) { award in
                    NavigationLink(value: CollectionRoute(kind: .award, id: award.id)) { AwardCard(award: award) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("award-\(award.id)")
                }
            }
        }
    }

    /// Estudios: A24, Pixar, Ghibli… cada uno con sus tres películas más vistas y su nombre al frente.
    private var studiosSection: some View {
        let covers = Self.spread(collections.model.studios.map(\.id), from: collections.model.studioItems)
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            DSChapterHead(label: Text("Estudios"), symbol: CollectionSection.studios.symbol)
            CenteredCarousel(items: collections.model.studios.map { StudioItem(id: $0.id, name: $0.name) }, id: \.id, cardWidth: DS.PlatformFan.width) { studio in
                NavigationLink(value: CollectionRoute(kind: .studio, id: String(studio.id))) {
                    CollectionCard(title: Text(verbatim: studio.name), detail: Text("Lo más visto"), name: studio.name,
                                   posters: covers[studio.id] ?? [], tint: DS.Collections.studio, captioned: false) {
                        StudioEmblem(name: studio.name, logo: collections.model.studioLogos[studio.id])
                    }
                }
                .buttonStyle(.plain)
                .task { await collections.model.loadStudio(studio.id) }
            }
        }
    }

    /// Temporadas: la de ahora (o la siguiente en llegar) en grande y, debajo, las próximas de la más cercana a la más lejana,
    /// cada una con sus tres títulos más vistos, su ícono y su nombre al pie y el halo de su color.
    private var seasonsSection: some View {
        let language = env.services.appSettings.uiLanguage
        let countdown = collections.model.seasonCountdown
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            DSChapterHead(label: Text("Temporadas"), symbol: CollectionSection.seasons.symbol)
            if let now = countdown.first {
                NavigationLink(value: CollectionRoute(kind: .season, id: now.season.slug)) {
                    SeasonFeature(slug: now.season.slug, name: Strings.tr(now.season.title, language: language), blurb: Strings.tr(now.season.blurb, language: language),
                                  days: now.days, posters: (collections.model.seasonItems[now.season.slug] ?? []).map(\.poster),
                                  tint: DS.Collections.season(now.season.slug))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, DS.Space.gutter)
                .accessibilityIdentifier("season-now")
                .task { await collections.model.loadSeason(now.season.slug) }
            }
            DSSectionHead(title: Text("Próximas temporadas"), eyebrow: Text("Lo que viene")).padding(.horizontal, DS.Space.gutter)   // D5-B (Fer, 11 dic 2026): subsección de «Temporadas», con su porqué
                .padding(.top, DS.Space.s2)
            // Una línea de tiempo (Fernando, 31 oct 2026, decisión 7A): un punto por temporada con cuánto falta, la línea las une.
            let lastSlug = countdown.last?.season.slug
            let covers = Self.spread(countdown.dropFirst().map(\.season.slug), from: collections.model.seasonItems)
            CenteredCarousel(items: countdown.dropFirst().map { SeasonStop(season: $0.season, days: $0.days) }, id: \.season.slug,
                             cardWidth: DS.PlatformFan.width,
                             header: { AnyView(SeasonTimelineStop(days: $0.days, last: $0.season.slug == lastSlug)) }) { stop in
                let season = stop.season
                let name = Strings.tr(season.title, language: language)
                NavigationLink(value: CollectionRoute(kind: .season, id: season.slug)) {
                    CollectionCard(title: Text(verbatim: name), detail: Text(verbatim: Strings.tr(season.blurb, language: language)), name: name,
                                   posters: covers[season.slug] ?? [],
                                   tint: DS.Collections.season(season.slug), captioned: false) {
                        CollectionIconEmblem(slug: season.slug, name: name)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("season-\(season.slug)")
                .task { await collections.model.loadSeason(season.slug) }
            }
        }
    }

    /// Una temporada de la línea de tiempo y cuántos días faltan.
    private struct SeasonStop { let season: TmdbSeason; let days: Int }

    /// Un grupo de listas («Tus listas» y «De tus complementos»): mosaicos que se deslizan en todas las pantallas.
    @ViewBuilder private func listRows(label: Text, symbol: String, cards: [ListCardItem], create: (() -> Void)? = nil) -> some View {
        listTiles(label: label, symbol: symbol, cards: cards, create: create)
    }

    /// TL-A (Fernando, 23 nov 2026: «ya no puedo ver todas al mismo tiempo… que se vea como un cuadriculado»): todas tus
    /// listas a la vez, en la cuadrícula de Biblioteca (dos columnas en el iPhone, las que quepan con espacio) con portadas en
    /// rectángulo, y «Nueva lista» al final como una más. Antes, una fila que se deslizaba (se veían dos y media).
    private func listTiles(label: Text, symbol: String, cards: [ListCardItem], create: (() -> Void)?) -> some View {
        let columns = DS.Saved.listColumns(forWidth: WindowMetrics.column.width)
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            DSChapterHead(label: label, symbol: symbol)
            LazyVGrid(columns: DS.Fold.grid(columns, spacing: DS.Space.s2),
                      alignment: .leading, spacing: DS.Space.s4) {
                ForEach(cards) { c in
                    if let shelf = c.shelf {
                        NavigationLink(value: shelf) { SavedListTile(name: Text(verbatim: c.name), posters: c.posters, aspect: DS.Saved.gridAspect) }
                            .buttonStyle(.plain).pointerHover(.lift)
                            .accessibilityIdentifier("list-\(c.id)")
                    }
                }
                if let create {
                    Button(action: create) { SavedNewListTile(aspect: DS.Saved.gridAspect) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("list-create")
                }
            }
            .padding(.horizontal, DS.Space.gutter)
        }
    }

    /// Lo mejor del género: el Top 10 del año de cada género (TMDB, por nota), con su ícono y su nombre al pie.
    private var genresSection: some View {
        let language = env.services.appSettings.uiLanguage
        let covers = Self.spread(collections.model.genres.map(\.slug), from: collections.model.genreCharts.mapValues(\.items))
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            DSChapterHead(label: Text("Géneros"), symbol: CollectionSection.genres.symbol)
            CenteredCarousel(items: collections.model.genres, id: \.slug, cardWidth: DS.PlatformFan.width) { genre in
                let name = Strings.tr(genre.title, language: language)
                NavigationLink(value: CollectionRoute(kind: .genre, id: genre.slug)) {
                    CollectionCard(title: Text(verbatim: name), detail: Text("Las mejor calificadas del año"), name: name,
                                   posters: covers[genre.slug] ?? [],
                                   tint: DS.Collections.genre(genre.slug), captioned: false) {
                        CollectionIconEmblem(slug: genre.slug, name: name)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("genre-\(genre.slug)")
                .task { await collections.model.loadGenre(genre.slug) }
            }
        }
    }

    /// Por año: cada año con cuatro de sus películas (las premiadas, y si faltan, lo más popular).
    private var yearsSection: some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSChapterHead(label: Text("Años"), symbol: CollectionSection.years.symbol)
            CenteredCarousel(items: collections.model.years, id: \.self, cardWidth: DS.Collections.yearWidth) { year in
                NavigationLink(value: CollectionRoute(kind: .year, id: String(year))) {
                    YearCard(year: year, posters: collections.model.yearPosters[year] ?? [])
                }
                .buttonStyle(.plain)
                .task { await collections.model.loadYearPosters(year) }
            }
        }
    }

    // MARK: estantes
    private func shelf(_ plan: ShelfPlan, index: Int = 0) -> some View {
        let items = model.items(for: plan)
        // El porqué arriba del título (como una revista).
        return Shelf(title: shelfTitle(plan),
                     route: ShelfRoute(id: plan.id), loading: model.isLoading(shelf: plan) && items.isEmpty, source: Self.shelfSource(plan, console: model.source == .console), eyebrow: shelfMeta(plan)) {
            ForEach(items) { s in
                PlanPoster(suggestion: s, plan: plan, model: model, style: plan.style, badge: model.badges[s.imdb], entrada: ForYouBand.entrada(plan, index: index))
                    .simultaneousGesture(TapGesture().onEnded { Task { await env.services.forYou.noteRelevance { $0.tap() } } })   // RS-A: tocaste una
            }
        }
        // RS-A: la fila se abrió con estos al frente (lo que cabe en pantalla); de aquí sale el uso y la frescura.
        .task(id: items.prefix(DS.ParaTiB.shownForRelevance).map(\.imdb)) {
            let front = Array(items.prefix(DS.ParaTiB.shownForRelevance).map(\.imdb))
            if !front.isEmpty { await env.services.forYou.noteRelevance { $0.show(front) } }
        }
        // Los pósters ya se pidieron al llegar la lista (`ParaTiModel.prefetchPosters`); aquí, los que siguen a la derecha.
        .task(id: items.first?.imdb) { ImagePipeline.shared.prefetchPosters(items.dropFirst(ParaTiModel.prefetchPerShelf).prefix(DS.Size.searchPrefetch).map(\.poster)) }
    }

    /// Sin ninguna fuente tuya: lo que está en tendencia en Trakt y una invitación (un botón, no una tarjeta gris).
    @ViewBuilder private var sourcesFallback: some View {
        if !model.mosaic.isEmpty {
            Shelf(title: Text("En tendencia"), meta: Text("Lo más visto ahora en Trakt")) {
                ForEach(model.mosaic) { s in
                    ShelfPoster(suggestion: s, style: .plain, inList: false) { dismissed in Task { await model.dismiss(dismissed) } }
                }
            }
        }
        DSEmptyState(symbol: "link", title: Text("Conecta Trakt o tu Orbital"),
                     message: Text("Mi lista, tus recomendaciones y el Top 10 de tus plataformas aparecen aquí.")) {
            NavigationLink(value: SettingsRoute()) { Label("Abrir Ajustes", systemImage: "gearshape") }
        }
    }
}

/// Si Explorar está arriba de todo (ver `ListsView.top`).
@MainActor @Observable final class ScrollTop { var value = true }

/// La sombra de arriba, solo arriba de todo: lee `ScrollTop` aquí y no en `ListsView`.
private struct TopVeil: View {
    let top: ScrollTop
    var body: some View { if top.value { DoorVeil() } }
}

/// La orilla del sistema se esconde arriba de todo (ahí la sombra de UX1-B hace su trabajo).
private struct TopEdge: ViewModifier {
    let top: ScrollTop
    func body(content: Content) -> some View { content.scrollEdgeEffectHidden(top.value, for: .top) }
}

/// La sombra de arriba de Explorar (UX1-B), que se apaga mientras la puerta del mosaico se abre.
private struct DoorVeil: View {
    @Environment(RefreshPull.self) private var pull: RefreshPull?

    var body: some View {
        let open = MosaicCover.doorEnabled ? ((pull?.entering ?? false) ? 1 : (pull?.doorProgress ?? 0)) : 0
        ArtVeil(kind: .top, at: 1, strength: .deep)
            .frame(height: DS.ParaTiB.topScrim).ignoresSafeArea(edges: .top).allowsHitTesting(false)
            .opacity(DS.ParaTiB.doorLeft(open))
            // En el iPhone (pantalla completa) las barras del sistema se apagan con la puerta, siguiendo al dedo.
            .onChange(of: open) { _, now in if !TopRow.tabsInLogoRow { DoorBars.set(1 - now) } }
    }
}

/// Lo que va debajo del muro de Explorar se apaga mientras la puerta del mosaico se abre: abajo el muro se desvanece como el
/// mosaico, y detrás del mosaico solo hay fondo (antes se asomaba «Decide por mí» y desaparecía de golpe al cambiar).
private struct DoorFade: ViewModifier {
    @Environment(RefreshPull.self) private var pull: RefreshPull?

    func body(content: Content) -> some View {
        if !MosaicCover.doorEnabled { content } else {
            content.opacity(DS.ParaTiB.doorLeft((pull?.entering ?? false) ? 1 : (pull?.doorProgress ?? 0)))
        }
    }
}
