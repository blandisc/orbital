import Foundation
import OrbitalCore
import OrbitalAddons

/// La ficha de una película o serie: datos en tu idioma, temporadas y episodios con su estado (visto, a medias,
/// descargado), Mi lista (Stremio), watchlist (Trakt) y las acciones de ver y descargar.
@MainActor
public final class TitleModel: ObservableModel {
    public override var observesByProperty: Bool { true }   // V9: cada parte de la ficha se pinta con lo que lee (`@Tracked`)
    public private(set) var kind: String
    public private(set) var metaID: String
    @Tracked public private(set) var title = ""
    @Tracked public private(set) var originalTitle = ""
    @Tracked public private(set) var info = MetaInfo(year: "", rating: "", genres: [], description: "", logo: nil, runtime: "")
    @Tracked public private(set) var credits = Credits(cast: [], directors: [], writers: [], released: "", awards: "", country: "")
    @Tracked public private(set) var poster: String? = nil
    @Tracked public private(set) var background: String? = nil
    @Tracked public private(set) var seasons: [Season] = []
    @Tracked public private(set) var selectedSeason = 1
    /// Ya se puso la temporada de entrada (o la elegiste tú): de aquí en adelante no salta sola.
    private var seasonSettled = false
    @Tracked public private(set) var rows: [EpisodeRow] = []
    /// En Mi lista (el teléfono, al día con tu watchlist de Trakt).
    @Tracked public private(set) var inLibrary = false
    /// Tus listas de Trakt y si este título está en cada una («Guardar en…»); `nil` mientras no se han pedido.
    @Tracked public internal(set) var lists: [SavedList]? = nil
    @Tracked public internal(set) var loadingLists = false
    /// ¿Está guardado en algún lado? (Mi lista, tu watchlist o una de tus listas): el botón dice «Guardado».
    public var isSaved: Bool { inLibrary || inOtherLists }
    /// Si está en alguna de tus listas. Las que salen de la memoria sin conexión no saben en cuáles está (solo lo pendiente):
    /// ahí manda lo que ya sabía la ficha, para que «Guardado» no pase a «Guardar» (revisión del 30 nov 2026).
    var inOtherLists: Bool {
        guard let lists else { return inSomeList }
        return lists.contains(where: \.contains) || (listsFromMemory && inSomeList)
    }
    /// `lists` salió de la memoria (sin conexión): al volver a abrir «Guardar en…» se piden de nuevo.
    public internal(set) var listsFromMemory = false
    /// Está en alguna de tus listas de Trakt (sin abrir «Guardar en…»; al abrirla manda lo que diga cada lista).
    @Tracked public private(set) var inSomeList = false
    @Tracked public private(set) var traktAvailable = false
    /// Está en tus favoritos de Trakt (el corazón de la ficha). Va aparte de «Guardar»: no cuenta para «Guardada».
    @Tracked public internal(set) var isFavorite = false
    /// El corazón solo se enseña con Trakt conectado y un título con IMDb (Trakt no conoce los demás).
    public var canFavorite: Bool { traktAvailable && metaID.hasPrefix("tt") }
    /// Cambios del corazón que aún no contesta Trakt: una lectura que llega mientras tanto no lo regresa a como estaba.
    var favoriteWrites = 0
    /// Las listas con un cambio en camino («Guardar en…»).
    var togglingLists: Set<String> = []
    /// Cuántas veces se ha tocado «Mi lista»: una lectura de lo tuyo que salió antes de un toque trae el valor viejo y no lo
    /// pisa (al abrir la ficha llegaban los episodios de Trakt y «Mi lista» se regresaba sola).
    private var libraryEdits = 0
    /// Cambios tuyos (guardar, marcar, quitar) desde que se pidió lo tuyo al cargar: si hubo, lo pedido ya es viejo y se vuelve
    /// a leer (revisión del 28 nov 2026: tocar «Guardar» o «Vista» mientras cargaba se deshacía al terminar de cargar).
    var stateEdits = 0
    @Tracked public private(set) var isLoading = false
    @Tracked public private(set) var error: String? = nil
    /// La ficha no llegó (sin red o Cinemeta caído): «Ver» se vuelve «Reintentar», también en una película o una serie que ya
    /// empezaste (antes el botón decía «Ver» y llevaba a «Sin internet»).
    public var loadFailed: Bool { error != nil && meta == nil }
    /// El nombre que se manda a Mi lista, Trakt y el reproductor: el original o, si la ficha no llegó, el que se ve (antes iba
    /// vacío).
    public var sentTitle: String { originalTitle.isEmpty ? title : originalTitle }
    @Tracked public internal(set) var message: String? = nil
    /// Cómo se pinta `message`: en rojo solo lo que falló; «llega a Trakt en cuanto haya conexión» no es un error.
    @Tracked public internal(set) var messageTone: NoticeTone = .error
    /// La sinopsis que dio tu Orbital (en español cuando puede) y si su logo es oscuro (se pinta blanco); nil si no hay consola.
    @Tracked public private(set) var consoleOverview: String? = nil
    /// La ficha rica de TMDB (elenco con foto, saga, tráiler…); nil sin clave de TMDB o mientras llega.
    @Tracked public private(set) var extras: TitleExtras? = nil
    /// «Lo mejor disponible» entre las fuentes del episodio o película que toca (como el encabezado de Infuse).
    /// Lo mejor que hay (para «Disponible: 4K · Dolby Vision» en los detalles).
    @Tracked public private(set) var bestSource: Source? = nil
    /// La que va a sonar al tocar «Ver»: la recomendada (idioma, calidad y tamaño; la primera de «Elegir la fuente»). Su
    /// calidad es la que dice el botón (antes decía la mejor, 4K, y luego sonaba la recomendada en 1080p).
    @Tracked public private(set) var recommendedSource: Source? = nil
    /// En qué idioma va a sonar la recomendada («es-419»): «Ver» dice «Latino · 1080p» (nada a escondidas).
    @Tracked public private(set) var recommendedLanguage: String? = nil
    /// La versión que elegiste en «Elegir versión» desde la ficha, y de qué video: elegir no reproduce (Fernando, 26 nov: la
    /// cambiaba para mandarla a la TV y arrancaba en el iPhone). «Ver» y «En la TV» usan esta. Sin `@Tracked`: lo visible es
    /// `recommendedSource`.
    public private(set) var chosen: (videoID: String, source: Source)? = nil
    /// N5-A: la de un idioma que va antes en tu orden y no ganó «Ver» porque aquí no se ve bien (la ficha lo dice en una línea).
    @Tracked public private(set) var poorFit: PoorFit? = nil
    /// Si ya se sabe que no hay fuentes (o no hay red), «Ver» lo dice en vez de abrir un reproductor que va a fallar.
    @Tracked public internal(set) var sourceCheck: SourceCheck = .unknown
    /// Por qué no hay qué ver, si se sabe algo mejor que «no hay» (D5): «Tu Real-Debrid venció» con «Renovar», «No tienes
    /// complementos prendidos»…; nil si hay versiones o no se sabe.
    @Tracked public internal(set) var unavailableCause: UnavailableCause? = nil
    /// «Pedirlo y avisarme» (R2-A, R4): la versión que existe pero Real-Debrid todavía no tiene, lista para pedir; nil si la
    /// recomendada arranca al instante, si no hay qué pedir o sin clave de Real-Debrid.
    @Tracked public internal(set) var debridOffer: DebridOffer? = nil
    /// El video para el que se buscó lo de «Ver» (al cambiar de episodio se busca otra vez).
    private var sourcesFor: String?
    /// FQ1-A (Fernando, 3 nov): «Ver» arranca ya en otro idioma de tu orden y el tuyo existe pero hay que pedirlo: al lado,
    /// «Pedir a la nube en latino» con esta versión.
    @Tracked public internal(set) var wantedOffer: DebridOffer? = nil
    /// La calificación de Trakt (0–10), si alguien votó.
    @Tracked public private(set) var traktRating: Double? = nil

    let services: Services
    /// Si Torrentio sin Real-Debrid contestó que no hay ningún torrent (por título): la causa 11.
    @Tracked var lookupEmpty: [String: Bool] = [:]
    /// Las huellas que Torrentio dio para cada video (la última búsqueda): un paquete pedido desde otro episodio las comparte.
    @Tracked var listedHashes: [String: Set<String>] = [:]
    @Tracked private(set) var meta: JSON? = nil           // la ficha ORIGINAL
    @Tracked private var localized: JSON? = nil
    /// Lo tuyo de este título en el teléfono (dónde ibas, lo visto, Mi lista).
    @Tracked private var entry: LibraryEntry? = nil
    @Tracked private(set) var watched = Set<String>()   // lo visto (ids de video); lo lee «¿Cuándo la viste?» (TitleModel+Watched)
    /// Sube cada vez que se vuelve a leer lo tuyo: «La viste N veces» pregunta otra vez (marcar, ver o deshacer fuera de la hoja).
    @Tracked public private(set) var stateVersion = 0
    @Tracked private var downloadStates: [String: DownloadState] = [:]
    /// Por video, el id de la copia que se enseña (`downloadID`).
    var downloadIDs: [String: String] = [:]

    @Tracked private var downloadProgress: [String: Double] = [:]
    /// Cómo va la descarga de un video de este título (nil: no se ha pedido).
    public func downloadState(_ videoID: String?) -> DownloadState? { videoID.flatMap { downloadStates[$0] } }
    /// Cuánto lleva (0…1) una descarga en curso de este título.
    public func downloadFraction(_ videoID: String?) -> Double? { videoID.flatMap { downloadProgress[$0] } }

    /// Mientras la ficha está abierta: cada cambio de las descargas (avance, terminó, falló) se ve al momento.
    public func followDownloads() async {
        for await items in services.downloads.makeUpdates() { applyDownloads(items) }
    }

    private func applyDownloads(_ items: [DownloadItem]) {
        // Puede haber dos versiones del mismo video («Bajar también esta»): por video se enseña la que más importa (la que
        // está bajando antes que la terminada). Antes se armaba con claves únicas y con dos versiones la app se cerraba.
        var chosen: [String: DownloadItem] = [:]
        for item in items where item.metaID == metaID {
            if let current = chosen[item.videoID], Self.rank(current.state) <= Self.rank(item.state) { continue }
            chosen[item.videoID] = item
        }
        downloadIDs = chosen.mapValues(\.id)   // la copia que se enseña es la que pausa, cancela o reintenta la ficha
        let states = chosen.mapValues(\.state)
        let progress = chosen.compactMapValues(\.progress)
        guard states != downloadStates || progress != downloadProgress else { return }
        let stateChanged = states != downloadStates
        downloadStates = states; downloadProgress = progress
        if stateChanged { buildRows() }   // el avance solo: ya avisó `downloadProgress` (V9)
    }

    /// Qué versión de un video se enseña en la ficha: la que bajando, luego en cola, en pausa, lista y, al final, la fallida.
    static func rank(_ state: DownloadState) -> Int {
        switch state {
        case .downloading: 0
        case .queued: 1
        case .paused: 2
        case .done: 3
        case .failed: 4
        }
    }

    public init(_ services: Services, kind: String, metaID: String, hint: (title: String, poster: String?)? = nil) {
        self.services = services; self.kind = kind; self.metaID = metaID
        super.init()
        // El título que se muestra puede venir traducido: el ORIGINAL (lo que se guarda en Stremio) solo sale de Cinemeta, al cargar.
        if let hint { title = hint.title; poster = hint.poster }
        // Si Trakt está conectado se sabe ya (sin red): «Guardar» va a tu watchlist desde el primer toque, no a Mi lista
        // mientras llega `refreshState`.
        traktAvailable = services.trakt?.linked ?? false
        // El fondo de metahub se conoce por el id: el arte empieza a bajar al abrir, no después de Cinemeta y la traducción
        // (3 a 5 viajes de red en una serie). Si Cinemeta trae otro, se cambia al llegar.
        if metaID.hasPrefix("tt") { background = String(format: ForYou.metahubBackground, metaID) }
    }

    /// Cuánto espera Cinemeta a su traducción para pintarse junto con ella.
    /// Para medir (`Tracking`, solo en las compilaciones de medición de la Mac): el nombre de cada dato que se lee o cambia.
    public static func trackedName(_ path: AnyKeyPath) -> String? { trackedNames[path] }
    private static let trackedNames: [AnyKeyPath: String] = [
        \TitleModel.title: "title",
        \TitleModel.originalTitle: "originalTitle",
        \TitleModel.info: "info",
        \TitleModel.credits: "credits",
        \TitleModel.poster: "poster",
        \TitleModel.background: "background",
        \TitleModel.seasons: "seasons",
        \TitleModel.selectedSeason: "selectedSeason",
        \TitleModel.rows: "rows",
        \TitleModel.inLibrary: "inLibrary",
        \TitleModel.lists: "lists",
        \TitleModel.loadingLists: "loadingLists",
        \TitleModel.inSomeList: "inSomeList",
        \TitleModel.traktAvailable: "traktAvailable",
        \TitleModel.isFavorite: "isFavorite",
        \TitleModel.isLoading: "isLoading",
        \TitleModel.error: "error",
        \TitleModel.message: "message",
        \TitleModel.consoleOverview: "consoleOverview",
        \TitleModel.extras: "extras",
        \TitleModel.bestSource: "bestSource",
        \TitleModel.recommendedSource: "recommendedSource",
        \TitleModel.recommendedLanguage: "recommendedLanguage",
        \TitleModel.poorFit: "poorFit",
        \TitleModel.sourceCheck: "sourceCheck",
        \TitleModel.unavailableCause: "unavailableCause",
        \TitleModel.debridOffer: "debridOffer",
        \TitleModel.wantedOffer: "wantedOffer",
        \TitleModel.traktRating: "traktRating",
        \TitleModel.lookupEmpty: "lookupEmpty",
        \TitleModel.listedHashes: "listedHashes",
        \TitleModel.meta: "meta",
        \TitleModel.localized: "localized",
        \TitleModel.entry: "entry",
        \TitleModel.watched: "watched",
        \TitleModel.downloadStates: "downloadStates",
        \TitleModel.downloadProgress: "downloadProgress",
    ]

    static let translationWait: TimeInterval = 0.15

    /// Lo que dé `task` si llega antes de `seconds`; si no, nil (y `task` sigue).
    static func soon<T: Sendable>(_ task: Task<T, Never>, within seconds: TimeInterval) async -> T? {
        let once = Once()
        return await withCheckedContinuation { (done: CheckedContinuation<T?, Never>) in
            Task { let value = await task.value; if once.claim() { done.resume(returning: value) } }
            Task { _ = await Task.nap(for: .seconds(seconds)); if once.claim() { done.resume(returning: nil) } }
        }
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        // Lo tuyo en Stremio (avance, vistos) se pide a la vez que la ficha: no espera a Cinemeta ni a la traducción.
        let watch = services.watch, id = metaID
        let editsAtStart = stateEdits
        let state = Task { await watch.entry(metaID: id) }
        // Los complementos, a la vez que la ficha y lo tuyo: las fuentes ya no esperan a `addonCollectionGet` al final.
        let finder = services.finder
        Task { await finder.warmAddons() }
        // Las fuentes, en cuanto se sabe qué video toca (película: ya; serie: con lo tuyo o la ficha): no esperan a la traducción
        // ni al resto de la ficha. `loadBestSource` luego se une a esta misma petición (o la encuentra ya guardada).
        let cinemeta = services.cinemeta, introDB = services.introDB, kind = kind
        Task {
            // Película: el video es ella misma (salvo un `video_id` raro guardado), así que no espera a lo tuyo. Serie: el
            // episodio sale de lo tuyo y adivinarlo sería pedir fuentes de otro episodio.
            if kind == "movie" { Task { await finder.warm(kind: kind, videoID: id) } }
            let mine = await state.value
            var video = Self.continueVideoID(kind: kind, metaID: id, entry: mine, seasons: [])
            if video == nil || (kind == "series" && mine?.nextUp == true), let meta = try? await cinemeta.meta(kind: kind, id: id) {
                video = Self.continueVideoID(kind: kind, metaID: id, entry: mine, seasons: CinemetaParsing.seasons(meta))
            }
            if let video { introDB.warm(videoID: video); await finder.warm(kind: kind, videoID: video) }   // «Saltar intro» listo al reproducir
        }
        do {
            let original = try await services.cinemeta.meta(kind: kind, id: metaID)
            // La traducción casi siempre llega enseguida (guardada): si llega en `translationWait`, la ficha se pinta una sola
            // vez con todo; antes se pintaba y acomodaba entera dos veces seguidas (~35 ms aparte, 24 nov 2026). Si tarda, el
            // arte y el póster no la esperan.
            let localizer = services.localizer, kind = kind
            let translating = Task { await localizer.meta(kind: kind, meta: original) }
            let soon = await Self.soon(translating, within: Self.translationWait)
            meta = original
            poster = CinemetaParsing.medium(original["poster"]?.string) ?? poster
            // Si Cinemeta no trae fondo, tampoco hay en metahub: se cae al póster (no a un hueco).
            if let art = original["background"]?.string, !art.isEmpty { background = art } else { background = nil }
            let local: JSON
            if let soon { local = soon } else { local = await translating.value }
            localized = local
            title = local["name"]?.string ?? original["name"]?.string ?? title
            originalTitle = original["name"]?.string ?? title
            if local["name"]?.string != original["name"]?.string { services.titleNames.remember(id: metaID, name: title) }
            info = CinemetaParsing.describe(local)
            credits = CinemetaParsing.credits(local)
            seasons = CinemetaParsing.seasons(local)
            error = nil
        } catch where !Task.isCancelled {
            // Con internet no se culpa a la conexión: es Cinemeta (de donde sale la ficha) el que no contestó.
            self.error = services.isOnline() ? "No pude cargar la ficha: el servicio de las fichas no contesta. Intenta en un rato." : "No pude cargar la ficha. Revisa tu conexión."
        } catch {}   // cancelado al salir: sin error falso
        let mine = await state.value
        await refreshState(prefetched: stateEdits == editsAtStart ? mine : nil)
        // Los episodios que viste en otro aparato (Trakt), aunque la serie no esté entre las recientes: llegan y se repinta.
        if kind == "series", metaID.hasPrefix("tt"), services.trakt?.linked == true {
            let sync = services.sync, id = metaID, name = sentTitle
            Task { [weak self] in await sync.pullShow(imdb: id, name: name); await self?.refreshState() }
        }
    }

    /// El logo; nil (va el nombre) si está hecho en tu idioma: el de metahub dice «Even the Wind Is Afraid» (Fernando, 3 nov).
    public var logo: String? { localized?[Localizer.nativeKey]?.bool == true ? nil : info.logo ?? Artwork.logoURL(metaID: metaID) }
    /// El logo solo si dice el nombre que se enseña (`shown`); el logo trae el de la fuente (`originalTitle`). PU2-A.
    public func logo(shown: String) -> String? {
        guard let logo else { return nil }
        return DisplayTitle.logoFits(source: originalTitle.isEmpty ? title : originalTitle, shown: shown) ? logo : nil
    }

    /// La sinopsis de la ficha: la que el iPhone tradujo con TMDB (en el idioma de la app); la de tu Orbital solo si aquí no
    /// hay clave de TMDB; si no, la de Cinemeta de siempre. Antes la de la consola ganaba siempre (y siempre en español).
    public var overview: String { services.tmdb.configured ? info.description : consoleOverview ?? info.description }

    /// Pide a tu Orbital la sinopsis y el tipo de logo (`/api/foryou/details`). Sin consola o sin respuesta no cambia nada.
    /// Lo de la ficha rica: TMDB (elenco, saga, tráiler…; la clasificación en la escala de `uiLanguage`) y la de Trakt, a la vez.
    public func loadExtras() async {
        guard metaID.hasPrefix("tt") else { return }
        let trakt = services.trakt, kind = kind, metaID = metaID, region = services.appSettings.region, language = services.appSettings.titleLanguage
        // En el idioma de las fichas (Fer, 5 dic 2026: con la app en inglés, el lema de Yellowjackets salía en español): el
        // cliente de siempre pide en es-MX; el lema, «Más como esto», la saga y el tráiler siguen al idioma de los títulos.
        var tmdb = services.tmdb
        tmdb.language = Localizer.tmdbLanguage(language) ?? "en-US"
        // La calificación de Trakt: la misma que ya se enseñó en Inicio o en una lista (`TraktRatings`); solo se pide si no hay.
        let known = TraktRatings.known(metaID)
        if let known { traktRating = known }
        async let rating = known == nil ? try? trakt?.rating(kind: kind, imdb: metaID) : nil
        if tmdb.configured, let id = try? await tmdb.findID(imdb: metaID, kind: kind) {
            extras = try? await tmdb.extras(kind: kind, tmdbID: id, region: region, metadataLanguage: language)
        }
        if known == nil { traktRating = TraktRatings.note(metaID, await rating?.rating) }
    }

    /// Busca las fuentes del video que toca (el mismo pedido que «Elegir fuente», así luego sale de la caché) y se queda con
    /// la mejor para el encabezado. Sin fuentes o sin red, no se enseña nada.
    /// Deja `source` como la que va a sonar en `videoID` sin reproducir: el botón «Ver» la dice y la usan «Ver» y «En la TV».
    public func select(_ source: Source, videoID: String) {
        let prefs = services.titlePrefs.languages(for: metaID, settings: services.appSettings).prefs
        chosen = (videoID, source)
        guard videoID == continueVideoID else { return }
        coalescing {
            recommendedSource = source
            recommendedLanguage = source.pickedLanguage ?? Streams.playingLanguage(source, prefs)?.code
            poorFit = nil
        }
    }

    /// La elegida para `videoID`, si elegiste una.
    public func chosenSource(for videoID: String?) -> Source? {
        guard let chosen, chosen.videoID == (videoID ?? continueVideoID) else { return nil }
        return chosen.source
    }

    public func loadBestSource(onCellular: Bool = false) async {
        guard let videoID = continueVideoID else { return }
        // Otro episodio (terminaste el anterior): lo de «Ver» se vuelve a buscar desde cero; antes se quedaba la versión, el «no
        // hay» y la oferta de la nube del episodio anterior (revisión del 27 nov 2026).
        if sourcesFor != videoID {
            sourcesFor = videoID
            coalescing {
                bestSource = nil; recommendedSource = nil; recommendedLanguage = nil; poorFit = nil
                sourceCheck = .unknown; unavailableCause = nil; debridOffer = nil
            }
        }
        let prefs = services.titlePrefs.languages(for: metaID, settings: services.appSettings, onCellular: onCellular).prefs
        do {
            await services.freshenDebrid()   // RC1: con código, la llave al día antes de pedir versiones
            let found = try await services.finder.find(kind: kind, videoID: videoID, prefs: prefs, purpose: .watch)
            guard !Task.isCancelled, videoID == continueVideoID else { return }   // llegó tarde: ya es otro episodio
            listedHashes[videoID] = Set(found.compactMap { $0.torrent?.hash })
            // La veías en otro idioma (inglés): ese dice qué va a sonar y si te queda, no el de Ajustes (Fernando, 6 nov).
            var prefs = prefs
            // Cualquier idioma (japonés, cantonés…), como lo sabe el reproductor (`SubtitleLanguage.code`); antes solo español e inglés.
            // Solo el que pusiste tú o el idioma del título; el de este mismo episodio también (`resumeAudio`).
            if let heard = SubtitleLanguage.code(TrackChooser.resumeAudio(services.titlePrefs.resumeChoice(metaID: metaID, videoID: videoID)?.audio,
                                                                          titleAudio: prefs.audio, sameEpisode: true)?.language) { prefs.audio = heard }
            // Todo lo de «Ver» de una vez: un solo repintado de la ficha, no uno por campo (tirones al desplazarte).
            coalescing {
                bestSource = Source.best(found)
                // «Ver» dice lo que de verdad va a sonar: la versión con que lo dejaste (ese video), o la de su misma familia en el
                // siguiente episodio; si no, la recomendada (lo mismo que elige el reproductor).
                let resume = services.titlePrefs.resumeChoice(metaID: metaID, videoID: videoID)?.source
                let family = services.titlePrefs.lastChoice(metaID: metaID)?.binge
                // La que elegiste sigue, con el idioma del renglón donde la tocaste (si no, el botón volvía a 🇲🇽).
                let picked = chosenSource(for: videoID).flatMap { mine in found.first { $0.key == mine.key }.map { var s = $0; s.pickedLanguage = mine.pickedLanguage; return s } }
                recommendedSource = picked ?? SourcesModel.toPlay(found, resume: resume, family: family)
                recommendedLanguage = recommendedSource.flatMap { $0.pickedLanguage ?? Streams.playingLanguage($0, prefs)?.code }
                if let ready = recommendedSource, ready.instant, let url = ready.playbackURL { StreamWarmup.warm(url, parallel: ready.resolution == "4K") }   // ST5
                poorFit = recommendedSource.flatMap { Streams.poorFit(found, playing: $0, prefs: prefs, kind: kind) }
                sourceCheck = !found.isEmpty ? .available : services.isOnline() ? .none : .offline   // sin red, «no hay» no es cierto
            }
            // Lo que falta se pide (R4): si la recomendada no arranca al instante (o no hay ninguna), qué torrent existe.
            let wanted = recommendedSource.map { !$0.instant } ?? true
            var offer = wanted && sourceCheck != .offline ? await offerToRequest(videoID: videoID, prefs: prefs, found: found) : nil
            guard !Task.isCancelled else { return }
            let why = sourceCheck == .none ? await cause(videoID: videoID, language: prefs.wanted, offer: offer) : nil
            // Con tu cuenta vencida, sin Premium o con la clave vieja no se puede pedir nada: la salida es esa («Renovar»), no
            // «Pedirlo y avisarme» (que fallaría). Análisis de fondo con la TV, 3 nov.
            if let why, why.blocksRequests { offer = nil }
            let aside = await wantedAside(videoID: videoID, prefs: prefs, found: found)
            // Mientras se preguntaba, «Ver» pasó al siguiente episodio: la oferta de este no se pone en el otro (pediría el torrent
            // equivocado; revisión del 30 nov 2026).
            guard !Task.isCancelled, videoID == continueVideoID else { return }
            coalescing { debridOffer = offer; wantedOffer = aside; unavailableCause = why }
        } catch {
            // Sin red puede fallar antes de preguntarle a los complementos (al leer cuáles tienes): también es «sin conexión»
            // (antes se quedaba «Buscando versión…» para siempre).
            if !Task.isCancelled { sourceCheck = error is StreamFinderError || Degraded.isOffline(error) || !services.isOnline() ? .offline : .unknown }
            // Hay internet y ningún complemento contestó: son ellos (la causa 8), no tu conexión. Si falló otra cosa (leer tus
            // complementos), no se pudo ni buscar (la causa 3), con el error en palabras.
            if sourceCheck == .offline && services.isOnline() { unavailableCause = UnavailableCause.addonsOffline.shown(instant: offersInstant) }
            else if sourceCheck == .unknown && services.isOnline() && !Task.isCancelled {
                unavailableCause = .cannotSearch(reason: UserMessages.humanize(String(describing: error))); sourceCheck = .none
            } else { unavailableCause = nil }
        }
    }

    /// Un título de TMDB (recomendación, saga, filmografía) → su id de IMDb, para abrir su ficha.
    public static func imdbID(of title: TmdbTitle, services: Services) async -> String? {
        try? await services.tmdb.details(kind: title.kind, tmdbID: title.tmdbID, urgent: true).imdb
    }

    /// «4 de 10 vistos» de la temporada elegida.
    /// Lo mismo que cuenta «Vista» (lo estrenado): el encabezado decía «8 de 10» y el menú «8 de 8» (revisión del 28 nov 2026).
    public var seasonProgress: (watched: Int, total: Int) { watchedCount(.season(selectedSeason)) }

    /// Respaldo sin clave de TMDB en el iPhone: la sinopsis en español que calcula tu Orbital. Con clave, el iPhone no le
    /// pregunta nada a la consola (el tono del logo lo mide `LogoTone` aquí mismo).
    public func loadConsoleDetails() async {
        let remote = services.orbital
        guard !services.tmdb.configured, remote.isConfigured, metaID.hasPrefix("tt") else { return }
        guard let json = try? await remote.foryouDetails(key: "video:\(metaID)", kind: kind) else { return }
        if let text = json["overview"]?.nonEmptyString?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { consoleOverview = text }
    }

    /// Lo que cambia viendo, descargando o marcando: lo tuyo en el teléfono, Trakt y las descargas.
    public func refreshState() async { await refreshState(prefetched: nil) }

    /// Lo tuyo en el teléfono, Trakt y las descargas: las consultas a la vez.
    private func refreshState(prefetched: LibraryEntry?? = nil) async {
        let forYou = services.forYou, downloads = services.downloads, watch = services.watch, id = metaID
        async let linked = forYou.traktLinked
        async let listed = forYou.listKeys()
        async let favorites = forYou.favoriteKeys()
        async let queue = downloads.all
        let edits = libraryEdits
        if let prefetched { entry = prefetched } else { entry = await watch.entry(metaID: id) }
        watched = entry?.seen ?? []
        if edits == libraryEdits { inLibrary = entry?.inList ?? false }
        traktAvailable = await linked
        inSomeList = await listed.contains(metaID)
        let onTraktFavorites = await favorites.contains(metaID)
        let favorite = services.traktOutbox.pending(target: TraktOutbox.favorites, imdb: metaID) ?? onTraktFavorites
        if favoriteWrites == 0 { isFavorite = favorite }
        applyDownloads(await queue)
        settleSeason()
        buildRows()
        stateVersion += 1
    }

    /// La temporada salta sola solo al abrir la ficha; luego manda la tuya (Fernando, 9 nov: volver de ver la cambiaba).
    private func settleSeason() {
        guard !seasons.isEmpty else { return }
        if !seasonSettled, kind == "series", let state = continueVideoID, let season = seasons.first(where: { $0.episodes.contains { $0.id == state } }) {
            selectedSeason = season.season
        } else if !seasons.contains(where: { $0.season == selectedSeason }) {
            selectedSeason = seasons.first { !$0.isSpecials }?.season ?? seasons.first?.season ?? 1
        }
        seasonSettled = true
    }

    public func select(season: Int) { seasonSettled = true; selectedSeason = season; buildRows() }

    private func buildRows() {
        let current = entry?.nextUp == false ? entry?.videoID : nil
        let progress = entry?.progress, left = max(0, (entry?.duration ?? 0) - (entry?.position ?? 0))
        rows = (seasons.first { $0.season == selectedSeason }?.episodes ?? []).map { ep in
            let ongoing = ep.id == current && progress != nil && (entry?.duration ?? 0) > 0
            let seasonNumber = selectedSeason
            return EpisodeRow(id: ep.id, season: seasonNumber, number: ep.episode, title: ep.title, hasTitle: ep.hasTitle, overview: ep.overview, thumbnail: ep.thumbnail,
                              watched: watched.contains(ep.id), progress: ongoing ? progress : nil,
                              timeLeft: ongoing ? PlaybackRules.timeLeft(left) : "",
                              leftMinutes: ongoing ? PlaybackRules.minutesLeft(left) : 0, download: downloadStates[ep.id],
                              airs: Self.airDate(ep.released, now: services.now()), titleLanguage: ep.titleLanguage, overviewLanguage: ep.overviewLanguage)
        }
    }

    // MARK: ver
    /// El video con el que sigue el botón principal: donde ibas, o el primer episodio.
    public var continueVideoID: String? { Self.continueVideoID(kind: kind, metaID: metaID, entry: entry, seasons: seasons, now: services.now().timeIntervalSince1970) }

    /// La misma cuenta sin abrir la ficha (lo usa «¿Qué vemos?» para que «Ver» ponga el capítulo en que vas): con lo tuyo en
    /// el teléfono (`entry`) y las temporadas de Cinemeta.
    nonisolated public static func continueVideoID(kind: String, metaID: String, entry: LibraryEntry?, seasons: [Season],
                                                   now: Double = Date().timeIntervalSince1970) -> String? {
        if let entry, let video = entry.videoID, !video.isEmpty, entry.position > 0 || kind == "series" {
            // La biblioteca puede adelantar «Sigue» a una temporada por estrenar. Conserva ese
            // marcador, pero ofrece el último capítulo emitido mientras llega el siguiente.
            if kind == "series", entry.nextUp, entry.position == 0 {
                let episodes = seasons.filter { !$0.isSpecials }.flatMap(\.episodes)
                if let i = episodes.firstIndex(where: { $0.id == video }),
                   !CinemetaParsing.aired(episodes[i].released, now: now),
                   let previous = episodes[..<i].last(where: { CinemetaParsing.aired($0.released, now: now) }) {
                    return previous.id
                }
            }
            // Ibas al día y terminaste el último que había: «Ver» pone el que salió después, si ya salió. Antes se quedaba en
            // el que ya viste y lo ponía otra vez desde el principio, mientras Inicio decía «Nuevo» (revisión del 30 nov 2026).
            if kind == "series", !entry.nextUp, entry.position == 0, entry.seen.contains(video) {
                let episodes = seasons.filter { !$0.isSpecials }.flatMap(\.episodes)
                if let i = episodes.firstIndex(where: { $0.id == video }), i + 1 < episodes.count,
                   CinemetaParsing.aired(episodes[i + 1].released, now: now) { return episodes[i + 1].id }
            }
            return video
        }
        if kind == "movie" { return metaID }
        // Una serie que solo tiene especiales: el primero (antes «Aún sin episodios» con la lista llena abajo).
        return (seasons.first { !$0.isSpecials } ?? seasons.first)?.episodes.first?.id
    }

    /// «Continuar T2 E5» / «Reproducir» / «Reproducir T1 E1».
    public var continueLabel: (isResume: Bool, season: Int?, episode: Int?) {
        guard let video = continueVideoID else { return (false, nil, nil) }
        let resume = entry?.videoID == video && entry?.nextUp == false && (entry?.position ?? 0) > 1
        if kind == "series" {
            let numbers = LibraryRules.episodeNumbers(videoID: video, metaID: metaID)
            if let s = numbers.season, let e = numbers.episode { return (resume, s, e) }
        }
        return (resume, nil, nil)
    }

    /// Minutos para acabar lo que pone el botón principal: lo que falta si vas a medias, si no la duración (de la película o
    /// del episodio típico de la serie). nil si no se sabe. Con esto la ficha dice «terminas a las 23:21».
    public var minutesToFinish: Int? {
        guard continueVideoID != nil else { return nil }
        let duration = entry?.duration ?? 0, offset = entry?.position ?? 0
        if continueLabel.isResume, duration > offset, offset > 0 { return max(1, PlaybackRules.minutesLeft(duration - offset)) }
        return CinemetaParsing.episodeMinutes(info.runtime, kind: kind, episodes: seasons.filter { !$0.isSpecials }.reduce(0) { $0 + $1.episodes.count })
    }

    /// Cuánto llevas visto de lo que pone el botón principal (0…1); nil si no ibas a medias.
    public var resumeFraction: Double? {
        guard continueLabel.isResume else { return nil }
        return entry?.progress
    }

    public func playRequest(videoID: String? = nil, fromStart: Bool = false) -> PlayRequest? {
        guard let video = videoID ?? continueVideoID else { return nil }
        var label = ""
        if kind == "series", let found = episode(video) { label = services.episodeLabel(found.0, found.1.episode) + (found.1.hasTitle ? " · \(found.1.title)" : "") }
        return PlayRequest(kind: kind, metaID: metaID, videoID: video, originalTitle: sentTitle, displayTitle: title, episodeLabel: label,
                           poster: poster, year: info.year, meta: meta, fromStart: fromStart)
    }

    // MARK: Mi lista
    /// Adónde va «Guardar» sin elegir: Mi lista (el teléfono y tu watchlist de Trakt).
    public var saveDestination: SaveDestination { .preferred(traktLinked: traktAvailable, metaID: metaID) }
    /// Las fijas de «Guardar en…» y del menú de «Guardar».
    public var fixedDestinations: [SaveDestination] { SaveDestination.fixed(traktLinked: traktAvailable, metaID: metaID) }
    /// Qué hace un toque en «Guardar».
    public var quickSave: QuickSave {
        QuickSave.decide(inList: inLibrary, inOtherLists: inOtherLists)
    }

    public func isSaved(in destination: SaveDestination) -> Bool { inLibrary }

    public func toggle(_ destination: SaveDestination) async { await toggleLibrary() }

    /// Mi lista: cambia aquí al instante y viaja a tu watchlist de Trakt (sin conexión, en cuanto haya).
    public func toggleLibrary() async {
        let target = !inLibrary
        libraryEdits += 1; stateEdits += 1
        inLibrary = target
        await services.watch.setInLibrary(kind: kind, metaID: metaID, title: sentTitle, poster: poster, add: target, outbox: services.traktOutbox)
        await services.forYou.clearCache(["trakt:watchlist"])   // solo la watchlist: lo demás de Para ti sigue válido
    }

    /// Marca un episodio (o la película) como visto: en el teléfono al instante y en Trakt (y la copia a Stremio). Marcar un
    /// episodio anterior no mueve tu punto de «Seguir viendo».
    public func markWatched(_ videoID: String) async {
        await services.watch.markWatched(kind: kind, metaID: metaID, videoID: videoID, name: sentTitle)
        await refreshState()
    }

    /// «Marcar como no visto»: sale de lo visto aquí y en Trakt.
    public func unmarkWatched(_ videoID: String) async {
        await services.watch.unmarkWatched(kind: kind, metaID: metaID, videoID: videoID)
        await refreshState()
    }


    /// «T2 E5» de un episodio de esta serie; nil en una película.
    public func episodeLabel(_ videoID: String) -> String? {
        guard kind == "series", let found = episode(videoID) else { return nil }
        return services.episodeLabel(found.0, found.1.episode)
    }

    /// El video que bajaría «Descargar» de un toque: la película, o el episodio que sigue en una serie.
    public var downloadTarget: String? { kind == "movie" ? metaID : continueVideoID }


}
