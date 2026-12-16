import SwiftUI
import OrbitalCore
import OrbitalModels

struct RootView: View {
    @Environment(\.titleName) var titleName
    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// El reproductor y los avisos: solo la raíz se vuelve a pintar cuando cambian.
    private let ui = AppEnvironment.shared.ui
    @State private var session: ModelObserver<SessionModel>
    @State private var services: ModelObserver<Services>
    @State private var returnedFromBackground = false
    @Environment(\.scenePhase) private var scenePhase

    /// La entrada de la app: solo al arrancar en frío (cada arranque arma una raíz nueva). En modo demo, solo con
    /// `-demo-splash` (las capturas no la esperan).
    @State private var splashing: Bool
    /// El zoom tarjeta → reproductor.
    @Namespace private var playerZoom
    /// Si al volver a la app hay que pedir otra vez lo de la red (no al bajar el Centro de control ni cada pocos segundos).
    @State private var foreground = ForegroundRefresh()
    /// Ya se armó la raíz una vez en este arranque (la entrada no se repite).
    @MainActor private static var launched = false

    init() {
        let env = AppEnvironment.shared
        #if DEBUG
        let wanted = !Demo.isOn || Demo.has("-demo-splash")
        #else
        let wanted = true
        #endif
        // Solo la primera vez: SwiftUI vuelve a armar la raíz cuando cambia algo (el QR, el idioma…) y antes volvía a marcar
        // `ui.splashing`, y el logotipo de Inicio se quedaba escondido para siempre.
        let splash = wanted && !Self.launched
        Self.launched = true
        _splashing = State(wrappedValue: splash)
        EntranceCover.active = { env.ui.splashCovers }
        if splash { env.ui.splashing = true; env.ui.brandEntered = true; env.ui.splashCovers = true }   // EN-A: sin repetir la entrada; Inicio no se pinta tapado
        _session = State(wrappedValue: ModelObserver(env.session))
        _services = State(wrappedValue: ModelObserver(env.services))
    }

    /// Las pestañas con lo que se abre a pantalla completa encima (reproductor, guía, historias) y sus preguntas. Aparte del
    /// cuerpo: de una sola pieza, el Swift de la CI (Xcode 26.3) no lo alcanzaba a revisar.
    @ViewBuilder private func presented() -> some View {
        // Se entra sin cuenta de Stremio: lo tuyo vive en el teléfono (y viaja por Trakt). Stremio se conecta en Ajustes, como respaldo.
        withPrompts(withCovers(MainTabs().opacity(splashing && ui.splashCovers ? 0 : 1).onAppear { Perf.mark("app.tabs") }
        .environment(\.playerZoom, playerZoom)
        .background(DS.bg.ignoresSafeArea())
        .overlay { DownloadFlightLayer(flight: ui.downloadFlight, libraryCenter: { [ui] in ui.libraryTabCenter }).ignoresSafeArea() }
        .overlay { if splashing { LaunchSplash(ui: ui) { splashing = false; ui.splashing = false } } }))
    }

    /// Lo que se abre a pantalla completa: el reproductor, la guía y las historias (una pieza por cubierta).
    private func withCovers<V: View>(_ content: V) -> some View {
        withStories(withGuide(withSimpsons(withPlayer(content))))
    }

    /// El reproductor crece desde la tarjeta que se tocó y, al cerrar, se encoge de vuelta a ella (con su avance al día).
    private func withPlayer<V: View>(_ content: V) -> some View {
        @Bindable var env = env
        return content.fullScreenCover(item: $env.playing, onDismiss: { ui.playerSource = nil }, content: playerCover)
    }

    /// «Un Simpson al azar»: la ruleta y, encima de ella, su episodio. Desde la raíz, como el reproductor: lo que abre una
    /// pestaña iOS lo vuelve a armar al salir de la app (`AppUI.rollingSimpsons`).
    private func withSimpsons<V: View>(_ content: V) -> some View {
        @Bindable var ui = ui
        return content.fullScreenCover(isPresented: $ui.rollingSimpsons, content: simpsonsCover)
    }

    private func simpsonsCover() -> some View {
        SimpsonsRoulette(tint: ui.simpsonsTint).simpsonsZoom(in: ui.simpsonsZoom)
            .environment(env).duoBars()
    }

    private func playerCover(_ request: PlayRequest) -> some View {
        PlayerScreen(request: request).playerZoom(from: ui.playerSource, in: playerZoom)
            .environment(env).duoBars()   // en la Mac la cubierta no la heredaba a tiempo y la app tronaba (DesignRulesTests+Covers)
    }

    /// La guía de la primera vez (y la de Ajustes › Aprende Orbital › «Ver la guía otra vez»).
    private func withGuide<V: View>(_ content: V) -> some View {
        content.fullScreenCover(isPresented: showingGuide, onDismiss: endGuide) {
            OnboardingView(practice: ui.practiceGuide) { ui.showingGuide = false }.environment(env).duoBars()
        }
    }
    private func endGuide() { ui.practiceGuide = false; Demo.practice = false }

    /// Una lección de Aprende (AF1-B): desde Ajustes, «Ver la lección» de un aviso o un «?».
    private func withStories<V: View>(_ content: V) -> some View {
        content.fullScreenCover(item: openLesson) { (route: LessonRoute) in LessonScreen(route: route) { ui.openLesson = nil }.environment(env).duoBars() }
    }

    private var showingGuide: Binding<Bool> { Binding(get: { ui.showingGuide }, set: { ui.showingGuide = $0 }) }
    private var openLesson: Binding<LessonRoute?> { Binding(get: { ui.openLesson }, set: { ui.openLesson = $0 }) }

    /// El toque al empezar, cambiar la fecha y «¿Terminaste de verlo?».
    private func withPrompts(_ content: some View) -> some View {
        content
            .dsFeedback(.impact(flexibility: .soft), trigger: ui.playing?.id)   // empieza la función: un toque suave
            .appSheet(item: Binding(get: { ui.redate }, set: { ui.redate = $0 })) { r in
                ViewingDatePicker(title: Text("¿Cuándo la viste?"), initial: r.at) { date in Task { await env.redate(r, to: date) } }
            }
            .alert("¿Terminaste de verlo?", isPresented: Binding(get: { env.askFinished != nil }, set: { if !$0 { env.askFinished = nil } })) {   // ds-exception: sí o no que llega al volver de Infuse sobre lo que esté abierto (una hoja en la raíz no se vería encima de otra)
                Button("Sí, marcar como visto") { if let r = env.askFinished { Task { await env.confirmFinished(r) } } }
                Button("No", role: .cancel) { env.askFinished = nil }
            } message: { Text("Infuse no dice cuánto dura, así que no sé si llegaste al final.") }
    }

    var body: some View {
        let _ = services.model   // cualquier cambio de los servicios (idioma, cuenta) vuelve a pintar la raíz
        presented()
        // Los avisos, siempre abajo (al alcance del pulgar, sobre la barra de pestañas) y del mismo tipo (`Toast`).
        // «Sigue en tu Orbital · Deshacer» gana: los demás esperan a que se vaya.
        .overlay(alignment: .bottom) {
            Group {
                if let h = ui.handoff {
                    // «Sigue en tu Orbital · Minions & Monstruos · desde 12:34»; si iba al principio, lo dice así (no «en 0:00»).
                    Toast(tone: .success, title: Text("Sigue en tu Orbital"), detail: Text("\(Text(verbatim: "\(titleName(h.request.displayTitle, id: h.request.metaID, kind: h.request.kind)) · "))\(Self.handoffFrom(h.position))"),
                          actionTitle: "Deshacer", actionSymbol: "arrow.uturn.backward", action: { Task { await env.undoHandoff() } },
                          symbol: "tv.and.mediabox", color: DS.brandMoon, seconds: DS.Timing.toastAction, dismiss: { env.handoff = nil })
                        .transition(DS.Motion.notice(reduceMotion))
                } else if !ui.coverShowsNotices {
                    BannerView()
                }
            }
            // A `DS.Toast.gap` de lo que tenga abajo: la barra, «Viendo en la TV» (antes lo tapaba justo al mandar algo a la
            // TV) o lo que la pantalla deje flotando (el pie del mosaico).
            .dsNoticePlacement(lift: Self.reminderLift(barsTop: ui.barsTop) + ui.noticeLift)
            .animation(DS.Motion.enter(reduceMotion), value: ui.noticeLift)
        }
        // Calificar lo que terminaste: la pastilla sobre la barra de pestañas (Fernando, 11 nov 2026: como estaba antes).
        .overlay(alignment: .bottom) { FloatingRatingReminder(lift: Self.reminderLift(barsTop: ui.barsTop)) }
        .animation(ui.handoff == nil ? DS.Motion.leave(reduceMotion) : DS.Motion.noticeIn(reduceMotion), value: ui.handoff)
        .animation(env.notices.current == nil ? DS.Motion.leave(reduceMotion) : DS.Motion.noticeIn(reduceMotion), value: env.notices.current)
        .task {
            #if DEBUG
            if Demo.isOn, let at = Demo.handoff { env.handoff = .init(request: Demo.handoffRequest, position: at) }
            if Demo.isOn { Demo.showNotice(env) }
            if Demo.isOn { ui.showingGuide = Demo.firstRun } else if OnboardingModel.shouldShow(env.services) { ui.showingGuide = true }
            // `-demo-lesson <id>[:<pantalla>]`: una lección de Aprende abierta (capturas de sus escenas).
            if Demo.isOn, let lesson = Demo.value(after: "-demo-lesson") { ui.openLesson = Demo.lessonRoute(lesson) }
            #elseif MAC_DRIVE
            // Medir en Release (`-DMAC_DRIVE`) con la demostración: sin la guía encima (tapaba lo que se medía, 9 dic 2026).
            if !Demo.isOn, OnboardingModel.shouldShow(env.services) { ui.showingGuide = true }
            #else
            if OnboardingModel.shouldShow(env.services) { ui.showingGuide = true }
            #endif
            await env.services.syncLibrary()
            // Con tu Orbital conectada: lo nuevo de la consola (otra clave, Trakt recién conectado allá) llega solo.
            if env.services.orbital.isConfigured { _ = try? await env.services.connectOrbital() }
        }
        .task { env.tvNow.setActive(scenePhase == .active) }
        // En la Mac, toda lista deja aire entre sus grupos (no solo las del panel de Ajustes): en Real-Debrid y Torrentio el
        // rótulo del grupo siguiente se pegaba a la explicación del anterior (10 dic 2026).
        .listSectionSpacing(ThisDevice.isMac ? .custom(DS.Mac.settingsSectionGap) : .default)
        // Tu nube de tus otros aparatos, también al arrancar: en la Mac la app nace ya activa y `onChange(of: scenePhase)` no
        // corre, así que tu TorBox del iPhone no llegaba hasta abrir la página de tu nube (23 nov 2026).
        .task(priority: .utility) { await env.services.refreshSharedDebrid() }
        // Fase 8: tus juegos de «Llevar conmigo» quedan guardados al abrir Orbital, no solo al abrir Juegos.
        .task(priority: .utility) {   // R6: después del primer cuadro
            AppDelegate.afterFirstFrame()
            EngineVersions.refresh(); GameDownloads.keepAwayFresh(orbital: env.services.orbital)
        }
        // Tus pedidos a Real-Debrid: mientras la app está abierta y algo baja, cada 20 s (R10); al volver, en cuanto se abre.
        .task(id: scenePhase == .active) { if scenePhase == .active { await env.services.debridRequests.follow(every: DS.Timing.debridPoll) } }
        // Las colecciones (una para toda la app): lo visto se vuelve a preguntar y otra cuenta no hereda nada.
        .onChange(of: env.watchedSomething) { env.collections.forgetWatched(); Task { await env.ratings.refresh(force: true) } }
        .onChange(of: env.services.generation) { env.collections.resetAccount() }
        .task(priority: .userInitiated) {
            // Buscar, adelantado y primero (antes que la fila de imágenes de Inicio): el color de su n.º 1 y los pósters del
            // Top 10 de la copia guardada; luego lo de hoy, y si cambió, otra vez.
            @MainActor func warm() async {
                await ArtTint().load(env.catalog.popular.first?.poster)
                let pixels = DS.Image.card * ImagePipeline.screenScale   // el mismo tamaño que pinta el póster
                let urls = env.catalog.popular.prefix(DS.Size.searchPrefetch).compactMap { $0.poster.flatMap(URL.init(string:)) }
                await withTaskGroup(of: Void.self) { group in
                    for url in urls { group.addTask { _ = await ImagePipeline.shared.image(url, maxPixel: pixels) } }
                }
            }
            let before = env.catalog.popular.first?.poster
            await warm()
            await env.catalog.load()
            if env.catalog.popular.first?.poster != before { await warm() }
        }
        .onChange(of: env.services.orbitalOn) { _, on in NotificationButtons.register(language: env.services.appSettings.uiLanguage, tv: on); env.services.publishWidget() }
        // `initial`: en la Mac la ventana ya abre activa y nunca «pasaba» a activa: no pedía tus estrellas ni salía la pastilla de
        // calificar (10 dic 2026). En el iPhone la segunda vez es `.skip` (ya vista).
        .onChange(of: scenePhase, initial: true) { _, phase in
            // «Viendo en la TV» y lo que la TV dejó para el iPhone se sondean mientras la app está activa; al irse a segundo
            // plano se le pide a iOS despertarla luego (mejor esfuerzo).
            // Con algo sonando en la TV, al salir de la app se le sigue preguntando lo que iOS deja (unos 30 s): la isla y la
            // pantalla bloqueada siguen a la TV si cambias de capítulo justo después (26 nov: «tengo que volver a entrar»).
            if phase == .background, env.tvNow.now != nil { TVKeepFresh.start(env.tvNow) }
            else if phase != .inactive { TVKeepFresh.stop(); env.tvNow.setActive(phase == .active) }
            if phase == .background { returnedFromBackground = true; env.ui.beginBackgroundReturn(); foreground.wentToBackground() }
            if phase == .active, returnedFromBackground { returnedFromBackground = false; env.resumeMediaDownloads() }
            if phase == .active { GamePlayingActivity.endLeftovers()   // JG-A: apaga la de una versión anterior que se quedó prendida
                // De vuelta a la app con el Duo abierto: el giro se suelta otra vez y la ventana se vuelve a medir. Acostado, al salir y
                // volver ya de pie, seguía en horizontal y unas piezas se acomodaban y otras no (Fer, 11 dic 2026).
                Orientation.release()
                if let bounds = AppWindows.keyWindow?.bounds.size { WindowMetrics.shared.update(bounds) }
                let decision = foreground.becameActive(at: Date())
                // V8 (10 nov 2026): antes salían 8 tareas a la vez al volver a la app, todas peleando con la pantalla que se
                // pinta. Ahora va primero lo que se ve (tu biblioteca y tus estrellas) y lo demás después, una cosa tras otra
                // y con prioridad baja.
                if decision == .refresh {
                    Task { await env.services.syncLibrary() }   // al abrir ya la pide el arranque (y si va una en camino, se une a ella)
                    env.ui.returnedToApp += 1   // la pantalla abierta (Explorar, una ficha) se pone al día
                }
                if decision != .skip { Task { await env.ratings.refresh() } }
                Task(priority: .utility) {
                    await env.services.refreshSharedDebrid()   // CX2-A, TEC-6: lo de iCloud puede llegar en cualquier momento
                    await DownloadsModel(env.services, freeSpace: { DiskSpace.freeBytes() }).retryPendingNext()   // lo que no bajó sin red
                    EngineVersions.refresh(); GameDownloads.keepAwayFresh(orbital: env.services.orbital)   // fases 6 y 8: una app de consola nueva; si sales de casa
                    guard decision != .skip else { return }
                    await env.syncChoices()
                    await env.services.addonSync.refresh()   // S6: tu lista y la de tu TV (solo Ultra con TV)
                    await DebridReminderNotifier.refresh(env.services)
                    await ReleaseNotifier.check(origin: "al-abrir")
                    await AppearNotifier.check()   // R15: lo que nadie tenía, una vez al día
                }
            }
            #if DEBUG
            if phase == .active { DemoHTTPClient.postReleaseAlert(language: env.services.appSettings.uiLanguage) }
            #endif
            if phase == .background { InboxBackgroundTask.schedule(); ReleaseNotifier.schedule() }
            // Las descargas en cola se crean antes de irse (en segundo plano iOS las posterga): ver `Downloads.setBackgrounded`.
            if phase == .background || phase == .active {
                let background = phase == .background
                let id: UIBackgroundTaskIdentifier = background ? UIApplication.shared.beginBackgroundTask(withName: "orbital.downloads") : UIBackgroundTaskIdentifier.invalid
                Task {
                    // Primero el carril (lo que arranque la cola al irte ya nace en segundo plano), luego la cola.
                    await env.setDownloadsBackgrounded(background)
                    await env.services.downloads.setBackgrounded(background)
                    if id != UIBackgroundTaskIdentifier.invalid { UIApplication.shared.endBackgroundTask(id) }
                }
            }
        }
    }
}

/// La barra de pestañas nativa: en iOS 26 es de vidrio (Liquid Glass) y se encoge al deslizar.
struct MainTabs: View {
    @Environment(AppEnvironment.self) var env
    private let ui = AppEnvironment.shared.ui   // la ficha o la pestaña que se pide abrir
    @State private var tvNow = ModelObserver(AppEnvironment.shared.tvNow)
    @State private var showRemote = false
    /// Esta ventana (V9: sus acciones del entorno viven en `AppUI`, ver `RemoteOpener`).
    @State private var window = AppEnvironment.shared.ui.newWindow()
    /// El acompañante del juego abierto en la consola.
    @State private var showGame = false
    /// La hoja del control estirada (el control completo) o corta.
    @State private var remoteLarge = false
    @State private var tab: Int; @State private var macTabs = MacTabs()   // la tira de la Mac: una caja por ventana
    /// Cuántas descargas siguen bajando o en pausa: el globito de la pestaña Descargas.
    @State private var pendingDownloads = 0
    @State private var finishedDownloads = 0
    /// Uno por pestaña, Juegos (`GamesTab.tab`, la 4) incluida: Juegos lleva su propio camino, pero lo que pide «la pestaña
    /// actual» (Ajustes, un aviso, ⌘[) lo busca aquí. Con 4, abrir algo estando en Juegos tronaba la app (1 dic 2026).
    @State var paths: [NavigationPath] = Array(repeating: NavigationPath(), count: GamesTab.tab + 1)
    /// Primero se cierran las hojas encima (no la guía ni el reproductor) y luego se va (`openTab`, Ajustes).
    private func afterCovers(_ go: @escaping () -> Void) {
        if LinkCovers.clear(keep: ui.showingGuide || env.playing != nil) { Task { _ = await Task.nap(for: DS.Motion.tabSettle); go() } } else { go() }
    }
    /// Ventana ancha (iPad, Mac): las hojas son tarjetas sin alturas que estirar, así que el control abre completo.
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// La ficha de la Mac a la derecha, en su propia capa (`MacTitleHost`): tocar una serie o película la abre ahí, sobre lo
    /// que veías, sin volver a acomodar lo de atrás.
    @State var titleHost = MacTitleHost()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        // En modo demo la pestaña pedida (`-demo-tab`) manda siempre, aunque iOS restaure la última que viste
        // (la restauración de escena no es nuestra ni se puede desactivar por vista: se vuelve a pedir en `.task`,
        // después de que la restauración ya aplicó lo suyo). Fuera de demo, la pestaña que recuerdes sigue igual.
        var initial = 0
        #if DEBUG
        if Demo.isOn { initial = Demo.tab } else if let start = Demo.startTab { initial = start }
        #endif
        _tab = State(initialValue: initial)
    }

    /// Abrir el control (si hay TV configurada); aparte para que el compilador no se ahogue con el cuerpo. Como panel, el
    /// mismo botón lo cierra.
    private var openRemoteAction: RemoteOpener? {
        guard tvNow.model.isConfigured else { return nil }
        ui.remoteButtons[window] = {
            if remoteAsPanel && showRemote { showRemote = false; return }
            if remoteAsPanel { titleHost.hide() }   // un solo panel a la derecha: el control reemplaza a la ficha
            remoteLarge = tvNow.model.now == nil || sizeClass == .regular; showRemote = true
        }
        return RemoteOpener(wide: remoteAsPanel || sizeClass == .regular, window: window)
    }

    /// Ventana ancha (iPad horizontal, Mac): el control va en un panel fijo a la derecha y se navega a la vez. Angosta (iPad
    /// de pie, dos apps en pantalla): la tarjeta. En el iPhone el ancho nunca es regular: la hoja de siempre.
    private var remoteAsPanel: Bool { sizeClass == .regular && (WindowMetrics.size.width >= DS.Remote.panelWindowWidth || WindowMetrics.duoBook) }   // ds-exception: decide si hay panel: mide la ventana

    /// La ficha como panel a la derecha: con ancho regular (iPad de pie o acostado, Mac). En el iPhone, a pantalla completa.
    /// Desde FE1 (4 nov 2026) la ficha del iPad se abre a pantalla completa, como en el iPhone. En la Mac con ventana ancha, a
    /// la derecha sobre lo que estabas viendo (FI-B, Fernando, 22 nov 2026: «que yo le pique y salga a la derecha»): revisas
    /// varias fichas seguidas sin perder la fila. Va encima, no como columna: así Inicio no se vuelve a acomodar al abrirla.
    var titleAsPanel: Bool { ThisDevice.isMac && remoteAsPanel }
    /// En el Duo abierto y acostado la ficha se abre a pantalla completa, como de pie (Fernando, 1 dic 2026: en la mitad derecha
    /// «se abre como si fuera otra aplicación»; antes DX1). El control sí sigue en la mitad derecha (DU4-A).

    /// ¿Hay algo en el panel de la derecha? (El control en ventana ancha o una ficha.)
    private var sidePanelShown: Binding<Bool> {
        Binding(get: { showRemote && remoteAsPanel && !WindowMetrics.duoBook },
                set: { if !$0 { showRemote = false; titleHost.hide() } })
    }

    /// El panel de la derecha: el control de la TV. La ficha ya no va aquí: flota a la izquierda, del tamaño del iPhone.
    @ViewBuilder private var sidePanel: some View {
        RemoteSheet(tvNow: tvNow, large: .constant(true), onContinueHere: { now in showRemote = false; openNowPlaying(now) },
                    close: { showRemote = false })
        .inspectorColumnWidth(min: DS.Remote.panelWidth.min, ideal: DS.Remote.panelWidth.ideal, max: DS.Remote.panelWidth.max)
    }

    /// Abrir fichas en el panel (iPad, Mac); en el iPhone no existe y navegan a pantalla completa.
    private var titleOpener: TitlePanelOpener? {
        guard titleAsPanel else { return nil }
        ui.titlePanels[window] = { route, _ in
            // La ficha flota a la izquierda y el control sigue a la derecha: abrir una ficha ya no cierra el control sin avisar
            // (revisión del 9 dic 2026). Conviven; el control se cierra con su botón.
            titleHost.show(route)
        }
        return TitlePanelOpener(window: window)
    }

    /// Las cuatro pilas de navegación, una por pestaña.
    private var homeStack: some View { NavigationStack(path: $paths[0]) { HomeView() }.tint(DS.primary).macHidesTabBar().ratingReminderRoom().tracksBarsTop() }
    private var exploreStack: some View {
        NavigationStack(path: $paths[1]) {
            // Colecciones (la repisa): la tarjeta de Para ti empuja `RepisaRoute`; un título abre su ficha en la misma pila.
            ParaTiView()
                .navigationDestination(for: RepisaRoute.self) { _ in RepisaView { paths[1].append($0) } }
                .navigationDestination(for: RepisaCollectionRoute.self) { r in RepisaCollectionView(id: r.id) { paths[1].append($0) } }
                .navigationDestination(for: WatchingRoute.self) { _ in WatchingView { paths[1].append($0) } }   // Lo que ves
        }.tint(DS.primary).macHidesTabBar(hidden: env.ui.mosaicFullScreen && paths[1].isEmpty).ratingReminderRoom().tracksBarsTop()
    }
    private var libraryStack: some View { NavigationStack(path: $paths[3]) { DownloadsView { paths[3].append($0) } }.tint(DS.primary).macHidesTabBar().ratingReminderRoom().tracksBarsTop() }
    private var searchStack: some View { NavigationStack(path: $paths[2]) { BrowseView() }.tint(DS.primary).macHidesTabBar().ratingReminderRoom().tracksBarsTop() }

    /// Las cuatro pestañas, cada una con su pila de navegación. En la Mac, una baraja (`MacTabDeck`): las pantallas ya
    /// abiertas se quedan armadas y solo se esconden; con las pestañas del sistema cada clic las desarmaba y rearmaba
    /// (0.6–1.1 s con la app congelada, medido el 23 nov 2026).
    @ViewBuilder private func tabs(_ selection: Binding<Int>) -> some View {
        if MacTabDeck<EmptyView, EmptyView, EmptyView, EmptyView>.isOn {
            // Una sola pestaña (sin barra): así el accesorio «En la TV» y el panel siguen siendo los del sistema.
            TabView {
                Tab("Orbital", systemImage: "house") {
                    MacTabDeck(home: homeStack, explore: exploreStack, library: libraryStack, search: searchStack)
                        .macHidesTabBar()
                }
            }
        } else {
            TabView(selection: selection) {
                Tab("Inicio", systemImage: "house", value: 0) { homeStack }
                Tab("Explorar", image: OrbitalIcon.spark.asset, value: 1) { exploreStack }   // antes «Para ti» (Fernando, 31 oct 2026)
                // Juegos (Ultra, solo el iPhone): en diseño hasta que Fernando apruebe las pantallas (`GamesTab.isOn`).
                if GamesTab.isOn { Tab("Juegos", systemImage: "gamecontroller", value: GamesTab.tab) { GamesTab().tracksBarsTop() } }
                // Biblioteca: Descargas · Mi media · Guardado (Fernando, 3 nov 2026: BI2-A); antes «Descargas». Su ícono, una pila
                // de tarjetas (tu colección), del mismo trazo que la casa y la lupa; los libros parecían de lectura (4 nov, la 1774).
                Tab("Biblioteca", systemImage: "rectangle.stack", value: 3) { libraryStack }
                    .badge(env.ui.seeingDownloads ? 0 : pendingDownloads)   // viéndola, sin marca; solo lo que baja a este aparato (lo de la nube vive en su fila)
                // Buscar es la pestaña de búsqueda del sistema: va aparte, al final, y se abre con el campo listo.
                Tab("Buscar", systemImage: "magnifyingglass", value: 2, role: .search) { searchStack }
            }
        }
    }

    /// Las pestañas con su barra, el panel de la derecha, los avisos y el accesorio «En la TV». En partes (`shell`, `wired`):
    /// el cuerpo de una sola pieza no lo alcanzaba a revisar el Swift de la CI (Xcode 26.3).
    private func shell(_ selection: Binding<Int>) -> some View {
        tabs(selection)
        .tracksColumnSize()   // lo que queda sin el panel de la derecha (`WindowMetrics.column`): la portada y las tiras
        // iPhone: la barra de abajo de siempre. iPad y Mac: la barra de arriba que se abre como barra lateral.
        // En la Mac, sin barra lateral ni barra de pestañas: las pestañas van en el renglón del logo (`MacTabStrip`, MAC-A).
        .modifier(TabStyle())
        // Como Apple (TV, Música): la barra arriba también acostado; la lateral, a un toque del botón de la barra (DK1, 4 nov 2026).
        .modifier(TabBarFirst())
        .gameSessionHost()   // UP-A: un juego se abre y se cierra igual desde cualquier pantalla
        .saveImportHost()   // una partida de otra app (Delta, Archivos): de qué juego es y confirmarla
        // El control como panel fijo a la derecha en ventana ancha (el inspector de SwiftUI); si la ventana se angosta con
        // el panel abierto, pasa solo a la tarjeta (`remoteAsPanel`).
        // y la ficha (iPad, Mac): tocar una serie o película la abre ahí, con el diseño del iPhone. Un solo panel: abrir uno
        // cierra el otro.
        // Lo de adentro se arma solo con el panel abierto (el inspector lo armaba al abrir la app aunque nadie lo viera).
        .inspector(isPresented: sidePanelShown) { if sidePanelShown.wrappedValue { sidePanel.environment(env) } }   // como las hojas: la app a mano (Screens/AppSheet.swift)
        .environment(\.dropsOnTV, showRemote && remoteAsPanel && WindowMetrics.duoBook && env.services.orbital.isConfigured)   // DX2
        .duoHalfPanel(showRemote && remoteAsPanel && WindowMetrics.duoBook) {   // DU4-A
            sidePanel.takesDropsForTV(env).environment(env)
        }
        .modifier(SideTitle(host: titleHost, enabled: titleAsPanel))
        .environment(\.titlePanel, titleOpener)
        // Al bajar, la barra se encoge a un botón con la sección en la que estás; al tocarlo se abre y al arrastrar dice cada
        // sección (DK-B, Fernando, 27 nov 2026; antes, desde el 2 nov, siempre completa). La del sistema: igual en todo iPhone.
        .tabBarMinimizeBehavior(.onScrollDown)
        .onChange(of: tab) { _, t in Perf.signposter.emitEvent("tab", "\(t, privacy: .public)"); if t == 2 { Perf.begin("stab"); Perf.mark("stab.tap") } }
        .task {
            let downloads = env.services.downloads
            let all = await downloads.all
            pendingDownloads = all.filter { $0.state != .done }.count
            finishedDownloads = all.filter { $0.state == .done }.count   // lo que ya estaba descargado no vibra al abrir
            for await items in downloads.makeUpdates() {
                let count = items.filter { $0.state != .done }.count
                if count != pendingDownloads { pendingDownloads = count }
                let done = items.filter { $0.state == .done }.count
                if done != finishedDownloads { finishedDownloads = done }
            }
        }
        // Terminó una descarga: un toque de «listo» en la mano, estés en la pantalla que estés.
        .dsFeedback(.success, trigger: finishedDownloads) { (old: Int, new: Int) -> Bool in new > old }
        // El accesorio mientras la TV reproduce algo o corre un juego, en cualquier pantalla (antes se iba al entrar a una
        // ficha y parecía que a veces no salía). Sin nada en la TV, el control se abre con el botón junto al avatar.
        // Con el control abierto como panel (iPad acostado, Mac) la barrita se esconde: repetía lo que ya dice el panel
        // (revisión 2 del 11 nov).
        .bottomAccessory(isEnabled: (tvNow.model.now != nil || tvNow.model.game != nil) && !(showRemote && remoteAsPanel)) {
            // Un juego en la consola: su acompañante (como el control lo es de lo que suena).
            Group {
                if let game = tvNow.model.game {
                    GameAccessory(game: game) { showGame = true }
                } else if let now = tvNow.model.now {
                    TVAccessory(now: now, busy: tvNow.model.busy, toggle: { Task { await tvNow.model.control("toggle") } }, openRemote: { remoteLarge = sizeClass == .regular; showRemote = true },
                                yearOf: { kind, imdb in
                                    let meta = try? await env.services.cinemeta.meta(kind: kind, id: imdb)
                                    let found = (meta?["releaseInfo"]?.string ?? meta?["year"]?.string)?.trimmingCharacters(in: .whitespaces) ?? ""
                                    return found.isEmpty ? nil : found
                                })
                }
            }
            .modifier(AccessoryPlacementReport())   // si va encima de la barra o a su lado (la pastilla de calificar se acomoda)
        }
    }

    /// Lo que se le pasa a todas las pantallas y lo que abre el control o el juego de la TV.
    private func wired(_ selection: Binding<Int>) -> some View {
        macTabs.select = MacTabDeck<EmptyView, EmptyView, EmptyView, EmptyView>.isOn ? { [macTabs] in macTabs.current = $0 } : { selection.wrappedValue = $0 }; macTabs.focusSearch = { [env] in env.ui.focusSearch = true }; macTabs.libraryMoved = { [env] in env.ui.libraryTabCenter = $0 }   // sin observar
        return shell(selection)
        .environment(\.macTabs, TopRow.tabsInLogoRow ? macTabs : nil)   // la misma caja siempre: el entorno no cambia al cambiar de pestaña
        .onChange(of: [tab, env.ui.seeingDownloads ? 0 : pendingDownloads], initial: true) { _, now in macTabs.sync(tab: deck ? macTabs.current : now[0], badge: now[1]) }
        .environment(\.posterQuick, ThisDevice.isMac ? .app(env) : nil)
        .environment(\.openRemote, openRemoteAction)
        .environment(\.tallArt, TallArtLookup(env.services.tallArt))   // el póster sin texto en los marcos altos (ficha, «En tendencia»)
        .onChange(of: showRemote) { _, visible in ui.remotePresented = visible; if visible { ui.cancelDownloadReturn() } }
        // (Estirado, el control completo sirve aunque no haya video: se queda.)
        // Se dice con un aviso breve: la hoja no desaparece sin explicación (revisión del 9 dic 2026).
        .onChange(of: tvNow.model.now == nil) { _, stopped in
            if stopped, !remoteLarge, showRemote { showRemote = false; env.notify("Terminó en la TV", tone: .info) }
        }
        #if DEBUG
        .onChange(of: tvNow.model.now == nil) { _, stopped in   // `-demo-open remote` (corta) o `remote-full` (estirada)
            if !stopped, Demo.isOn, ["remote", "remote-full", "remote-pad", "voice-guide"].contains(Demo.open) { remoteLarge = Demo.open != "remote" || sizeClass == .regular; showRemote = true }
        }
        .task { if Demo.isOn, Demo.open == "remote-idle" { remoteLarge = true; showRemote = true } }   // el control sin nada en la TV
        #endif
        // Tocar el accesorio abre el control remoto completo (−10 · pausa · +10 · siguiente, salir, seguir aquí).
        .appSheet(isPresented: $showGame) {
            if let game = tvNow.model.game {
                GameCompanionView(tvNow: tvNow, game: game).dsSheetContent(sides: false)   // su carrusel llega a las orillas
                    .fittedSheet().presentationDragIndicator(.visible)   // del alto de lo que tiene, como el control
            }
        }
        .onChange(of: tvNow.model.game == nil) { _, ended in if ended { showGame = false } }
        .onChange(of: tvNow.model.gameEnded) { _, _ in CompanionAlerts.endTimers(env, keeping: tvNow.model.game) }
        // Los avisos del juego, con la hoja abierta o no.
        .onChange(of: tvNow.model.game?.closesAt) { _, _ in CompanionAlerts.scheduleCloseWarning(env, game: tvNow.model.game) }
        .onChange(of: tvNow.model.console?.batteryPercent) { _, percent in
            if let game = tvNow.model.game { CompanionAlerts.warnBattery(env, game: game, percent: percent, plugged: tvNow.model.console?.plugged ?? true) }
        }
        #if DEBUG
        .onChange(of: tvNow.model.game?.id) { _, id in if id != nil, Demo.isOn, Demo.open == "game" { showGame = true } }   // `-demo-open game`
        #endif
        // Se cerró un juego en la consola: su resumen.
        .appSheet(isPresented: Binding(get: { showRemote && !remoteAsPanel }, set: { if !$0 { showRemote = false } })) {
            RemoteSheet(tvNow: tvNow, large: $remoteLarge, onContinueHere: { now in showRemote = false; openNowPlaying(now) })
        }
    }

    /// En la Mac la pestaña vive en `macTabs` y solo la baraja la lee (`MacTabDeck`): cambiar de pestaña no vuelve a armar esta
    /// raíz. Antes cada clic pasaba por `tab` y la raíz entera se recalculaba: SwiftUI volvía a resolver letras y colores de las
    /// cuatro pantallas y la app se congelaba ~0.5 s en cada cambio, aunque la pestaña ya estuviera armada (24 nov 2026).
    private var deck: Bool { MacTabDeck<EmptyView, EmptyView, EmptyView, EmptyView>.isOn }
    var currentTab: Int { deck ? macTabs.current : tab }
    func setTab(_ new: Int) {
        if deck { macTabs.current = new } else { tab = new }
    }

    var body: some View {
        // Tocar «Buscar» estando ya en Buscar abre el campo con el teclado (TabView avisa aunque la pestaña no cambie).
        let selection = Binding(get: { tab }, set: { new in
            if new == 2, tab == 2, paths[2].isEmpty { ui.focusSearch = true }
            tab = new
        })   // en la Mac la tira no pasa por aquí: le avisa a `macTabs` (ver `setTab`)
        wired(selection)
        .macDefaults()
        .tint(DS.accent)   // la pestaña elegida lleva el acento; dentro, los botones vuelven al papel
        .onAppear(perform: openDemoScreen)
        .onAppear(perform: openPendingTitle)
        .onChange(of: ui.pendingTitle) { openPendingTitle() }
        // Un aviso o «Tus pedidos» (RX1-A) abre la pestaña desde su principio: Descargas, no Ajustes encima.
        .onChange(of: ui.openTab, initial: true) { _, new in   // también si llegó antes de aparecer (notificación con la app cerrada)
            guard let new else { return }
            env.openTab = nil
            afterCovers { titleHost.hide(); withAnimation(DS.Motion.base(reduceMotion)) { setTab(new) }; paths[new] = NavigationPath() }   // el cambio de pestaña, suave (revisión del 9 dic 2026)
        }
        .onChange(of: ui.goBack) { _, back in
            guard back else { return }
            ui.goBack = false
            if titleHost.isOpen { titleHost.hide() } else if !paths[currentTab].isEmpty { paths[currentTab].removeLast() }   // ⌘[ quita lo de encima
        }
        // Desde una hoja (la «?» de «Versión») primero se cierra: antes Ajustes quedaba detrás de ella (revisión del 30 nov 2026).
        .onChange(of: ui.openSettings) { _, open in if open { ui.openSettings = false; afterCovers { titleHost.hide(); paths[currentTab].append(SettingsRoute()) } } }
        // Una ficha pedida por una pantalla (`openingTitles`): siempre por la pila, así «Atrás» y las sugerencias no se cruzan.
        .onChange(of: ui.pushTitle) { _, route in if let route { ui.pushTitle = nil; paths[currentTab].append(route) } }
        // Ajustes › Tus idiomas (N4-A): Ajustes encima y ella abre su página (y apaga la bandera).
        .onChange(of: ui.openLanguages) { _, open in if open { afterCovers { paths[currentTab].append(SettingsRoute()) } } }
        // «Un Simpson al azar» del Centro de control: a Inicio, que abre la ruleta (y apaga la bandera).
        .onChange(of: ui.openSimpsons, initial: true) { _, wants in if wants { afterCovers { setTab(0) } } }
        .onChange(of: ui.openRemote, initial: true) { _, wants in
            guard wants else { return }
            ui.openRemote = false
            guard env.services.capabilities.console else { return }   // la Mac no tiene control de la TV (ni manda a Ajustes a conectarla)
            // Sin tu Orbital conectada (el control del Centro de control abre la app igual): a Ajustes, donde se conecta.
            // Como panel, ⌘R (y el control del Centro de control) lo abre y lo cierra.
            if tvNow.model.isConfigured { if remoteAsPanel && showRemote { showRemote = false } else if !showRemote { afterCovers { titleHost.hide(); remoteLarge = true; showRemote = true } } }
            else { afterCovers { paths[currentTab].append(SettingsRoute()) } }   // con una hoja encima no salía nada (30 nov 2026)
        }
        .task {
            forceDemoTab()   // una segunda vez: gana aunque la restauración de escena llegue después de aparecer
            #if MAC_DRIVE
            MacDrive.start(tabs: macTabs, closeTitle: { [titleHost] in titleHost.hide() })   // solo compilaciones de medición
            #endif
            #if DEBUG
            // `-demo-open control-simpsons`: como si tocaras «Un Simpson al azar» en el Centro de control (con `-demo-free-tabs`).
            if Demo.isOn, Demo.open == "control-simpsons" { _ = await Task.nap(for: .seconds(2)); OpenSimpsonsIntent.open?() }
            // `-demo-tab-cycle N -perf -demo-free-tabs`: de Inicio a Explorar N veces, midiendo cada cambio (ver `Perf.cycle`).
            if Demo.isOn, let n = Demo.value(after: "-demo-tab-cycle").flatMap(Int.init) {
                _ = await Task.nap(for: .seconds(10))   // Demo: que termine de arrancar
                for i in 1...max(1, n) {
                    setTab(0)
                    guard await Task.nap(for: .seconds(3)) else { return }   // Demo: que Inicio se asiente
                    Perf.begin("xtab"); Perf.cycle("xtab", i); HitchMeter.measure("xtab", seconds: 2)
                    setTab(Demo.value(after: "-demo-tab-cycle-to").flatMap(Int.init) ?? 1)   // a otra pestaña, para comparar
                    guard await Task.nap(for: .seconds(4)) else { return }   // Demo: lo que tarda en asentarse Explorar
                }
                Perf.cycle("done", n)
            }
            await MacSelfCheck.runIfRequested()   // la Mac: medidas y recorrido sin manos, si se pidieron
            #endif
        }
        #if DEBUG
        // iOS restaura la pestaña que viste la última vez (independiente de nuestro @State) y lo hace después de
        // aparecer y del `.task` de arriba: si en modo demo algo la cambia por detrás, se vuelve a pedir la tuya.
        .onChange(of: tab) { _, new in if Demo.isOn, !Demo.freeTabs, new != Demo.tab { setTab(Demo.tab) } }
        #endif
    }

    /// Tocar el accesorio «En la TV» abre la ficha de lo que suena (en Inicio).
    private func openNowPlaying(_ now: OrbitalRemote.NowPlaying) {
        guard let metaID = now.metaID else { return }
        setTab(0)
        paths[0].append(TitleRoute(kind: now.kind, metaID: metaID, title: now.title, poster: now.poster))
    }

    /// Una ficha pedida por un enlace (`orbital-ios://title`): se abre en Inicio, encima de lo que hubiera.
    private func openPendingTitle() {
        guard let route = env.pendingTitle else { return }
        env.pendingTitle = nil
        let show = { setTab(0); if titleAsPanel { titleHost.show(route) } else { paths[0].append(route) } }   // iPad y Mac: flotando
        if LinkCovers.clear(keep: ui.showingGuide || env.playing != nil) { Task { _ = await Task.nap(for: DS.Motion.tabSettle); show() } } else { show() }
    }
}

/// Un aviso de la app (sin Infuse, sin fuentes, descargando…), abajo como todos: se va solo; tocarlo lo cierra.
struct BannerView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let ui = AppEnvironment.shared.ui

    var body: some View {
        if let banner = env.notices.current {
            let hasAction = banner.action != nil
            Toast(tone: banner.tone, title: Text(verbatim: banner.text), detail: banner.detail.map { Text(verbatim: $0) },
                  actionTitle: hasAction ? banner.actionTitle.map { LocalizedStringKey($0) } ?? "Ver" : nil, actionSymbol: banner.actionSymbol,
                  action: hasAction ? { env.runBannerAction(banner) } : nil,
                  second: banner.second.map { n in Toast.Second(title: banner.secondTitle ?? "", symbol: banner.secondSymbol ?? "arrow.uturn.backward") { env.notices.perform(n) } },
                  symbol: banner.symbol, art: banner.art,
                  seconds: Toast.duration(banner.tone, hasAction: hasAction), dismiss: { env.dismissBanner(banner.serial) })
                .id(banner.serial)
                .transition(DS.Motion.notice(reduceMotion))
                .dsFeedback(banner.feedback, trigger: banner.serial)
        }
    }
}
