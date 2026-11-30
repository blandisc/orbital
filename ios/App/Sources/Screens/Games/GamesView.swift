import OrbitalCore
import SwiftUI

/// La pestaña «Juegos» (Ultra, P1–P3): lo reciente aquí o en la TV, tus consolas y tus favoritos, como en la TV.
/// Cada consola abre su rejilla con los órdenes de la TV (P2) y cada juego su ficha (`GameDetailView`).
struct GamesTab: View {
    /// Solo en Ultra y en el iPhone (UX1-B, «Vamos con tus sugerencias», 30 nov 2026).
    @MainActor static var isOn: Bool { ThisDevice.capabilities.emulation && ThisDevice.platform == "iphone" }
    /// Con `-demo-games`, la muestra de las pantallas; si no, lo que diga la TV.
    @State private var catalog = Demo.has("-demo-games") ? GamesCatalog.demo() : GamesCatalog(games: [])
    @Environment(AppEnvironment.self) private var env
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            GamesHome()
                .navigationDestination(for: GameConsoleRoute.self) { GameConsoleView(console: $0.console) }
                .navigationDestination(for: GameRoute.self) { GameDetailView(id: $0.id) }
                .navigationDestination(for: GameSavesRoute.self) { GameSavesView(id: $0.id) }
                .navigationDestination(for: GamesSettingsRoute.self) { GamesSettingsRoute.view($0) }
        }
        .tint(DS.primary)
        .environment(catalog)
        .onAppear(perform: openDemo)
        .task { if !Demo.has("-demo-games") { await catalog.load(from: env.services.orbital) } }
    }

    /// `-demo-game <id>` abre la ficha de un juego; `-demo-games-console <id>` una consola; `-demo-games-empty` la TV sin catálogo.
    private func openDemo() {
        if Demo.has("-demo-games-empty") { catalog.games = []; catalog.reachable = false }
        if Demo.has("-demo-games-offline") { catalog.reachable = false }
        if let id = Demo.value(after: "-demo-games-console"), let console = GameConsole.all.first(where: { $0.id == id }) {
            path.append(GameConsoleRoute(console: console))
        }
        if let id = Demo.value(after: "-demo-game") { path.append(GameRoute(id: id)) }
        if let id = Demo.value(after: "-demo-game-saves") { path.append(GameRoute(id: id)); path.append(GameSavesRoute(id: id)) }
        if let raw = Demo.value(after: "-demo-games-settings") {
            path.append(GamesSettingsRoute.main)
            if let page = GamesSettingsRoute(rawValue: raw), page != .main { path.append(page) }
        }
    }
}

struct GameRoute: Hashable { let id: String }
struct GameConsoleRoute: Hashable { let console: GameConsole }

private struct GamesHome: View {
    @Environment(GamesCatalog.self) private var catalog
    @Environment(AppEnvironment.self) private var env

    var body: some View {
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
                    if !catalog.reachable {
                        DSNotice(text: "La TV no responde: juegas lo que ya bajaste. Tus partidas se mandan al volver a casa.")
                            .padding(.horizontal, DS.Space.gutter)
                    }
                    if !catalog.recent.isEmpty {
                        section(DSSectionHead(title: Text("Recientes"), eyebrow: catalog.reachable ? Text("Aquí o en la TV") : Text("En tu iPhone"))) {
                            ForEach(catalog.recent) { game in
                                NavigationLink(value: GameRoute(id: game.id)) { GameRecentCover(game: game) }.buttonStyle(.plain)
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                        DSSectionHead(title: Text("Tus consolas"))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: DS.Games.consoleMin), spacing: DS.Space.s2)], spacing: DS.Space.s2) {
                            ForEach(catalog.consoles) { console in
                                NavigationLink(value: GameConsoleRoute(console: console)) {
                                    ConsoleDoor(console: console, games: catalog.games(of: console))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, DS.Space.gutter)
                    if !catalog.favorites.isEmpty {
                        section(DSSectionHead(title: Text("Favoritos"))) {
                            ForEach(catalog.favorites) { game in
                                NavigationLink(value: GameRoute(id: game.id)) { GameBox(game: game).frame(width: DS.Games.boxWidth) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.top, DS.Layout.screenTop)
                .padding(.bottom, DS.Layout.screenBottom)
            }
        }
        .background(Backdrop())
        .orbitalRefreshable { if !Demo.has("-demo-games") { await catalog.load(from: env.services.orbital) } }
        .dsNavigationTitle("Juegos")
        .navigationSubtitle(catalog.games.isEmpty ? Text(verbatim: "") : Text("\(catalog.onPhone.count) en tu iPhone"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink(value: GamesSettingsRoute.main) { Label("Ajustes de juegos", systemImage: "gearshape") }
            }
        }
    }

    /// Un encabezado y su tira que se desliza de orilla a orilla.
    private func section<Content: View>(_ head: DSSectionHead, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            head.padding(.horizontal, DS.Space.gutter)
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
}

/// Una consola con sus juegos (P2): los órdenes de la TV y, solo aquí, «En tu iPhone». Lo que todavía no corre se ve apagado
/// con ⊘ (E6-A), pero se puede abrir su ficha (P4).
struct GameConsoleView: View {
    let console: GameConsole
    @Environment(GamesCatalog.self) private var catalog
    @State private var order = GameOrder.recent

    var body: some View {
        let games = order.apply(catalog.games(of: console))
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                DSSelector(options: GameOrder.allCases.map { .init(id: $0, title: Text($0.title)) }, selection: $order)
                if games.isEmpty {
                    Text(order == .onPhone ? "Todavía no bajas juegos de esta consola." : "Nada por aquí.")
                        .recipe(.footnote, color: DS.textMuted)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: DS.Games.gridMin), spacing: DS.Space.s2, alignment: .top)],
                              spacing: DS.Space.s4) {
                        ForEach(games) { game in
                            NavigationLink(value: GameRoute(id: game.id)) { GameBox(game: game) }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, DS.Space.gutter)
            .padding(.top, DS.Layout.screenTop)
            .padding(.bottom, DS.Layout.screenBottom)
        }
        .background(Backdrop())
        .navigationTitle(Text(console.name))
        .navigationSubtitle(GameConsole.countText(catalog.games(of: console).count))
    }
}

/// Una puerta de «Tus consolas»: el nombre y cuántos juegos tiene, como en la TV.
private struct ConsoleDoor: View {
    let console: GameConsole
    let games: [GameItem]

    var body: some View {
        DSCard {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                // Las portadas de sus primeros juegos, encimadas: se reconoce la consola sin leer.
                HStack(spacing: -DS.Games.doorOverlap) {
                    ForEach(games.prefix(3)) { game in
                        GameArt(title: game.title, url: game.art.cover, showsTitle: false)
                            .frame(width: DS.Games.doorCover, height: DS.Games.doorCover / DS.Games.boxAspect)
                            .clipShape(.rect(cornerRadius: DS.Radius.xs, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: DS.Radius.xs, style: .continuous).strokeBorder(DS.surface, lineWidth: DS.Stroke.regular) }
                    }
                }
                Spacer(minLength: DS.Space.s2)
                Text(console.name).recipe(.cardTitle)
                GameConsole.countText(games.count).recipe(.data, color: DS.textMuted)
            }
            .frame(maxWidth: .infinity, minHeight: DS.Games.consoleHeight, alignment: .leading)
        }
        .contentShape(.rect)
    }
}

/// El arte de un juego, el mismo de la TV (portada o fondo). Mientras llega, o si la TV no tiene, un degradado del color del
/// título (como `PosterStandIn`) con el nombre encima cuando se pide.
struct GameArt: View {
    let title: String
    var url: URL?
    var showsTitle = true
    /// El logo de la TV en lugar del nombre escrito (cuando hay).
    var logo: URL?

    var body: some View {
        let hue = DS.Poster.missingHue(title)
        ZStack(alignment: .bottomLeading) {
            EllipticalGradient(colors: [hue.opacity(DS.Poster.missingGlow), hue.opacity(DS.Poster.missingBase)],
                               center: UnitPoint(x: 0.25, y: 0.15), startRadiusFraction: 0, endRadiusFraction: 1)
                .background(DS.backdropDeep)
            if let url {
                RemoteImage(url: url, maxPoints: DS.Games.artMaxPoints) { phase in
                    if case .success(let image) = phase {
                        Color.clear.overlay { image.resizable().scaledToFill() }.clipped().transition(.opacity)
                    }
                }
            }
            if showsTitle {
                if url != nil { ArtVeil() }
                if let logo {
                    RemoteImage(url: logo, maxPoints: DS.Games.logoMaxPoints) { phase in
                        if case .success(let image) = phase { image.resizable().scaledToFit() } else { name }
                    }
                    .frame(maxWidth: DS.Games.logoMaxPoints, maxHeight: DS.Games.logoHeight, alignment: .bottomLeading)
                    .padding(DS.Space.s2)
                } else {
                    name
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var name: some View { Text(title).recipe(.cardTitle, color: DS.paper).lineLimit(3).padding(DS.Space.s2) }
}

/// La caja de un juego en una rejilla o tira: portada 3:4 y su nombre. Apagada con ⊘ si todavía no corre (E6-A).
struct GameBox: View {
    let game: GameItem

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            GameArt(title: game.title, url: game.art.cover, showsTitle: false)
                .aspectRatio(DS.Games.boxAspect, contentMode: .fit)
                .clipShape(.rect(cornerRadius: DS.Radius.md, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if !game.playable {
                        Image(systemName: "nosign").font(DS.TextRecipe.label.font).foregroundStyle(DS.paper).padding(DS.Space.s2)
                    }
                }
                .opacity(game.playable ? 1 : DS.Games.unavailable)
            Text(game.title).recipe(.caption, color: DS.text).lineLimit(2)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(game.title))
        .accessibilityHint(game.playable ? Text("") : Text("Todavía no corre en el iPhone"))
    }
}

/// La tarjeta ancha de «Recientes» (y de «Seguir jugando» en Inicio): el fondo con el logo o el nombre encima y dónde lo jugaste.
struct GameRecentCover: View {
    let game: GameItem

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            GameArt(title: game.title, url: game.art.hero ?? game.art.cover, logo: game.art.logo)
                .aspectRatio(DS.Games.wideAspect, contentMode: .fit)
                .clipShape(.rect(cornerRadius: DS.Radius.md, style: .continuous))
            Text("\(game.lastPlayedText) · \(game.place == .phone ? Text("en tu iPhone") : Text("en la TV"))").recipe(.caption, color: DS.textMuted)
        }
        .frame(width: DS.Games.wideWidth)
        .contentShape(.rect)
    }
}

extension GameConsole {
    /// «1 juego», «5 juegos».
    static func countText(_ n: Int) -> Text { n == 1 ? Text("1 juego") : Text("\(n) juegos") }
}

extension GameItem {
    /// «Hoy», «Hace 3 días».
    var lastPlayedText: Text {
        switch lastPlayedDays {
        case nil: Text("Sin jugar")
        case 0?: Text("Hoy")
        case 1?: Text("Ayer")
        case let days?: Text("Hace \(Int(days)) días")
        }
    }
    /// «9 h 40 min», «45 min».
    var playedText: Text {
        let h = minutesPlayed / 60, m = minutesPlayed % 60
        if h == 0 { return Text("\(m) min") }
        return m == 0 ? Text("\(h) h") : Text("\(h) h \(m) min")
    }
    /// «7.1 GB», «16 MB».
    var sizeText: String { Self.sizeText(gigabytes) }
    static func sizeText(_ gigabytes: Double) -> String { Int64(gigabytes * 1_000_000_000).formatted(.byteCount(style: .file)) }
}

/// «Seguir jugando» en Inicio (UX2-A, 30 nov 2026): debajo de «Seguir viendo», los juegos de este iPhone que jugaste en las
/// últimas dos semanas (en la TV o aquí, por lo que dejó su app de consola). Sin ninguno, no aparece. Un toque abre el telón y
/// el juego, como «Seguir viendo» sigue la serie.
struct HomeGamesSection: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase
    @State private var games: [GameItem] = []
    @State private var playing: GameItem?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if !games.isEmpty {
                VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                    DSSectionHead(title: Text("Seguir jugando"), eyebrow: Text("En tu iPhone")).padding(.horizontal, DS.Space.gutter)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                            ForEach(games) { game in
                                Button { playing = game } label: { GameRecentCover(game: game) }.buttonStyle(.plain)
                                    .accessibilityHint(Text("Abre el juego"))
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .rowEdge(.bleeds)
                    .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
                    .scrollTargetBehavior(.viewAligned)
                    .pagingArrows()
                }
            }
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)   // ds-exception: el ancla invisible de la carga (sin juegos la fila no existe)
                .task(id: scenePhase == .active) { if scenePhase == .active { await load() } }
        }
        .fullScreenCover(item: $playing) { game in
            GameLaunchView(game: game) { _ in playing = nil }.environment(env).duoBars()
        }
    }

    private func load() async {
        let states = EngineLink.saveStates()
        let recent = DS.Games.continueWithin
        if Demo.has("-demo-games") {
            games = GamesCatalog.demo().games.filter { $0.phoneGame != nil && ($0.lastPlayedDays ?? .max) <= recent }
                .sorted { ($0.lastPlayedDays ?? .max) < ($1.lastPlayedDays ?? .max) }
            return
        }
        guard env.services.orbital.isConfigured, let library = try? await env.services.orbital.games() else { return }
        let now = Date.now
        // La última vez: la de la TV o la de su app de consola en este iPhone, la que sea más nueva.
        func last(_ g: OrbitalRemote.LibraryGame) -> Date? {
            let here = PhoneGame.matching(tvTitle: g.title)?.partida.flatMap { states[$0] }.map { Date(timeIntervalSince1970: $0.fecha) }
            return [g.lastPlayed, here].compactMap { $0 }.max()
        }
        let picked = library.filter { g in
            guard PhoneGame.matching(tvTitle: g.title) != nil, let when = last(g) else { return false }
            return now.timeIntervalSince(when) <= Double(recent) * 86_400
        }
        .sorted { (last($0) ?? .distantPast) > (last($1) ?? .distantPast) }
        games = GamesCatalog.items(picked, states: states, now: now)
    }
}
