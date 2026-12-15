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
    @State private var catalog = GamesCatalog.shared
    @Environment(AppEnvironment.self) private var env
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            GamesHome(open: { path.append($0) }, openAll: { path.append($0) }, openPhone: { path.append(GamesPhoneRoute()) })
                .navigationDestination(for: GameConsoleRoute.self) { GameConsoleView(console: $0.console) }
                .navigationDestination(for: GamesAllRoute.self) { GameConsoleView(filter: $0.filter) }
                .navigationDestination(for: GameRoute.self) { GameDetailView(id: $0.id, autoPlay: $0.play) }
                .navigationDestination(for: GamesPhoneRoute.self) { _ in GamesPhoneView() }.gamesTVDestination()
                .navigationDestination(for: SettingsRoute.self) { _ in SettingsView() }   // tu foto (EJ-B); ahí está «Juegos» (AJ-A)
        }
        .tint(DS.primary)
        .environment(catalog)
        .onAppear(perform: openDemo)
        .onAppear(perform: openReady)
        .onChange(of: GameReady.shared.playRequest) { openReady() }
        // Al cambiar el idioma de fichas en Ajustes, la ficha de tus juegos se vuelve a pedir en el nuevo (`?lang=`).
        .task(id: env.services.appSettings.titleLanguage) { if !Demo.has("-demo-games") { await catalog.load(from: env.services.orbital) } }
        // Mientras algo baja, cómo va se lee del llavero que escribe quien baja, en toda la pestaña (la ficha, Descargas y
        // la portada lo ven igual; antes solo la ficha preguntaba).
        // Switch (ES-A): mientras tu Mac prepara algo, cómo va se le pregunta a la TV.
        .task(id: catalog.isPreparing) {
            while !Task.isCancelled, catalog.live, catalog.isPreparing {
                do { try await Task.sleep(for: DS.Games.prepPoll) } catch { return }
                await catalog.loadPreps(from: env.services.orbital)
            }
        }
        .task(id: catalog.isDownloading) {
            while !Task.isCancelled, catalog.live, catalog.isDownloading {
                await GameStates.shared.refresh()   // el llavero, fuera del hilo principal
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

    /// `-demo-game <id>` abre la ficha de un juego; `-demo-games-console <id>` una consola; `-demo-games-empty` la TV sin catálogo; `-demo-games-phone`, Juegos en tu iPhone.
    private func openDemo() {
        if Demo.has("-demo-games-empty") { catalog.games = []; catalog.reachable = false }
        if Demo.has("-demo-games-offline") { catalog.reachable = false }
        if Demo.has("-demo-switch-prep") { catalog.demoPreps() }
        if let id = Demo.value(after: "-demo-games-console"), let console = GameConsole.all.first(where: { $0.id == id }) {
            path.append(GameConsoleRoute(console: console))
        }
        // `-demo-game-art <url>`: el arte de los juegos de la muestra sale de <url>/<id>-cover.jpg, -hero.jpg y -logo.png (en el
        // simulador no hay arte de la TV; con un servidor local se revisa dónde caen la caja, el fondo y el logo). Lo que no
        // esté ahí sale como sin arte.
        if let raw = Demo.value(after: "-demo-game-art"), let base = URL(string: raw) {
            for i in catalog.games.indices {
                let id = catalog.games[i].id
                catalog.games[i].art = GameArtwork(cover: base.appendingPathComponent("\(id)-cover.jpg"),
                                                   hero: base.appendingPathComponent("\(id)-hero.jpg"),
                                                   logo: base.appendingPathComponent("\(id)-logo.png"))
            }
        }
        if let id = Demo.value(after: "-demo-game") { path.append(GameRoute(id: id)) }
        if let id = Demo.value(after: "-demo-game-saves") { path.append(GameRoute(id: id)) }   // la ficha abre la hoja
        if Demo.has("-demo-games-settings") { path.append(SettingsRoute()) }   // Ajustes › Juegos (AJ-A): la abre `SettingsView`
        if Demo.has("-demo-games-phone") { path.append(GamesPhoneRoute()) }   // Juegos en tu iPhone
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
/// mismos componentes… el icono para filtrar, el icono para ordenar»). Se puede abrir la ficha de cualquiera (P4).
///
/// Página de consola (Fernando, 3 dic 2026: «Vamos con PCA. Vamos con PPA. Vamos con PBA. Vamos con PEA»):
/// - PC-A: arriba la vitrina de la consola, su foto sobre su color, con tus datos (cuántos juegos, cuántos en tu iPhone, las
///   horas) y «Seguir con…» al último que jugaste. Con 1 juego la página ya no queda vacía.
/// - PP-A: la vitrina es `DSPageHeader`, la misma pieza que Colecciones, la repisa y los rankings.
/// - PB-A: con 1 a 3 juegos no hay nada que ordenar: se esconden el orden y los filtros y las cajas pasan a 2 columnas.
/// - Al bajar, la barra se porta como la de Juegos: con la vitrina a la vista solo flota «‹»; cuando sale, «Switch» y su vidrio.
struct GameConsoleView: View {
    var console: GameConsole?
    @State var filter = GameFilter.all
    @Environment(GamesCatalog.self) private var catalog
    @State private var order = GameOrder.recent
    /// La vitrina ya salió de la pantalla: el nombre pasa a la barra.
    @State private var scrolled = false

    var body: some View {
        let all = console.map { catalog.games(of: $0) } ?? catalog.visible
        let games = filter.apply(order.apply(all))
        let few = Self.isFew(all.count)
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                if let console { showcase(console, all) }
                if !few {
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
                }
                if games.isEmpty {
                    // Un vacío enseña qué hacer y regresa a todos (antes, «Nada por aquí.» en gris).
                    DSEmptyState(symbol: filter.emptySymbol, title: filter.emptyTitle, message: filter.emptyMessage, fills: false) {
                        Button("Ver todos") { filter = .all }
                    }
                } else {
                    LazyVGrid(columns: few ? Self.fewColumns : DS.Fold.columns(minimum: DS.Games.gridMin, spacing: DS.Space.s2)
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
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > DS.Games.consoleTitleAfter } action: { _, now in scrolled = now }
        .background(Backdrop())
        // Junto a «‹», sin subtítulo (1 dic 2026). Con vitrina, solo cuando la vitrina ya no se ve.
        .dsInlineTitle(console.map { Text($0.name) } ?? Text("Tus juegos"), shown: console == nil || scrolled)
        .toolbarBackground(console == nil || scrolled ? .automatic : .hidden, for: .navigationBar)
    }

    /// PB-A: de 1 a 3 juegos no hay nada que ordenar ni filtrar.
    static func isFew(_ count: Int) -> Bool { count <= DS.Games.fewGames }
    /// PB-A: con pocos, cajas más grandes (dos en el iPhone). Con lo ancho, tantas como quepan de `gridFewMin` (y en el Duo
    /// abierto, por mitad): con dos columnas fijas, en el Duo abierto salían dos cajas enormes con el nombre fuera de la
    /// pantalla, y en el cerrado el nombre bajo las pestañas (15 dic 2026).
    private static var fewColumns: [GridItem] {
        DS.Fold.columns(minimum: DS.Games.gridFewMin, spacing: DS.Space.s2)
            ?? [GridItem(.adaptive(minimum: DS.Games.gridFewMin), spacing: DS.Space.s2, alignment: .top)]
    }

    /// PC-A: la vitrina de la consola, con tus datos y «Seguir con…» al último que jugaste.
    private func showcase(_ console: GameConsole, _ games: [GameItem]) -> some View {
        let last = GameOrder.recent.apply(games.filter { $0.lastPlayedDays != nil }).first
        return DSPageHeader(style: .showcase(DS.Games.ConsoleTint.color(console.id)), title: Text(console.name),
                            detail: Self.detail(games)) {
            ConsoleEmblem(console: console, games: games, height: DS.PageHeader.showcaseEmblem)
        } action: {
            if let last {
                NavigationLink(value: GameRoute(id: last.id, play: last.place == .phone && last.playable)) {
                    Label { Text("Seguir con \(last.title)") } icon: { Image(systemName: "play.fill") }
                        .recipe(.labelLarge, color: DS.PageHeader.actionInk).lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
                }
                .buttonStyle(.plain)
                .padding(.top, DS.Space.s1)
                .accessibilityIdentifier("console-continue")
            }
        }
        .accessibilityIdentifier("console-showcase")
    }

    /// «5 juegos · 3 en tu iPhone · 21 h» · «1 juego · en tu iPhone · 4 h»: lo que la consola sabe de ti.
    static func detail(_ games: [GameItem]) -> Text {
        let here = games.filter { $0.place == .phone }.count
        let minutes = games.reduce(0) { $0 + $1.minutesPlayed }
        var parts: [Text] = [GameConsole.countText(games.count)]
        if here > 0 { parts.append(games.count == 1 ? Text("en tu iPhone") : Text("\(here) en tu iPhone")) }
        if minutes >= 60 { parts.append(Text("\(minutes / 60) h")) } else if minutes > 0 { parts.append(Text("\(minutes) min")) }
        return parts.dropFirst().reduce(parts[0]) { Text("\($0) · \($1)") }
    }
}

/// Lo que reconoce a una consola: su foto (la misma de la TV) o, si no tiene (PS2, Otras), las portadas de sus primeros juegos
/// encimadas. Lo usan su puerta (`ConsoleDoor`) y su vitrina (PC-A).
struct ConsoleEmblem: View {
    let console: GameConsole
    let games: [GameItem]
    let height: CGFloat

    var body: some View {
        if let photo = console.photo {
            Image(photo).resizable().scaledToFit()
                .frame(maxHeight: height)
                .accessibilityHidden(true)
        } else {
            // Las portadas de sus primeros juegos, encimadas: se reconoce la consola sin leer.
            let cover = height * DS.Games.doorCover / DS.Games.doorPhotoCompact
            HStack(spacing: -cover * DS.Games.doorOverlap / DS.Games.doorCover) {
                ForEach(games.prefix(3)) { game in
                    GameArt(title: game.title, url: game.art.cover, showsTitle: false, whole: true, maxPoints: DS.Games.boxArtPoints)
                        .frame(width: cover, height: cover / console.boxAspect)
                        .clipShape(.rect(cornerRadius: DS.Radius.xs, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: DS.Radius.xs, style: .continuous).strokeBorder(DS.surface, lineWidth: DS.Stroke.regular) }
                }
            }
            .frame(maxHeight: height)
            .accessibilityHidden(true)
        }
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
            ConsoleEmblem(console: console, games: games, height: compact ? DS.Games.doorPhotoCompact : DS.Games.doorPhoto)
                .frame(maxWidth: .infinity, alignment: .leading)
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
                // Regla de las puertas: el nombre entero con su letra, en dos renglones si hace falta (chica, en uno salía
                // «Game Boy Adv…» aun achicado). Solo con letra muy grande se achica un poco.
                title.recipe(.cardTitle).lineLimit(2).minimumScaleFactor(DS.Games.factShrink)
                detail.recipe(.data, color: DS.textMuted).lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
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

/// La caja de un juego en una rejilla o tira: la portada completa en la forma de la caja de su consola y su nombre, con su estado en el disco de la esquina (PE-A).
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
            // PE-A (Fernando, 3 dic 2026: «Vamos con PEA»): un solo estado, el mismo disco en la misma esquina. Lo que no corre en
            // el iPhone dice «Solo en la TV» con la tele, sin apagar la caja (apagada parecía que no cargó).
            .overlay(alignment: .bottomTrailing) { GamePlaceGlyph(game: game).padding(DS.Space.s1) }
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
        case .notYet: Text("solo en la TV")   // PE-A: lo mismo que dice su disco; el porqué, en la pista de VoiceOver
        case .canDownload: Text("se baja, \(game.sizeText)")
        case .preparing: game.prep != nil ? Text("esperando a tu Mac") : Text("la TV lo está preparando")
        case .downloading: game.prep != nil ? Text("preparando, \(n)\u{00A0}%") : Text("bajando, \(n)\u{00A0}%")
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
        // Switch (ES-A): lo que tu Mac prepara va como una bajada: esperando a la Mac, preparando, y luego su avance en dos tramos.
        if let prep, place != .phone {
            switch prep.step {
            case .waitsMac: return .preparing
            case .mac, .phone: return .downloading((prep.segments.mac + prep.segments.phone) / 2)
            case .failed: return .failed
            case .unconvertible: return .tvOnly   // «No se puede convertir»: vive en la TV, sin cómo bajarlo
            case .ready: break
            }
        }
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
/// La lista vive en `HomeGamesStore` (no en la vista): al volver del reproductor o abrir la app ya está, con lo último que se
/// supo, en vez de aparecer un rato después que el resto de Inicio (Fernando, 6 dic 2026).
struct HomeGamesSection: View {
    @Environment(AppEnvironment.self) private var env
    private var store: HomeGamesStore { .shared }

    var body: some View {
        if !store.games.isEmpty {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                DSSectionHead(title: Text("Seguir jugando"), eyebrow: Text("En tu iPhone")).padding(.horizontal, DS.Space.gutter)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                        ForEach(store.games) { game in
                            Button { GameSession.shared.play(game) } label: { GameRecentCover(game: game) }.buttonStyle(.plain)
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
    }
}

/// Los juegos de «Seguir jugando», fuera de la vista: se arman al momento con la biblioteca guardada de la última vez y
/// `HomeView` los refresca a la par de lo demás de Inicio (no después).
@MainActor @Observable final class HomeGamesStore {
    static let shared = HomeGamesStore()
    private static let libraryKey = "home.games.library"
    private(set) var games: [GameItem] = []

    private init() {
        if Demo.has("-demo-games") { games = Self.demoGames(); return }
        repick()
    }

    /// Vuelve a escoger con la biblioteca guardada y lo que este iPhone ya sabe (cuándo abriste cada juego, la fecha de tu
    /// partida). Lo llaman al abrir o cerrar un juego y cuando la TV no contesta: antes la fila solo cambiaba si la TV
    /// respondía y si la app pasaba al fondo, y lo jugado dentro de Orbital o lejos de la TV no salía (Fer, 11 dic 2026).
    func repick() {
        #if DEBUG
        if Demo.has("-demo-games") { return }   // la demostración tiene su propia fila
        #endif
        guard let data = UserDefaults.standard.data(forKey: Self.libraryKey),
              let library = try? JSONDecoder().decode([OrbitalRemote.LibraryGame].self, from: data) else { return }
        let fresh = Self.pick(library)
        if fresh != games { games = fresh }
    }

    func load(_ orbital: OrbitalRemote) async {
        if Demo.has("-demo-games") { games = Self.demoGames(); return }
        guard orbital.isConfigured, let library = try? await orbital.games() else {
            await GameStates.shared.refresh()
            repick()   // sin la TV: la biblioteca de la última vez, con las fechas de este iPhone al día
            return
        }
        if let data = try? JSONEncoder().encode(library) { UserDefaults.standard.set(data, forKey: Self.libraryKey) }
        await GameStates.shared.refresh()
        let fresh = Self.pick(library)
        if fresh != games { games = fresh }
    }

    private static func demoGames() -> [GameItem] {
        GamesCatalog.demo().games.filter { $0.phoneGame != nil && ($0.lastPlayedDays ?? .max) <= DS.Games.continueWithin }
            .sorted { ($0.lastPlayedDays ?? .max) < ($1.lastPlayedDays ?? .max) }
    }

    /// Lo elige `ContinuePlaying` (OrbitalCore, con prueba): cualquier juego de la TV que tenga app aquí y esté en el
    /// iPhone, no solo los cinco de antes, con la fecha más nueva que se sepa.
    private static func pick(_ library: [OrbitalRemote.LibraryGame]) -> [GameItem] {
        let states = GameStates.shared.saves, downloads = GameStates.shared.downloads, now = Date.now
        let picked = ContinuePlaying.pick(library, states: states, downloads: downloads, playedHere: PlayedHere.date,
                                          now: now, withinDays: DS.Games.continueWithin, byMac: MacPrepared.ids)
        // La tarjeta dice la fecha que la puso ahí (la de su partida, aunque abrieras la app directo), no otra.
        return GamesCatalog.items(picked.map(\.game), states: states, downloads: downloads, now: now,
                                  lastPlayed: Dictionary(picked.map { ($0.game.id, $0.last) }, uniquingKeysWith: { a, _ in a }))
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
