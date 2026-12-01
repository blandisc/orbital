import OrbitalCore
import SwiftUI

/// La portada de Juegos (GL1 + HR1 + IC2, 30 nov 2026; Canvas 4CmXdg18XK2TKsNCKoJmYe): arriba, a sangre, el arte ancho del
/// último juego con su logo (se desliza entre los tres últimos); luego «En tu iPhone», tus consolas con su foto (como la TV) y
/// tus favoritos. Al bajar, la barra de vidrio dice «Juegos».
struct GamesHome: View {
    let open: (GameRoute) -> Void
    @Environment(GamesCatalog.self) private var catalog
    @Environment(AppEnvironment.self) private var env
    @Environment(\.colorScheme) private var scheme
    @State private var playing: GameItem?
    /// Ya bajaste más allá de la portada: la barra se pone de vidrio y dice «Juegos».
    @State private var scrolled = false

    var body: some View {
        let hero = heroGames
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
                    if !hero.games.isEmpty {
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
                    if !catalog.onPhone.isEmpty {
                        strip {
                            NavigationLink(value: GamesPhoneRoute()) {
                                DSSectionHead(title: Text("En tu iPhone"), count: catalog.onPhone.count, chevron: true, eyebrow: Text("Juegas sin la TV"))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("games-on-phone")
                        } content: {
                            ForEach(GameOrder.recent.apply(catalog.onPhone)) { game in
                                NavigationLink(value: GameRoute(id: game.id)) { GameBox(game: game).frame(width: DS.Games.boxWidth) }.buttonStyle(.plain)
                            }
                        }
                    }
                    consoles
                    if !catalog.favorites.isEmpty {
                        strip {
                            DSSectionHead(title: Text("Favoritos"), eyebrow: Text("Los que marcaste"))
                        } content: {
                            ForEach(catalog.favorites) { game in
                                NavigationLink(value: GameRoute(id: game.id)) { GameBox(game: game).frame(width: DS.Games.boxWidth) }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.top, hero.games.isEmpty ? DS.Layout.screenTop : 0)
                .padding(.bottom, DS.Layout.screenBottom)
            }
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > DS.Games.heroTitleAfter } action: { _, now in scrolled = now }
        .background(Backdrop())
        .orbitalRefreshable { if !Demo.has("-demo-games") { await catalog.load(from: env.services.orbital) } }
        // Con portada, el arte llega hasta arriba y la barra flota encima (como la ficha); al bajar, el vidrio y «Juegos».
        .dsTabTitle(TopRow.tabsInLogoRow || (!hero.games.isEmpty && !scrolled) ? "" : "Juegos")   // en el Duo, a la izquierda: centrado caía en el pliegue
        .toolbarTitleDisplayMode(TopRow.tabsInLogoRow || !hero.games.isEmpty ? .inline : .inlineLarge)   // como Buscar: el título en el renglón de los botones, sin un renglón vacío arriba
        .toolbarBackground(hero.games.isEmpty || scrolled ? .automatic : .hidden, for: .navigationBar)
        .toolbar {
            if let pick = pickable.randomElement() {
                ToolbarItem(placement: .primaryAction) {
                    Button { open(GameRoute(id: (pickable.randomElement() ?? pick).id)) } label: { Label("Elegir por mí", systemImage: DS.Symbol.shuffle) }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                NavigationLink(value: GamesSettingsRoute.main) { Label("Ajustes de juegos", systemImage: "gearshape") }
            }
        }
        .fullScreenCover(item: $playing) { game in
            GameLaunchView(game: game) { _ in playing = nil }.environment(env).environment(catalog).duoBars()
        }
    }

    /// Los tres últimos que jugaste; sin historia, uno de los que ya están en el iPhone «Para empezar».
    private var heroGames: (games: [GameItem], firstTime: Bool) {
        let recent = Array(catalog.recent.prefix(DS.Games.heroCount))
        if !recent.isEmpty { return (recent, false) }
        return (Array(GameOrder.recent.apply(catalog.onPhone.filter(\.playable)).prefix(1)), true)
    }

    /// «Elegir por mí»: uno de los que se juegan aquí.
    private var pickable: [GameItem] { catalog.onPhone.filter(\.playable) }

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

    /// «Tus consolas» (IC2): la foto de cada consola, como la TV; la más jugada primero.
    private var consoles: some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSSectionHead(title: Text("Tus consolas"), eyebrow: Text("Todo lo que vive en la TV"))
            LazyVGrid(columns: DS.Fold.columns(minimum: DS.Games.consoleMin, spacing: DS.Space.s2, alignment: nil)
                      ?? [GridItem(.adaptive(minimum: DS.Games.consoleMin), spacing: DS.Space.s2)], spacing: DS.Space.s2) {
                ForEach(catalog.consolesByPlay) { console in
                    NavigationLink(value: GameConsoleRoute(console: console)) {
                        ConsoleDoor(console: console, games: catalog.games(of: console))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, DS.Space.gutter)
    }
}

/// La portada (HR1): el arte ancho a sangre de tus últimos juegos, uno por página, con su logo, dónde y cuánto lo jugaste y
/// «Jugar». Lo que solo corre en la TV lo dice en lugar del botón.
private struct GamesHero: View {
    let games: [GameItem]
    let firstTime: Bool
    let open: (GameRoute) -> Void
    let play: (GameItem) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var slot: Int?

    var body: some View {
        let index = min(slot ?? 0, max(0, games.count - 1))
        ScrollView(.horizontal, showsIndicators: false) {   // recorta: carrusel de página completa (lo de al lado no debe asomar) · sin flechas: página completa, como Inicio
            LazyHStack(spacing: 0) {
                ForEach(Array(games.enumerated()), id: \.element.id) { i, game in
                    GamesHeroSlide(game: game, firstTime: firstTime, aspect: aspect, open: open, play: play)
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
        if HomeBoard.duo { return HomeBoard.duoHeroAspect }
        if WindowMetrics.foldAcross { return WindowMetrics.column.width / max(1, WindowMetrics.duoFoldTop - DS.TitleAction.duoFoldAir - DS.Size.touchTarget) }   // menos los puntos de abajo
        return DS.HomeHero.current
    }
}

private struct GamesHeroSlide: View {
    let game: GameItem
    let firstTime: Bool
    let aspect: CGFloat
    let open: (GameRoute) -> Void
    let play: (GameItem) -> Void
    @Environment(GamesCatalog.self) private var catalog

    var body: some View {
        let art = (game.art.hero ?? game.art.cover)?.absoluteString
        BleedArt(url: art, title: game.title, aspect: aspect, fallback: game.art.cover?.absoluteString, missingSymbol: DS.Symbol.missingGame) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Eyebrow(text: firstTime ? Text("Para empezar") : Text("Lo último que jugaste"), onArt: true)
                    TitleLogo(url: game.art.logo?.absoluteString, title: game.title, size: .hero)
                    DataLine(parts: game.heroData, color: DS.onArtSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: Text("Ver ficha")) { open(GameRoute(id: game.id)) }
                HeroActions {
                    if game.place == .phone, game.playable {
                        WithArtColors(url: art) { colors in
                            Button { play(game) } label: { Label("Jugar", systemImage: "play.fill").lineLimit(1) }
                                .dsArtButton(colors)
                                .accessibilityIdentifier("games-hero-play")
                        }
                    } else if game.place == .tv, game.downloadable, game.playable {
                        // PJ4-A (Fernando, 30 nov 2026): lo que se puede bajar lo ofrece aquí mismo; si no cabe, la ficha lo
                        // dice con «Ver qué quitar».
                        WithArtColors(url: art) { colors in
                            Button { download() } label: {
                                Label("Bajar de la TV · \(game.sizeText)", systemImage: "arrow.down.circle").lineLimit(1)
                            }
                            .dsArtButton(colors)
                            .accessibilityIdentifier("games-hero-download")
                        }
                    } else if case .downloading = game.place {
                        Label("Bajando al iPhone", systemImage: "arrow.down.circle").recipe(.label, color: DS.onArtSecondary)
                    } else {
                        Label("Se juega en la TV", systemImage: "tv").recipe(.label, color: DS.onArtSecondary)
                    }
                }
            }
            .dsChromeType()
            .accessibilityShowsLargeContentViewer()
            .frame(maxWidth: HomeBoard.duo ? HomeBoard.duoHalfContent : nil, alignment: .leading)   // el Duo abierto: el texto y «Jugar» en la mitad izquierda
            .padding(.bottom, DS.Space.s6)
        }
        .contentShape(Rectangle())
        .onTapGesture { open(GameRoute(id: game.id)) }
    }

    private func download() {
        // Sin lugar, o con datos (la ficha pregunta si esperar la wifi): a la ficha.
        if game.neededGigabytes > Double(catalog.freeGigabytes) || GameDownloads.onCellular { open(GameRoute(id: game.id)); return }
        catalog.perform(.bajar, game.id)
    }
}

struct GamesPhoneRoute: Hashable {}

/// «En tu iPhone» completo: cuánto ocupan y cuánto te queda arriba, lo que ya está aquí primero (con qué app se juega) y,
/// al final, lo que se puede bajar con su tamaño.
struct GamesPhoneView: View {
    @Environment(GamesCatalog.self) private var catalog

    var body: some View {
        let here = GameOrder.recent.apply(catalog.onPhone)
        let cloud = catalog.games.filter { $0.place == .tv && $0.downloadable && $0.playable }
        let used = here.reduce(0) { $0 + $1.gigabytes }
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.betweenSections) {
                if used > 0 {
                    Text("Ocupan \(GameItem.sizeText(used)) · te quedan \(catalog.freeGigabytes) GB libres").recipe(.footnote, color: DS.textMuted)
                }
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    ForEach(here) { row($0) }
                }
                if !cloud.isEmpty {
                    VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                        DSSectionHead(title: Text("Para bajar"), eyebrow: Text("Viven en la TV"))
                        VStack(alignment: .leading, spacing: DS.Space.s2) { ForEach(cloud) { row($0) } }
                    }
                }
            }
            .padding(.horizontal, DS.Space.gutter)
            .padding(.top, DS.Layout.screenTop)
            .padding(.bottom, DS.Layout.screenBottom)
        }
        .background(Backdrop())
        .dsNavigationTitle("En tu iPhone")
        .navigationSubtitle(GameConsole.countText(here.count))
    }

    private func row(_ game: GameItem) -> some View {
        NavigationLink(value: GameRoute(id: game.id)) {
            HStack(spacing: DS.Space.s2) {
                GameArt(title: game.title, url: game.art.cover, showsTitle: false)
                    .frame(width: DS.Games.listCover, height: DS.Games.listCover / DS.Games.boxAspect)
                    .clipShape(.rect(cornerRadius: DS.Radius.xs, style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    Text(game.title).recipe(.labelLarge, color: DS.text).lineLimit(2)
                    game.listDetail.recipe(.footnote, color: DS.textMuted).lineLimit(1)
                }
                Spacer(minLength: DS.Space.s2)
                // Aquí todos están en el iPhone: en lugar del ícono, cuánto ocupa; lo que se baja lleva la nube y su tamaño.
                if game.place == .phone {
                    if game.gigabytes > 0 { Text(game.sizeText).recipe(.data, color: DS.textMuted) }
                } else {
                    GamePlaceGlyph(game: game)
                }
            }
            .padding(DS.Space.s2)
            .frame(minHeight: DS.Size.touchTarget)
            .dsCard(.row, translucent: true)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// Dónde está un juego, en la esquina de su caja: el iPhone si ya se juega aquí; la nube con su tamaño si se puede bajar; nada
/// si por ahora se juega en la TV.
struct GamePlaceGlyph: View {
    let game: GameItem

    var body: some View {
        if game.place == .phone, game.playable {
            chip(Image(systemName: DS.Symbol.onPhone).font(DS.TextRecipe.label.font)).accessibilityLabel(Text("En tu iPhone"))
        } else if game.place == .tv, game.downloadable, game.playable {
            chip(Text("\(Image(systemName: DS.Symbol.cloud)) \(game.sizeText)").recipe(.data, color: DS.paper))
                .accessibilityLabel(Text("Se baja: \(game.sizeText)"))
        }
    }

    /// Sobre la portada, en una cápsula oscura: se lee sobre cualquier arte.
    private func chip(_ content: some View) -> some View {
        content.foregroundStyle(DS.paper)
            .padding(.horizontal, DS.Space.s2).padding(.vertical, DS.Space.s1)
            .background(DS.scrimStrong, in: .capsule)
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
        var parts = [String(localized: console.name)]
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
    var listDetail: Text {
        if let engine = phoneGame?.engine.name { return Text("\(Text(console.name)) · con \(engine)") }
        return Text(console.name)
    }
}
