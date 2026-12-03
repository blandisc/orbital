import OrbitalCore
import SwiftUI

/// La pestaña «Juegos» (Ultra, P1–P3): lo reciente aquí o en la TV, tus consolas y tus favoritos, como en la TV.
/// Cada consola abre su rejilla con los órdenes de la TV (P2) y cada juego su ficha (`GameDetailView`).
struct GamesTab: View {
    /// Solo en Ultra y en el iPhone (UX1-B, «Vamos con tus sugerencias», 30 nov 2026).
    @MainActor static var isOn: Bool { ThisDevice.capabilities.emulation && ThisDevice.platform == "iphone" }
    /// Su lugar en la barra de pestañas (`RootView`).
    static let tab = 4
    /// Con `-demo-games`, la muestra de las pantallas; si no, lo que diga la TV.
    @State private var catalog = Demo.has("-demo-games") ? GamesCatalog.demo() : GamesCatalog(games: [])
    @Environment(AppEnvironment.self) private var env
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            GamesHome { path.append($0) }
                .navigationDestination(for: GameConsoleRoute.self) { GameConsoleView(console: $0.console) }
                .navigationDestination(for: GamesAllRoute.self) { GameConsoleView(filter: $0.filter) }
                .navigationDestination(for: GameRoute.self) { GameDetailView(id: $0.id, autoPlay: $0.play) }
                .navigationDestination(for: GamesPhoneRoute.self) { _ in GamesPhoneView() }
                .navigationDestination(for: GameSavesRoute.self) { GameSavesView(id: $0.id) }
                .navigationDestination(for: GamesSettingsRoute.self) { GamesSettingsRoute.view($0) }
        }
        .tint(DS.primary)
        .environment(catalog)
        .onAppear(perform: openDemo)
        .onAppear(perform: openReady)
        .onChange(of: GameReady.shared.playRequest) { openReady() }
        .task { if !Demo.has("-demo-games") { await catalog.load(from: env.services.orbital) } }
        // Mientras algo baja, cómo va se lee del llavero que escribe quien baja, en toda la pestaña (la ficha, Descargas y
        // la portada lo ven igual; antes solo la ficha preguntaba).
        .task(id: catalog.isDownloading) {
            while !Task.isCancelled, catalog.live, catalog.isDownloading {
                catalog.applyDownloads()
                do { try await Task.sleep(for: DS.Games.downloadPoll) } catch { return }   // se fue de la pestaña
            }
        }
    }

    /// «Jugar» desde el aviso o la notificación de un juego que terminó de bajar: su ficha y el juego; varios, Descargas.
    private func openReady() {
        guard let request = GameReady.shared.playRequest else { return }
        GameReady.shared.playRequest = nil
        path = NavigationPath()
        if request == GameReady.downloadsRequest { path.append(GamesPhoneRoute()) } else { path.append(GameRoute(id: request, play: true)) }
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

struct GameRoute: Hashable {
    let id: String
    /// Abre el juego al llegar (CD-B: «Jugar» desde el aviso de «ya está en tu iPhone»).
    var play = false
}
struct GameConsoleRoute: Hashable { let console: GameConsole }
/// Todos tus juegos con un filtro puesto (PJ-A: «Favoritos» dejó de ser fila de la portada; su puerta abre esto).
struct GamesAllRoute: Hashable { var filter = GameFilter.all }

/// Una consola con sus juegos (P2), o todos tus juegos (`console` nil): arriba el renglón de toda lista (`ListControlsRow`),
/// con el orden a la izquierda y los filtros a la derecha, los mismos de Mi lista (Fernando, 2 dic 2026: «hay que usar los
/// mismos componentes… el icono para filtrar, el icono para ordenar»). Lo que todavía no corre se ve apagado con ⊘ (E6-A),
/// pero se puede abrir su ficha (P4).
struct GameConsoleView: View {
    var console: GameConsole?
    @State var filter = GameFilter.all
    @Environment(GamesCatalog.self) private var catalog
    @State private var order = GameOrder.recent

    var body: some View {
        let games = filter.apply(order.apply(console.map { catalog.games(of: $0) } ?? catalog.visible))
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                ListControlsRow {
                    DSSortMenu(selection: $order, options: GameOrder.allCases) { $0.title }
                } kind: {
                } trailing: {
                    DSFiltersMenu(count: filter == .all ? 0 : 1) {
                        Picker(selection: $filter) {
                            ForEach(GameFilter.allCases, id: \.self) { $0.title.tag($0) }
                        } label: { EmptyView() }
                        .pickerStyle(.inline)
                    }
                }
                if games.isEmpty {
                    // Un vacío enseña qué hacer y regresa a todos (antes, «Nada por aquí.» en gris).
                    DSEmptyState(symbol: filter.emptySymbol, title: filter.emptyTitle, message: filter.emptyMessage, fills: false) {
                        Button("Ver todos") { filter = .all }
                    }
                } else {
                    LazyVGrid(columns: DS.Fold.columns(minimum: DS.Games.gridMin, spacing: DS.Space.s2)
                                  ?? [GridItem(.adaptive(minimum: DS.Games.gridMin), spacing: DS.Space.s2, alignment: .top)],
                              spacing: DS.Space.s4) {
                        ForEach(games) { game in
                            NavigationLink(value: GameRoute(id: game.id)) { GameBox(game: game, slot: GameBox.slot(games)) }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, DS.Space.gutter)
            .padding(.top, DS.Layout.screenTop)
            .padding(.bottom, DS.Layout.screenBottom)
        }
        .background(Backdrop())
        .dsInlineTitle(console.map { Text($0.name) } ?? Text("Tus juegos"))   // junto a «‹», sin subtítulo: era dos letras en una barra descentrada (1 dic 2026)
    }
}

/// Una puerta de «Tus consolas» (IC2, 30 nov 2026): la foto de la consola, como en la TV, su nombre, cuántos juegos tiene y
/// cuántos se juegan en este iPhone. Las que no tienen foto (PS2, Otras) llevan las portadas de sus juegos encimadas. En la
/// portada va chica, en una tira (PJ-A, 2 dic 2026).
struct ConsoleDoor: View {
    let console: GameConsole
    let games: [GameItem]
    var compact = false

    var body: some View {
        let here = games.filter { $0.place == .phone && $0.playable }.count
        GameDoor(compact: compact, title: Text(console.name),
                 detail: here > 0 ? Text("\(GameConsole.countText(games.count)) · \(Image(systemName: DS.Symbol.onPhone)) \(here)") : GameConsole.countText(games.count)) {
            if let photo = console.photo {
                Image(photo).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: compact ? DS.Games.doorPhotoCompact : DS.Games.doorPhoto, alignment: .leading)
                    .accessibilityHidden(true)
            } else {
                // Las portadas de sus primeros juegos, encimadas: se reconoce la consola sin leer.
                HStack(spacing: -DS.Games.doorOverlap) {
                    ForEach(games.prefix(3)) { game in
                        GameArt(title: game.title, url: game.art.cover, showsTitle: false, whole: true, maxPoints: DS.Games.boxArtPoints)
                            .frame(width: DS.Games.doorCover, height: DS.Games.doorCover / console.boxAspect)
                            .clipShape(.rect(cornerRadius: DS.Radius.xs, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: DS.Radius.xs, style: .continuous).strokeBorder(DS.surface, lineWidth: DS.Stroke.regular) }
                    }
                }
            }
        }
    }
}

/// La tarjeta de una puerta de Juegos: arriba lo que la reconoce (la foto de la consola, un ícono), abajo su nombre y cuántos
/// juegos. La usan las consolas y «Favoritos»; chica (`compact`) en la tira de la portada.
struct GameDoor<Art: View>: View {
    var compact = false
    let title: Text
    let detail: Text
    @ViewBuilder var art: Art

    var body: some View {
        DSCard {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                art
                Spacer(minLength: DS.Space.s2)
                title.recipe(.cardTitle).lineLimit(compact ? 1 : 2)
                detail.recipe(.data, color: DS.textMuted).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: compact ? DS.Games.doorCompactHeight : DS.Games.consoleHeight, alignment: .leading)
        }
        .frame(width: compact ? DS.Games.doorCompactWidth : nil)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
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
    /// La portada en su caja: completa, sin recortar (sobre su copia difuminada si no tiene la forma exacta). Un fondo
    /// ancho, en cambio, llena su marco (Fernando, 1 dic 2026: «se ven como que un poquito cortadas»).
    var whole = false
    /// Hasta qué tamaño se decodifica: una caja chica no necesita la imagen de un fondo a lo ancho.
    var maxPoints: CGFloat = DS.Games.artMaxPoints

    var body: some View {
        let hue = DS.Poster.missingHue(title)
        ZStack(alignment: .bottomLeading) {
            EllipticalGradient(colors: [hue.opacity(DS.Poster.missingGlow), hue.opacity(DS.Poster.missingBase)],
                               center: UnitPoint(x: 0.25, y: 0.15), startRadiusFraction: 0, endRadiusFraction: 1)
                .background(DS.backdropDeep)
            if url == nil, !showsTitle {
                // Sin arte ni nombre (la ficha, la caja de una fila): el control, como el destacado (30 nov 2026).
                GeometryReader { box in
                    Image(systemName: DS.Symbol.missingGame).resizable().scaledToFit()
                        .foregroundStyle(DS.text.opacity(DS.Opacity.faint))
                        .frame(width: min(box.size.width, box.size.height) * DS.Poster.missingIconShare)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            if let url {
                RemoteImage(url: url, maxPoints: maxPoints) { phase in
                    if case .success(let image) = phase {
                        Color.clear.overlay {
                            if whole {
                                ZStack {
                                    image.resizable().scaledToFill().blur(radius: DS.Image.wholeBlur)
                                    image.resizable().scaledToFit()
                                }
                            } else {
                                image.resizable().scaledToFill()
                            }
                        }
                        .clipped().transition(.opacity)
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

/// La caja de un juego en una rejilla o tira: la portada completa en la forma de la caja de su consola y su nombre. Apagada con ⊘ si todavía no corre (E6-A).
struct GameBox: View {
    let game: GameItem
    /// El hueco de la caja en su fila: el de la caja más alta (`GameBox.slot(_:)`). La caja va arriba y el nombre debajo del
    /// hueco, así los nombres de una fila empiezan a la misma altura aunque las cajas sean de consolas distintas (Fernando,
    /// 1 dic 2026: «el top alineado del póster, pero también el título»). La caja se para abajo del hueco, pegada a su nombre:
    /// las más bajas dejaban un vacío entre la portada y el título (Fernando, 2 dic 2026: «solamente con el título alineado abajo»).
    let slot: CGFloat?

    /// La proporción de la caja más alta de una fila o rejilla.
    static func slot(_ games: [GameItem]) -> CGFloat? { games.map(\.console.boxAspect).min() }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            if let slot {
                Color.clear.aspectRatio(slot, contentMode: .fit).fixedSize(horizontal: false, vertical: true).overlay(alignment: .bottom) { art }   // pegada a su nombre; el hueco no se encoge por un nombre de dos renglones
            } else {
                art
            }
            Text(game.title).recipe(.caption, color: DS.text).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Self.spoken(game))   // dónde está, no solo el nombre: VoiceOver dice lo que la caja pinta
        .accessibilityHint(game.playable ? Text("Abre su ficha") : Text("Todavía no corre en el iPhone"))
    }

    private var art: some View {
        GameArt(title: game.title, url: game.art.cover, showsTitle: false, whole: true, maxPoints: DS.Games.boxArtPoints)
            .aspectRatio(game.console.boxAspect, contentMode: .fit)
            .clipShape(.rect(cornerRadius: DS.Radius.md, style: .continuous))
            .fixedSize(horizontal: false, vertical: true)   // la portada toma su alto del ancho: un nombre de dos renglones ya no la encoge
            .overlay(alignment: .topTrailing) {
                if !game.playable {
                    Image(systemName: "nosign").font(DS.TextRecipe.label.font).foregroundStyle(DS.paper).padding(DS.Space.s2)
                }
            }
            .overlay(alignment: .bottomTrailing) { GamePlaceGlyph(game: game).padding(DS.Space.s1) }
            .opacity(game.playable ? 1 : DS.Games.unavailable)
    }
}

extension GameBox {
    /// «Pikmin, en tu iPhone» · «Pikmin, en pausa, 42 %» · «Pikmin, solo en la TV»: lo que dice el círculo de su caja.
    static func spoken(_ game: GameItem) -> Text { Text("\(game.title), \(stateText(game.shelf, game: game))") }

    /// EJ-A: el estado en palabras, el mismo en la caja (VoiceOver), en la portada y en la página de Descargas.
    static func stateText(_ state: GameShelfState, game: GameItem) -> Text {
        let n = Int((state.fraction ?? 0) * 100)
        return switch state {
        case .tvOnly: Text("solo en la TV")
        case .notYet: Text("todavía no corre en el iPhone")
        case .canDownload: Text("se baja, \(game.sizeText)")
        case .preparing: Text("la TV lo está preparando")
        case .downloading: Text("bajando, \(n)\u{00A0}%")
        case .paused: Text("en pausa, \(n)\u{00A0}%")
        case .waitsWifi: Text("sigue al tener wifi, \(n)\u{00A0}%")
        case .offline: Text("sin red, \(n)\u{00A0}%")
        case .failed: Text("no se pudo bajar")
        case .ready: Text("en tu iPhone")
        case .saveNeedsLook: Text("en tu iPhone, revisa tu partida")
        }
    }
}

extension GameItem {
    /// EJ-A: cómo está, en una palabra (`GameShelfState`).
    var shelf: GameShelfState {
        let placement: PhoneGame.Placement = switch place {
        case .phone: .phone
        case .tv: .tv(downloadable: downloadable)
        case .downloading(let done): .downloading(done, stopped: downloadStopped)
        }
        return GameShelfState.of(placement: placement, note: downloadNote, failed: downloadIssue != nil, playable: playable,
                                 saveNeedsLook: save == .choose || save == .failed)
    }
}

/// La tarjeta ancha de «Recientes» (y de «Seguir jugando» en Inicio): el fondo con el logo o el nombre encima y dónde lo jugaste.
struct GameRecentCover: View {
    let game: GameItem

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            GameArt(title: game.title, url: game.art.hero ?? game.art.cover, logo: game.art.logo, whole: game.art.hero == nil)
                .aspectRatio(DS.Games.wideAspect, contentMode: .fit)
                .clipShape(.rect(cornerRadius: DS.Radius.md, style: .continuous))
            Text("\(game.lastPlayedText) · \(place)").recipe(.caption, color: DS.textMuted)
        }
        .frame(width: DS.Games.wideWidth)
        .contentShape(.rect)
    }

    /// Dónde está, o lo que pide atención (PJ-A: el juego ya no sale también en la fila de abajo, así que su aviso va aquí).
    private var place: Text {
        switch game.shelf {
        case .ready, .canDownload, .tvOnly: game.place == .phone ? Text("en tu iPhone") : Text("en la TV")
        case let state: GameBox.stateText(state, game: game)
        }
    }
}

extension GameConsole {
    /// La foto de la consola (la misma de la TV, `orbital/web/img/consoles`); nil para las que no tienen (PS2, Otras).
    var photo: String? { Self.photos.contains(id) ? "consoles/" + id : nil }
    private static let photos: Set<String> = ["switch", "gamecube", "wii", "gba", "nds", "psp", "xbox", "xbox360", "ps3", "ps4"]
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

    /// Cuánto lleva bajado (0 si no baja, 1 si ya está aquí).
    var doneFraction: Double {
        switch place { case .downloading(let done): done; case .phone: 1; case .tv: 0 }
    }

    /// Cómo va una bajada, igual en la ficha y en Descargas: «1.2 GB de 4.5 GB · 12 MB/s · faltan 4 min», o por qué está
    /// quieta («en pausa», «sigue al tener wifi»…). La velocidad sale de lo que avanzó (`GamesCatalog.speeds`).
    func downloadLine(speed: Double?) -> Text {
        let done = doneFraction
        let have = GameItem.sizeText(gigabytes * done), all = sizeText
        let preparing = downloadNote == "preparando", waitsWifi = downloadNote == "espera wifi", offline = downloadNote == "sin red"
        if preparing { return Text("La TV está preparando el juego; empieza solo en un momento") }
        if waitsWifi { return Text("\(have) de \(all) · sigue al tener wifi") }
        if offline { return Text("\(have) de \(all) · sin red, sigue al volver") }
        if downloadStopped { return Text("\(have) de \(all) · en pausa") }
        guard let speed, speed > 0 else { return Text("\(have) de \(all)") }
        let rate = Int64(speed).formatted(.byteCount(style: .file))
        let minutes = max(1, Int(((1 - done) * gigabytes * 1_000_000_000 / speed / 60).rounded(.up)))
        return Text("\(have) de \(all) · \(rate)/s · faltan \(minutes) min")
    }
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

extension GameFilter {
    /// Lo que dice una consola sin juegos con ese filtro.
    var emptySymbol: String {
        switch self { case .onPhone: DS.Symbol.onPhone; case .favorites: "heart"; default: "gamecontroller" }
    }
    var emptyTitle: Text {
        switch self {
        case .onPhone: Text("Todavía no bajas juegos de esta consola")
        case .favorites: Text("Sin favoritos de esta consola")
        case .unplayed: Text("Ya jugaste todos")
        default: Text("Sin juegos")
        }
    }
    var emptyMessage: Text? {
        switch self {
        case .onPhone: Text("En la ficha de un juego, «Bajar de la TV».")
        case .favorites: Text("En la ficha de un juego, toca el corazón.")
        default: nil
        }
    }
}
