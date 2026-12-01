import Foundation
import OrbitalCore
import OrbitalAddons

/// Todo lo que la app necesita, armado en un solo lugar (la «raíz de composición»). Los modelos de vista
/// reciben esto y no saben de dónde salen la red, el Keychain ni las descargas.
@MainActor
public final class Services: ObservableModel {
    public let http: HTTPClient
    public let secrets: SecretsStore
    public let kv: KeyValueStore
    /// Lo último que se vio (historial de Trakt, Inicio, Para ti, Buscar, Top 10), en archivos de Caches (`CacheStore`);
    /// `kv` queda para ajustes y lo tuyo chico. Sin `cacheRoot` (pruebas), va en `kv`.
    public let caches: CacheStore
    /// La memoria en disco de los detalles de TMDB y la fila de lo que sale a la red: una sola para todas las copias de `Tmdb`.
    private let detailsMemo: TmdbDetailsMemo?
    private let detailsGate = TmdbDetailsGate(limit: 6)
    public let settings: SettingsStore
    public let titlePrefs: TitlePreferences
    /// «Revisar por dentro» el audio (12 nov): con el cliente de la app (demo y pruebas, sin internet); la app real pone `.shared`.
    public var audioProbe: AudioProbe
    /// Lo que guardaste en Trakt y aún no llega (sin conexión, o con tu Orbital apagada): se manda en cuanto se pueda.
    public let traktOutbox: TraktOutbox
    public let pending: PendingStore
    /// Lo tuyo en el teléfono (avance, visto, Mi lista): la verdad para la pantalla. Trakt es la copia que comparten tus aparatos.
    public let library: LocalLibrary
    /// Lo último que se le contó a Trakt (o el problema): vive aquí, no en `WatchService`, porque `reconfigure()` lo rearma.
    public let scrobbleLog: ScrobbleLog
    /// La cola única de Trakt (F4): la misma para el `WatchService` de antes y el de después de `rebuild()`, así que lo que uno
    /// anota mientras el otro vacía no se pierde. Lo que Trakt no aceptó queda en `traktQueue.discards`.
    public let traktQueue: TraktQueue

    public private(set) var registry: AddonRegistry { didSet { notify() } }
    /// Tus complementos en el teléfono (en tu orden, con apagado) y tu Real-Debrid.
    public let addonList: AddonList
    public let debrid: DebridAccount
    /// Cómo le va a cada complemento en este aparato (C1, C2): «Contesta en 0,6 s» y quién se salta.
    public let addonHealth: AddonHealth
    /// Los avisos de vencimiento de Real-Debrid que ya se programaron.
    public let debridReminders: DebridReminderBook
    /// Tus pedidos a Real-Debrid (R12, R13): la libreta de este aparato, pedir y seguir cuánto lleva cada uno.
    public let debridRequests: DebridRequestsModel
    /// R15 · «Avisarme cuando aparezca»: lo que nadie tenía, revisado una vez al día durante 14 días.
    public let appearWatch: AppearWatch
    /// Tu lista de complementos, la misma que la de tu TV (S1, S3, S6): solo en Ultra con una TV emparejada.
    public let addonSync: AddonTVSync
    /// El nombre de este aparato («iPhone», «iPad», «Mac»): quién hizo cada pedido.
    public let deviceName: String
    /// K1 · qué pasó con la llave de este aparato (la TV la pide o lo quitó): la frase de «Escanear».
    public let orbitalAuth: OrbitalAuthState
    /// K1 · `"pairing"` de `GET /api/companion`: 2 si tu TV reparte llaves por aparato. Se sabe al conectar (cada arranque).
    public internal(set) var tvPairing = 1 { didSet { if oldValue != tvPairing { changed() } } }
    /// IOS-2 · ¿contestó tu TV? «Conectada» solo si contestó hace menos de 2 min (como la TV con tus aparatos, `PHONE_LIVE`).
    /// V9: cambia con cada vez que se le pregunta a la TV; solo repinta a quien lo lee (no a toda la app, como antes).
    @Tracked(alone: true) public internal(set) var tvLink: TVLink = .unknown
    /// CX2-A · qué dice la copia de tu clave que comparten tus aparatos Apple (al abrir y al volver a la app).
    /// V9: como `tvLink`, solo repinta a quien lo lee.
    @Tracked(alone: true) public internal(set) var sharedDebrid: SharedDebrid = .none
    public private(set) var finder: StreamFinder { didSet { notify() } }
    /// Tu OneDrive (la cuenta) y tu carpeta ya reconocida: sus videos salen como fuentes.
    public let oneDrive: OneDrive
    public let oneDriveLibrary: OneDriveLibrary
    public private(set) var cinemeta: Cinemeta { didSet { notify() } }
    public private(set) var localizer: Localizer { didSet { notify() } }
    /// La puerta única del nombre de un título en tu idioma (revisión 2, 11 nov): la usan todas las vistas.
    public private(set) lazy var titleNames: TitleNames = TitleNames(
        language: { [settings] in Localizer.tmdbLanguage(settings.value.titleLanguage) },
        lookup: titleLookup(), known: titleKnown())
    private func titleLookup() -> TitleNames.Lookup { let l = localizer; return { kind, imdb in await l.title(kind: kind, imdb: imdb) } }
    private func titleKnown() -> TitleNames.Known { let l = localizer; return { await l.allKnownTitles() } }
    /// El póster sin texto de cada título, para los marcos altos (`TallArt`); la clave de TMDB se lee en cada consulta.
    public let tallArt: TallArt
    /// IntroDB: dónde saltar la intro y el resumen (y cuándo empiezan los créditos).
    public var introDB: IntroDB { IntroDB(http: http, recent: introDBRecent, store: kv) }
    private let introDBRecent = IntroDBRecent()
    public var jumpScares: JumpScares { JumpScares(http: http) }

    /// Los sustos de una película (id de IMDb), guardados la primera vez; nil si no hay mapa. El nombre en inglés y el año
    /// salen de Cinemeta (como los escribe el sitio); si no contesta, el que se da.
    static let savedScaresLimit = 300
    public func scares(imdb: String, fallbackTitle: String) async -> [JumpScare]? {
        let key = "jumpscares.\(imdb)"
        if let data = kv.data(key), let saved = try? JSONDecoder().decode([JumpScare].self, from: data) { return saved.isEmpty ? nil : saved }
        let meta = try? await cinemeta.meta(kind: "movie", id: imdb)
        let title = meta?["name"]?.string ?? fallbackTitle
        let year = (meta?["year"]?.string ?? meta?["releaseInfo"]?.string).flatMap { Int($0.prefix(4)) }
        let found = await jumpScares.scares(title: title, year: year, imdb: imdb)
        if let found, let data = try? JSONEncoder().encode(found) {
            BoundedKeys(store: kv, prefix: "jumpscares", limit: Self.savedScaresLimit).set(key, data: data)   // con tope (F10)
        }
        return (found?.isEmpty ?? true) ? nil : found
    }
    /// TMDB directo (la ficha rica: elenco, saga, «Más como esto»…); sin clave, `configured` es false.
    public private(set) var tmdb: Tmdb { didSet { notify() } }
    public private(set) var trakt: Trakt? { didSet { notify() } }
    public private(set) var forYou: ForYou { didSet { notify() } }
    /// «Para ti» de tu Orbital (la consola), cuando está conectada; `ParaTiModel` decide si la usa.
    public private(set) var forYouRemote: RemoteForYou { didSet { notify() } }
    public private(set) var watch: WatchService { didSet { notify() } }
    /// Trae de Trakt lo que cambió en tus otros aparatos (`/sync/last_activities`) y lo junta con lo del teléfono.
    public private(set) var sync: LibrarySync
    public private(set) var downloads: Downloads { didSet { notify() } }
    /// «Para ti» de tu Orbital en vez de calcularlo en el iPhone. Apagado: el iPhone lo calcula él mismo (Trakt, el Top 10 de
    /// Netflix, las tendencias de JustWatch, TMDB) y no depende de que la consola conteste; la consola solo se entera de lo
    /// que marcas «No me interesa». Encendido solo en la demostración (`-demo-console`) y en las pruebas de esa ruta.
    public var forYouFromConsole = false
    /// ¿El iPhone tiene internet? (el `NWPathMonitor` de la app; en la demostración, `-demo-offline` lo apaga). Para decir la
    /// causa de verdad cuando algo no llega (`Degraded`): sin red no es que Trakt o un complemento estén caídos.
    public var isOnline: @Sendable () -> Bool = { true }
    /// Cómo se escribe «T2 · E5» en el idioma de la app (la interfaz lo cambia; por omisión, en español).
    public var episodeLabel: @Sendable (Int, Int) -> String = { "T\($0) · E\($1)" }
    /// El episodio de lo que manda la TV en el idioma de la app: con los números (temporada, episodio; 0 = especiales) si la
    /// consola los manda; si no (versión anterior), a partir de su etiqueta en español («T2 · E5»).
    public var tvEpisodeLabel: @Sendable (_ season: Int?, _ episode: Int?, _ label: String) -> String = { _, _, label in label }
    /// Los textos del widget «Lo siguiente para ti» en el idioma de la app (la interfaz los cambia; por omisión, español).
    public var widgetLabels: WidgetLabels = .spanish
    /// Quién publica el snapshot del widget (la app: baja y reduce las imágenes, lo escribe en el App Group y recarga el widget).
    /// `HomeModel` lo llama al terminar de actualizar Inicio.
    public var onWidgetSnapshot: (@MainActor (WidgetSnapshot) -> Void)?
    /// Los títulos que Siri debe reconocer («Oye Siri, pon Los Simpson en Orbital»): cada uno con su nombre original (el que se
    /// le pide a la consola) y, si es otro, su nombre en español. `HomeModel` los pasa al terminar de actualizar Inicio.
    public var onSiriTitles: (@MainActor ([[String]]) -> Void)?
    /// Lo que se busca desde Spotlight (Seguir viendo y Mi lista): tipo, id, nombre y póster.
    public var onSpotlightTitles: (@MainActor ([SpotlightTitle]) -> Void)?
    private var widgetContinue: [HomeItem] = []
    private var widgetAirings: [Airing] = []
    private var widgetRecent: [Airing] = []
    /// Arma y publica el snapshot del widget con lo último que se sabe de «Seguir viendo» (Inicio), de «Próximos estrenos»
    /// (Inicio o Para ti) y de lo que ya salió (`recent`, Inicio): cada quien pasa solo lo suyo y se conserva lo otro.
    public func publishWidget(continueWatching: [HomeItem]? = nil, airings: [Airing]? = nil, recent: [Airing]? = nil) {
        if let continueWatching { widgetContinue = continueWatching }
        if let airings { widgetAirings = airings }
        if let recent { widgetRecent = recent }
        guard let publish = onWidgetSnapshot else { return }
        // Ni lo que dejaste de seguir ni lo que escondiste (SS1-A), aunque venga de una carga de antes (de una escondida, solo
        // lo que dejaste a medias).
        let hidden = ForYou.hidden(kv), off = ForYou.unfollowed(kv).union(hidden)
        let upcoming = WidgetSnapshot.timeline(recent: widgetRecent.filter { !off.contains($0.series.imdb) },
                                               upcoming: widgetAirings.filter { !off.contains($0.series.imdb) }, now: now(), episode: episodeLabel)
        // El widget y la pantalla de inicio dicen el mismo nombre que la app (la puerta de `titleNames`).
        let names = titleNames
        let shown = widgetContinue.filter { $0.shownInContinue(hidden: hidden) }.map { item -> HomeItem in
            var item = item; item.title = names.name(item.title, id: item.metaID, kind: item.kind); return item
        }
        let named = upcoming.map { episode -> WidgetSnapshot.UpcomingEpisode in
            var episode = episode; episode.title = names.name(episode.title, id: episode.metaID, kind: "series"); return episode
        }
        publish(WidgetSnapshot.make(continueWatching: shown, labels: widgetLabels, language: appSettings.uiLanguage,
                                    upcoming: named.isEmpty ? nil : named, tv: orbitalOn && orbital.isConfigured))
    }
    /// Cambia cuando se reconfiguran claves (para que las pantallas se actualicen).
    public private(set) var generation = 0 { didSet { notify() } }

    /// Un ajuste cambió (apariencia, idioma, cómo se ve Inicio…): quien escucha a los servicios (la app entera) se vuelve a
    /// pintar. Antes nadie se enteraba y el modo oscuro o el carrusel no cambiaban hasta reabrir la app.
    public func settingsDidChange() { changed() }

    /// Mientras `reconfigure()` rearma cinco servicios, los avisos se juntan en uno solo al final: antes cada pieza avisaba y
    /// la app entera se volvía a pintar hasta seis veces seguidas (auditoría del 31 oct 2026, B7).
    private var holding = false
    private var held = false
    private func notify() { if holding { held = true } else { changed() } }
    private func batched(_ work: () -> Void) {
        holding = true
        work()
        holding = false
        if held { held = false; changed() }
    }

    /// Carpeta de lo que se guarda para enseñarlo al instante al abrir (stale-while-revalidate). nil = sin disco (pruebas).
    let cacheRoot: URL?
    /// El Client ID de Trakt incluido en la app (Info.plist › `OrbitalTraktClientID`, del ajuste de compilación
    /// `ORBITAL_TRAKT_CLIENT_ID`): el último recurso, después del de Ajustes y el de tu Orbital. Vacío: solo los otros dos.
    let builtInTraktClientID: String
    public nonisolated static var bundledTraktClientID: String {
        ((Bundle.main.object(forInfoDictionaryKey: "OrbitalTraktClientID") as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// La clave de TMDB incluida en la app (Info.plist › `OrbitalTMDBKey`, del ajuste `ORBITAL_TMDB_KEY` de `Secrets.xcconfig`,
    /// que no va a git): con ella la app sola tiene fichas en español, temporadas y «Nuevo en tus plataformas». La de Ajustes ›
    /// Avanzado (o la que trae tu Orbital) gana. Vacía: solo esas.
    let builtInTMDBKey: String
    public nonisolated static var bundledTMDBKey: String {
        let key = ((Bundle.main.object(forInfoDictionaryKey: "OrbitalTMDBKey") as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return key.hasPrefix("$(") ? "" : key   // sin `Secrets.xcconfig`, el ajuste queda sin sustituir
    }
    /// La clave de TMDB que se usa: la tuya (Ajustes o tu Orbital) y, si no hay, la incluida.
    nonisolated static func tmdbKey(secrets: SecretsStore, builtIn: String) -> String {
        let own = (secrets.get(SecretKey.tmdbKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return own.isEmpty ? builtIn : own
    }
    /// ¿Hay clave de TMDB, la tuya o la incluida?
    public var hasTMDBKey: Bool { !Self.tmdbKey(secrets: secrets, builtIn: builtInTMDBKey).isEmpty }
    /// ¿Se está usando la incluida en la app (no pusiste la tuya)?
    public var usesBuiltInTMDBKey: Bool { !builtInTMDBKey.isEmpty && (secrets.get(SecretKey.tmdbKey) ?? "").isEmpty }
    private let downloadTransport: DownloadTransport
    private let downloadsRoot: URL
    let freeSpace: @Sendable () -> Int64
    private let clock: @Sendable () -> Date
    /// Qué aparato es (iPhone o iPad): va en cada petición a tu Orbital.
    let device: OrbitalRemote.Device?
    /// «iphone», «ipad» o «mac» (la Mac, aunque se presente como iPad, es «mac»): quién puede quitar a quién (CX5), quién ve
    /// la invitación (CX4) y quién puso la copia compartida de tu clave (CX2).
    public let platform: String
    private let onDownloadsChange: @Sendable ([DownloadItem]) -> Void

    public init(http: HTTPClient, secrets: SecretsStore, kv: KeyValueStore, pending: PendingStore, library: LocalLibrary = LocalLibrary(), downloadTransport: DownloadTransport,
                downloadsRoot: URL, savedDownloads: [DownloadItem] = [], freeSpace: @escaping @Sendable () -> Int64, cacheRoot: URL? = nil,
                clock: @escaping @Sendable () -> Date = { Date() }, onDownloadsChange: @escaping @Sendable ([DownloadItem]) -> Void = { _ in },
                builtInTraktClientID: String = Services.bundledTraktClientID, builtInTMDBKey: String = Services.bundledTMDBKey,
                device: OrbitalRemote.Device? = nil, deviceName: String? = nil, platform: String? = nil,
                capabilities: Capabilities = .ultra, detailsMemo: TmdbDetailsMemo? = nil) {
        self.cacheRoot = cacheRoot
        self.audioProbe = AudioProbe(reader: HTTPRangeReader(http: http))
        self.caches = CacheStore(directory: cacheRoot?.appendingPathComponent("models", isDirectory: true), legacy: kv)
        self.detailsMemo = detailsMemo
        let detailsGate = self.detailsGate
        self.capabilities = capabilities
        let console = capabilities.console   // esta versión y este aparato hablan con la TV
        let instant = capabilities.instantStreams   // sin Real-Debrid en la versión (Orbital) no se pide nada a la nube
        self.device = device
        let platform = platform ?? device?.kind ?? "iphone"
        self.platform = platform
        self.builtInTraktClientID = builtInTraktClientID
        self.builtInTMDBKey = builtInTMDBKey
        self.http = http; self.secrets = secrets; self.kv = kv; self.pending = pending; self.library = library; self.downloadTransport = downloadTransport
        self.downloadsRoot = downloadsRoot; self.freeSpace = freeSpace; self.clock = clock; self.onDownloadsChange = onDownloadsChange
        let scrobbleLog = ScrobbleLog(kv: kv)
        self.scrobbleLog = scrobbleLog
        let settings = SettingsStore(kv)
        // Al borrar la app se van los ajustes (UserDefaults) pero el Keychain se queda: la dirección de tu Orbital y la app de
        // Trakt se recuperan de ahí (antes, tras reinstalar, Trakt y «Para ti» no cargaban hasta volver a escanear el QR).
        if settings.value.orbitalAddress.isEmpty, let saved = secrets.get(SecretKey.orbitalAddress), !saved.isEmpty {
            settings.update { $0.orbitalAddress = saved; $0.orbitalEnabled = true }   // apagarla borra esto: si está, la usabas
        }
        if settings.value.traktClientID.isEmpty, let saved = secrets.get(SecretKey.traktClientID), !saved.isEmpty {
            settings.update { $0.traktClientID = saved }
        }
        self.settings = settings
        self.titlePrefs = TitlePreferences(kv)
        let traktQueue = TraktQueue(store: pending, clock: clock)
        self.traktQueue = traktQueue
        self.traktOutbox = TraktOutbox(queue: traktQueue, kv: kv, clock: clock)
        // Stremio fuera (E1, Fernando, 3 nov 2026): la sesión que quedara guardada se borra y nada vuelve a usarla.
        secrets.set(SecretKey.stremioAuth, nil)
        let vault = AppAddonVault(secrets: secrets, kv: kv)
        let addonList = AddonList(vault: vault)
        self.addonList = addonList
        let clouds = DebridClients.live(fetch: RealDebrid.fetch(http), clock: clock)   // DN1: Real-Debrid, TorBox o AllDebrid
        self.debrid = DebridAccount(providers: clouds.providers, vault: vault, platform: platform,
                                    deviceName: { kv.data(Services.deviceNameKey).flatMap { String(data: $0, encoding: .utf8) } }, clock: clock)
        self.debridReminders = DebridReminderBook(vault: vault)
        let deviceName = deviceName ?? device?.name ?? "iPhone"
        self.deviceName = deviceName
        let registry = AddonRegistry(http: http,
                                     own: { (secrets.get(SecretKey.ownAddons) ?? "").split(separator: "\n").map(String.init) },
                                     local: addonList, disk: cacheRoot?.appendingPathComponent("addons"), clock: clock)
        let cinemeta = Cinemeta(http: http, cached: http is URLSessionHTTPClient ? URLSessionHTTPClient.publicCache("cinemeta") : nil,
                                registry: registry,
                                disk: cacheRoot?.appendingPathComponent("cinemeta"),
                                clock: clock)
        let oneDrive = OneDrive(http: http, secrets: secrets, clientID: { settings.value.oneDriveClientID }, clock: clock)
        let oneDriveLibrary = OneDriveLibrary(drive: oneDrive, cinemeta: cinemeta, kv: kv, folder: { settings.value.oneDriveFolder }, clock: clock)
        let addonHealth = AddonHealth(vault: vault, clock: clock)
        self.addonHealth = addonHealth
        // M5: «kitsu:» y «tmdb:» al de IMDb (para Trakt y los complementos que solo saben de IMDb), recordado en los ajustes.
        IDBridge.memo.attach(kv)
        let bridge = IDBridge(http: http, tmdb: { Tmdb(http: http, key: Services.tmdbKey(secrets: secrets, builtIn: builtInTMDBKey), memo: detailsMemo, gate: detailsGate) })
        let finder = StreamFinder(http: http, registry: registry, health: addonHealth, bridge: bridge,
                                  internetSubtitles: { settings.value.internetSubtitles },
                                  openSubtitles: Services.makeOpenSubtitles(http: http, secrets: secrets, settings: settings), clock: clock)
        self.oneDrive = oneDrive; self.oneDriveLibrary = oneDriveLibrary
        let tmdb = Tmdb(http: http, key: Services.tmdbKey(secrets: secrets, builtIn: builtInTMDBKey), language: "es-MX", memo: detailsMemo, gate: detailsGate)
        let localizer = Localizer(tmdb: tmdb, language: { settings.value.titleLanguage }, clock: clock, store: kv)
        self.tallArt = TallArt(tmdb: { Tmdb(http: http, key: Services.tmdbKey(secrets: secrets, builtIn: builtInTMDBKey), language: "es-MX", memo: detailsMemo, gate: detailsGate) }, clock: clock, store: kv)
        let trakt = Services.makeTrakt(http: http, secrets: secrets, settings: settings.value, builtIn: builtInTraktClientID, clock: clock)
        let debrid = self.debrid
        // La libreta va en los ajustes de la app (no lleva claves ni enlaces); la clave, en el llavero.
        // `by`: el nombre con que este aparato se presenta a la TV (su renglón en Cuentas); `account`: el id de usuario de Real-Debrid.
        let orbitalAuth = OrbitalAuthState(secrets: secrets)
        self.orbitalAuth = orbitalAuth
        let makeOrbital: @Sendable () -> OrbitalRemote = {
            Services.makeOrbital(http: http, settings: settings, secrets: secrets, device: device, allows: console, auth: orbitalAuth)
        }
        let systemName = console ? (device?.name).flatMap { $0.isEmpty ? nil : $0 } ?? deviceName : deviceName
        // IOS-11: quién lo pidió es el nombre que escribiste al conectar («iPhone de Fernando», CX7-A); sin él, el de iOS (que
        // en un iPhone de verdad es solo «iPhone», y en el simulador, el modelo).
        let requestsBy: @Sendable () -> String = {
            kv.data(Services.deviceNameKey).flatMap { String(data: $0, encoding: .utf8) }.flatMap { $0.isEmpty ? nil : $0 } ?? systemName
        }
        // Se junta con la libreta de tu Orbital (corte S2 de la TV, contrato «requests») si la tienes conectada.
        let requester = DebridRequester(book: DebridRequestBook(vault: vault), api: ActiveDebridTorrents(vault: vault, clients: clouds),
                                        token: { vault.debridToken() }, device: requestsBy,
                                        account: { await debrid.owner() }, knownAccount: debrid.savedOwner,
                                        currentOwner: { debrid.savedOwner ?? DebridOwner.make(debrid.service, account: nil) }, clock: clock,
                                        sync: OrbitalRemoteDebridRequestSync(remote: makeOrbital))
        // K1: con llave, `enabled[<id de este aparato>]`; sin ella, `enabled[<plataforma>]` (lo de antes).
        self.addonSync = AddonTVSync(list: addonList, vault: vault, remote: AddonListRemote(remote: makeOrbital),
                                     available: { console && settings.value.orbitalEnabled },
                                     device: { AddonDevice(platform: platform, id: (secrets.get(SecretKey.orbitalDeviceKey)).flatMap(OrbitalDeviceKey.deviceID(of:))) },
                                     deviceName: { requestsBy() }, manifest: Services.manifestReader(http: http))
        self.debridRequests = DebridRequestsModel(requester: requester, lookup: TorrentLookup(http: http), addonList: addonList,
                                                  finder: { finder }, hasKey: { instant && debrid.hasToken }, clock: clock)
        self.debridRequests.alsoMine = [systemName]   // lo pedido antes de ponerle nombre sigue siendo tuyo (avisos)
        self.debridRequests.notifiesTVRequests = platform == "iphone" && console   // R14-B: solo el iPhone
        let requests = self.debridRequests, appearPrefs = self.titlePrefs
        self.appearWatch = AppearWatch(kv: kv, clock: clock) { entry in
            let wanted = appearPrefs.languages(for: entry.metaID, settings: settings.value).prefs
            // Con tu Real-Debrid se pregunta qué torrents existen (R4); sin él, si algún complemento ya da una versión.
            if requests.canRequest { return await requests.torrents(kind: entry.kind, videoID: entry.videoID, prefs: wanted).map { !$0.isEmpty } }
            guard let found = try? await finder.find(kind: entry.kind, videoID: entry.videoID, prefs: wanted, fresh: true) else { return nil }
            return !found.isEmpty
        }
        self.registry = registry; self.finder = finder; self.cinemeta = cinemeta; self.localizer = localizer; self.trakt = trakt; self.tmdb = tmdb
        self.forYou = ForYou(trakt: trakt, tmdb: tmdb, charts: Charts(http: http, tmdb: tmdb, cinemeta: cinemeta, kv: caches, region: { settings.value.region }, clock: clock),
                             addons: registry, http: http, region: { settings.value.region }, kv: kv, clock: clock)
        self.forYouRemote = RemoteForYou(remote: makeOrbital, clock: clock)
        self.watch = WatchService(library: library, cinemeta: cinemeta, trakt: trakt,
                                  pending: pending, clock: clock, queue: traktQueue, scrobbleLog: scrobbleLog)
        self.sync = LibrarySync(trakt: trakt, library: library, kv: kv, outbox: traktOutbox, pending: pending, clock: clock)
        // El audio de lo que no lo dice: el idioma original (TMDB, si hay clave) y el país (Cinemeta); lo comprobado al verla.
        let origins = OriginBook(tmdb: { Tmdb(http: http, key: Services.tmdbKey(secrets: secrets, builtIn: builtInTMDBKey), memo: detailsMemo, gate: detailsGate) }, cinemeta: cinemeta)
        let prefs = titlePrefs
        Task {
            await finder.configureNotes { PlayerModel.note($0) }   // qué dio cada complemento y cuánto tardó (12 nov)
            await finder.configure(origin: { kind, metaID in await origins.origin(kind: kind, metaID: metaID) },
                                   checked: { key in prefs.checkedAudio(key) },
                                   // T2 → R6; con «Tus idiomas» (N4-A) ya no: Torrentio sale de ahí, no al revés.
                                   fallback: { settings.value.languages == nil ? TorrentioConfig.fallbackCodes(addonList.torrentio?.options) : [] })
            // Lo que pediste y ya está: «Al instante · la pediste», aunque Torrentio diga otra cosa o ni lo liste.
            await finder.configureReady({ kind, videoID in
                requester.ready(kind: kind, videoID: videoID).map { r in
                    // Otro episodio de un paquete listo: su archivo lo dice Torrentio (solo se marca lo que lista).
                    let asked = r.videoIDs.contains(videoID)
                    return ReadyTorrent(hash: r.hash, fileIdx: r.files[videoID] ?? (asked && r.videoIDs.count == 1 ? r.fileIdx : nil), release: r.release,
                                        listedOnly: !asked || (r.coversWholeTorrent && r.files[videoID] == nil))
                }
            }, link: { hash, videoID in await requester.streamLink(hash: hash, videoID: videoID) },
               refused: { metaID in requester.refused(metaID: metaID) },
               cloud: { vault.debridService })   // DN1: lo pedido y listo dice «[TB+] TorBox» con TorBox
        }
        self.downloads = Downloads(transport: downloadTransport, secrets: secrets, root: downloadsRoot, saved: savedDownloads, freeSpace: freeSpace,
                                   refresh: Services.refresher(finder: finder, settings: settings, titlePrefs: titlePrefs, library: oneDriveLibrary),
                                   otherSource: Services.otherSource(finder: finder, settings: settings, titlePrefs: titlePrefs),
                                   subtitles: Services.subtitleFetcher(http: http, finder: finder, settings: settings, titlePrefs: titlePrefs),
                                   clock: clock, onChange: onDownloadsChange)
        super.init()
        migrateLanguages()
        orbitalAuth.onChange = { [weak self] in Task { @MainActor in self?.changed() } }
    }

    /// El Client ID, en orden: el de Ajustes (escrito a mano, o el que trajo tu Orbital si no había uno), el del Keychain
    /// (sobrevive a reinstalar) y, al final, el incluido en la app. Sin ninguno, no hay Trakt.
    static func traktClientID(settings: AppSettings, secrets: SecretsStore, builtIn: String) -> String {
        if !settings.traktClientID.isEmpty { return settings.traktClientID }
        if let saved = secrets.get(SecretKey.traktClientID), !saved.isEmpty { return saved }
        return builtIn
    }

    static func makeTrakt(http: HTTPClient, secrets: SecretsStore, settings: AppSettings, builtIn: String = "",
                          clock: @escaping @Sendable () -> Date) -> Trakt? {
        let id = traktClientID(settings: settings, secrets: secrets, builtIn: builtIn)
        guard !id.isEmpty else { return nil }
        // Las apps nuevas de Trakt (PKCE) no tienen secreto: el código y la renovación van sin él. Una antigua lo guarda en el Keychain.
        let secret = secrets.get(SecretKey.traktClientSecret) ?? ""
        let trakt = Trakt(http: http, secrets: secrets, clientID: id, clientSecret: secret, clock: clock)
        // La sesión que antes prestaba tu Orbital ya no se usa (cada dispositivo con la suya): se olvida aquí sin revocarla, y
        // Ajustes ofrece conectar Trakt en este iPhone.
        trakt.forgetBorrowedSession()
        return trakt
    }

    /// Un enlace nuevo de Real-Debrid para una descarga cuyo enlace caducó: el mismo complemento y la misma fuente.
    static func refresher(finder: StreamFinder, settings: SettingsStore, titlePrefs: TitlePreferences, library: OneDriveLibrary? = nil) -> @Sendable (DownloadItem) async -> URL? {
        { item in
            // De Mi media: un enlace nuevo del mismo archivo de tu OneDrive.
            if item.addon == OneDriveLibrary.addonName { return await library?.refreshURL(release: item.release) }
            let prefs = titlePrefs.languages(for: item.metaID, settings: settings.value).prefs
            guard let sources = try? await finder.find(kind: item.kind, videoID: item.videoID, prefs: prefs, purpose: .download, fresh: true) else { return nil }
            // El número de fuente sale del enlace: si el enlace cambió, el número también. Se busca la misma fuente por su nombre de
            // archivo y tamaño (y del mismo complemento); si no está, la mejor disponible.
            let same = sources.first { $0.index == item.sourceIndex }
                ?? sources.first { !item.release.isEmpty && $0.release == item.release && (item.expectedBytes == nil || Int64($0.size) == item.expectedBytes) && ($0.addon == item.addon || item.addon.isEmpty) }
                ?? sources.first { !item.release.isEmpty && $0.release == item.release }
            return (same ?? sources.first)?.playbackURL
        }
    }

    /// La siguiente fuente para guardar (en el orden de siempre) que no sea una de las que ya no dieron el video.
    static func otherSource(finder: StreamFinder, settings: SettingsStore, titlePrefs: TitlePreferences) -> @Sendable (DownloadItem) async -> DownloadSource? {
        { item in
            guard item.addon != OneDriveLibrary.addonName else { return nil }   // tu archivo de OneDrive no tiene otra fuente
            let prefs = titlePrefs.languages(for: item.metaID, settings: settings.value).prefs
            guard let sources = try? await finder.find(kind: item.kind, videoID: item.videoID, prefs: prefs, purpose: .download, fresh: true) else { return nil }
            let skipped = Set(item.skippedReleases)
            guard let next = sources.first(where: { $0.playbackURL != nil && !skipped.contains($0.release.isEmpty ? "#\($0.index)" : $0.release) }),
                  let url = next.playbackURL else { return nil }
            return DownloadSource(url: url, addon: next.addon, release: next.release, sourceIndex: next.index, size: next.size > 0 ? Int64(next.size) : nil)
        }
    }

    /// Los subtítulos que se guardan con una descarga: TODOS los de español e inglés (y tus idiomas), hasta 50 por idioma,
    /// los que aún no tiene (ni por id ni por enlace), de 3 en 3. Para que en el avión haya varios que probar si uno sale
    /// desfasado. nil: sin red (se vuelve a intentar).
    static func subtitleFetcher(http: HTTPClient, finder: StreamFinder, settings: SettingsStore, titlePrefs: TitlePreferences) -> @Sendable (DownloadItem) async -> SubtitleFetch? {
        { item in
            let s = settings.value
            let languages = DownloadSubtitles.languages([titlePrefs.languages(for: item.metaID, settings: s).subtitles, s.subtitles, s.audio, s.uiLanguage])
            guard let found = await finder.subtitleSearch(kind: item.kind, videoID: item.videoID) else { return nil }
            // Los de la API de OpenSubtitles no se bajan en montón: gastan tu cuota diaria (solo el que tú eliges).
            let picks = DownloadSubtitles.pick(found.filter { $0.url.scheme != OpenSubtitlesAPI.scheme }, languages: languages, release: item.release, saved: item.allSavedSubtitles)
            return await DownloadSubtitles.fetchAll(picks) { url in
                guard let response = try? await http.send(HTTPRequest(url: url, timeout: 20)), response.status == 200 else { return nil }
                return response.data
            }
        }
    }

    /// Conecta tu Orbital (el QR de la TV o Ajustes) y trae de ella lo que falte aquí: la clave de TMDB, el Client ID de la
    /// aplicación de Trakt y el país (si no lo elegiste). Es un atajo: sin consola el iPhone usa el Client ID incluido en la app (o el de Ajustes ›
    /// Avanzado). La sesión de Trakt NO se trae: el iPhone conecta la suya con un código. Devuelve qué se trajo («TMDB»,
    /// «Trakt»); lanza si no contesta.
    @discardableResult
    public func connectOrbital(address: String? = nil, token: String? = nil) async throws -> [String] {
        guard capabilities.console else { return [] }   // la Mac no se empareja con tu Orbital (ni guarda la dirección)
        // Emparejar (el QR o a mano) prende «Usar con tu Orbital»; sin emparejar y apagado no se le pregunta nada.
        if address != nil || token != nil { settings.update { $0.orbitalEnabled = true } }
        guard orbitalOn else { return [] }
        if let address { settings.update { $0.orbitalAddress = address }; secrets.set(SecretKey.orbitalAddress, address) }
        if let token { secrets.set(SecretKey.orbitalToken, token) }
        // Avisar ya (antes de preguntarle a la consola): el control y el sondeo aparecen aunque no se haya traído nada nuevo.
        // Antes solo se avisaba si cambiaban TMDB, Trakt o el país, y al volver a emparejar seguía «Sin conectar».
        if address != nil || token != nil { changed() }
        let remote = orbital
        try await remote.check()
        let keys = try await remote.keys()
        if tvPairing != keys.pairing { tvPairing = keys.pairing }
        noteTVID(keys.tvID)   // TEC-30: otro `tv_id` es otra TV (o reinstalada): «Tu TV es nueva»
        var got: [String] = []
        if !keys.tmdbKey.isEmpty, (secrets.get(SecretKey.tmdbKey) ?? "").isEmpty { secrets.set(SecretKey.tmdbKey, keys.tmdbKey); got.append("TMDB") }
        if !keys.traktClientID.isEmpty, settings.value.traktClientID.isEmpty { settings.update { $0.traktClientID = keys.traktClientID }; got.append("Trakt") }
        // El Client ID que de verdad se usa, también en el Keychain (sobrevive a reinstalar). Antes se guardaba el de la consola
        // aunque aquí hubieras pegado otro.
        if !settings.value.traktClientID.isEmpty { secrets.set(SecretKey.traktClientID, settings.value.traktClientID) }
        if !settings.value.orbitalAddress.isEmpty { secrets.set(SecretKey.orbitalAddress, settings.value.orbitalAddress) }
        // El país, como lo demás, solo si falta: el que elegiste aquí (o el que ya se trajo) no lo pisa la consola.
        // Si el iPhone ya dice su país, manda ese (es donde estás tú, no donde está la tele).
        let fromConsole = keys.region.count == 2 && !settings.value.regionChosen && Locale.current.region == nil
        let regionChanged = fromConsole && keys.region != settings.value.region
        if fromConsole { settings.update { $0.region = keys.region; $0.regionChosen = true } }
        // Solo se rearma si algo cambió: rearmar tira las cachés (traducciones, listas) y vuelve a pintar toda la app, y esto
        // corre en cada arranque.
        // La sesión prestada de antes se olvida aquí SIN revocarla (revocarla desconectaría la consola): Ajustes ofrece conectar
        // la tuya.
        let forgotBorrowed = trakt?.forgetBorrowedSession() ?? false
        if !got.isEmpty || regionChanged || forgotBorrowed { reconfigure() }
        return got
    }

    /// Tu Orbital de la TV («Ver en la TV»), con la dirección y el token de Ajustes. Sin consola en esta versión o aparato (la Mac, Plus, Orbital) nunca queda
    /// configurado: ni control, ni «En la TV», ni lo que manda la TV, aunque el llavero traiga una dirección y un token.
    public var orbital: OrbitalRemote {
        Services.makeOrbital(http: http, settings: settings, secrets: secrets, device: device, allows: capabilities.console, auth: orbitalAuth)
    }

    /// Qué trae esta versión (D1-B): la consola (nunca en la Mac, ni en Plus ni en Orbital), ver al instante con Real-Debrid…
    /// Lo decide la raíz de composición una vez; nadie más pregunta por la versión.
    public let capabilities: Capabilities
    /// ¿Prendiste «Usar con tu Orbital»? Apagado (como viene), no se ve nada de la consola: la app es de una sola pieza.
    public var orbitalOn: Bool { capabilities.console && settings.value.orbitalEnabled }

    /// Apaga «Usar con tu Orbital»: se olvidan la dirección y el token (también del llavero) y la app queda sola otra vez.
    /// Lo que viste sigue aquí y en Trakt; volver a prenderla pide emparejar de nuevo.
    public func turnOffOrbital() {
        settings.update { $0.orbitalEnabled = false; $0.orbitalAddress = "" }
        secrets.set(SecretKey.orbitalAddress, nil); secrets.set(SecretKey.orbitalToken, nil)
        secrets.set(SecretKey.orbitalDeviceKey, nil)   // K1: la TV la sigue listando hasta que la quites allá
        orbitalAuth.clear(); tvPairing = 1
        changed()
    }

    public func now() -> Date { clock() }
    /// Al abrir, al volver a la app o al deslizar: primero sube lo de aquí (para que no regrese como estaba), luego trae de
    /// Trakt lo que cambió en tus otros aparatos.
    /// RC1 · si conectaste Real-Debrid con código, su llave vence: se renueva antes y se pone al día lo que la usa (los
    /// complementos la toman sola del llavero; la TV, si le pasaste la de este iPhone, la vuelve a recibir).
    public func freshenDebrid() async {
        guard await debrid.renewIfNeeded() else { return }
        await resetAccountCaches()
        // La renovada es de Real-Debrid. Si en este iPhone ya usas otra nube, no se manda nada: mandar la clave de la otra
        // cambiaría de nube a la TV sin que lo pidas (DN1); la TV sigue con lo que le pasaste.
        if kv.data(Self.tvFollowsDebridKey) != nil, canShareKeysWithTV, debrid.service == .realDebrid, let key = addonList.debridToken {
            _ = try? await orbital.putRealDebrid(token: key, service: .realDebrid)
        }
    }
    public static let tvFollowsDebridKey = "debrid-tv-follows-code"

    public func syncLibrary(force: Bool = false) async {
        // Si ya va una en camino (el arranque y la carga de Inicio la piden casi juntas), se espera esa en vez de repetirla
        // (V8, 10 nov 2026). `force` sí arranca otra.
        if !force, let running = librarySync { await running.value; return }
        let task = Task { [self] in
            await freshenDebrid()
            await watch.flushPending()   // lo visto y lo de tus listas: la misma cola
            await sync.pull(force: force)
        }
        librarySync = task
        await task.value
        if librarySync == task { librarySync = nil }
    }
    private var librarySync: Task<Void, Never>?
    public var appSettings: AppSettings { settings.value }

    /// Tras cambiar una clave (TMDB, Trakt): se rearman las piezas que dependen de ellas.
    public func reconfigure() { batched(rebuild) }

    private func rebuild() {
        let s = settings.value
        let tmdb = Tmdb(http: http, key: Services.tmdbKey(secrets: secrets, builtIn: builtInTMDBKey), language: "es-MX", memo: detailsMemo, gate: detailsGate)
        let settings = settings, secrets = secrets
        localizer = Localizer(tmdb: tmdb, language: { settings.value.titleLanguage }, clock: clock, store: kv)
        titleNames.reset(lookup: titleLookup(), known: titleKnown())
        self.tmdb = tmdb
        trakt = Services.makeTrakt(http: http, secrets: secrets, settings: s, builtIn: builtInTraktClientID, clock: clock)
        let charts = Charts(http: http, tmdb: tmdb, cinemeta: cinemeta, kv: caches, region: { settings.value.region }, clock: clock)
        forYou = ForYou(trakt: trakt, tmdb: tmdb, charts: charts, addons: registry, http: http, region: { settings.value.region }, kv: kv, clock: clock)
        watch = WatchService(library: library, cinemeta: cinemeta, trakt: trakt,
                             pending: pending, clock: clock, queue: traktQueue, scrobbleLog: scrobbleLog)
        sync = LibrarySync(trakt: trakt, library: library, kv: kv, outbox: traktOutbox, pending: pending, clock: clock)
        generation += 1
    }

    /// Arma la lista del teléfono con los complementos que pegaste en Ajustes (una vez). Devuelve cuántos llegaron.
    @discardableResult
    public func importOwnAddons(again: Bool = false) async throws -> Int {
        let own = (secrets.get(SecretKey.ownAddons) ?? "").split(separator: "\n").map(String.init)
        let added = addonList.importOnce(AddonImport.addons(own: own), again: again)
        await adoptDebridKeyFromImport()
        addonList.adoptImportedTorrentio()   // C5: un solo Torrentio de Stremio pasa al de Orbital con todas sus opciones
        await resetAccountCaches()
        return added
    }

    /// Las claves de tu Torrentio importado (B-P1-2, contrato `from_torrentio`): cada una para su nube; sin nube con clave,
    /// la primera queda como la tuya. Así hay estado de tu cuenta, avisos de vencimiento y «venció» en vez de un fallo.
    public func adoptDebridKeyFromImport() async {
        let urls = addonList.installed.filter { !$0.isBuiltIn }.compactMap { addonList.resolvedURL($0) }
        if await debrid.adoptKey(fromAddonURLs: urls) { await resetAccountCaches() }
    }

    /// Los complementos o la cuenta cambiaron: se vuelve a preguntar todo.
    public func resetAccountCaches() async {
        await registry.invalidate()
        await finder.forgetAll()
        await forYou.clearCache()
        await forYouRemote.clearCache()
        generation += 1
    }
}

/// De dónde es cada título (idioma original y país), una vez por título: el audio de las versiones que no lo dicen.
actor OriginBook {
    private let tmdb: @Sendable () -> Tmdb
    private let cinemeta: Cinemeta
    private var known: [String: TitleOrigin] = [:]
    init(tmdb: @escaping @Sendable () -> Tmdb, cinemeta: Cinemeta) { self.tmdb = tmdb; self.cinemeta = cinemeta }

    func origin(kind: String, metaID: String) async -> TitleOrigin? {
        if let hit = known[metaID] { return hit }
        guard metaID.hasPrefix("tt") else { return await foreign(kind: kind, metaID: metaID) }
        let client = tmdb()
        async let facts = client.configured ? (try? await client.original(imdb: metaID, kind: kind)) : nil
        async let meta = try? await cinemeta.meta(kind: kind, id: metaID)
        let info = await meta
        // El año solo en películas (una serie dura años: sus episodios no dicen el del estreno).
        let year = kind == "movie" ? (info?["year"]?.string ?? info?["releaseInfo"]?.string).flatMap { Int($0.prefix(4)) } : nil
        // Los nombres de TMDB y el de Cinemeta: una versión que no dice ninguno puede ser otro título (como la TV).
        let tmdb = await facts
        var titles = tmdb?.titles ?? []
        if let name = info?["name"]?.nonEmptyString, !titles.contains(name) { titles.append(name) }
        let found = TitleOrigin(language: tmdb?.language, country: info?["country"]?.nonEmptyString, year: year, titles: titles,
                                seriesYears: kind == "series" ? Streams.seriesYears(info?["releaseInfo"]?.string ?? info?["year"]?.string) : nil)
        if found.language != nil || found.country != nil { known[metaID] = found }
        return found
    }

    /// Un id que no es de IMDb (`kitsu:…`, `tmdb:…`): su ficha (del complemento que la da) dice su IMDb, y de ahí lo mismo
    /// que un título de IMDb. Kitsu es solo anime: sin nada mejor, japonés. Antes no había origen y lo que no dice su idioma
    /// salía «Inglés (se supone)» (análisis de fondo con la TV, 3 nov: «Cowboy Bebop» por Kitsu).
    private func foreign(kind: String, metaID: String) async -> TitleOrigin? {
        let info = try? await cinemeta.meta(kind: kind, id: metaID)
        var found = TitleOrigin()
        if let imdb = info?["imdb_id"]?.nonEmptyString, imdb.hasPrefix("tt"), let mapped = await origin(kind: kind, metaID: imdb) { found = mapped }
        if found.language == nil, metaID.hasPrefix("kitsu:") { found.language = "ja" }
        for name in [info?["name"]?.nonEmptyString].compactMap({ $0 }) + (info?["aliases"]?.array ?? []).compactMap(\.nonEmptyString) where !found.titles.contains(name) {
            found.titles.append(name)
        }
        if found.language != nil || found.country != nil { known[metaID] = found }
        return found.language == nil && found.country == nil && found.titles.isEmpty ? nil : found
    }
}

/// Un título para el buscador del iPhone (Spotlight): al tocarlo se abre su ficha.
public struct SpotlightTitle: Sendable, Equatable {
    public var kind: String, id: String, name: String, original: String, poster: String?
    public init(kind: String, id: String, name: String, original: String, poster: String?) {
        self.kind = kind; self.id = id; self.name = name; self.original = original; self.poster = poster
    }
}
