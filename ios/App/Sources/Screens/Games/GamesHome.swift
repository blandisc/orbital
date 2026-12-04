import OrbitalCore
import SwiftUI

/// La portada de Juegos (GL1 + HR1 + IC2, 30 nov 2026; PJ-A, 2 dic 2026, Canvas 9tv4HjKMr9KTMten1XGyTm): arriba, a sangre, el
/// arte ancho del último juego con su logo (se desliza entre los tres últimos) y «Jugar aquí» o «Se juega en la TV»; luego
/// «Seguir jugando», «En tu iPhone» y «En la TV» sin repetir lo de arriba; luego «Favoritos» y «Elegir por mí» en dos renglones y al final la tira de consolas (QJ-D). Al bajar, la barra de vidrio dice «Juegos».
/// Arriba a la derecha, como Inicio: tus juegos en el iPhone y tu foto (EJ-B).
struct GamesHome: View {
    let open: (GameRoute) -> Void
    /// Todos tus juegos con un filtro (Favoritos).
    var openAll: (GamesAllRoute) -> Void = { _ in }
    /// Tus juegos en el iPhone (su renglón, cuando no sale la fila «En tu iPhone»).
    var openPhone: () -> Void = {}
    @Environment(GamesCatalog.self) private var catalog
    @Environment(AppEnvironment.self) private var env
    @Environment(\.colorScheme) private var scheme
    @State private var playing: GameItem?
    /// Ya bajaste más allá de la portada: la barra se pone de vidrio y dice «Juegos».
    @State private var scrolled = false

    var body: some View {
        let hero = heroGames
        let sides = twoSides && !hero.games.isEmpty
        HStack(spacing: 0) {
        if sides {
            // JH-A (Fernando, 1 dic 2026): acostado, tu juego a la izquierda a todo lo alto y las filas a la derecha; en el Duo
            // abierto cada lado cae en una mitad.
            // Hasta arriba y la orilla, pero no bajo la barra de pestañas: acostado en el Duo la tarjeta y sus puntos quedaban
            // debajo de ella (Fernando, 2 dic 2026: «en el Duo abierto y horizontal no se ve bien»).
            GeometryReader { geo in
                GamesHero(games: hero.games, firstTime: hero.firstTime, open: open, side: true, sideSize: geo.size) { playing = $0 }
            }
            .frame(width: WindowMetrics.column.width / 2)
            .ignoresSafeArea(edges: [.top, .leading])
        }
        ScrollView {
            if catalog.games.isEmpty, catalog.loading {
                DSLoadingState().padding(.top, DS.Space.s16)
            } else if catalog.games.isEmpty {
                DSEmptyState(symbol: "tv", title: Text("Tus juegos viven en la TV"),
                             message: Text("Prende Orbital en la TV y conéctate a la misma wifi para ver tu catálogo.")) {
                    Button("Buscar de nuevo") {
                        if Demo.has("-demo-games") { catalog.reachable = true; catalog.games = GamesCatalog.demo().games }
                        else { Task { await catalog.load(from: env.services.orbital) } }
                    }
                }
                .padding(.top, DS.Space.s16)
            } else {
                VStack(alignment: .leading, spacing: DS.Layout.betweenSections) {
                    if !hero.games.isEmpty && !sides {
                        GamesHero(games: hero.games, firstTime: hero.firstTime, open: open) { playing = $0 }
                    }
                    if !catalog.reachable {
                        // Un problema trae su arreglo: «Reintentar» vuelve a preguntarle a la TV.
                        DSProblem(title: Text("La TV no responde"),
                                  detail: Text("Juegas lo que ya está en tu iPhone. Tus partidas se mandan al volver a casa."), symbol: "tv") {
                            Button("Reintentar", systemImage: "arrow.clockwise") {
                                Task { await catalog.load(from: env.services.orbital) }
                            }
                            .dsProblemFix(primary: true)
                            .disabled(catalog.loading)
                        }
                        .padding(.horizontal, DS.Space.gutter)
                    }
                    // JP-A (Fernando, 1 dic 2026; Canvas https://claude.ai/artifact/3AT54TQeaSUSzAgvzed2gS): tu juego al frente y
                    // filas por estado, como las consolas: Seguir jugando, Bajando (con su avance), En tu iPhone y En la TV.
                    // «Bajando» y «En tu iPhone» abren Descargas; las consolas quedan al final, como atajo.
                    let more = Array(catalog.recent.dropFirst(hero.firstTime ? 0 : hero.games.count))
                    // PJ-A (Fernando, 2 dic 2026: «vamos con tu recomendación»): cada juego sale una sola vez. Lo que ya está
                    // arriba (la portada y «Seguir jugando») no se repite en las filas de abajo.
                    let shown = Set((hero.games + more).map(\.id))
                    if !more.isEmpty {
                        strip {
                            DSSectionHead(title: Text("Seguir jugando"), eyebrow: Text("Lo que jugaste estos días"))
                        } content: {
                            ForEach(more) { game in
                                NavigationLink(value: GameRoute(id: game.id)) { GameRecentCover(game: game).frame(width: DS.Games.wideWidth) }.buttonStyle(.plain)
                            }
                        }
                    }
                    // DS-A (Fernando, 2 dic 2026): «Bajando» y «En tu iPhone» eran dos filas que abrían la misma página y el juego
                    // brincaba de una a otra al terminar. Ahora es una: lo que baja va al frente con su círculo y ahí se queda.
                    let phone = (catalog.downloading + GameOrder.recent.apply(catalog.onPhone)).filter { !shown.contains($0.id) }
                    if !phone.isEmpty {
                        strip {
                            downloadsHead(count: catalog.downloading.count + catalog.onPhone.count, downloading: catalog.downloading.filter { !$0.shelf.halted }.count)   // lo detenido no «baja»
                        } content: {
                            ForEach(phone) { game in
                                NavigationLink(value: GameRoute(id: game.id)) { GameBox(game: game, slot: GameBox.slot(phone)).frame(width: DS.Games.boxWidth) }.buttonStyle(.plain)
                            }
                        }
                    }
                    let tv = Array(GameOrder.recent.apply(catalog.visible.filter { $0.place == .tv && !shown.contains($0.id) }).prefix(DS.Games.tvRow))
                    if !tv.isEmpty {
                        strip {
                            DSSectionHead(title: Text("En la TV"), eyebrow: Text("Bájalos o juégalos allá"))
                        } content: {
                            ForEach(tv) { game in
                                NavigationLink(value: GameRoute(id: game.id)) { GameBox(game: game, slot: GameBox.slot(tv)).frame(width: DS.Games.boxWidth) }.buttonStyle(.plain)
                            }
                        }
                    }
                    shortcuts(phoneRow: phone.isEmpty)
                    consoles
                }
                .padding(.top, hero.games.isEmpty || sides ? DS.Layout.screenTop : 0)
                .padding(.bottom, DS.Layout.screenBottom)
            }
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > DS.Games.heroTitleAfter } action: { _, now in scrolled = now }
        // Acostado con dos lados no hay vidrio (cortaba la tarjeta de la izquierda): sin esto las filas pasaban por debajo de
        // ⬇︎ ⤮ ⚙︎ y se leían encimadas (Duo abierto, 2 dic 2026). Ahora lo que sube se tapa a la altura de la barra, solo en la
        // columna de las filas.
        .scrollEdgeEffectStyle(sides ? .hard : .automatic, for: .top)
        }
        .background(Backdrop())
        .orbitalRefreshable { if !Demo.has("-demo-games") { await catalog.load(from: env.services.orbital) } }
        // Con portada, el arte llega hasta arriba y la barra flota encima (como la ficha); al bajar, el vidrio y «Juegos».
        // Acostado con dos lados, sin título ni vidrio: centrado caía en el pliegue del Duo y el vidrio cortaba la tarjeta de la
        // izquierda (Fernando, 2 dic 2026). La pestaña ya dice «Juegos».
        .dsTabTitle(TopRow.tabsInLogoRow || sides || (!hero.games.isEmpty && !scrolled) ? "" : "Juegos")   // en el Duo, a la izquierda: centrado caía en el pliegue
        .toolbarTitleDisplayMode(TopRow.tabsInLogoRow || !hero.games.isEmpty ? .inline : .inlineLarge)   // como Buscar: el título en el renglón de los botones, sin un renglón vacío arriba
        .toolbarBackground((hero.games.isEmpty || scrolled) && !sides ? .automatic : .hidden, for: .navigationBar)
        .toolbar {
            // EJ-B (Fernando, 3 dic 2026): como Inicio, tu foto, que abre Ajustes (ahí viven los de juegos, AJ-A). Tus juegos en
            // el iPhone ya no van aquí arriba (Fernando, 4 dic 2026: «hay que ponerlo abajo en el cuerpo principal»): los abre el
            // encabezado de «En tu iPhone» o, si esa fila no sale, su renglón junto a «Favoritos» (DJ-A: siempre a un toque).
            ToolbarItem(placement: .topBarTrailing) { ProfileButton().buttonStyle(.plain).foregroundStyle(DS.text).fixedSize() }
        }
        .fullScreenCover(item: $playing) { game in
            GameLaunchView(game: game) { _ in playing = nil }.environment(env).environment(catalog).duoBars()
        }
    }

    /// Los tres últimos que jugaste; sin historia, uno de los que ya están en el iPhone «Para empezar».
    private var heroGames: (games: [GameItem], firstTime: Bool) {
        let recent = Array(catalog.recent.prefix(DS.Games.heroCount))
        if !recent.isEmpty { return (recent, false) }
        let ready = GameOrder.recent.apply(catalog.onPhone.filter(\.playable)).prefix(1)
        if !ready.isEmpty { return (Array(ready), true) }
        // Sin nada jugado ni bajado: un juego destacado de tu TV (con su fondo), para empezar por algo.
        return (Array(catalog.visible.filter { $0.place == .tv && $0.playable && $0.art.hero != nil }.prefix(1)), true)
    }

    /// Acostado en un iPhone: dos lados (JH-A). En el Duo abierto, no (Fernando, 4 dic 2026: «que en modo abierto acostado se
    /// vea igual que las otras pantallas, una sola columna que se hace ancha y no dos»): como Inicio, la portada de orilla a
    /// orilla arriba y las filas debajo (abierto o a medio abrir, de pie o acostado).
    private var twoSides: Bool { WindowMetrics.column.width > WindowMetrics.column.height && !WindowMetrics.duoInner }

    /// Lo que dice el renglón de tus juegos en el iPhone: lo que baja, cuántos hay o qué se hace para tener alguno.
    private var phoneDetail: Text {
        let downloading = catalog.downloading.filter { !$0.shelf.halted }.count
        if downloading > 0 { return Text("\(downloading) bajando") }
        if !catalog.onPhone.isEmpty { return GameConsole.countText(catalog.onPhone.count) }
        return Text("Baja uno de la TV y juégalo sin ella")
    }

    /// «Elegir por mí»: uno de los que se juegan aquí.
    private var pickable: [GameItem] { catalog.onPhone.filter(\.playable) }

    /// El encabezado de «En tu iPhone» (DS-A): abre la página de tus juegos en el iPhone; si algo baja, lo dice arriba.
    private func downloadsHead(count: Int, downloading: Int) -> some View {
        NavigationLink(value: GamesPhoneRoute()) {
            DSSectionHead(title: Text("En tu iPhone"), count: count, chevron: true,
                          eyebrow: downloading > 0 ? Text("\(downloading) bajando") : Text("Juegas sin la TV"))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("games-on-phone")
    }

    /// Un encabezado y su tira que se desliza de orilla a orilla (en el Duo abierto sigue a la derecha, más allá del pliegue).
    private func strip<Head: View, Content: View>(@ViewBuilder head: () -> Head, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            head().padding(.horizontal, DS.Space.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: DS.Space.s2) { content() }.scrollTargetLayout()
            }
            .rowEdge(.bleeds)   // lo que crece al picarlo no se corta en la orilla del listón
            .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .pagingArrows()   // C4: ‹ › con el puntero
            .edgeBump()
        }
    }

    /// QJ-D (Fernando, 3 dic 2026: «en tus consolas quiero que nada más salgan consolas. Lo de favoritos y elegir para mí,
    /// ponlo en otro lugar»): dos renglones propios antes de las consolas. Abren algo (no repiten juegos de arriba, PJ-A).
    /// `phoneRow`: la fila «En tu iPhone» no salió (nada bajado o ya está todo arriba), así que tus juegos en el iPhone van
    /// aquí, en su renglón: se llega a un toque haya algo o no (DJ-A), sin un botón arriba (4 dic 2026).
    @ViewBuilder private func shortcuts(phoneRow: Bool) -> some View {
        if phoneRow || !catalog.favorites.isEmpty || !pickable.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if phoneRow {
                    DSRow(title: Text("Juegos en tu iPhone"), detail: phoneDetail, symbol: "arrow.down.circle", tint: DS.accent,
                          accessory: .chevron) { openPhone() }
                        .accessibilityIdentifier("games-downloads")
                }
                if !catalog.favorites.isEmpty {
                    DSRow(title: Text("Favoritos"), detail: GameConsole.countText(catalog.favorites.count), symbol: DS.Favorites.symbolFilled,
                          tint: DS.Favorites.filled, accessory: .chevron) { openAll(GamesAllRoute(filter: .favorites)) }
                        .accessibilityIdentifier("games-favorites")
                }
                if !pickable.isEmpty {
                    DSRow(title: Text("Elegir por mí"), detail: Text("Uno de tu iPhone"), symbol: DS.Symbol.shuffle, tint: DS.accent,
                          accessory: .chevron) { if let game = pickable.randomElement() { open(GameRoute(id: game.id)) } }
                        .accessibilityIdentifier("games-pick")
                }
            }
            .padding(.horizontal, DS.Space.gutter)
            .frame(maxWidth: DS.Fold.splits ? DS.Fold.half : DS.TitleAction.wideReading, alignment: .leading)
        }
    }

    /// «Tus consolas» (IC2): la foto de cada consola, como la TV; la más jugada primero. Solo consolas (QJ-D).
    private var consoles: some View {
        strip {
            DSSectionHead(title: Text("Tus consolas"), eyebrow: Text("Todo lo que vive en la TV"))
        } content: {
            ForEach(catalog.consolesByPlay) { console in
                NavigationLink(value: GameConsoleRoute(console: console)) {
                    ConsoleDoor(console: console, games: catalog.games(of: console), compact: true)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// La portada (HR1): el arte ancho a sangre de tus últimos juegos, uno por página, con su logo, dónde y cuánto lo jugaste y
/// «Jugar». Lo que solo corre en la TV lo dice en lugar del botón.
private struct GamesHero: View {
    let games: [GameItem]
    let firstTime: Bool
    let open: (GameRoute) -> Void
    /// JH-A: a la izquierda, a todo lo alto (acostado).
    var side = false
    /// Acostado: lo que mide su lado, sin la barra de pestañas.
    var sideSize: CGSize? = nil
    let play: (GameItem) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var slot: Int?

    var body: some View {
        let index = min(slot ?? 0, max(0, games.count - 1))
        ScrollView(.horizontal, showsIndicators: false) {   // recorta: carrusel de página completa (lo de al lado no debe asomar) · sin flechas: página completa, como Inicio
            LazyHStack(spacing: 0) {
                ForEach(Array(games.enumerated()), id: \.element.id) { i, game in
                    GamesHeroSlide(game: game, firstTime: firstTime, aspect: aspect, side: side, open: open, play: play)
                        .containerRelativeFrame(.horizontal).id(i)   // ds-exception: mide el carrusel (ya del ancho de la página), como Inicio
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $slot)
        .overlay(alignment: .bottom) {
            PageDots(count: games.count, index: index).padding(.bottom, DS.Space.s2).allowsHitTesting(false)
        }
        // En oscuro el arte se funde con el fondo y sube detrás de la barra; en claro es una tarjeta.
        .ignoresSafeArea(edges: scheme == .dark ? .top : [])
        .dsFeedback(.selection, trigger: slot) { old, _ in old != nil }
        .accessibilityIdentifier("games-hero")
    }

    /// En el Duo abierto, de orilla a orilla y más bajo (deja ver «En tu iPhone»); si no, el alto de la portada de Inicio.
    /// De pie, la portada termina antes del pliegue, como Inicio: «Jugar» queda arriba y «En tu iPhone» se ve abajo (revisión de
    /// producto, 30 nov 2026: llenaba la pantalla y «Jugar» quedaba bajo la barra).
    private var aspect: CGFloat {
        if side, let size = sideSize, size.height > 0 { return size.width / size.height }
        if side { return (WindowMetrics.column.width / 2) / max(1, WindowMetrics.column.height) }
        if HomeBoard.duo { return HomeBoard.duoHeroAspect }
        if WindowMetrics.foldAcross { return WindowMetrics.column.width / max(1, WindowMetrics.duoFoldTop - DS.TitleAction.duoFoldAir - DS.Size.touchTarget) }   // menos los puntos de abajo
        return DS.HomeHero.current
    }
}

private struct GamesHeroSlide: View {
    let game: GameItem
    let firstTime: Bool
    let aspect: CGFloat
    var side = false
    let open: (GameRoute) -> Void
    let play: (GameItem) -> Void
    @Environment(GamesCatalog.self) private var catalog

    var body: some View {
        let art = (game.art.hero ?? game.art.cover)?.absoluteString
        BleedArt(url: art, title: game.title, aspect: aspect, fallback: game.art.cover?.absoluteString, missingSymbol: DS.Symbol.missingGame) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Eyebrow(text: firstTime ? (game.place == .tv ? Text("De tu TV") : Text("Para empezar")) : Text("Lo último que jugaste"), onArt: true)   // DS-B: «Seguir jugando» es la fila de abajo
                    TitleLogo(url: game.art.logo?.absoluteString, title: game.title, size: .hero)
                    DataLine(parts: game.heroData, color: DS.onArtSecondary)
                    if game.shelf == .saveNeedsLook {   // PJ-A: el juego ya no sale también abajo; su aviso va aquí
                        Label("Revisa tu partida", systemImage: "arrow.triangle.2.circlepath").recipe(.label, color: DS.warning)
                            .accessibilityIdentifier("games-hero-save")
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: Text("Ver ficha")) { open(GameRoute(id: game.id)) }
                HeroActions {
                    if game.place == .phone, game.playable {
                        WithArtColors(url: art) { colors in
                            Button { play(game) } label: { Label("Jugar aquí", systemImage: "play.fill").lineLimit(1).minimumScaleFactor(DS.Games.factShrink) }   // PJ-A: dice dónde
                                .dsArtButton(colors)
                                .accessibilityIdentifier("games-hero-play")
                        }
                    } else if game.shelf == .canDownload {   // la que falló no ofrece «Bajar» como si nunca se hubiera bajado
                        // PJ4-A (Fernando, 30 nov 2026): lo que se puede bajar lo ofrece aquí mismo; si no cabe, la ficha lo
                        // dice con «Ver qué quitar».
                        WithArtColors(url: art) { colors in
                            Button { download() } label: {
                                Label("Bajar de la TV · \(game.sizeText)", systemImage: "arrow.down.circle").lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
                            }
                            .dsArtButton(colors)
                            .accessibilityIdentifier("games-hero-download")
                        }
                    } else {
                        // EJ-A: lo que está pasando, con las mismas palabras de su caja («En pausa · 42 %», no «Bajando»).
                        heroState.recipe(.label, color: DS.onArtSecondary)
                            .accessibilityIdentifier("games-hero-state")
                    }
                    // JP-A: la ficha a un toque, junto a «Jugar» (como «Información» en la portada de una consola).
                    DSIconButton(symbol: "info.circle", label: "Ficha", size: .large) { open(GameRoute(id: game.id)) }
                        .accessibilityIdentifier("games-hero-info")
                }
            }
            .dsChromeType()
            .accessibilityShowsLargeContentViewer()
            .frame(maxWidth: HomeBoard.duo && !side ? HomeBoard.duoHalfContent : nil, alignment: .leading)   // el Duo abierto: el texto y «Jugar» en la mitad izquierda
            .padding(.bottom, DS.Space.s6)
        }
        .contentShape(Rectangle())
        .onTapGesture { open(GameRoute(id: game.id)) }
    }

    /// La línea de la portada cuando no hay botón: cómo va la bajada, que falló o que todavía no corre aquí.
    private var heroState: Label<Text, Image> {
        let state = game.shelf
        let n = Int((state.fraction ?? 0) * 100)
        return switch state {
        case .downloading: Label { Text("Bajando al iPhone · \(n)\u{00A0}%") } icon: { Image(systemName: "arrow.down.circle") }
        case .preparing: Label("La TV está preparando el juego", systemImage: "hourglass")
        case .paused: Label { Text("En pausa · \(n)\u{00A0}%") } icon: { Image(systemName: "pause.circle") }
        case .waitsWifi: Label { Text("Sigue al tener wifi · \(n)\u{00A0}%") } icon: { Image(systemName: "wifi") }
        case .offline: Label { Text("Sin red · \(n)\u{00A0}%") } icon: { Image(systemName: "wifi.slash") }
        case .failed: Label("No se pudo bajar · ve la ficha", systemImage: "exclamationmark.circle")
        case .notYet: Label("Todavía no corre en el iPhone", systemImage: "nosign")
        case .tvOnly, .canDownload, .ready, .saveNeedsLook: Label("Se juega en la TV", systemImage: "tv")
        }
    }

    private func download() {
        // Sin lugar, o con datos (la ficha pregunta si esperar la wifi): a la ficha.
        if game.neededGigabytes > Double(catalog.freeGigabytes) || GameDownloads.onCellular { open(GameRoute(id: game.id)); return }
        catalog.perform(.bajar, game.id)
    }
}

struct GamesPhoneRoute: Hashable {}

/// Descargas de juegos (Fernando, 1 dic 2026: «un solo lugar con todo lo que se baja»): lo que va bajando con su avance y su
/// velocidad, lo que ya está en tu iPhone (con sus extras, como la TV) y, al final, lo que se puede bajar con su tamaño. Se
/// abre desde la portada de Juegos.
struct GamesPhoneView: View {
    @Environment(GamesCatalog.self) private var catalog
    @Environment(AppEnvironment.self) private var env
    /// QJ-A (Fernando, 3 dic 2026: «en juegos descargados que también le puedas dar como a la derecha para eliminarlo»): el
    /// juego que deslizaste para quitar; se pregunta antes, porque volver a bajarlo tarda.
    @State private var removing: GameItem?

    var body: some View {
        let downloading = catalog.downloading + catalog.preparing.filter { $0.place != .phone }   // Switch: lo que tu Mac prepara
        let here = GameOrder.recent.apply(catalog.onPhone)
        let cloud = catalog.games.filter { $0.place == .tv && $0.downloadable && $0.playable }
        ScrollView {
            Group {
                if DS.Fold.splits && !cloud.isEmpty {
                    // A medio abrir y acostado, una mitad cada uno (como Descargas): a la izquierda lo tuyo, a la derecha lo que
                    // se puede bajar; el pliegue cae entre las dos.
                    FoldHalves(splits: true, alignment: .top) {
                        mine(here: here, downloading: downloading)
                    } trailing: {
                        section(Text("Para bajar"), eyebrow: Text("Viven en la TV"), cloud)
                    }
                } else {
                    VStack(alignment: .leading, spacing: DS.Layout.betweenSections) {
                        mine(here: here, downloading: downloading)
                        if !cloud.isEmpty { section(Text("Para bajar"), eyebrow: Text("Viven en la TV"), cloud) }
                    }
                    // Una lista se lee en una columna: en pantallas anchas (el Duo abierto, el iPad) al centro, como Descargas
                    // (Fernando, 4 dic 2026, del Duo abierto y acostado: «no se ve muy bien»; iba pegada a la izquierda).
                    .frame(maxWidth: DS.TitleAction.wideReading)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, DS.Space.gutter)
            .padding(.top, DS.Layout.screenTop)
            .padding(.bottom, DS.Layout.screenBottom)
            .overlay(alignment: .top) {
                if downloading.isEmpty, here.isEmpty, cloud.isEmpty {
                    DSEmptyState(symbol: "arrow.down.circle", title: Text("Nada bajado todavía"),
                                 message: Text("En la ficha de un juego, «Bajar de la TV»."), fills: false)
                        .padding(.top, DS.Layout.screenTop)
                }
            }
        }
        .swipesRows()
        .background(Backdrop())
        .dsInlineTitle("Juegos en tu iPhone")   // DS-C: «Descargas» ya es la de Biblioteca (películas y series)
        .dsConfirm(askTitle(removing), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Quitar del iPhone", role: .destructive) { if let game = removing { catalog.perform(.quitar, game.id) }; removing = nil }
            Button("Dejarlo", role: .cancel) { removing = nil }
        } message: {
            askDetail(removing)
        }
    }

    /// La misma pregunta que la ficha («Quitar del iPhone»).
    private func askTitle(_ game: GameItem?) -> Text {
        guard let game else { return Text(verbatim: "") }
        return Text("¿Quitar \(game.title) del iPhone?")
    }

    private func askDetail(_ game: GameItem?) -> Text {
        guard let game else { return Text(verbatim: "") }
        return Text("Liberas \(game.sizeText). Tu partida se queda en la TV; para volver a jugar aquí hay que bajarlo otra vez.")
    }

    /// Lo tuyo: el espacio (como Descargas, por consola en su color), lo que baja y lo que ya está aquí.
    @ViewBuilder private func mine(here: [GameItem], downloading: [GameItem]) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.betweenSections) {
            if !here.isEmpty { storage(here) }
            if !downloading.isEmpty { section(Text("Bajando"), eyebrow: nil, downloading) }
            if !here.isEmpty { section(Text("En tu iPhone"), eyebrow: Text("Juegas sin la TV"), here) }
        }
    }

    /// La barra de espacio de Descargas (`StorageBar`): tus juegos por consola, cada una en su color (las tres que más
    /// ocupan; el resto, «Otras consolas»), lo de las otras apps y lo libre.
    private func storage(_ here: [GameItem]) -> some View {
        let gb: Double = 1_000_000_000
        let byConsole = Dictionary(grouping: here, by: \.console.id).map { (id: $0.key, console: $0.value[0].console, bytes: $0.value.reduce(0) { $0 + $1.gigabytes }) }
            .sorted { $0.bytes > $1.bytes }
        var parts = byConsole.prefix(DS.Games.storageConsoles).map {
            StorageBar.Part(id: $0.id, label: Text($0.console.name), bytes: Int64($0.bytes * gb), color: DS.Games.ConsoleTint.color($0.id))
        }
        let rest = byConsole.dropFirst(DS.Games.storageConsoles).reduce(0) { $0 + $1.bytes }
        if rest > 0 { parts.append(.init(id: "otras", label: Text("Otras consolas"), bytes: Int64(rest * gb), color: DS.accent)) }
        let free = Int64(catalog.freeGigabytes) * Int64(gb)
        let total = catalog.live ? DiskSpace.totalBytes() : DS.Games.demoDiskBytes
        return StorageBar(parts: parts, free: free, total: total, format: { ByteSize.text($0, locale: env.uiLocale) }, used: { Text("Tus juegos usan \($0)") })
            .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s4)
            .dsCard(.card)
            .accessibilityIdentifier("games-phone-storage")
    }

    private func section(_ title: Text, eyebrow: Text?, _ games: [GameItem]) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSSectionHead(title: title, count: games.count, eyebrow: eyebrow)
            VStack(alignment: .leading, spacing: DS.Space.s2) { ForEach(games) { row($0) } }
        }
    }

    private func row(_ game: GameItem) -> some View {
        NavigationLink(value: GameRoute(id: game.id)) {
            HStack(spacing: DS.Space.s2) {
                GameArt(title: game.title, url: game.art.cover, showsTitle: false, whole: true, maxPoints: DS.Games.boxArtPoints)
                    .frame(width: DS.Games.listCover, height: DS.Games.listCover / game.console.boxAspect)
                    .clipShape(.rect(cornerRadius: DS.Radius.xs, style: .continuous))
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(game.title).recipe(.labelLarge, color: DS.text).lineLimit(2)
                    if game.prep != nil, game.place != .phone {
                        SwitchPrepProgress(game: game, reachable: catalog.reachable)
                    } else if case .downloading(let done) = game.place {
                        DSProgress(fraction: done)
                        game.downloadLine(speed: catalog.speeds[game.id]).recipe(.footnote, color: DS.textMuted)
                    } else {
                        game.listDetail.recipe(.footnote, color: DS.textMuted).lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
                    }
                    if let extras = GameDetailView.extrasText(game) {
                        extras.recipe(.footnote, color: DS.textMuted)   // DLC y expansiones, con las palabras de la TV
                    }
                }
                Spacer(minLength: DS.Space.s2)
                trailing(game)
            }
            .padding(DS.Space.s2)
            .frame(minHeight: DS.Size.touchTarget)
            .dsCard(.row, translucent: true)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .contain)
        // QJ-A: deslizar a la izquierda para quitarlo (iOS 27); en iOS 26, al mantener el dedo. La misma pregunta que la ficha.
        .contextMenu { if catalog.removable(game) { Button("Quitar del iPhone", systemImage: "trash", role: .destructive) { removing = game } } }
        .swipeActions {
            if catalog.removable(game) {
                Button("Quitar", systemImage: "trash", role: .destructive) { removing = game }.tint(DS.danger)
            }
        }
        .accessibilityAction(named: Text("Quitar del iPhone")) { if catalog.removable(game) { removing = game } }
    }

    /// Lo que baja se pausa o se reanuda ahí mismo (con tu TV de verdad); lo demás dice dónde está.
    @ViewBuilder private func trailing(_ game: GameItem) -> some View {
        if case .downloading = game.place, catalog.live, game.downloadNote != "preparando" {
            if game.downloadStopped {
                DSIconButton(symbol: "arrow.down", label: "Reanudar", size: .regular, steady: true) { catalog.perform(.seguir, game.id) }
            } else {
                DSIconButton(symbol: "pause.fill", label: "Pausar", size: .regular, steady: true) { catalog.perform(.pausa, game.id) }
            }
        } else {
            GamePlaceGlyph(game: game)
        }
    }
}

/// Cómo está un juego, en la esquina de su caja (EJ-A, Fernando 2 dic 2026): un círculo, el mismo anillo de las descargas de
/// películas. Se llena mientras baja (turquesa, con cuánto lleva); ámbar si está quieto (en pausa, esperando wifi, sin red) o
/// si tu partida pide verla; rojo si la bajada falló; lleno con ✓ si ya está en tu iPhone; vacío con ↓ si se puede bajar; y
/// la TV si solo vive allá. El motivo exacto y qué hacer siguen en la ficha. Siempre sobre su disco oscuro: se lee sobre
/// cualquier arte.
struct GamePlaceGlyph: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let game: GameItem

    var body: some View {
        let state = game.shelf
        disc(state)   // PE-A: también lo que todavía no corre aquí: «Solo en la TV», con la tele
    }

    private func disc(_ state: GameShelfState) -> some View {
        ZStack {
            // Ya en tu iPhone: un disco verde lleno con la palomita gruesa (Fernando, 3 dic 2026: «estilízalo más»), no el
            // anillo con una palomita delgada.
            Circle().fill(state == .ready ? DS.success : DS.scrimStrong)
            if let ring = ring(state) {
                DownloadRing(fraction: ring.fraction, tint: ring.tint, lineWidth: DS.Games.stateRingLine)
                    .padding(DS.Games.stateRingLine / 2)
                    .accessibilityHidden(true)
            }
            center(state)
        }
        .frame(width: DS.Games.stateRing, height: DS.Games.stateRing)
        .environment(\.colorScheme, .dark)   // siempre sobre el disco oscuro: los colores de la sala, en los dos modos
        .dsChromeType()
        .accessibilityElement()
        .accessibilityLabel(GameBox.stateText(state, game: game))
        .accessibilityIdentifier("game-state-" + game.id)
        // JD-A (Fernando, 3 dic 2026): al terminar de bajar, el anillo se cierra y el número se vuelve palomita, en la misma caja.
        .animation(DS.Motion.grow(reduceMotion), value: state)
    }

    private func ring(_ state: GameShelfState) -> (fraction: Double, tint: Color)? {
        switch state {
        case .downloading(let d): (d, DS.accent)
        case .paused(let d), .waitsWifi(let d), .offline(let d): (d, DS.warning)
        case .failed: (1, DS.danger)
        case .ready: nil   // el disco ya va lleno de verde
        case .saveNeedsLook: (1, DS.warning)
        case .canDownload, .preparing, .tvOnly, .notYet: nil   // sin avance no hay anillo: un anillo en cero deja un puntito suelto
        }
    }

    @ViewBuilder private func center(_ state: GameShelfState) -> some View {
        switch state {
        case .downloading(let d):
            Text(verbatim: "\(Int(d * 100))").font(DS.TextRecipe.data.font).monospacedDigit().minimumScaleFactor(DS.Games.stateRingDigitsScale)
                .foregroundStyle(DS.paper)
        case .tvOnly, .notYet: glyph("tv", DS.textMuted)
        case .preparing: glyph("hourglass", DS.paper)
        case .paused: glyph("pause.fill", DS.warning)
        case .waitsWifi: glyph("wifi", DS.warning)
        case .offline: glyph("wifi.slash", DS.warning)
        case .failed: glyph("exclamationmark", DS.danger)
        case .ready:
            Image(systemName: "checkmark").font(DS.styled(.footnote).weight(DS.Weight.bold)).foregroundStyle(DS.paper)
        case .saveNeedsLook: glyph("arrow.triangle.2.circlepath", DS.warning)
        case .canDownload: glyph("arrow.down", DS.paper)
        }
    }

    private func glyph(_ symbol: String, _ tint: Color) -> some View {
        Image(systemName: symbol).font(DS.TextRecipe.data.font).foregroundStyle(tint)
    }
}

extension GamesCatalog {
    /// Tus consolas, la más jugada primero (IC2).
    var consolesByPlay: [GameConsole] {
        consoles.sorted { a, b in
            games(of: a).reduce(0) { $0 + $1.minutesPlayed } > games(of: b).reduce(0) { $0 + $1.minutesPlayed }
        }
    }
}

extension GameItem {
    /// La línea de la portada: «Switch · Hoy · 9 h 40 min jugadas».
    var heroData: [String] {
        var parts = [String(localized: console.dataName)]
        if let days = lastPlayedDays {
            parts.append(days == 0 ? String(localized: "Hoy") : days == 1 ? String(localized: "Ayer") : String(localized: "Hace \(days) días"))
        }
        if minutesPlayed > 0 {
            let h = minutesPlayed / 60, m = minutesPlayed % 60
            parts.append(h == 0 ? String(localized: "\(m) min jugados") : m == 0 ? String(localized: "\(h) h jugadas") : String(localized: "\(h) h \(m) min jugadas"))
        }
        return parts
    }

    /// Debajo del nombre en «En tu iPhone»: la consola y con qué app se juega.
    @MainActor var listDetail: Text {
        if let playedWith { return Text(verbatim: "\(String(localized: console.dataName)) · \(playedWith)") }
        return Text(console.dataName)
    }
}
