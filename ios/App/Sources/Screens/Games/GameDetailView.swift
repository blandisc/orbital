import OrbitalCore
import OrbitalPartidas
import SwiftUI
import UserNotifications

/// La ficha de un juego (P4–P9): dónde está, cómo va tu partida, cómo corre y cuánto llevas. «Jugar» si está aquí, «Bajar de
/// la TV» si no; mientras baja, cuánto falta y cancelar. Lo que no corre todavía dice por qué y deja intentarlo.
struct GameDetailView: View {
    let id: String
    /// Llegó desde «Jugar» del aviso de «ya está en tu iPhone» (CD-B): abre el juego al llegar.
    var autoPlay = false
    @State private var autoPlayed = false
    /// CD-B: el juego acaba de quedar en tu iPhone (la palomita sobre su arte, la vibración de «listo»).
    @State private var celebrating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Lo alto del reloj y la barra: en oscuro el arte sube detrás (como la ficha de una película).
    @State private var topInset: CGFloat = 0
    @Environment(\.tabAccessoryRoom) private var accessoryRoom
    @State private var belowHero: CGFloat = 0   // hasta la fila Favorito · Más · Bajar (`GameHeroFit`)
    @Environment(GamesCatalog.self) private var catalog
    @Environment(AppEnvironment.self) private var env
    @State private var problem: GameProblem?
    /// Fase 2: los días que le quedan al permiso de Apple de su app de consola (lo deja la app al abrir). Se lee una vez.
    @State private var engineDaysLeft: Int?
    /// «Ver qué quitar» (no cabe): la lista de lo que tienes en el iPhone, y de regreso a esta ficha.
    @State private var showOnPhone = false
    @State private var confirmUncarry = false
    @State private var confirmRemove = false
    @State private var confirmCancel = false
    /// «Llevar conmigo» no llegó a la TV: se dice con su «Reintentar» (no falla en silencio).
    @State private var carryFailed = false
    /// Si hay permiso de avisos: sin él no se promete «te aviso al terminar».
    @State private var canNotify = false
    /// Fase 6: la foto de dónde te quedaste (la tomó su app al salir), si la hay y lo último fue aquí.
    @State private var savePhoto: URL?
    /// Fase 6: lo que se sabe sin la TV (lo último que dejó la app) dice si hay que elegir.
    @State private var mustChoose = false
    /// Tus partidas, en una hoja que sube desde abajo (Fernando, 3 dic 2026: «en vez de que sea una pantalla, que sea una hoja»).
    @State private var showsSaves = Demo.has("-demo-game-saves")
    /// La caja ya pasó bajo la barra al deslizar: arriba se quedan la caja chica y el nombre.
    @State private var pinned = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if let game = catalog.game(id) {
            Group {
                if twoSides {
                    // JH-A (Fernando, 1 dic 2026): acostado, el fondo y la caja a la izquierda y lo tuyo a la derecha, que se
                    // recorre por su cuenta; en el Duo abierto cada lado cae en una mitad (nada cruza el pliegue).
                    HStack(spacing: 0) {
                        hero(game, height: WindowMetrics.column.height).frame(width: WindowMetrics.column.width / 2).clipped().ignoresSafeArea()
                        ScrollView { details(game).padding(.horizontal, DS.Space.gutter).padding(.bottom, DS.Layout.screenBottom) }
                            .contentMargins(.top, DS.Size.touchTarget + DS.Layout.screenTop, for: .scrollContent)   // bajo el renglón de la barra (atrás, la hora)
                            .frame(width: WindowMetrics.column.width / 2)
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                            if movieHero { cardHero(game) } else { hero(game) }
                            details(game).padding(.horizontal, DS.Space.gutter).coordinateSpace(.named(GameHeroFit.space))
                        }
                        .padding(.bottom, DS.Layout.screenBottom)
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
                }
            }
            .ignoresSafeArea(edges: twoSides || movieHero ? [] : .top)
            .overlay(alignment: .top) { GamePinnedTitle(game: game).pinnedInBar(pinned && !twoSides) }
            .background(Backdrop())
            .navigationBarTitleDisplayMode(.inline)
            .appSheet(item: $problem) { found in
                GameProblemPrompt(problem: found, game: game, free: catalog.freeGigabytes, act: { solve(found, game) },
                                  other: found == .cellular ? { problem = nil; catalog.perform(.bajarConDatos, game.id) } : nil) { problem = nil }
            }
            .navigationDestination(isPresented: $showOnPhone) { GamesPhoneView() }
            .appSheet(isPresented: $showsSaves) { GameSavesView(id: game.id).environment(catalog) }
            .onChange(of: scenePhase) { _, phase in if phase == .active { readSavePhoto(game) } }
            .onChange(of: GameSession.shared.closes) { readSavePhoto(game) }   // UP-A: el regreso lo lleva GameSession
            .onChange(of: game.place) { old, new in
                guard case .downloading = old, new == .phone else { return }
                withAnimation(DS.Motion.grow(reduceMotion)) { celebrating = true }
                Task {
                    do { try await Task.sleep(for: DS.Games.readyCelebration) } catch { return }
                    withAnimation(DS.Motion.base(reduceMotion)) { celebrating = false }
                }
            }
            .task {
                guard autoPlay, !autoPlayed, game.place == .phone, game.playable else { return }
                autoPlayed = true
                play()
            }
            .task(id: game.phoneGame?.partida) { readSavePhoto(game) }
            .task {
                let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                canNotify = status == .authorized || status == .provisional
            }
            // Cuando el juego ya está en la lista (en la demo llega después de abrir la ficha).
            .task(id: catalog.game(id)?.phoneGame?.engine.id) {
                guard let engine = catalog.game(id)?.phoneGame?.engine else { return }
                engineDaysLeft = Demo.value(after: "-demo-motor-vence").flatMap(Int.init) ?? MotorInfo.leer(motor: engine.id)?.diasQueQuedan()
            }
            // Desde la ficha se escucha cómo tienes el teléfono: al tocar «Jugar» el juego ya abre de pie o acostado
            // aunque la app venga en frío (revisión del 14 dic 2026).
            .onAppear { Orientation.beginDeviceNotifications(); GameInsideView.noteSide() }
            .onDisappear { Orientation.endDeviceNotifications() }
            .onReceive(NotificationCenter.default.publisher(for: Orientation.deviceDidRotate)) { _ in GameInsideView.noteSide() }
            .onAppear {
                if let raw = Demo.value(after: "-demo-game-toast") { GameSession.shared.finished(.saved(GameItem.Save(rawValue: raw) ?? .synced), game: game, env: env) }
                if let raw = Demo.value(after: "-demo-game-sheet") { problem = GameProblem(rawValue: raw) }
                if Demo.has("-demo-game-downloading") { catalog.downloadSample(game.id) }
                // Fase 3 en el simulador: `-demo-game-issue «sin red»|cambió|…` (lo que dejaría quien baja) y
                // `-demo-game-tvproblem mac|demasiados|preparar` (lo que diría la TV).
                if let nota = Demo.value(after: "-demo-game-issue") { catalog.demoDownload(game.id, nota: nota) }
                if let why = Demo.value(after: "-demo-game-tvproblem") { catalog.demoTVProblem(game.id, why) }
                if Demo.has("-demo-game-launch") { GameSession.shared.open = .init(game: game, inside: true) }   // con -demo-game-hold o -demo-game-play
                // Fase 8 en el simulador: `-demo-game-cloud listo|subiendo|"en cola"|preparando|problema`.
                if let state = Demo.value(after: "-demo-game-cloud") { catalog.demoCloud(game.id, state) }
            }
        } else {
            DSEmptyState(symbol: "questionmark.square.dashed", title: Text("Ese juego ya no está en la TV")) { EmptyView() }
        }
    }

    private func readSavePhoto(_ game: GameItem) {
        guard let phone = game.phoneGame, let partida = phone.partida else { savePhoto = nil; mustChoose = false; return }
        let saves = GameSaves(partida: partida, motor: phone.engine.id, juego: phone.id)
        savePhoto = saves.photoIsCurrent ? saves.fotoURL : nil
        mustChoose = saves.mustChoose
    }

    /// UP-A: abrir, la guía de la primera vez (P10) y el regreso (P23, P24) son los mismos desde cualquier pantalla.
    private func play() { if let game = catalog.game(id) { GameSession.shared.play(game) } }

    /// El fondo ancho de la TV con su logo encima, como la ficha de una película (UX1-B); sin fondo, la portada.
    /// El Duo abierto y de pie (o a medio abrir): la portada llega hasta el pliegue.
    /// Acostado en un iPhone: dos lados (JH-A). El Duo abierto y acostado, como la ficha de una película (Fernando, 4 dic
    /// 2026: «una sola columna que se hace ancha y no dos»): el fondo de orilla a orilla arriba y lo demás debajo; a medio
    /// abrir, los botones y el texto se quedan en la mitad izquierda (`DS.Fold.half`), sin cruzar el pliegue.
    private var twoSides: Bool { WindowMetrics.column.width > WindowMetrics.column.height && !WindowMetrics.duoInner }

    /// El nombre, la acción, tu partida, las piezas y de qué trata (de pie bajo el fondo; acostado, a la derecha).
    @ViewBuilder private func details(_ game: GameItem) -> some View {
        // Como la ficha de una película (pulido de Juegos, 1 dic 2026): el nombre y su línea de datos, la acción con
        // lo que le pasa a tu partida, de qué trata y, al final, «Detalles». Entre grupos, el aire de subsección.
        VStack(alignment: .leading, spacing: DS.Layout.betweenSubsections) {
            VStack(alignment: centered ? .center : .leading, spacing: DS.Space.s2) {
                if game.art.logo == nil { Text(game.title).recipe(.title).multilineTextAlignment(centered ? .center : .leading) }
                DataLine(parts: game.dataParts, color: DS.textMuted)
            }
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                actions(game)
                // JF-B y pulido del 7 dic 2026: Orbital ya prepara sola el modo rápido (PIN y su VPN), así que solo se dice algo
                // cuando falta un paso, con el mismo nombre que en Ajustes › Juegos › Modo rápido.
                if game.needsFastMode, game.playable, case .problem(let missing) = RapidModeProbe.quickState() {
                    GameStatusLine(symbol: "bolt.slash", text: Text("Modo rápido: \(Text(RapidModeSection.status(.problem(missing))))"))
                }
                oneDriveLine(game)   // OD-B: junto a «Bajar» y «Jugar», donde decides bajar
                tiles(game).measuresBelowHero($belowHero)
                extraRows(game)
                if let phone = game.phoneGame, phone.partida != nil, game.place == .phone, game.playable {
                    // Fase 6 (PJ1-A cumplido): la fila abre tus partidas de verdad, con la foto de dónde te quedaste.
                    Button { showsSaves = true } label: {
                        HStack(spacing: DS.Space.s2) {
                            if let photo = savePhoto { GameSavePhoto(url: photo, title: game.title).frame(width: DS.Games.savePhotoWidth) }
                            if game.downloadable || mustChoose { GameSaveLine(save: mustChoose ? .choose : game.save) }
                            else { GameNewsLine(news: GameSaveNews.from(phone.partida.flatMap { GameStates.shared.saves[$0] }, since: nil), onArt: false) }
                            Spacer(minLength: DS.Space.s2)
                            Image(systemName: "chevron.forward").font(DS.TextRecipe.caption.font).foregroundStyle(DS.textMuted)
                        }
                        .frame(minHeight: DS.Size.touchTarget).contentShape(.rect)   // toda la fila se toca (44 pt)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text("Abre tus partidas"))
                    .accessibilityIdentifier("game-saves-row")
                } else if let phone = game.phoneGame, !game.downloadable {
                    // Lo que dejó su app de consola (UX1-B), la misma línea del telón.
                    GameNewsLine(news: GameSaveNews.from(phone.partida.flatMap { GameStates.shared.saves[$0] }, since: nil),
                                 shares: phone.partida != nil, onArt: false)
                } else if game.place == .phone, game.playable {
                    GameSaveLine(save: game.save)
                }
                if !game.playable {
                    GameStatusLine(symbol: "nosign", text: Text("Todavía no corre en el iPhone"))
                    if let note = game.note {
                        Text("\(Text(note)). Puedes intentarlo igual; tu partida de la TV no se toca.")
                            .recipe(.body, color: DS.textMuted)
                    }
                }
                if let hint = game.versionHint { Text(hint).recipe(.footnote, color: DS.eyebrow) }
                if game.place == .tv, game.downloadable { Text(Self.downloadNote(cloud: game.cloud?.ready == true, notifies: canNotify)).recipe(.footnote, color: DS.textMuted) }
            }
            .frame(maxWidth: actionsWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)   // en el Duo abierto, al centro como «Ver»
            // Como la sinopsis de una película: de qué trata, justo bajo las acciones; «Detalles» al final.
            if let about = game.about {
                FoldingText(text: about, lines: DS.TitleAction.synopsisLines, identifier: "game-about-more")
                    .frame(maxWidth: DS.Fold.splits ? DS.Fold.half : DS.TitleAction.wideReading, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                DSSectionHead(title: Text("Detalles"))
                GameFactTiles(game: game, spansFold: !twoSides)   // JF-A: las piezas con ícono
                facts(game)
            }
            .frame(maxWidth: DS.Fold.splits ? DS.Fold.half : DS.TitleAction.wideReading, alignment: .leading)
        }
        // En el Duo abierto y de pie, todo en la misma columna al centro (8 dic 2026, la captura de Pikmin: los botones a la
        // izquierda con hueco a la derecha y la descripción a todo lo ancho; la línea de datos bajo la pestaña de la orilla).
        .frame(maxWidth: centered ? DS.TitleAction.wideColumn : nil, alignment: .leading)
        .frame(maxWidth: centered ? .infinity : nil)
    }

    /// Lo que se hace (la acción y lo que le pasa a tu partida), como la columna de la ficha de una película: a medio abrir, en
    /// la mitad izquierda (no cruza el pliegue); en el Duo abierto, el ancho de la columna de la ficha ancha («Jugar» de
    /// orilla a orilla en 951 pt se veía como una barra); en el iPhone, todo el ancho.
    /// El Duo abierto y de pie: el nombre, sus datos y «Jugar» al centro en la columna de la ficha ancha de una película
    /// (`DS.TitleAction.wideColumn`), como «Ver» (Fernando, 8 dic 2026: «sigue sin estar centrado como en las películas»).
    /// Acostado también al centro (Fernando, 8 dic 2026, en su iPhone: «siguen sin corregir la landing page de los juegos…
    /// que esté centrada»): a la izquierda dejaba media pantalla vacía. A medio abrir, en la mitad izquierda (no cruza el
    /// pliegue); en el iPhone, como siempre.
    private var centered: Bool { WindowMetrics.duoInner && !DS.Fold.splits }

    private var actionsWidth: CGFloat? {
        DS.Fold.splits ? DS.Fold.half : WindowMetrics.duoInner ? DS.TitleAction.wideColumn : nil
    }

    /// El arte de la ficha de una película (`cardHero`): en el iPhone de pie. El Duo (abierto o de pie) y lo ancho siguen con
    /// el suyo, que mide su alto con la pantalla (en 951 pt, la proporción del iPhone dejaba el arte de pantalla y media).
    private var movieHero: Bool { !twoSides && !WindowMetrics.duoInner && WindowMetrics.column.width <= DS.TitleAction.readableWidth }

    private var duoStand: Bool { WindowMetrics.foldAcross }   // solo a medio abrir: abierto del todo, la pantalla entera

    private func hero(_ game: GameItem, height: CGFloat? = nil) -> some View {
        GameArt(title: game.title, url: game.art.hero ?? game.art.cover, showsTitle: false, whole: game.art.hero == nil)   // sin fondo, la caja completa
            .frame(height: height ?? (duoStand ? WindowMetrics.duoFoldTop + WindowMetrics.foldWidth + DS.TitleAction.duoFoldAir - DS.Layout.titleToContent   // de pie: el título empieza después del pliegue, sin medir (al deslizar se quedaba pegado)
                     : HomeBoard.duo ? WindowMetrics.column.width / HomeBoard.duoHeroAspect   // el Duo abierto: la portada baja de Juegos; si no, «Jugar» quedaba bajo la barra
                                     : WindowMetrics.duoBook ? WindowMetrics.column.height * DS.Games.duoBookHeroShare   // abierto y acostado: «Jugar» arriba de la barra sin deslizar (7 dic 2026)
                                     : min(WindowMetrics.column.width * DS.Games.heroShare, DS.Games.heroMax)))
            .clipped()
            .overlay { LinearGradient(colors: [.clear, DS.bg], startPoint: .center, endPoint: .bottom) }
            // QJ-C (Fernando, 3 dic 2026: «me gustaría que el póster estuviera al lado izquierdo… y tal vez pones el icono del
            // juego del lado derecho»): la caja a la izquierda, donde empieza la lectura, y el logo a la derecha.
            .overlay(alignment: .bottom) {
                // QJ-C dentro de la columna: la caja a su izquierda y el logo a su derecha; en el Duo de pie, la columna al
                // centro (antes cada uno en su orilla, lejos).
                pinWhenUnderBar(HStack(alignment: .bottom, spacing: DS.Space.s2) {
                    heroBox(game)
                    Spacer(minLength: 0)
                    heroLogo(game)
                })
                .frame(maxWidth: centered ? DS.TitleAction.wideColumn : nil)
                .padding(.horizontal, DS.Space.gutter)
            }
            .opacity(game.playable ? 1 : DS.Games.unavailable)
            .overlay { readyMark }
            .scaleEffect(celebrating && !reduceMotion ? DS.Games.readyLift : 1)
    }

    /// La caja (o el logo, sin caja) ya pasó bajo la barra: se mide su borde de abajo al deslizar, en cualquier tamaño (el
    /// Duo cerrado, el abierto, la caja 3:4), en lugar de adivinarlo por el alto del arte (revisión del 14 dic 2026).
    private func pinWhenUnderBar(_ row: some View) -> some View {
        row.onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY < topInset + DS.Size.touchTarget } action: { past in
            withAnimation(DS.Motion.base(reduceMotion)) { pinned = past }
        }
    }

    /// QJ-C: el logo a la derecha del arte (sin logo, el nombre va debajo, en la ficha).
    @ViewBuilder private func heroLogo(_ game: GameItem) -> some View {
        if let logo = game.art.logo {
            RemoteImage(url: logo, maxPoints: DS.Games.logoMaxPoints) { phase in
                if case .success(let image) = phase { image.resizable().scaledToFit() } else { Text(game.title).recipe(.title).multilineTextAlignment(.trailing) }
            }
            .frame(maxWidth: game.art.hero != nil && game.art.cover != nil ? DS.Games.logoBesideBox : DS.Games.logoMaxPoints,
                   maxHeight: DS.Games.logoHeight, alignment: .bottomTrailing)
            .accessibilityElement().accessibilityLabel(Text(game.title)).accessibilityAddTraits(.isHeader)
        }
    }

    /// QJ-C: la caja a la izquierda, sobre el fondo (sin fondo, el arte ya es la caja).
    @ViewBuilder private func heroBox(_ game: GameItem) -> some View {
        // JF-A: con fondo propio, su caja encima (como el hub de un juego en la consola); sin fondo, el arte ya es la caja.
        if game.art.hero != nil, let cover = game.art.cover {
            GameArt(title: game.title, url: cover, showsTitle: false, whole: true, maxPoints: DS.Games.boxArtPoints)
                .aspectRatio(game.console.boxAspect, contentMode: .fit)
                .frame(width: DS.Games.fichaBox)
                .clipShape(.rect(cornerRadius: DS.Radius.md, style: .continuous))
                // Ya bajado: la misma palomita que en las listas, en la esquina de su caja (en lugar de la pieza
                // «Dónde se juega», que no decía nada; Fernando, 3 dic 2026).
                .overlay(alignment: .bottomTrailing) {
                    if game.place == .phone { GamePlaceGlyph(game: game).padding(DS.Space.s1) }
                }
                .shadow(DS.Elevation.medium)
                .accessibilityHidden(true)
        }
    }

    /// Como la ficha de una película (Fernando, 4 dic 2026: «más similar… para que se sienta la misma aplicación»): el arte es
    /// el de las películas (`BleedArt`): en claro, una tarjeta con esquinas; en oscuro, de orilla a orilla detrás del reloj y
    /// la barra, y al deslizar se recoge igual. Encima, la caja a la izquierda y el logo a la derecha (QJ-C).
    private func cardHero(_ game: GameItem) -> some View {
        let extra = scheme == .dark ? topInset : 0
        let width = WindowMetrics.column.width
        // En el teléfono ancho y bajo (el Duo cerrado) el arte cede, como en la ficha de una película: si no, «Jugar» quedaba
        // tapado por la tira «Jugando en la consola» y las pestañas (8 dic 2026).
        // Con letra de accesibilidad cede como en la de una película (`heroAspectMaxLarge`): «Jugar» quedaba debajo de la tira
        // «Jugando en la consola» (15 dic 2026).
        let base = typeSize.isAccessibilitySize ? DS.TitleAction.heroAspectMaxLarge
            : WindowMetrics.shortPhone ? DS.TitleAction.heroAspectMax : DS.TitleAction.heroAspect
        let fit = GameHeroFit.aspect(width: width, base: base, extra: extra, below: belowHero, accessory: accessoryRoom, bigType: typeSize.isAccessibilitySize)
        let aspect = extra > 0 && width > 0 ? width / (width / fit + extra) : fit
        return BleedArt(url: (game.art.hero ?? game.art.cover)?.absoluteString, title: game.title, aspect: aspect, collapses: true,
                        fallback: game.art.hero == nil ? nil : game.art.cover?.absoluteString, missingSymbol: "gamecontroller", standInPhoto: game.console.photo,
                        fadesTop: false, raised: extra) {
            pinWhenUnderBar(HStack(alignment: .bottom, spacing: DS.Space.s4) {
                heroBox(game)
                Spacer(minLength: 0)
                heroLogo(game)
            })
        }
        .opacity(game.playable ? 1 : DS.Games.unavailable)
        .overlay { readyMark }
        .scaleEffect(celebrating && !reduceMotion ? DS.Games.readyLift : 1)
        .padding(.top, -extra)
    }

    /// CD-B: la palomita de «listo» sobre el arte, con su vibración; con «Reducir movimiento», un fundido.
    private var readyMark: some View {
        WatchedMark(watched: celebrating, tint: DS.paper)
            .scaleEffect(DS.Games.readyMarkScale)
            .padding(DS.Space.s4)
            .background { if celebrating { Circle().fill(DS.scrimStrong) } }
            .allowsHitTesting(false)
            .dsFeedback(.success, trigger: celebrating) { old, new in !old && new }   // llegó «listo» tras bajar el juego, no al abrir
    }

    @ViewBuilder private func actions(_ game: GameItem) -> some View {
        HStack(spacing: DS.Space.s2) {
            switch game.place {
            case .phone:
                if catalog.live, let file = GameDownloads.file(of: game), let engine = game.phoneGame?.engine {
                    // IN2-A: con Delta o XeniOS el juego se pasa con «Abrir con…» (un paso más, pero funciona hoy).
                    ShareLink(item: file) { Label("Abrir con \(engine.name)", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }   // no-es-título: el nombre de una app
                        .dsPrimaryButton().dsControlSize(.large)
                } else if game.playable {
                    Button(action: play) { Label("Jugar", systemImage: "play.fill").frame(maxWidth: .infinity) }
                        .dsPrimaryButton().dsControlSize(.large)
                } else {
                    Button(action: play) { Text("Intentar de todos modos").frame(maxWidth: .infinity) }
                        .dsGlassButton().dsControlSize(.large)
                }
            case .tv where game.console == .nintendoSwitch && catalog.live:
                SwitchPrepActions(game: game)   // Switch sin emulador (ES-A): se lo pide a tu Mac; mientras, los dos tramos
            case .tv where game.engineSetup != nil:
                if let setup = game.engineSetup { EngineSetupNote(setup: setup, console: game.console) }
            case .tv where !game.downloadable:
                // Sin app de consola en este iPhone o sin archivo que bajar: se juega en la TV (IJ1-A) y se dice por qué.
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    GameStatusLine(symbol: game.whyOnTV.symbol, text: game.whyOnTV.title)
                    if let detail = game.whyOnTV.detail { detail.recipe(.footnote, color: DS.textMuted) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .tv:
                if let issue = game.downloadIssue {
                    // Fase 3: la bajada se detuvo por algo con nombre; el botón la retoma donde iba.
                    VStack(alignment: .leading, spacing: DS.Space.s2) {
                        GameIssueNote(issue: issue)
                        Button { retry(issue, game) } label: { Label(issue.action, systemImage: issue == .noSpace ? "trash" : "arrow.clockwise").frame(maxWidth: .infinity) }
                            .dsPrimaryButton().dsControlSize(.large)
                    }
                } else if game.playable {
                    // JD-C (Fernando, 4 dic 2026): como una película, «Jugar» arriba y «Bajar» entre las tarjetas; hasta bajarlo aquí no corre.
                    Button(action: {}) { Label("Jugar", systemImage: "play.fill").frame(maxWidth: .infinity) }
                        .dsPrimaryButton().dsControlSize(.large).disabled(true)
                        .accessibilityHint(Text("Bájalo para jugar aquí"))
                } else {
                    // E6-A: lo que no corre se puede intentar, pero no se ofrece como la acción principal.
                    Button { download(game) } label: { Label("Bajar para intentarlo", systemImage: "arrow.down").frame(maxWidth: .infinity) }
                        .dsGlassButton().dsControlSize(.large)
                }
            case .downloading(let done):
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    DSProgress(fraction: done)
                    game.downloadLine(speed: catalog.speeds[game.id]).recipe(.data, color: DS.textMuted)
                    HStack(spacing: DS.Space.s2) {
                        if game.downloadNote == "espera wifi" {   // fase 4: también en la muestra
                            Button("Bajar con datos", systemImage: "antenna.radiowaves.left.and.right") { catalog.perform(.conDatos, game.id) }
                                .dsSecondaryButton().dsControlSize(.regular)
                        } else if catalog.live {
                            if game.downloadStopped {
                                Button("Reanudar", systemImage: "arrow.down") { catalog.perform(.seguir, game.id) }.dsSecondaryButton().dsControlSize(.regular)
                            } else {
                                Button("Pausar", systemImage: "pause.fill") { catalog.perform(.pausa, game.id) }.dsSecondaryButton().dsControlSize(.regular)
                            }
                        }
                        Button("Cancelar la bajada") { confirmCancel = true }.dsSecondaryButton().dsControlSize(.regular)
                            .dsConfirm(Text("¿Cancelar la bajada?"), isPresented: $confirmCancel) {
                                Button("Cancelar la bajada", role: .destructive) { catalog.perform(.quitar, game.id) }
                                Button("Seguir bajando", role: .cancel) {}
                            } message: {
                                Text("Se borra lo que ya bajó.")
                            }
                    }
                }
            }
        }
    }

    /// Como las películas (Guardar · Descargar · Vista · Tráiler; Fernando, 4 dic 2026: «estilo de botones… que se sienta la
    /// misma aplicación»): bajo la acción, las tarjetas de acción (`ActionTileLabel`), todas del mismo ancho. Antes eran un ♥ y
    /// un «···» redondos junto a «Jugar». Lo que baja no las lleva (sus botones son pausar y cancelar).
    @ViewBuilder private func tiles(_ game: GameItem) -> some View {
        if case .downloading = game.place {} else {
            ViewThatFits(in: .horizontal) {
                ActionTileRow { tileItems(game) }
                VStack(spacing: DS.Space.s2) { tileItems(game) }   // letra muy grande: una debajo de otra
            }
            .dsConfirm(Text("¿Quitar \(game.title) del iPhone?"), isPresented: $confirmRemove) {
                Button("Quitar del iPhone", role: .destructive) { catalog.perform(.quitar, game.id) }
                Button("Dejarlo", role: .cancel) {}
            } message: {
                Text("Liberas \(game.sizeText). Tu partida se queda en la TV; para volver a jugar aquí hay que bajarlo otra vez.")
            }
            .dsConfirm(Text("¿No guardar \(game.title) en OneDrive?"), isPresented: $confirmUncarry) {
                Button("Dejarlo", role: .cancel) {}
                Button("No guardar en OneDrive", role: .destructive) { Task { await catalog.carry(game.id, false, orbital: env.services.orbital) } }
            } message: {
                Text("Se borra la copia de tu OneDrive. El juego se queda en la TV y en tu iPhone. Fuera de casa no se podrá bajar.")
            }
        }
    }

    /// Favorito · Partidas · Más · Bajar, en ese orden; cada una solo si aplica (la fila se reparte sin hueco).
    @ViewBuilder private func tileItems(_ game: GameItem) -> some View {
        Button { catalog.toggleFavorite(game.id) } label: {
            ActionTileLabel(title: Text("Favorito"), symbol: game.favorite ? DS.Favorites.symbolFilled : DS.Favorites.symbol, active: game.favorite, tint: DS.Favorites.filled, quietFrame: true)
        }
        .buttonStyle(.plain).frame(maxWidth: .infinity)
        .accessibilityLabel(game.favorite ? Text("Quitar de favoritos") : Text("Agregar a favoritos"))
        .accessibilityIdentifier("game-favorite")
        if game.playable, GameSavesView.ready, game.phoneGame?.partida != nil {
            Button { showsSaves = true } label: { ActionTileLabel(title: Text("Partidas"), symbol: "clock.arrow.circlepath") }
                .buttonStyle(.plain).frame(maxWidth: .infinity)
                .accessibilityIdentifier("game-saves-tile")
        }
        // OD-B: OneDrive ya no es una tarjeta (la TV lo guarda sola, y la tarjeta parecía un paso por hacer): su único ajuste vive en «Más».
        if catalog.reachable, game.cloud != nil || (game.cloudOk && (game.tvFile || game.downloadable)) {
            Menu {
                if game.cloud != nil {
                    Button("No guardar en OneDrive", systemImage: "externaldrive.badge.xmark", role: .destructive) { confirmUncarry = true }
                } else {
                    Button("Guardar en OneDrive", systemImage: "externaldrive.badge.plus") { carry(game) }
                }
            } label: { ActionTileLabel(title: Text("Más"), symbol: "ellipsis") }
                .buttonStyle(.plain).frame(maxWidth: .infinity)
                .accessibilityIdentifier("game-more")
        }
        // JD-C: la cuarta tarjeta es «Bajar» (lo que ya está en el iPhone dice «En el iPhone» y pregunta antes de quitarlo, como
        // «Descargar» → «Lista» en una película). Sin archivo que bajar, no sale: la fila se reparte sin hueco.
        if game.place == .tv, game.downloadable, game.downloadIssue == nil {
            Button { download(game) } label: { ActionTileLabel(title: Text("Bajar"), symbol: DS.Symbol.download) }
                .buttonStyle(.plain).frame(maxWidth: .infinity)
                .accessibilityLabel(Text("Bajar de la TV"))
                .accessibilityIdentifier("game-download")
        } else if catalog.removable(game) {
            Button { confirmRemove = true } label: { ActionTileLabel(title: Text("En el iPhone"), symbol: "checkmark.circle.fill", active: true, quietFrame: true) }
                .buttonStyle(.plain).frame(maxWidth: .infinity)
                .accessibilityLabel(Text("Quitar del iPhone"))
                .accessibilityIdentifier("game-on-phone")
        }
    }

    /// Lo que antes vivía en «Más»: abrir en la app de consola y los ajustes para jugar, en renglones bajo la acción.
    @ViewBuilder private func extraRows(_ game: GameItem) -> some View {
        if let phone = game.phoneGame, InsideLaunch.ready(phone, console: game.console.id) {
            Button { if let game = catalog.game(id) { GameSession.shared.play(game, inside: false) } } label: { extraRow(Text("Abrir en \(phone.engine.name)"), "arrow.up.forward.app") }   // no-es-título: la app de consola
                .buttonStyle(.plain)
        }
        NavigationLink { GamePlaySettings() } label: { extraRow(Text("Ajustes para jugar"), "circle.grid.cross") }.buttonStyle(.plain)
    }

    private func extraRow(_ title: Text, _ symbol: String) -> some View {
        HStack(spacing: DS.Space.s2) {
            Label { title } icon: { Image(systemName: symbol) }.recipe(.label, color: DS.textMuted)
            Spacer(minLength: DS.Space.s2)
            Image(systemName: "chevron.forward").font(DS.TextRecipe.caption.font).foregroundStyle(DS.textMuted)
        }
        .frame(minHeight: DS.Size.touchTarget).contentShape(.rect)
    }

    /// Lo que conviene saber antes de jugar, en renglones.
    /// Lo que no cabe en una pieza (JF-A): avisos y datos largos, en renglones debajo de las piezas.
    private func facts(_ game: GameItem) -> some View {
        VStack(spacing: 0) {
            if game.place == .tv, game.downloadable {
                GameFact(label: "Necesita", value: Text("\(Int(game.neededGigabytes.rounded(.up))) GB · tienes \(Int(catalog.freeGigabytes)) libres"))
            }
            if game.playable, let note = game.note { GameFact(label: "Qué se sabe", value: Text(note)) }
            if let extras = Self.extrasText(game) { GameFact(label: "Incluye", value: extras) }
            if let daysCount = engineDaysLeft, daysCount <= GameItem.engineWarningDays, let engine = game.phoneGame?.engine {
                GameFact(label: "Su app", value: daysCount == 0 ? Text("\(Text(verbatim: engine.name)) ya no abre: se reinstala desde la Mac")   // no-es-título: el nombre de la app de consola
                                                               : Text("\(Text(verbatim: engine.name)) deja de abrir en \(daysCount) días: se reinstala desde la Mac"))   // no-es-título: la app de consola
            }
        }
    }

    /// Fase 7: lo que viaja con un juego de Switch, con las palabras de la TV (`extras` en menus-settings.js).
    static func extrasText(_ game: GameItem) -> Text? {
        switch (game.withUpdate, game.extras) {
        case (false, 0): nil
        case (true, 0): Text("Con su actualización")
        case (true, 1): Text("Con su actualización · 1 extra")
        case (true, let n): Text("Con su actualización · \(n) extras")
        case (false, 1): Text("1 extra")
        case (false, let n): Text("\(n) extras")
        }
    }

    /// Cómo va la copia en tu OneDrive (fase 8), con las mismas palabras que la TV (`cloudValue` en menus-settings.js;
    /// design/vocabulario.json lo cuida). El porcentaje se trunca en los dos: nunca «100 %» antes de terminar.
    static func cloudText(_ cloud: OrbitalRemote.Cloud) -> Text {
        switch cloud.state {
        case "listo": Text("En tu OneDrive")
        case "subiendo": Text("Subiendo \(Int(cloud.fraction * 100))\u{00A0}%")
        case "preparando": Text("Preparando")
        case "problema": Text("No se pudo subir")
        default: Text("En fila para subir")
        }
    }

    /// Qué pasa al bajar: de dónde viene y si te avisa (solo con permiso de avisos).
    static func downloadNote(cloud: Bool, notifies: Bool) -> LocalizedStringKey {
        switch (cloud, notifies) {
        case (true, true): "Se baja aunque cierres Orbital: en casa, de la TV; fuera, de tu OneDrive. Te aviso al terminar."
        case (true, false): "Se baja aunque cierres Orbital: en casa, de la TV; fuera, de tu OneDrive."
        case (false, true): "Se baja en casa, por wifi, aunque cierres Orbital. Te aviso al terminar."
        case (false, false): "Se baja en casa, por wifi, aunque cierres Orbital."
        }
    }

    /// OD-B: de OneDrive la ficha no dice nada cuando todo está bien (la TV lo guarda sola). Solo habla cuando cambia lo que puedes
    /// hacer: fuera de casa no se podrá bajar (aún no termina, falló o lo apagaste). Junto a «Bajar», con palabras de persona.
    @ViewBuilder private func oneDriveLine(_ game: GameItem) -> some View {
        let outside = game.cloudOk && game.place == .tv && (game.tvFile || game.downloadable)
        if game.cloud?.state == "problema" || carryFailed {
            DSProblem(title: Text("Aún no se puede bajar fuera de casa"),
                      detail: carryFailed ? Text("La TV no contestó. Revisa que esté prendida.")
                                          : Text(verbatim: game.cloud.flatMap { $0.how.isEmpty ? nil : $0.how } ?? String(localized: "La TV no pudo guardarlo en tu OneDrive.")),
                      symbol: "externaldrive.badge.xmark") {
                Button("Reintentar", systemImage: "arrow.clockwise") { carry(game) }.dsProblemFix(primary: true)
            }
            .transition(.opacity)
        } else if outside, let cloud = game.cloud, !cloud.ready {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                GameStatusLine(symbol: "clock", text: Text("Aún no se puede bajar fuera de casa"))
                (cloud.state == "subiendo" ? Text("La TV lo está guardando en tu OneDrive · \(Int(cloud.fraction * 100))\u{00A0}%")
                                           : Text("La TV lo guardará en tu OneDrive en cuanto pueda."))
                    .recipe(.footnote, color: DS.textMuted)
            }
        } else if outside, game.cloud == nil {
            GameStatusLine(symbol: "externaldrive.badge.xmark", text: Text("No se guarda en OneDrive · Fuera de casa no se podrá bajar"))
        }
    }

    /// «Llevar conmigo» y «Reintentar»: la TV empieza a subirlo; si no contesta, se dice.
    private func carry(_ game: GameItem) {
        Task {
            let ok = await catalog.carry(game.id, true, orbital: env.services.orbital)
            withAnimation(DS.Motion.base(reduceMotion)) { carryFailed = !ok }
        }
    }

    private func download(_ game: GameItem) {
        if game.neededGigabytes > Double(catalog.freeGigabytes) { problem = .noSpace; return }
        if GameDownloads.onCellular { problem = .cellular; return }   // fase 4: con datos se pregunta antes
        catalog.perform(.bajar, game.id)
    }

    /// El botón de cada problema hace lo que dice (fase 3) y te deja en esta ficha.
    private func solve(_ found: GameProblem, _ game: GameItem) {
        problem = nil
        switch found {
        case .tvDown: Task { if catalog.live { await catalog.load(from: env.services.orbital) }; download(game) }
        case .noSpace: showOnPhone = true
        case .offline, .tvPlaying: play()
        case .cellular: catalog.perform(.bajarConWifi, game.id)
        }
    }

    private func retry(_ issue: EngineLink.DownloadState.Issue, _ game: GameItem) {
        switch issue {
        case .noSpace: if game.neededGigabytes > Double(catalog.freeGigabytes) { problem = .noSpace } else { catalog.perform(.bajar, game.id) }
        case .tvDown, .noCloud: Task { if catalog.live { await catalog.load(from: env.services.orbital) }; catalog.perform(.bajar, game.id) }
        case .noNetwork, .changed, .incomplete, .failed: catalog.perform(.bajar, game.id)
        }
    }
}
