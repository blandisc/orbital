import Foundation
import OrbitalCore
import OrbitalAddons
import os

/// Orquesta una reproducción: elige la fuente, reanuda donde ibas, pone el audio y los subtítulos que quieres,
/// guarda el avance (cada minuto, al pausar y al cerrar), ofrece «Siguiente episodio» y cambia de fuente si una falla.
/// No conoce SwiftUI ni el motor concreto: `PlayerEngine` y los relojes se inyectan, así se prueba entero.
///
/// Concurrencia: todo ocurre en el hilo principal, pero hay `await` en medio (red); por eso cada cambio de video lleva un número
/// (`generation`) y se revisa tras cada espera, y las instantáneas del motor se ignoran mientras se carga otra fuente.
@MainActor
public final class PlayerModel: ObservableModel {
    // Lo de pistas y versiones de subtítulos vive en `PlayerModel+Tracks.swift` y `PlayerModel+Subtitles.swift`: lo que esas
    // extensiones tocan es interno al módulo (no `private`), no público.
    public enum Phase: Equatable { case idle, preparing, playing, failed(String), closed }
    /// Por qué falló: cada caso tiene su pantalla y sus salidas (no un aviso rojo encima de los controles).
    public enum Failure: Equatable, Sendable {
        /// Real-Debrid no tiene nada para este video (un estreno de hoy, algo raro).
        case noSources
        /// Había fuentes y ninguna arrancó.
        case noneWorked
        /// No se pudieron pedir las fuentes (sin red, el complemento caído).
        case network
        /// Arrancó y la fuente dejó de responder.
        case sourceDied
        /// La descarga del iPhone no se puede leer.
        case localFile
    }
    public private(set) var failure: Failure? { didSet { if oldValue != failure { changed() } } }

    public internal(set) var phase: Phase = .idle { didSet { if oldValue != phase { changed() } } }
    /// La búsqueda de versiones de verdad (para la órbita de «Buscando la mejor versión»): a qué complementos se les
    /// pregunta, cuántas trajo cada uno y cuántas quedaron para elegir. nil si no se buscó (tu descarga, la que elegiste).
    public struct SourceSearch: Sendable, Equatable {
        public var addons: [String] = []
        /// Lo que contestó cada complemento (versiones con enlace; nil: no contestó a tiempo).
        public var answers: [String: Int?] = [:]
        /// Las versiones con las que se quedó (ya sin las de torrent sin Real-Debrid): llega al terminar.
        public var choices: Int?
        public var found: Int { choices ?? answers.values.reduce(0) { $0 + ($1 ?? 0) } }
        public var answered: Int { answers.count }
        mutating func apply(_ event: SearchEvent) {
            switch event {
            case .asking(let names): addons = names
            case .answered(let addon, let count): answers[addon] = count
            }
        }
    }
    public private(set) var search: SourceSearch? { didSet { if oldValue != search { changed() } } }
    /// Lo que dice el motor. La posición cambia cuatro veces por segundo: va al reloj aparte (`time`) y solo lo demás (estado,
    /// pistas, capítulos, duración) avisa a la pantalla entera (auditoría del 31 oct 2026, A2).
    public internal(set) var snapshot = EngineSnapshot() {
        didSet {
            time.update(position: snapshot.position, duration: snapshot.duration)
            pastNextMark = snapshot.duration > 0 && snapshot.position >= snapshot.duration * PlaybackRules.nextEpisodeAt
            if !snapshot.sameExceptPosition(oldValue) { changed() }
        }
    }
    /// Ya pasó el 90 % del video: desde ahí los controles ofrecen «Siguiente». Avisa una vez al cruzarlo (la posición sola ya
    /// no avisa a la pantalla, y «Siguiente» no salía hasta volver a tocar; auditoría, tanda 5).
    public private(set) var pastNextMark = false { didSet { if oldValue != pastNextMark { changed() } } }
    /// La posición y la duración, para lo único que se mueve con el video: la barra de avance y sus tiempos.
    public let time = PlayerTime()
    /// Un episodio descargado que viste hasta el final y del que el reproductor pasó solo al siguiente (para «Borrar al
    /// terminar de verlo»: el último lo atiende quien cierra el reproductor).
    public var onFinishedLocal: (@MainActor (PlayRequest) -> Void)?
    public internal(set) var request: PlayRequest? { didSet { changed() } }
    public internal(set) var source: Source? { didSet { if oldValue != source { changed() } } }
    public internal(set) var sourceChoices: [Source] = [] { didSet { if oldValue != sourceChoices { changed() } } }
    public internal(set) var upNext: UpNext? { didSet { if oldValue != upNext { changed() } } }
    public internal(set) var skipIntroTo: Double? { didSet { if oldValue != skipIntroTo { changed(); startSkipFloat() } } }
    /// «Saltar intro» solo, sin los controles: unos segundos de video y se va (con los controles a la vista sigue ahí).
    public internal(set) var skipFloats = false { didSet { if oldValue != skipFloats { changed() } } }
    var skipFloatEnd: Double?
    var skipFloatUntil: Double = 0
    /// Qué se salta con el botón: la intro o el resumen («Anteriormente en…»).
    public enum SkipKind: Sendable, Equatable { case intro, recap }
    public internal(set) var skipKind: SkipKind = .intro { didSet { if oldValue != skipKind { changed() } } }
    /// Las marcas de la comunidad (IntroDB) del video que suena: intro, resumen y créditos.
    public internal(set) var segments: SkipSegments? { didSet { if oldValue != segments { changed() } } }
    var segmentsFor: String?
    /// Dónde empieza el tramo que ofrece «Saltar» (para la raya de avance del botón).
    var skipStart: Double?
    public internal(set) var stillWatchingPrompt = false { didSet { if oldValue != stillWatchingPrompt { changed() } } }
    public internal(set) var notice: PlayerNotice? { didSet { if oldValue != notice { changed() } } }
    /// Sincronía de los subtítulos (s): positivo los atrasa, negativo los adelanta (como Infuse). Se recuerda por versión
    /// (`SubtitleOffsets`): al volver a esa versión de ese título, se pone sola.
    public internal(set) var subtitleDelay: Double = 0 { didSet { if oldValue != subtitleDelay { changed() } } }
    public static let subtitleStep = 0.5, subtitleMaxDelay = 30.0
    public func nudgeSubtitles(by seconds: Double) { setSubtitleDelay(subtitleDelay + seconds) }
    public func resetSubtitleDelay() { setSubtitleDelay(0) }
    /// Un ajuste exacto (lo usa «Sincronizar con una línea»): se guarda para la versión puesta.
    public func setSubtitleDelay(_ value: Double) {
        subtitleDelay = max(-Self.subtitleMaxDelay, min(Self.subtitleMaxDelay, value.rounded(toPlaces: 1)))
        restoredDelay = nil
        if let request, let id = selectedVersionID { subtitleOffsets?.remember(metaID: request.metaID, versionID: offsetKey(id), subtitleDelay) }
    }
    /// La sincronía es de un subtítulo EN un archivo: la pista «track-3» de un archivo es otra en otro, y el mismo subtítulo
    /// de internet puede ir a otro ritmo con otra copia. Antes se guardaba solo por subtítulo y se llevaba mal a otra fuente.
    func offsetKey(_ versionID: String) -> String {
        let file = source?.key ?? request?.localFile?.lastPathComponent ?? ""
        return file.isEmpty ? versionID : "\(file)|\(versionID)"
    }
    /// El ajuste que se puso solo al volver a una versión (para decir «Usamos tu ajuste de +1.5 s»).
    public internal(set) var restoredDelay: Double? { didSet { if oldValue != restoredDelay { changed() } } }
    public var subtitleOffsets: SubtitleOffsets?
    /// La versión a la que ya se le puso su ajuste (las que pone el arranque solo, sin pasar por `apply`, también).
    var offsetVersionID: String?
    func restoreOffsetIfVersionChanged() {
        let id = selectedVersionID
        guard id != offsetVersionID else { return }
        offsetVersionID = id
        guard let id, let request else { return }
        let saved = subtitleOffsets?.offset(metaID: request.metaID, versionID: offsetKey(id)) ?? 0
        if saved != subtitleDelay { subtitleDelay = saved; restoredDelay = saved == 0 ? nil : saved }
    }

    /// Las versiones que ya probaste en este video (para no volver a las que no iban).
    public internal(set) var triedVersionIDs: Set<String> = [] { didSet { if oldValue != triedVersionIDs { changed() } } }
    /// Elegiste otra versión: se pregunta un momento «¿Va a tiempo?».
    public internal(set) var askInSync = false { didSet { if oldValue != askInSync { changed() } } }
    public func confirmInSync() { askInSync = false; restoredDelay = nil }
    /// «Probar otra»: la siguiente del mismo idioma que no hayas probado (y se vuelve a preguntar).
    public func tryAnotherVersion() async {
        guard let id = selectedVersionID, let current = allSubtitleVersions.first(where: { $0.id == id }) else { return }
        let versions = subtitleVersions(language: current.language)
        let untried = versions.first { !triedVersionIDs.contains($0.id) && $0.id != id }
        guard let next = untried ?? SubtitleVersions.next(after: id, in: versions), next.id != id else { return }
        await selectVersion(next)
    }
    /// Velocidad de reproducción elegida (sigue igual en el siguiente episodio y al cambiar de fuente).
    public internal(set) var rate: Float = 1 { didSet { if oldValue != rate { changed() } } }
    public static let rates: [Float] = [0.75, 1, 1.25, 1.5, 2]
    public internal(set) var attempts = 0 { didSet { if oldValue != attempts { changed() } } }

    let engine: PlayerEngine
    let finder: StreamFinder
    let watch: WatchService
    let titlePrefs: TitlePreferences
    /// Lo que recuerda tu Orbital de este título (de cualquier aparato), pedido al abrir: se espera antes de elegir fuente y pistas.
    var resumeSync: Task<Void, Never>?
    /// El último segundo donde de verdad iba (sonando, o a donde lo llevaste tú): si el motor se cae a 0, no se guarda ese 0.
    var lastGoodPosition: Double = 0
    let settings: SettingsStore
    let clock: @Sendable () -> Date
    let onCellular: @Sendable () -> Bool
    let episodeLabel: @Sendable (Int, Int) -> String
    let localEpisode: (@Sendable (_ metaID: String, _ videoID: String) async -> LocalEpisode?)?

    private var consuming: Task<Void, Never>?
    var transition: Task<Void, Never>?
    var failedSources = Set<Int>()
    /// El último aviso de Torrentio de este video (su «RD error» o su video de «descargando»): por qué falló, en palabras (R5).
    public internal(set) var lastNotice: StreamNotice? { didSet { if oldValue != lastNotice { changed() } } }
    /// Las versiones que ya se le pidieron a Real-Debrid al abrirlas: un reintento no las vuelve a pedir (R6).
    var queued = QueuedOnRealDebrid.shared
    /// Cuando Torrentio dice que hay un problema con tu cuenta: se le pregunta ya a Real-Debrid (la app pone `services.debrid`).
    public var debridTrouble: (@Sendable () async -> DebridHealth)?
    /// Lo que contestó Real-Debrid la última vez que hubo un problema con tu cuenta (para decir «venció», «sin Premium»…).
    public internal(set) var debridHealth: DebridHealth? { didSet { if oldValue != debridHealth { changed() } } }
    /// Lo último que se sabe de tu Real-Debrid sin preguntar (la app pone `services.debrid.saved`).
    public var debridSaved: (@Sendable () -> DebridStatus?)?
    /// El idioma que se buscaba («es-419»), para decir «de preferencia en latino».
    var wantedLanguage = ""
    /// Tus pedidos a Real-Debrid (la app pone `services.debridRequests`): R5 a R8.
    public var debridRequests: DebridRequestsModel?
    /// Lo de Real-Debrid de este video (`PlayerDebridState`): la versión pedida, por qué no se pudo buscar, R4 y R8.
    var rd = PlayerDebridState() { didSet { changed() } }

    /// Ya sonó este video (el motor llegó a reproducir): hasta entonces la pantalla enseña la carga, no el play.
    public internal(set) var hasPlayed = false { didSet { if oldValue != hasPlayed { changed() } } }
    /// Ya corre de verdad: desde que sonó avanzó `startupSettleSeconds` (o lo pausaste). El motor dice «suena» con casi nada en
    /// el búfer y enseguida se detiene a llenarlo, o recarga todo para cambiar la pista de audio: hasta que corre, la pantalla sigue
    /// enseñando la carga. Antes el botón hacía carga → pausa → carga → pausa en cada video.
    /// 0,3 s (antes 2 s y luego 0,5 s: la imagen ya corría con la carga encima; Fernando, 25 nov 2026). Un atorón después
    /// sigue la regla de «si dura» (`PlayerPresentation.settleDelay`).
    public internal(set) var playbackSettled = false { didSet { if oldValue != playbackSettled { changed() } } }
    static let startupSettleSeconds: Double = 0.3
    var startupPosition: Double = 0
    var startupDeadline: Date?
    /// El motor ya abrió el archivo de la carga en curso (desde ahí, lo que diga es de este video).
    var engineOpened = true
    var lastSnapshotAt: Date?
    var lastSave: Date
    var watchedUnsaved = 0.0
    var tracksApplied = false
    /// Rearmando el mismo video en pausa al volver de segundo plano (en pausa ya cuenta como «está»).
    var restoringInPlace = false
    /// Cambiaste de versión a mano: a cuál y a qué segundo volver si la nueva no llega a sonar (falla después de abrir, se
    /// acaba el plazo o es el aviso de Real-Debrid). Antes caía a cualquier otra fuente.
    var switchBack: (source: Source, position: Double)?
    // Cambios dentro del reproductor (`PlayerModel+Switching.swift`): el segundo de la carga en curso, el último guardado en
    // camino, el audio elegido que el motor aún pone y con qué elección se sumó el último subtítulo de internet.
    var loadTarget: Double = 0, pendingSave: Task<Void, Never>?, pendingAudioAt: Date?, addedSubtitleTicket = 0
    public internal(set) var pendingAudio: Int? { didSet { if oldValue != pendingAudio { changed() } } }
    /// Lo más que dura el video de aviso de Real-Debrid («la estamos bajando»): uno así en un título largo no es el título.
    static let placeholderMaxSeconds: Double = 120, placeholderTitleMinSeconds: Double = 600
    /// Lo más que el reproductor espera a que se pongan el audio y los subtítulos antes de seguir atendiendo al video.
    static let trackSetupWait: Double = 1
    /// Cuántas versiones de subtítulos se han pedido: si eliges otra antes de que llegue la anterior, la anterior ya no se recuerda.
    var subtitleTicket = 0

    /// Espera una tarea hasta `seconds`; si tarda más, se sigue (la tarea termina sola).
    static func waitBriefly(_ task: Task<Void, Never>, seconds: Double) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let once = Once()
            Task { await task.value; if once.claim() { done.resume() } }
            Task { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); if once.claim() { done.resume() } }
        }
    }

    /// Otro archivo: lo encontrado en internet se vuelve a buscar con su huella.
    func forgetSubtitleSearch() {
        foundSubtitles = nil; subtitleSearchFailed = false; subtitlesOffline = false; searchTask = nil
    }
    var addedExternalSubtitle = false
    var rescrobbleAfterSeek = false
    /// Trakt ya sabe que empezó este video (el `start` sale cuando el motor suena Y se sabe la duración).
    var scrobbleStarted = false
    /// Lo último que Trakt sabe: ¿está sonando (`start`) o en pausa (`pause`)?
    var scrobblePlaying = false
    var knownSubtitleIDs = Set<Int>()
    var preloadedNext = false
    /// S7: las versiones del siguiente episodio, buscadas 3 min antes del final; con la tarjeta se calienta la que va a sonar.
    var nextSources: (videoID: String, found: [Source])?
    var warmedNext: String?
    var upNextDeadline: Date?
    var lastTick: Date?
    /// «Audio y subtítulos» está abierto (la tarjeta de «Siguiente» no se ve y su cuenta se detiene).
    public var panelOpen = false
    var upNextDismissed = false
    /// Modo demostración: el estado puesto a mano no lo recalcula el avance.
    var demoPinned = false
    var autoAdvances = 0
    var reachedEnd = false
    var finalReported = false
    /// Dónde seguir según Trakt cuando solo se sabe el porcentaje (sin la duración): se busca en cuanto el motor la dice.
    var pendingResumeFraction: Double?
    /// S4: el segundo de Trakt que llegó después de abrir (sin porcentaje); se salta ahí una vez (`seekToPendingResume`).
    var pendingResumeSeconds: Double?
    var generation = 0
    var acceptingSnapshots = false     // false mientras se elige y se carga una fuente (lo que el motor diga entonces es del video anterior)
    var retrying = false
    var advancing = false
    var closing = false
    var choicesAt = Date.distantPast
    var nextLocal: LocalEpisode?
    let skipSegments: (@Sendable (String) async -> SkipSegments?)?
    let scareMap: (@Sendable (String, String) async -> [JumpScare]?)?
    /// Tu copia de un video (Mi media), si la hay: se usa antes que las fuentes cuando `request.ownCopy`.
    public var ownSource: (@Sendable (_ videoID: String, _ preferred: Int?) async -> Source?)?
    /// Cuántas veces se pidió tu copia en este video: dos (su enlace dura ~1 h; si se venció a media película se pide otro), luego Real-Debrid.
    private var ownAttempts = 0
    static let maxOwnAttempts = 2
    static let choicesLifetime: TimeInterval = StreamFinder.cacheSeconds   // los enlaces de Real-Debrid caducan

    // Valores por omisión de los cierres asíncronos: funciones con nombre, no cierres escritos en el argumento. Con el
    // compilador de la CI, un cierre asíncrono por omisión se compilaba mal y las pruebas se cerraban (31 oct 2026).
    // Sin cierre (nil): no hay nada (sin episodios en el iPhone, sin tramos para saltar, sin sustos).
    func findLocalEpisode(_ metaID: String, _ videoID: String) async -> LocalEpisode? {
        guard let localEpisode else { return nil }
        return await localEpisode(metaID, videoID)
    }
    func findSkipSegments(_ videoID: String) async -> SkipSegments? {
        guard let skipSegments else { return nil }
        return await skipSegments(videoID)
    }
    func findScareMap(_ imdb: String, _ title: String) async -> [JumpScare]? {
        guard let scareMap else { return nil }
        return await scareMap(imdb, title)
    }

    public init(engine: PlayerEngine, finder: StreamFinder, watch: WatchService, titlePrefs: TitlePreferences, settings: SettingsStore,
                clock: @escaping @Sendable () -> Date = { Date() }, onCellular: @escaping @Sendable () -> Bool = { false },
                episodeLabel: @escaping @Sendable (Int, Int) -> String = { "T\($0) · E\($1)" },
                localEpisode: (@Sendable (String, String) async -> LocalEpisode?)? = nil,
                skipSegments: (@Sendable (String) async -> SkipSegments?)? = nil,
                scareMap: (@Sendable (_ imdb: String, _ title: String) async -> [JumpScare]?)? = nil) {
        self.engine = engine; self.finder = finder; self.watch = watch; self.titlePrefs = titlePrefs; self.settings = settings
        self.clock = clock; self.onCellular = onCellular; self.episodeLabel = episodeLabel; self.localEpisode = localEpisode; self.skipSegments = skipSegments; self.scareMap = scareMap; self.lastSave = clock()
        super.init()
    }

    // MARK: arranque
    /// Empieza a reproducir. Devuelve cuando el motor ya recibió la fuente (el video puede tardar unos segundos).
    /// La bitácora (`note`) vive en `PlayerModel+Log.swift`.
    public func begin(_ request: PlayRequest) async {
        Self.note("abrir \(request.kind) \(request.videoID) local=\(request.localFile != nil)"); startup = StartupStages(at: clock())
        subtitleDelay = 0
        ownAttempts = 0
        backgroundPosition = 0
        guard !closing, phase != .closed else { return }
        generation += 1
        let mine = generation
        if self.request?.metaID != request.metaID { localizedMeta = nil }   // otra serie: su traducción llega aparte
        self.request = request
        resetForNewVideo()
        phase = .preparing
        startConsuming()
        loadSegmentsIfNeeded()   // IntroDB solo depende del video: a la vez que las fuentes, no después
        if request.localFile == nil { let finder = finder; Task { await finder.warmAddons() } }   // los complementos, ya: no después de «dónde ibas»
        if request.localFile != nil, request.kind == "series", let next = nextEpisodeIDIgnoringLocal() { nextLocal = await findLocalEpisode(request.metaID, next) }
        nextUp = nextEpisodeID().map { ($0, episodeText($0).0) }   // para «Siguiente» (una vez: leer los episodios cuesta)
        guard mine == generation, !closing else { return }
        await prepare(startAt: nil, generation: mine)
    }

    /// Una sola tarea escucha al motor durante toda la reproducción (también entre episodios).
    private func startConsuming() {
        guard consuming == nil else { return }
        let stream = engine.snapshots
        consuming = Task { [weak self] in for await s in stream { await self?.handle(s) } }
    }

    private func resetForNewVideo() {
        failure = nil
        triedVersionIDs = []; askInSync = false; restoredDelay = nil; offsetVersionID = nil; stopBriefSubtitles()
        failedSources = []; returnRetried = false; hasPlayed = false; playbackSettled = false; startupDeadline = nil; lastSnapshotAt = nil; watchedUnsaved = 0
        scrobbleStarted = false; scrobblePlaying = false; rescrobbleAfterSeek = false; lastGoodPosition = 0
        tracksApplied = false; addedExternalSubtitle = false; knownSubtitleIDs = []; preloadedNext = false; nextSources = nil; warmedNext = nil
        upNext = nil; upNextDeadline = nil; upNextDismissed = false; skipIntroTo = nil; skipFloatEnd = nil; skipAnchor = nil; skipLastPosition = nil; skipUserTarget = nil; skipPressedTo = nil; skipStart = nil; reachedEnd = false; finalReported = false
        pendingResumeFraction = nil; pendingResumeSeconds = nil
        notice = nil; attempts = 0; lastNotice = nil; debridHealth = nil; rd = PlayerDebridState(); lastSave = clock(); snapshot = EngineSnapshot(state: .loading); source = nil; sourceChoices = []; search = nil
        acceptingSnapshots = false; retrying = false; nextLocal = nil; choicesAt = .distantPast
        // Lo encontrado «En internet» y el mapa de sustos eran del video anterior.
        foundSubtitles = nil; addedSubtitleURLs = []; subtitleSearchFailed = false; subtitlesOffline = false; searchTask = nil; scares = nil
        addedTracks = [:]; pendingSubtitleURL = nil; tryingSubtitles = nil
        Task { [weak self] in await self?.loadScares() }
    }

    /// Justo antes de cargar: de aquí en adelante lo que diga el motor es del video nuevo.
    func startLoading() {
        loadSegmentsIfNeeded()
        acceptingSnapshots = true; retrying = false; hasPlayed = false; playbackSettled = false; tracksApplied = false; restoringInPlace = false; playRequest = nil
        engineOpened = false; returnReload = false
        // Toda carga tiene su plazo (abrir, volver a pedirla al regresar a la app, cambiar de versión): antes solo la primera; si el
        // motor se quedaba abriendo el archivo al volver a la app, la pantalla cargaba para siempre (3 min en el iPhone el 29 oct).
        startupDeadline = clock().addingTimeInterval(PlaybackRules.startupTimeout)
        // Otra fuente: el subtítulo externo (OpenSubtitles) se vuelve a sumar; antes se perdía al cambiar de fuente.
        addedExternalSubtitle = false; knownSubtitleIDs = []; addedTracks = [:]; pendingSubtitleURL = nil; addedSubtitleURLs = []
        scrobbleStarted = false   // otra carga (otra fuente, otro episodio): cuando suene, Trakt recibe el avance donde va
    }

    /// Elige fuente y la carga. `startAt` solo se pasa al reintentar con otra fuente (se sigue en el mismo punto).
    func prepare(startAt: Double?, generation mine: Int) async {
        guard let request else { return }
        // Dónde ibas se pregunta ya, a la vez que las fuentes (antes esperaba a que llegaran).
        let watch = watch
        // Lo más reciente entre Stremio y Trakt (lo que dejaste en la TV u otro dispositivo); sin Trakt, lo de Stremio.
        let resume: Task<ResumePoint, Never>? = startAt == nil && !request.fromStart && request.startPosition == nil
            ? Task { await watch.resumePoint(metaID: request.metaID, videoID: request.videoID, kind: request.kind) } : nil
        if startAt == nil && !request.fromStart { askOtherDevices(request) }
        if let file = request.localFile {
            var start = startAt ?? 0
            if startAt == nil && !request.fromStart { if let exact = request.startPosition { start = exact } else { start = await resumeStart(resume, request: request, generation: mine) } }
            guard mine == generation, !closing else { return }
            startLoading()
            do { try await loadVideo(file, at: start) } catch { guard mine == generation, !closing else { return }; fail("No pude abrir el archivo descargado.", .localFile) }
            return
        }
        let langs = titlePrefs.languages(for: request.metaID, settings: settings.value, onCellular: onCellular())
        wantedLanguage = langs.prefs.wanted
        while true {
            let found: Source?
            if request.ownCopy, ownAttempts < Self.maxOwnAttempts, let own = await ownSource?(request.videoID, request.sourceIndex) {
                ownAttempts += 1
                guard mine == generation, !closing else { return }
                source = own
                var start = startAt ?? 0
                if startAt == nil && !request.fromStart { if let exact = request.startPosition { start = exact } else { start = await resumeStart(resume, request: request, generation: mine) } }
                guard mine == generation, !closing, let url = own.playbackURL else { markFailed(own, "tu copia sin enlace"); continue }
                startLoading()
                do { try await loadVideo(url, at: start); return }
                catch { guard mine == generation else { return }; markFailed(own, "tu copia no abrió: \(error)"); notice = triedAnother(); acceptingSnapshots = false; continue }
            }
            do {
                if search == nil { search = SourceSearch() }
                let events = await finder.events(kind: request.kind, videoID: request.videoID)
                let listening = Task { [weak self] in
                    for await event in events { guard let self, self.generation == mine else { return }; self.search?.apply(event) }
                }
                defer { listening.cancel() }
                sourceChoices = try await finder.find(kind: request.kind, videoID: request.videoID, prefs: langs.prefs)
                Self.note("versiones encontradas: \(sourceChoices.count)"); markStartup(.found)
                await noteTorrentioNotices(await finder.notices(kind: request.kind, videoID: request.videoID), generation: mine)
                // Real-Debrid acaba de decir que tu cuenta no sirve (venció, sin Premium, clave vieja): ninguna versión va a
                // abrir, así que se dice ya en vez de probarlas. Si solo lo guardado dice que venció, se le pregunta antes (21 nov).
                if mine == generation, let blocked = debridHealth != nil ? accountCause : accountCause == nil ? nil : await accountStopsRetries(generation: mine) { return fail(blocked.title(), .noSources) }
                if mine == generation { search?.choices = sourceChoices.count }
                choicesAt = clock()
                guard mine == generation, !closing else { return }
                await resumeSync?.value
                if let chosen = request.sourceIndex, failedSources.isEmpty, let pick = sourceChoices.first(where: { $0.index == chosen }) { found = pick }
                // «Continuar» del mismo episodio (aquí o desde la TV): la versión con que lo estabas viendo, si sigue ahí, antes que
                // lo que pediste a tu nube (Fernando, 25 nov 2026: escogía un paquete pedido que para ese episodio era el aviso de
                // 30 s de Real-Debrid y luego no hallaba la suya). Para otro episodio, lo pedido sigue ganando (error 9).
                else if failedSources.isEmpty, !request.fromStart, let key = titlePrefs.resumeChoice(metaID: request.metaID, videoID: request.videoID)?.source,
                        let pick = sourceChoices.first(where: { $0.key == key && !$0.isOtherTitle }), !retrySkip.contains(pick.index) { found = pick }
                // Lo que pediste y ya está (la misma regla que «Ver» de la ficha, `SourcesModel.toPlay`).
                else if failedSources.isEmpty, let ready = SourcesModel.toPlay(sourceChoices, resume: nil, family: nil), ready.requested, !retrySkip.contains(ready.index) { found = ready }
                // Otro episodio: la misma familia de versión con que dejaste la serie (no solo el mismo idioma).
                else {
                    let family = request.binge ?? (request.fromStart ? nil : titlePrefs.lastChoice(metaID: request.metaID)?.binge)
                    // Un reintento solo prueba las que arrancan al instante: nunca le pide otra descarga a Real-Debrid (R6).
                    found = try await finder.best(kind: request.kind, videoID: request.videoID, prefs: langs.prefs, binge: family, skip: retrySkip,
                                                  instantOnly: !failedSources.isEmpty)
                }
            } catch {
                guard mine == generation else { return }
                // Con internet y sin que fuera la red (leer tus complementos falló): no se pudo ni buscar (la causa 3).
                if !(error is StreamFinderError), !(error is NetworkError), !Degraded.isOffline(error) { return cannotSearch(error) }
                // Alguno no contestó y nadie dio nada: se dice quién, no «no hay» ni «sin internet» (Fernando, 9 nov).
                if let unsure = error as? StreamFinderError, case .incomplete = unsure { Self.note("sin respuesta: \(unsure)"); return fail(unsure.description, .network) }
                return fail("Sin conexión: no pude buscar dónde verlo.", .network)
            }
            guard mine == generation, !closing else { return }
            guard let found else { return failedSources.isEmpty ? await noSources(generation: mine) : fail("Ninguna versión funcionó.", .noneWorked) }
            source = found
            noteChoice(found, prefs: langs.prefs, generation: mine); chose(found)   // en qué idioma quedó (y si se puede pedir); su enlace, ya
            var start = startAt ?? 0
            if startAt == nil && !request.fromStart { if let exact = request.startPosition { start = exact } else { start = await resumeStart(resume, request: request, generation: mine) } }
            guard mine == generation, !closing else { return }
            guard let url = found.playbackURL else { markFailed(found, "sin enlace para el iPhone"); continue }
            // Ya se le pidió a Real-Debrid hace poco (se abrió y mandó su «descargando»): no se pide otra vez, se dice.
            if !found.instant, queued.contains(found.key, now: clock()) || alreadyRequested(found) {
                lastNotice = .downloading
                rd.pendingSource = found
                return fail("Todavía no está en la nube.", .noSources)
            }
            startLoading()
            // Abrirla le pide a Real-Debrid que la baje: se anota en la libreta para seguirla (R12).
            if !found.instant { queued.mark(found.key, at: clock()); noteOpenedOnDebrid(found) }
            var loadError: Error
            do { try await loadVideo(url, at: start); return } catch { loadError = error }
            // Cancelada al abrir sin que nadie la cambiara: es el cierre del video anterior que alcanzó a la carga nueva (pasaba
            // siempre justo después de un cambio de versión; la siguiente sí abría). Se intenta la misma otra vez, no se descarta.
            if loadError is CancellationError, mine == generation, !closing {
                Self.note("la carga se canceló al cerrar la anterior: otra vez la misma")
                try? await Task.sleep(for: .milliseconds(400))
                guard mine == generation, !closing else { return }
                do { try await loadVideo(url, at: start); return } catch { loadError = error }
            }
            do { throw loadError }
            catch {
                guard mine == generation else { return }
                markFailed(found, "no abrió en \(Int(clock().timeIntervalSince(loadStartedAt))) s (\(String(describing: error).prefix(80))): otra versión")
                attempts = failedSources.count
                if let blocked = await accountStopsRetries(generation: mine) { return fail(blocked.title(), .noSources) }
                if failedSources.count > PlaybackRules.maxSourceRetries || remainingInstant == 0 { return fail("Ninguna versión funcionó.", .noneWorked) }
                notice = triedAnother()
                acceptingSnapshots = false
            }
        }
    }

    /// El segundo donde empezar. Si Trakt solo dio un porcentaje (sin duración conocida) se empieza en 0 y se busca ese punto
    /// cuando el motor diga cuánto dura (`seekToPendingResume`).
    /// S4 (6 dic): a Trakt se le espera a lo más `resumeWaitLimit` (un archivo descargado, nada); si tarda, se abre con lo de
    /// este teléfono y, cuando conteste, se salta a su punto (`applyLateResume`).
    private func resumeStart(_ resume: Task<ResumePoint, Never>?, request: PlayRequest, generation mine: Int) async -> Double {
        guard let resume else { return 0 }
        let limit = request.localFile != nil ? PlaybackRules.resumeWaitLimitLocalFile : PlaybackRules.resumeWaitLimit
        if let point = await ResumeWait.value(of: resume, within: limit) {
            pendingResumeFraction = point.fraction
            return point.seconds
        }
        let local = watch.localResumePoint(metaID: request.metaID, videoID: request.videoID)
        Self.note("dónde ibas: Trakt tarda más de \(limit) s; abre con lo de aquí")
        pendingResumeFraction = local.fraction
        Task { [weak self] in
            let late = await resume.value
            await self?.applyLateResume(late, opened: local, generation: mine)
        }
        return local.seconds
    }

    /// Trakt contestó después de abrir: si dice otro punto, se salta ahí (una vez, con el mismo mecanismo de la fracción).
    func applyLateResume(_ late: ResumePoint, opened: ResumePoint, generation mine: Int) async {
        guard mine == generation, !closing, late != opened else { return }
        if let fraction = late.fraction { pendingResumeFraction = fraction; pendingResumeSeconds = nil }
        else if abs(late.seconds - opened.seconds) > PlaybackRules.lateResumeMinJump { pendingResumeSeconds = late.seconds; pendingResumeFraction = nil }
        else { return }
        Self.note("dónde ibas: Trakt llegó tarde; se salta a su punto")
        if snapshot.duration > 0, snapshot.state == .playing || snapshot.state == .paused { await seekToPendingResume(snapshot) }
    }

    /// Los mensajes de los motores pueden traer la dirección del video (con tu clave): nunca llegan a la pantalla.
    func fail(_ message: String, _ kind: Failure) {
        Self.note("falló \(String(describing: kind)): \(stripURLs(message))")
        failure = kind
        phase = .failed(stripURLs(message)); startupDeadline = nil; reconnecting = false; foregroundCheck = nil
        if source != nil { Task { await engine.pause() } }   // con un video a medio cargar: que no siga una ruedita detrás
    }

    /// Intentar otra vez desde el principio (otra búsqueda de fuentes), donde ibas.
    public func retry() async {
        guard let request else { return }
        failure = nil
        await begin(request)
    }

    // MARK: lo que dice el motor

    // MARK: pistas

    /// «Buscar en internet» (Subtítulos del reproductor): todo lo que hay en OpenSubtitles y tus complementos, por idioma.
    public internal(set) var foundSubtitles: [SubtitleOption]? { didSet { if oldValue != foundSubtitles { changed() } } }
    /// Los sustos de la película que suena (Where's The Jump), marcados en la barra; nil: no hay mapa.
    public internal(set) var scares: [JumpScare]? { didSet { if oldValue != scares { changed() } } }

    public internal(set) var searchingSubtitles = false { didSet { if oldValue != searchingSubtitles { changed() } } }

    var searchTask: Task<Void, Never>?

    /// No se encontró nada en la última búsqueda (o no había red).
    public internal(set) var subtitleSearchFailed = false { didSet { if oldValue != subtitleSearchFailed { changed() } } }
    /// La última búsqueda no llegó a internet (modo avión, sin señal): solo hay los del video y los guardados con la descarga.
    public internal(set) var subtitlesOffline = false { didSet { if oldValue != subtitlesOffline { changed() } } }

    /// Los que ya se sumaron (no se suma dos veces el mismo).
    public internal(set) var addedSubtitleURLs: Set<URL> = [] { didSet { if oldValue != addedSubtitleURLs { changed() } } }

    // MARK: versiones de subtítulos («Subtítulos» del panel)
    /// Las elecciones de «Este va bien» por serie (las pone quien arma el reproductor).
    public var subtitlePicks: SubtitlePicks?
    /// Los subtítulos de internet ya sumados al video → su pista en el motor.
    public internal(set) var addedTracks: [URL: Int] = [:] { didSet { if oldValue != addedTracks { changed() } } }
    var pendingSubtitleURL: URL? { didSet { if oldValue != pendingSubtitleURL { changed() } } }
    /// La tira para probar versiones sobre el video (el idioma que se está probando); nil: no se ve.
    public internal(set) var tryingSubtitles: String? { didSet { if oldValue != tryingSubtitles { changed() } } }

    /// La versión que tenías antes de apagarlos (para prenderlos otra vez igual).
    var versionBeforeOff: SubtitleVersion?

    // MARK: controles

    var playRequest: (at: Date, position: Double)? { didSet { if (oldValue == nil) != (playRequest == nil) { changed() } } }
    var scrubFinishing = false
    var scrubTarget: Double?
    var scrubTask: Task<Void, Never>?

    /// Regresaste con los subtítulos apagados: se ven unos segundos («¿qué dijo?», como en Apple TV) y se vuelven a apagar.
    var briefSubtitles: Task<Void, Never>?

    // MARK: intro y siguiente episodio
    /// Las marcas de IntroDB del video que va a sonar (una vez por video; otra fuente del mismo no las vuelve a pedir).
    /// Esperas entre reintentos de las marcas de IntroDB cuando no responde.
    /// Antes eran dos (2 y 5 s) y luego se rendía por toda la reproducción: con la red floja al empezar, el episodio se quedaba
    /// sin botón aunque la intro llegara minutos después (las de Game of Thrones empiezan pasados los 7 min).
    var segmentRetryDelays: [Double] = [2, 5, 15, 30, 60, 120]
    /// Cómo se espera entre reintentos (las pruebas lo controlan con un disparador: sin relojes ni esperas de tiempo).
    var segmentRetryWait: @Sendable (Double) async -> Void = { try? await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }

    /// La ficha traducida a tu idioma (la pide la pantalla con el traductor de la app): los nombres de los episodios en
    /// «Siguiente episodio» salen igual que en la ficha de la serie, no en inglés. Sin ella, la original.
    public internal(set) var localizedMeta: JSON?

    /// El siguiente episodio y su «T5 E3», calculados al abrir (para el botón «Siguiente» de los controles).
    public private(set) var nextUp: (videoID: String, label: String)? { didSet { if oldValue?.videoID != nextUp?.videoID || oldValue?.label != nextUp?.label { changed() } } }

    // MARK: cierre
    /// Cierra el reproductor y guarda dónde te quedaste. Se puede llamar varias veces: solo la primera hace algo.
    public func close() async {
        guard !closing, phase != .closed else { return }
        closing = true
        generation += 1                       // cualquier carga o cambio de episodio en curso queda sin efecto
        transition?.cancel(); pendingRecovery = nil   // ni «otra versión» ni «volver a pedirlo» siguen por detrás
        consuming?.cancel(); consuming = nil
        let finished = (reachedEnd && endIsReal) || LibraryRules.finished(position: snapshot.position, duration: snapshot.duration, kind: request?.kind)
        // Primero se calla (la pantalla ya se fue); guardar en la red puede tardar.
        await engine.pause()
        await engine.stop()                   // ya: guardar en la red puede tardar y una carga a medias no debe abrirse mientras tanto
        if !finalReported { await report(.stopped(finished: finished)) }
        phase = .closed
        await engine.stop()
    }

    /// Al pasar a segundo plano: se guarda ya (iOS puede suspender la app).
    public func appDidEnterBackground() async { if hasPlayed, phase != .closed, !closing { await report(.background) } }

    // MARK: volver de segundo plano
    /// Volviendo de segundo plano: «Reconectando…» en vez de una pantalla negra, hasta que el video vuelve a avanzar.
    public internal(set) var reconnecting = false { didSet { if oldValue != reconnecting { changed() } } }
    var backgrounded = false, playWantedWhileRestoring = false   // tocaste play mientras se rearmaba en pausa
    var foregroundPending = false
    /// La app está en segundo plano (desde que pasó hasta que vuelve), suene o no: ahí no se recarga ni se cambia de versión
    /// (el sistema congela el motor y el reloj; antes se recargaba a ciegas y el plazo de 45 s se cumplía 3 min tarde).
    var inBackground = false
    var backgroundAt: Date?
    /// iOS congeló la app estando fuera: el reloj (`tick`, cada segundo) dejó de correr un rato. Se le dice al motor al volver.
    var frozenAway = false
    /// La carga de ahora es por haber vuelto a la app (no porque la versión fallara sonando): si no abre, no se tacha ni se
    /// cambia sola por otra. Se apaga en cuanto vuelve a sonar.
    var returnReload = false, returnRetried = false
    /// Lo que se quiso hacer estando en segundo plano y espera a que vuelvas.
    enum Recovery { case reload(at: Double, resume: Bool), anotherSource(String) }
    var pendingRecovery: Recovery?
    var backgroundPosition = 0.0
    var loadStartedAt = Date.distantPast, startup = StartupStages()
    /// Las direcciones finales de los complementos (`StreamLinks`): la de la app; las pruebas ponen la suya.
    var links = StreamLinks.shared
    var lastLoggedState = ""
    var resumeOnForeground = false
    /// Tras volver: si iba sonando y en este plazo no avanzó, el video se pide otra vez en el mismo punto.
    var foregroundCheck: (deadline: Date, position: Double)? { didSet { if foregroundCheck == nil { rearmExtended = false } } }
    var rearmExtended = false
    var bufferingSince: Date?
    /// Rearmando en pausa al volver de segundo plano: el video se vuelve a pedir sin enseñar la carga (se ve el cuadro guardado
    /// y el play). Antes, tras un rato fuera, volvías a una ruedita aunque solo quisieras ver dónde ibas.
    public internal(set) var restoringQuietly = false { didSet { if oldValue != restoringQuietly { changed() } } }
    /// Al volver a pedir el video (regresar a la app, reconectar): el punto donde iba. Hasta que el motor lo confirma, lo que
    /// diga de la posición (pasa un momento por 0 o por el inicio) no cuenta para «Saltar intro». `skipLastPosition`: la última; `skipUserTarget`: a donde lo mandaste.
    var skipAnchor: Double? { didSet { skipAnchorAt = skipAnchor == nil ? nil : clock() } }
    var skipLastPosition: Double?, skipUserTarget: Double?
    /// Desde cuándo está puesta el ancla: si el motor nunca regresa a ese punto exacto (cae en otro cuadro clave, se cambió de
    /// versión), pasado `skipAnchorLimit` sonando deja de contar; antes el botón no volvía a salir en todo el episodio.
    var skipAnchorAt: Date?
    /// «Saltar intro» ya tocado y el salto en camino: el botón no regresa con los cuadros de la intro que aún llegan.
    var skipPressedTo: Double?

}
