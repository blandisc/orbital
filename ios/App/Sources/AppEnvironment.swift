import SwiftUI
import UserNotifications
import UIKit
import WidgetKit
import os
import OrbitalCore
import OrbitalModels

/// Lo que la app necesita en todas partes: los servicios, quién reproduce y qué hacer cuando Infuse vuelve.
@MainActor
@Observable
final class AppEnvironment {
    /// Los servicios se observan por propiedad (rapidez, 9 dic 2026): quien lee `services.appSettings` se vuelve a pintar con
    /// un ajuste, quien lee `services.tmdb` con una clave nueva; leer `services` solo ya no repinta toda la app.
    var services: Services { core }
    private let core: Services
    let transport: BackgroundDownloadTransport
    /// Mantiene la app viva en segundo plano mientras baja algo que pediste (iOS 26, `BGContinuedProcessingTask`).
    let downloadContinuation = DownloadContinuation()
    /// Una sola sesión para toda la app (la pantalla de Ajustes y la raíz ven el mismo estado al cerrar sesión).
    let session: SessionModel
    /// «Viendo en la TV» y lo que la TV le deja al iPhone («Enviar» / «Descargar en el iPhone»): un solo sondeo para toda la app,
    /// no uno por pantalla (así una descarga mandada desde la TV arranca aunque estés en otra pestaña).
    let tvNow: TVNowModel
    /// Lo popular de Buscar: uno para toda la app, pedido al abrirla (Buscar ya lo encuentra listo, con su color).
    let catalog: CatalogModel
    let inbox: InboxModel
    /// Conectar OneDrive: uno para toda la app (si sales de Ajustes mientras escribes el código, al volver sigue esperando).
    @ObservationIgnored lazy var oneDriveSetup = OneDriveModel(services)
    /// Premios, tus listas de Trakt y «Por año»: uno para toda la app (cambiar entre mosaico y listas no lo vuelve a pedir todo).
    @ObservationIgnored lazy var collections = CollectionsModel(services)
    /// Lo que se sugiere en Explorar (`ParaTiModel`): uno para toda la app. Explorar lo pinta y «Decide por mí» lo usa desde
    /// cualquier puerta (Explorar o Inicio) sin cargarlo dos veces ni abrirse vacío.
    @ObservationIgnored lazy var paraTi: ModelObserver<ParaTiModel> = {
        let model = ParaTiModel(self.services)
        model.prefetchPosters = { ImagePipeline.shared.prefetchPosters($0) }   // cada estante, en cuanto llega su lista
        return ModelObserver(model)
    }()
    /// Tus plataformas (FR-5 A): una para toda la app (el renglón de Cuentas y su página).
    @ObservationIgnored lazy var platforms = ModelObserver(PlatformsModel(self.services))
    /// Lo que ves y el Wrapped: uno para toda la app (el historial se trae una vez y se cuenta por periodo).
    @ObservationIgnored lazy var watching: WatchingModel = {
        let model = WatchingModel(services)
        #if DEBUG
        if Demo.isOn { model.preload(Demo.yearInReview.plays.values.flatMap { $0 }) }   // el mismo historial inventado de «Tu año»
        #endif
        return model
    }()
    /// Las series que dejaste de seguir (sin avisos ni estrenos): una para toda la app.
    @ObservationIgnored lazy var follow = FollowModel(services)
    /// Letterboxd (solo leer): tu diario, tus reseñas y lo de tu archivo, para Lo que ves y la ficha.
    @ObservationIgnored lazy var letterboxd = LetterboxdModel(services)
    @ObservationIgnored lazy var openSubtitles = OpenSubtitlesModel(services)
    /// Colecciones (la repisa): una para toda la app, con lo visto de `collections` (el mismo caché).
    @ObservationIgnored lazy var repisa: RepisaModel = {
        let model = RepisaModel(services, watched: { [unowned self] in await self.collections.knownWatchedIDs() })
        if ThisDevice.isMac { model.entryCount = Motor.entryCountWide }   // la fila de la Mac es el doble de ancha
        return model
    }()
    /// ME-A: el momento de Explorar (se arma solo y rota por turno con el motor, `HomeMoments`).
    @ObservationIgnored lazy var moments = HomeMoments(self)
    /// El filtro avanzado: uno para toda la app (lo que elegiste se queda al volver a abrir el cajón).
    @ObservationIgnored lazy var advancedFilter = AdvancedFilterModel(services, watched: { [unowned self] in await self.collections.watchedIDs() })
    /// Tus calificaciones y el recordatorio de calificar (como en Trakt): uno para toda la app (la ficha y la pastilla ven lo mismo).
    @ObservationIgnored lazy var ratings = RatingsModel(services)
    /// «Tu nota» de cada título (gestor ola 3): en tu Trakt con VIP; si no, en este iPhone.
    @ObservationIgnored lazy var notes = NotesModel(services)
    /// Ver, guardar, quitar, favoritos y marcar como vista desde un póster: la lógica en `TitleActions` (OrbitalModels, con pruebas).
    @ObservationIgnored lazy var titles = TitleActions(services)
    /// «Un Simpson al azar»: la lógica vive en `SimpsonsModel` (OrbitalModels, con pruebas); aquí se le enchufan las imágenes y el aviso.
    @ObservationIgnored lazy var simpsons: SimpsonsModel = {
        let model = SimpsonsModel(services, reelLength: DS.Simpsons.reelLength)
        model.warmImages = { await ImagePipeline.shared.warmPosters($0) }
        model.onError = { [weak self] text, detail in self?.notify(text, detail: detail) }
        return model
    }()
    @ObservationIgnored private var servicesSubscription: ObservableModel.Subscription?
    let connectivity = Connectivity.shared
    private let liveActivity = DownloadLiveActivityController()
    /// «Viendo en la TV» en la pantalla bloqueada y la isla.
    private let tvActivity = TVLiveActivityController()
    @ObservationIgnored private var traktObserver: NSObjectProtocol?
    /// La actividad en vivo de las descargas: en segundo plano su barra avanza sola con lo estimado.
    func setDownloadsBackgrounded(_ value: Bool) async {
        // Con la app a la vista, las descargas por pedazos van por el carril rápido; al irte, pasan a segundo plano, salvo que
        // la tarea continua de iOS siga viva (entonces siguen igual de rápido).
        await transport.setForeground(!value || downloadContinuation.isRunning)
        await liveActivity.setBackgrounded(value)
    }

    /// El estado que solo pinta la raíz (el reproductor, los avisos, la pestaña que se pide abrir) vive aparte, en `ui`:
    /// así un aviso o el reproductor que se abre no vuelven a pintar Inicio, Para ti y la ficha (que observan `env`).
    let ui = AppUI()

    /// Lo que se está reproduciendo con el reproductor propio (la vista del reproductor cubre toda la pantalla).
    /// El reproductor puede girar; el resto de la app es vertical. Se permite antes de presentarlo: la pantalla
    /// presentada toma las orientaciones permitidas al aparecer y no las vuelve a leer.
    var playing: PlayRequest? {
        get { ui.playing }
        set {
            let old = ui.playing
            Orientation.mask = newValue == nil ? .portrait : .allButUpsideDown
            ui.playing = newValue
            if newValue == nil, old != nil { watchedSomething += 1 }
        }
    }
    /// Cambia cada vez que termina una reproducción (aquí o en Infuse): Inicio y la ficha se ponen al día.
    var watchedSomething = 0
    /// El motor del último video que sonó en este aparato: al mandar algo a la TV se calla, aunque el reproductor ya se haya
    /// ido de la pantalla (26 nov: «la puse en la tele y estaba reproduciendo el audio del iPhone»).
    @ObservationIgnored var lastLocalEngine: VideoPlayerEngine?
    /// Una ficha que pidió abrir un enlace (el widget): `MainTabs` la empuja en Inicio y la vacía.
    var pendingTitle: TitleRoute? { get { ui.pendingTitle } set { ui.pendingTitle = newValue } }
    /// Lo que se abrió en Infuse y está esperando a que vuelva (no se pinta).
    @ObservationIgnored var external: ExternalSession?
    /// Infuse volvió sin duración y no se sabe si terminaste: se pregunta.
    var askFinished: PlayRequest? { get { ui.askFinished } set { ui.askFinished = newValue } }
    /// Los avisos de la app («Descargando…», lo que salió mal): la cola vive en `NoticeCenter` (OrbitalModels, con pruebas);
    /// aquí solo se traducen y se mandan. La raíz pinta `notices.current`.
    let notices = NoticeCenter(queueLimit: DS.Toast.queueLimit)
    typealias Banner = Notice
    typealias BannerAction = NoticeAction
    /// Lo que acabas de pasar a la TV desde el reproductor: el aviso con «Deshacer» (regresa al iPhone en el mismo punto).
    var handoff: TVHandoff? { get { ui.handoff } set { ui.handoff = newValue } }
    struct TVHandoff: Equatable {
        var request: PlayRequest
        var position: Double
        static func == (a: TVHandoff, b: TVHandoff) -> Bool { a.request.id == b.request.id && a.position == b.position }
    }

    /// Un aviso con un botón propio: «Guardada en Mi lista · Cambiar», «Bajando la recomendada · Otra».
    func notify(_ text: String, detail: String? = nil, tone: NoticeTone = .success, actionTitle: String, actionSymbol: String? = nil,
                perform: @escaping () -> Void) {
        let language = services.appSettings.uiLanguage
        let serial = notices.register(perform)
        notices.show(Notice(text: say(text, language), tone: tone, action: .perform(serial),
                            detail: detail.map { say($0, language) }, actionTitle: Strings.tr(actionTitle, language: language),
                            actionSymbol: actionSymbol))
    }

    /// Un aviso con dos salidas: la primera con nombre y la segunda solo ícono («Vista hoy · Otra fecha · ↩︎»).
    func notify(_ text: String, detail: String? = nil, tone: NoticeTone = .success, actionTitle: String, actionSymbol: String? = nil,
                perform: @escaping () -> Void, secondTitle: String, secondSymbol: String, second: @escaping () -> Void) {
        let language = services.appSettings.uiLanguage
        var notice = Notice(text: say(text, language), tone: tone, action: .perform(notices.register(perform)),
                            detail: detail.map { say($0, language) }, actionTitle: Strings.tr(actionTitle, language: language),
                            actionSymbol: actionSymbol)
        notice.second = notices.register(second)
        notice.secondTitle = Strings.tr(secondTitle, language: language)
        notice.secondSymbol = secondSymbol
        notices.show(notice)
    }

    /// Se fue (se acabó su tiempo, lo tocaste o lo deslizaste): sale el siguiente que esperaba.
    func dismissBanner(_ serial: Int) { notices.dismiss(serial) }

    /// Su salida: ir a Descargas o lo que pidió quien avisó.
    func runBannerAction(_ banner: Banner) {
        switch banner.action {
        case .downloads: openTab = Self.downloadsTab
        case .perform(let n): notices.perform(n)
        case nil: break
        }
    }

    /// Una pestaña que un aviso pide abrir («Ver» en «Descargando…»). Biblioteca pedida así abre en «Descargas».
    var openTab: Int? {
        get { ui.openTab }
        set { if newValue == Self.downloadsTab { ui.showDownloads = true }; ui.openTab = newValue }
    }
    /// Biblioteca (Descargas · Mi media · Guardado): `downloadsTab` desde un aviso o «Ver en Descargas» abre su parte «Descargas».
    static let downloadsTab = 3
    /// Buscar (el vacío de Descargas lleva ahí).
    static let searchTab = 2
    /// Abre Buscar con ese texto ya escrito.
    func search(_ text: String) { ui.searchText = text; openTab = Self.searchTab }
    /// Explorar (el vacío de Guardado lleva ahí).
    static let exploreTab = 1

    /// Las imágenes de tu Orbital (logos de canales, arte de juegos) se piden con la llave de este aparato (K1) o, sin ella,
    /// con el token del túnel: tras el primer emparejado v2 el token ya no abre `/api/art` ni `/api/tv/logo` (K1-13).
    /// La clave de TMDB para los pósters (A12): copiada aquí, fuera del hilo principal.
    private let posterTmdb = OSAllocatedUnfairLock<Tmdb?>(initialState: nil)

    private func shareConsoleWithImages() {
        // Los pósters en el idioma de los títulos (24 nov 2026): TMDB los da con el nombre impreso en ese idioma. Al cambiarlo,
        // lo ya pintado se olvida para que llegue el nuevo.
        var fresh = services.tmdb
        fresh.language = Localizer.tmdbLanguage(services.appSettings.titleLanguage) ?? "en-US"
        let tmdb = fresh
        let before = posterTmdb.withLock { old -> String? in let was = old?.language; old = tmdb; return was }
        if let before, before != tmdb.language { ImagePipeline.shared.forgetPainted() }
        let key = services.secrets.get(SecretKey.orbitalDeviceKey).flatMap { OrbitalDeviceKey.isValid($0) ? $0 : nil }
        ImagePipeline.shared.setConsole(services.orbital.base, token: key ?? services.secrets.get(SecretKey.orbitalToken))
    }

    /// Un aviso: lo que arma la app en español se traduce aquí, una sola vez (el aviso ya se pinta tal cual).
    /// Neutral si nadie dice otra cosa: el ámbar es para lo que te necesita y el rojo, para cuando algo se perdió.
    /// `failure`: la causa, si es un error (F10: los de red, Trakt, Real-Debrid y descargas se traducen por su clave).
    func notify(_ text: String, detail: String? = nil, failure: Error? = nil, tone: NoticeTone = .info, action: BannerAction? = nil, actionTitle: String? = nil) {
        let language = services.appSettings.uiLanguage
        notices.show(Notice(text: say(text, language), tone: tone, action: action,
                            detail: detail.map { say($0, language) } ?? failure.map { spoken(Strings.message($0, language: language)) },
                            actionTitle: actionTitle.map { Strings.tr($0, language: language) }))
    }
    /// Un texto armado en español por un modelo (error o aviso), listo para `Text`/`DSNotice` en el idioma de la app.
    func message(_ text: String) -> String { say(text, services.appSettings.uiLanguage) }
    /// Un texto ya traducido dicho con tu nube: lo que se escribió con «Real-Debrid» (o «real-debrid.com») dice «TorBox» o
    /// «alldebrid.com» (`design/debrid-services.json › words`). La clave del catálogo y su inglés siguen siendo los de siempre.
    func spoken(_ text: String) -> String { services.debrid.service.spoken(text) }
    private func say(_ text: String, _ language: String) -> String { spoken(Strings.message(text, language: language)) }
    /// Un aviso con datos: la clave («… %@») se traduce primero y luego se llena (`LocalizedStringKey` no encuentra un texto ya armado).
    func notify(format key: String, _ args: CVarArg..., detail: String? = nil, failure: Error? = nil, tone: NoticeTone = .info, action: BannerAction? = nil) {
        let language = services.appSettings.uiLanguage
        notices.show(Notice(text: String(format: Strings.tr(key, language: language), arguments: args), tone: tone, action: action,
                            detail: detail.map { say($0, language) } ?? failure.map { spoken(Strings.message($0, language: language)) }))
    }

    /// Lo que bajaste de ese video, sin red (si ya no está, a Descargas).
    func playDownloaded(metaID: String, videoID: String) async {
        guard let item = await services.downloads.item(DownloadItem.makeID(metaID: metaID, videoID: videoID)), item.state == .done else {
            openTab = Self.downloadsTab; return
        }
        play(await DownloadsModel(services, freeSpace: { DiskSpace.freeBytes() }).playRequest(item))
    }

    /// Lo que pasó al pedir una descarga, dicho igual en toda la app (la ficha, Para ti, Mi media y lo que manda la TV).
    /// `.queued` lo dice quien la pidió (cada uno a su manera: el anillo, «Bajando la recomendada»).
    /// Sin archivo para bajar: «Real-Debrid no tiene…» solo donde hay Real-Debrid (Ultra y Plus); en Orbital, sin nombrarlo
    /// (revisión 2, D1-B: la versión de la App Store nunca dice «Real-Debrid»). Es la clave: `notify` la dice con tu nube.
    var noFileWords: String {
        services.capabilities.instantStreams ? "Real-Debrid no tiene un archivo de este título" : "No encontré un archivo de este título"   // edición: el primero solo con instantStreams
    }

    func report(_ outcome: TitleModel.DownloadOutcome, downloaded video: (metaID: String, videoID: String)? = nil) {
        switch outcome {
        case .queued: break
        case .noSources: notify("No hay una versión para bajar", detail: noFileWords)
        case .notEnoughSpace(let text): notify("No cabe en tu iPhone", detail: text, tone: .warn, action: .downloads, actionTitle: "Hacer lugar")
        case .already:
            if let video {
                notify("Ya está descargada", detail: "Para ver sin conexión", tone: .success, actionTitle: "Ver", actionSymbol: "play.fill") { [weak self] in
                    Task { await self?.playDownloaded(metaID: video.metaID, videoID: video.videoID) }
                }
            }
            else { notify("Ya está descargada", detail: "Para ver sin conexión", tone: .success, action: .downloads, actionTitle: "Descargas") }
        case .failed(let text): notify("No pude preparar la descarga", detail: text, tone: .warn)
        }
    }

    /// Un solo entorno para toda la app (las vistas lo comparten sin armar otro).
    static let shared = AppEnvironment()

    struct ExternalSession { var request: PlayRequest; var startedAt: Date; var startPosition: Double; var duration: Double }

    private init() {
        let transport = BackgroundDownloadTransport()
        self.transport = transport
        let services = AppComposition.makeServices(transport)
        self.core = services
        // Los modelos de toda la app nacen aquí, antes que cualquier otra cosa: ya no hay `!` que truene si alguien los lee antes.
        session = SessionModel(services)
        inbox = InboxModel(services)
        tvNow = TVNowModel(services)
        catalog = CatalogModel(services)
        let store = services.settings   // el almacén es seguro entre hilos: los cierres no tocan nada aislado al hilo principal
        transport.allowsCellular = { !store.value.wifiOnlyDownloads }
        services.episodeLabel = { Strings.episode(season: $0, episode: $1, language: store.value.uiLanguage) }
        services.tvEpisodeLabel = { Strings.tvEpisode(season: $0, episode: $1, label: $2, language: store.value.uiLanguage) }
        // El widget «Lo siguiente para ti»: sus textos en el idioma de la app y quién escribe su snapshot (al actualizar Inicio).
        services.widgetLabels = WidgetLabels(
            episode: { Strings.episode(season: $0, episode: $1, language: store.value.uiLanguage) },
            timeLeft: { Strings.timeLeft(minutes: $0, language: store.value.uiLanguage) },
            nextUp: { String(format: Strings.tr("Sigue: %@", language: store.value.uiLanguage), $0) })
        // Los mismos títulos le enseñan a Siri los nombres de «Seguir viendo» («Oye Siri, pon The Office en Orbital»).
        services.onWidgetSnapshot = { WidgetPublisher.publish($0) }
        services.onSiriTitles = { SiriTitles.save($0) }
        #if DEBUG
        // Demostración: el widget enseña un snapshot de ejemplo (o vacío con `-demo-widget empty`); con `-demo-widget live`, el de verdad.
        if Demo.isOn, Demo.widget != "live" {
            services.onWidgetSnapshot = nil
            WidgetPublisher.publish(Demo.widget == "empty" ? .empty : Demo.widgetSnapshot)
        }
        #endif
        // Cambiar el idioma (o una clave) vuelve a pintar toda la app (por Observation, ver `services`); aquí, la apariencia y las imágenes.
        // P1: primero el póster de TMDB (con la clave que tenga la app en ese momento). La clave se copia aquí al cambiar, para
        // que cada consulta no tenga que saltar al hilo principal a pedirla (A12, 10 nov 2026); lo encontrado vive en un archivo
        // de Caches, ya no en UserDefaults.
        servicesSubscription = services.onChange { [weak self] in self?.applyAppearance(); self?.shareConsoleWithImages() }
        shareConsoleWithImages()
        let posterFile = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Orbital-SWR/poster-source.json")
        let posterTmdb = self.posterTmdb
        let posters = PosterSource(file: posterFile, legacy: services.kv) { posterTmdb.withLock { $0 } }
        posters.activate()
        ImagePipeline.shared.setPosterSource(posters)
        // Si ni TMDB ni metahub tienen el póster, el de IMDb (en la demostración, por su cliente de mentira).
        ImagePipeline.shared.setImdbPoster(ImdbPoster(http: services.http is URLSessionHTTPClient ? URLSessionHTTPClient.publicCache("imdb", megabytes: 4) : services.http))
        tvNow.inbox = inbox
        tvNow.onCommandFailed = { [weak self] in self?.notifyOrbital($0) }
        tvActivity.language = { [services] in services.appSettings.uiLanguage }
        tvActivity.follow(tvNow)

        inbox.onEvent = { [weak self] event in self?.announce(event) }
        // Trakt cerró la sesión: se avisa una vez, con un botón a Ajustes (antes se desconectaba en silencio).
        traktObserver = NotificationCenter.default.addObserver(forName: Trakt.sessionLost, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.notify("Tu sesión de Trakt se cerró", detail: "Sin ella no llegan tus recomendaciones", tone: .warn,
                             actionTitle: "Conectar") { self?.ui.openSettings = true }
            }
        }
        Task { await services.downloads.start() }
        #if DEBUG
        // `-diag-download <imdb>`: con tu cuenta de verdad (no la demostración), baja esa película con la fuente recomendada, para
        // medir en el iPhone qué pasa al salir de la app (ver `DownloadTimeline`). `-diag-cleanup <imdb>` la borra.
        if let imdb = Demo.value(after: "-diag-download") {
            Task {
                FileManager.default.discard(DownloadTimeline.file)
                // El camino de siempre de «Descargar» (la fuente recomendada; si no da el video, la cola prueba otra).
                _ = await services.queueDownload(kind: "movie", metaID: imdb, videoID: imdb, title: Demo.diagTitle, originalTitle: Demo.diagTitle,
                                                           subtitle: "", poster: nil)
            }
        }
        if let imdb = Demo.value(after: "-diag-cleanup") {
            Task { for item in await services.downloads.all where item.metaID == imdb { await services.downloads.remove(item.id) } }
        }
        // `-demo-real-download <url>`: una descarga de verdad (con el transporte real, por pedazos) para medir el motor.
        if Demo.isOn, let raw = Demo.value(after: "-demo-real-download"), let url = URL(string: raw) {
            Task {
                let item = DownloadItem(id: "tt0000001|tt0000001", kind: "movie", metaID: "tt0000001", videoID: "tt0000001", title: "Prueba de velocidad",
                                        originalTitle: "Prueba", subtitle: "", poster: nil, addon: "Demo", sourceIndex: 0, expectedBytes: nil,
                                        relativePath: DownloadFiles.relativePath(metaID: "tt0000001", videoID: "tt0000001", ext: "bin"),
                                        createdAt: Date().timeIntervalSince1970)
                try? await services.downloads.enqueue(item, url: url)
            }
        }
        #endif
        DownloadsModel.clearShared()   // los enlaces de «Compartir» de la vez pasada
        Task.detached(priority: .background) { ImportedVideos.prune() }
        let settings = services.settings
        liveActivity.language = { settings.value.uiLanguage }
        Task { await liveActivity.follow(services.downloads) }
        // Una descarga que se detiene con la app cerrada se avisa (antes la actividad solo desaparecía).
        // La tarea continua de iOS: que sigan a toda velocidad aunque salgas de la app.
        let lanes = self.transport
        downloadContinuation.language = { settings.value.uiLanguage }
        let activity = liveActivity   // otro nombre: el Swift de la CI no deja que un cierre de arriba vea uno con el mismo
        downloadContinuation.onStarted = {
            await lanes.setForeground(true)
            GameDownloads.continuationChanged(true)   // los juegos también, por su carril rápido
            await activity.setSuppressed(true)   // una sola actividad: la de iOS mientras dura la tarea
        }
        downloadContinuation.onRequested = { await activity.setSuppressed(true) }   // un solo aviso desde que se pide
        downloadContinuation.onEnded = {
            GameDownloads.continuationChanged(false)
            await activity.setSuppressed(false)
        }
        let continuation = downloadContinuation
        GameDownloads.onProgress = { id, title, estado in
            continuation.updateGame(id, title: title, written: estado.bajado, expected: estado.total, downloading: estado.nota == "bajando")
            let cover = GameDownloads.covers[id], console = GameDownloads.consoles[id]
            Task { await activity.updateGame(id, title: title, cover: cover, console: console?.name ?? "", boxAspect: console?.box ?? 0,
                                             nota: estado.nota, written: estado.bajado, expected: estado.total) }
        }
        // Las bajadas de juegos se retoman al abrir aunque no entres a Juegos (antes solo si algo tocaba esa sección).
        GameDownloads.resume()
        services.titlePrefs.onPendingChoice = { [weak self] in Task { @MainActor in self?.scheduleChoiceSync() } }
        let orbital = services.orbital
        services.titlePrefs.exchangeResume = { changes, want in
            guard orbital.isConfigured else { return nil }
            return try? await orbital.syncResume(changes, want: want)
        }
        downloadContinuation.onExpired = { if UIApplication.shared.applicationState != .active { await lanes.setForeground(false) } }
        Task {
            for await items in services.downloads.makeUpdates() {
                DownloadFailureNotifier.observe(items, language: settings.value.uiLanguage)
                downloadContinuation.update(items)
                DownloadTimeline.record(items, fastLane: lanes.isFastLane, continued: downloadContinuation.isRunning)
                let active = items.filter { $0.state == .downloading }
                await trackLane(active.count == 1 ? active.first : nil)
            }
        }
    }

    @ObservationIgnored private var laneMonitor = DownloadLaneMonitor()
    @ObservationIgnored private var laneItem: DownloadItem?
    @ObservationIgnored private var laneWatch: Task<Void, Never>?

    /// Sin bytes nuevos no llega otro aviso de progreso. Mantener el reloj durante el atasco.
    private func trackLane(_ item: DownloadItem?) async {
        guard transport.isFastLane, let item, let total = item.expectedBytes else {
            laneWatch?.cancel()
            laneWatch = nil
            laneItem = nil
            laneMonitor = DownloadLaneMonitor()
            return
        }
        laneItem = item
        if laneWatch == nil {
            laneWatch = Task { @MainActor [weak self] in
                while await Task.nap(for: .seconds(DownloadPlan.slowWindow)) {
                    guard let self, let latest = self.laneItem else { return }
                    await self.trackLane(latest)
                }
            }
        }
        let outside = UIApplication.shared.applicationState == .background
        let ready = outside && downloadContinuation.isRunning && transport.canHandOff(item.id)
        if laneMonitor.sample(id: item.id, bytes: item.writtenBytes, total: total,
                              time: ProcessInfo.processInfo.systemUptime, background: outside, canTransfer: ready) {
            DownloadTimeline.event("velocidad baja sostenida: los rangos pendientes pasan a la sesión de iOS")
            await transport.setForeground(false)
        }
    }

    /// El aviso (con háptica, por el tono del aviso) de lo que pasó con lo que mandó la TV.
    private func announce(_ event: InboxModel.Event) {
        switch event {
        case .downloading(let name): notify(format: "La TV te mandó «%@»", name, detail: "Descargando en este iPhone", tone: .success, action: .downloads)
        case .received(let name): notify(format: "La TV te mandó «%@»", name)
        case .downloadFailed(let name, let reason):
            switch reason {
            case .noSources: notify(format: "No pude bajar «%@»", name, detail: noFileWords)
            case .notEnoughSpace: notify(format: "«%@» no cabe en el iPhone", name, detail: "Libera espacio en Descargas", tone: .warn, action: .downloads)
            case .other: notify(format: "No pude bajar «%@»", name, detail: "Lo mandó la TV: intenta desde su ficha")
            }
        case .played:
            break   // Se cerró un juego en la consola: sin resumen ni aviso (se sentía como un regaño por el tiempo jugado).
        }
    }

    /// En segundo plano (iOS lo permite cuando quiere): se mira lo que dejó la TV y se encolan las descargas, que siguen en la
    /// sesión de fondo. Lo seguro es abrir la app; esto es de mejor esfuerzo.
    /// El audio, la variante y los subtítulos de cada título valen en la TV y aquí: se manda lo que cambió y se trae lo de
    /// la TV (al abrir la app y unos segundos después de elegir algo). Sin tu Orbital, nada se pierde: espera.
    func syncChoices() async {
        guard services.orbital.isConfigured else { return }
        await services.titlePrefs.syncChoices(with: services.orbital)
        await services.titlePrefs.syncResume()   // con qué fuente y pistas viste cada cosa aquí: para «Continuar» en otro aparato
    }

    @ObservationIgnored private var choiceSync: Task<Void, Never>?
    func scheduleChoiceSync() {
        choiceSync?.cancel()
        choiceSync = Task { [weak self] in
            _ = await Task.nap(for: .seconds(3))   // varias elecciones seguidas (audio y subtítulos) van juntas
            guard !Task.isCancelled else { return }
            await self?.syncChoices()
        }
    }

    func checkTVInbox() async {
        guard services.orbital.isConfigured, let snapshot = try? await services.orbital.snapshot() else { return }
        await inbox.process(snapshot.inbox)
    }

    /// El de la Mac o el iPhone si ya habla el idioma de Orbital: con otro locale, cada texto se resolvía leyendo la tabla del
    /// disco (ver `OrbitalApp.init`). Solo si no coincide (el primer arranque tras cambiar de idioma), uno con ese idioma.
    var uiLocale: Locale {
        let language = services.appSettings.uiLanguage
        return Locale.current.language.languageCode?.identifier == language ? Locale.current : Locale(identifier: language)
    }
    /// El idioma de la interfaz («es» o «en»), para los textos que se arman en código.
    var language: String { services.appSettings.uiLanguage }
    /// Ajustes › Apariencia: nil sigue al iPhone.
    var colorScheme: ColorScheme? {
        #if DEBUG
        if let forced = Demo.appearance { return forced == "light" ? .light : .dark }
        #endif
        switch services.appSettings.appearance { case "light": return .light; case "dark": return .dark; default: return nil }
    }

    /// Pone el modo en todas las ventanas (la app, las hojas y el reproductor). `preferredColorScheme` no regresa a «Como el
    /// iPhone» después de forzar claro u oscuro y a veces no llega a las hojas abiertas: la ventana sí obedece siempre.
    func applyAppearance() {
        let style: UIUserInterfaceStyle = switch colorScheme { case .light: .light; case .dark: .dark; default: .unspecified }
        do {
            for window in AppWindows.all where window.overrideUserInterfaceStyle != style {
                // Con un fundido (como Ajustes): de golpe, toda la app se redibujaba en un cuadro y se sentía trabado.
                UIView.transition(with: window, duration: DesignTokens.Motion.slow, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                    window.overrideUserInterfaceStyle = style
                }
            }
        }
    }

    // MARK: reproducir
    /// Reproduce con el motor propio o, si lo prefieres (o fallara), con Infuse.
    func play(_ request: PlayRequest) { playing = request }

    /// Un enlace que llega a la app: un archivo de video, el QR de la TV, el widget o la vuelta de Infuse.
    func handle(url: URL) async {
        ui.cancelDownloadReturn()
        // Una partida de otra app (Delta de la App Store, Archivos): `.sav`, `.srm`, `.dsv` (14 dic 2026).
        if url.isFileURL, PartidaDeOtraApp.acepta(url) { return SaveImport.shared.receive(url, env: self) }
        // Un video que te pasaron (AirDrop, Archivos, «Abrir con…»).
        if url.isFileURL { return await openFile(url) }
        // El QR de «Conectar iPhone» en la TV: queda conectada sin escribir nada.
        // Sin consola en esta versión o en este aparato (D1-B), el QR y el control no hacen nada.
        if let link = OrbitalRemote.pairingLink(url) {
            if services.capabilities.opens(nil, pairing: true) { await pairWithOrbital(link) }
            return
        }
        // El widget «Lo siguiente para ti»: reproducir donde ibas o abrir la ficha.
        if let link = WidgetLink.parse(url) {
            if services.capabilities.opens(link) { await open(link) }
            return
        }
        guard let result = Infuse.parseCallback(url) else { return }
        await infuseReturned(result)
    }

    /// Un video de fuera: se copia a la app (los de hace días se borran), se reconoce por el nombre del archivo (Cinemeta: nombre,
    /// año, temporada y episodio) y se reproduce. Reconocido, el reproductor le busca subtítulos en OpenSubtitles con la huella
    /// del archivo (los de esa copia exacta) y guarda tu avance en el teléfono y en Trakt; sin reconocer, se ve igual, sin guardar nada.
    private func openFile(_ url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let target: URL
        do { target = try ImportedVideos.store(url) } catch { notify("No pude abrir ese archivo", tone: .warn); return }
        let parsed = ReleaseName.parse(url.lastPathComponent)
        let kind = parsed.isSeries ? "series" : "movie"
        let found = ((try? await services.cinemeta.searchAll(parsed.title)) ?? []).filter { $0.kind == kind }
        // Con año, el de ese año; sin año, solo si el nombre es exactamente el mismo («Vacaciones.mov» no es la película «Vacation»).
        func plain(_ text: String) -> String { text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber } }
        let match = parsed.year != nil
            ? found.first { r in r.year.hasPrefix(String(parsed.year ?? 0)) }
            : found.first { plain($0.title) == plain(parsed.title) }
        var request: PlayRequest
        if let match {
            let video = parsed.isSeries ? "\(match.metaID):\(parsed.season ?? 1):\(parsed.episode ?? 1)" : match.metaID
            request = PlayRequest(kind: kind, metaID: match.metaID, videoID: video, originalTitle: match.title, displayTitle: match.title,
                                  episodeLabel: parsed.isSeries ? Strings.episode(season: parsed.season, episode: parsed.episode ?? 1, language: services.appSettings.uiLanguage) : "",
                                  poster: match.poster, year: match.year, localFile: target)
        } else {
            request = PlayRequest(kind: "movie", metaID: "file:\(target.lastPathComponent)", videoID: "file:\(target.lastPathComponent)",
                                  originalTitle: parsed.title, displayTitle: parsed.title, localFile: target)
        }
        request.fromStart = match == nil
        play(request)
    }

    /// `orbital-ios://play?kind=&id=&video=` abre el reproductor en ese episodio (donde ibas); `orbital-ios://title?kind=&id=` abre la ficha.
    /// Sin episodio conocido, o si la ficha no carga, se cae a la ficha.
    private func open(_ link: WidgetLink) async {
        switch link {
        case .remote:
            ui.openRemote = true
        case .downloads:
            openTab = Self.downloadsTab
        case .gameDownloads:
            GameReady.shared.play(nil)   // Juegos › Descargas: lo que baja es un juego
        case .title(let kind, let id):
            pendingTitle = TitleRoute(kind: kind, metaID: id, title: "", poster: nil)
        case .play(let kind, let id, let video):
            // Primero se cierra la hoja que hubiera encima (el control, versiones, una lección): con ella abierta el reproductor
            // no podía salir y «Ver» del aviso o «Aquí» del widget no hacía nada (revisión del 30 nov 2026).
            if LinkCovers.clear(keep: ui.showingGuide || playing != nil) { _ = await Task.nap(for: DS.Motion.tabSettle) }
            // Si ese video ya está bajado, se ve lo bajado (sin red llegaba a una ficha que no cargaba).
            if let video, let item = await services.downloads.item(DownloadItem.makeID(metaID: id, videoID: video)), item.state == .done {
                return await playDownloaded(metaID: id, videoID: video)
            }
            guard let video, let meta = try? await services.cinemeta.meta(kind: kind, id: id) else {
                pendingTitle = TitleRoute(kind: kind, metaID: id, title: "", poster: nil)
                return
            }
            let name = meta["name"]?.string ?? ""
            var label = ""
            let parts = video.split(separator: ":")
            if kind == "series", parts.count >= 3, let episode = Int(parts[parts.count - 1]) {
                label = Strings.episode(season: Int(parts[parts.count - 2]), episode: episode, language: services.appSettings.uiLanguage)
            }
            await play(kind: kind, metaID: id, videoID: video, title: name, originalTitle: name, episodeLabel: label, poster: meta["poster"]?.string,
                       meta: meta)   // la ficha que ya llegó (sin ella se volvía a pedir antes de «Ver»)
        }
    }
}

