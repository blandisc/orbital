import Foundation

/// Guarda lo que ves. **Primero en el teléfono** (`LocalLibrary`: la pantalla responde sin red), luego en **Trakt** (lo que
/// comparten tus aparatos, con las reglas de `TraktProgressRule`). Lo que no se pueda subir espera en la cola única
/// (`TraktQueue`) y se sube al volver, sin pisar algo más nuevo. (La copia a Stremio se fue en F8, 11 nov 2026.)
public actor WatchService {
    public nonisolated let journeySignals = JourneySignals()
    let store: LocalLibrary
    let cinemeta: Cinemeta
    let trakt: Trakt?
    let pending: PendingStore
    let clock: @Sendable () -> Date
    /// La cola única de Trakt (la misma para todos los `WatchService` de la app).
    let traktQueue: TraktQueue
    let scrobbleLog: ScrobbleLog?
    let sleep: @Sendable (TimeInterval) async -> Void
    #if DEBUG
    /// Solo pruebas (revisión del 11 nov 2026: ya no existe en la app publicada): avisa de cada guardado en el teléfono, cuando
    /// ya quedó (las pruebas del reproductor cuentan cuándo y qué se guarda).
    let onSave: (@Sendable (ProgressEvent) async -> Void)?
    #endif
    /// Cuándo se le mandó a Trakt el último aviso de cada video que suena (para el respaldo cada 5 minutos).
    var lastTraktWrite: [String: Date] = [:]
    /// Videos cuyo último aviso fue un respaldo (`start` + `pause` mientras sonaba): la siguiente pausa o cierre llevan antes
    /// un `start`, o Trakt no movería `paused_at`.
    var afterBackup: Set<String> = []
    /// Segundos vistos de cada episodio de un canal en esta sesión de la app: zapear (menos de `LibraryEntry.channelMinWatched`)
    /// no lo pone en «Seguir viendo».
    var channelSeconds: [String: Double] = [:]
    /// Dónde ibas antes de «Marcar como vista» (un video): «Deshacer» o «Quitar de vistas» te regresan ahí, con «Seguir viendo»
    /// y el punto a medias (antes se perdían, 30 nov 2026). Solo mientras nada más lo haya movido.
    var beforeMark: [String: (marked: String, at: Double, entry: LibraryEntry)] = [:]

    public init(library: LocalLibrary = LocalLibrary(), cinemeta: Cinemeta,
                trakt: Trakt? = nil, pending: PendingStore, clock: @escaping @Sendable () -> Date = { Date() }, queue: TraktQueue? = nil,
                scrobbleLog: ScrobbleLog? = nil,
                sleep: @escaping @Sendable (TimeInterval) async -> Void = AsyncDefaults.sleep) {
        self.store = library; self.cinemeta = cinemeta; self.trakt = trakt
        self.pending = pending; self.clock = clock; self.traktQueue = queue ?? TraktQueue(store: pending, clock: clock); self.scrobbleLog = scrobbleLog; self.sleep = sleep
        #if DEBUG
        self.onSave = nil
        #endif
    }

    #if DEBUG
    /// Para las pruebas: el mismo servicio, avisando de cada guardado.
    init(library: LocalLibrary, cinemeta: Cinemeta, trakt: Trakt?, pending: PendingStore, clock: @escaping @Sendable () -> Date,
         scrobbleLog: ScrobbleLog?, sleep: @escaping @Sendable (TimeInterval) async -> Void, onSave: @escaping @Sendable (ProgressEvent) async -> Void) {
        self.store = library; self.cinemeta = cinemeta; self.trakt = trakt
        self.pending = pending; self.clock = clock; self.traktQueue = TraktQueue(store: pending, clock: clock); self.scrobbleLog = scrobbleLog; self.sleep = sleep
        self.onSave = onSave
    }
    #endif

    private func savedLocally(_ event: ProgressEvent) async {
        #if DEBUG
        await onSave?(event)
        #endif
    }

    // MARK: dónde seguir
    /// Dónde ibas en segundos (0 si no se sabe). Si de Trakt solo se sabe el porcentaje (sin la duración), lo de este teléfono
    /// (Infuse recibe segundos, no puede buscar después).
    public func resumePosition(metaID: String, videoID: String, kind: String? = nil) async -> Double {
        let point = await resumePoint(metaID: metaID, videoID: videoID, kind: kind)
        guard point.fraction != nil else { return point.seconds }
        guard let entry = store.entry(metaID), entry.videoID == videoID, !entry.nextUp, entry.fraction == nil else { return 0 }
        return entry.position
    }

    /// Dónde seguir: lo más reciente entre este teléfono y lo que Trakt guardó al pausar o cerrar en otro aparato.
    public func resumePoint(metaID: String, videoID: String, kind: String? = nil) async -> ResumePoint {
        let target = TraktTarget(videoID: videoID, kind: kind ?? (videoID == metaID ? "movie" : "series"))
        var paused: TraktPlayback?
        if let trakt, trakt.linked, let target { paused = await trakt.paused(target) }
        return ResumePoint.latest(local: store.entry(metaID), videoID: videoID, trakt: paused)
    }

    /// Dónde ibas según este teléfono, sin preguntar a Trakt (S4: lo que se usa si Trakt tarda o con un archivo descargado).
    public nonisolated func localResumePoint(metaID: String, videoID: String) -> ResumePoint {
        ResumePoint.latest(local: store.entry(metaID), videoID: videoID, trakt: nil)
    }

    // MARK: lo que ves
    /// `scrobbleToTrakt: false` para Infuse, que ya avisa a Trakt con su propia conexión (así no se duplica).
    @discardableResult
    public func report(_ event: ProgressEvent, phase: PlaybackPhase, scrobbleToTrakt: Bool = true) async -> ReportOutcome {
        var event = event
        if case .stopped(let finished) = phase { event.finished = finished || event.finished }
        var outcome = ReportOutcome()
        let final: Bool = { if case .stopped = phase { return true }; return false }()
        // Se abrió y se cerró sin ver nada: no se toca lo tuyo (salvo que se haya dicho que se terminó).
        // Un guardado de cada 15 s con casi nada visto tampoco (`saveEvery`): si no, abrirlo un momento ya lo metía.
        let trivial = (final || phase == .tick) && !event.finished && event.watched < PlaybackRules.minWatchedToSave && event.position < PlaybackRules.minPositionToSave
        // Primero el teléfono (así Trakt, al contestar, ya encuentra el título y lo marca como «mandado desde aquí»).
        if phase != .started && !trivial {
            journeySignals.record(event, stopped: final)
            await saveLocally(event); outcome.saved = true; await savedLocally(event)
        }
        if scrobbleToTrakt { await scrobble(event, phase) }
        return outcome
    }

    /// El avance en el teléfono. Terminado: queda visto y la serie pasa al siguiente episodio (el de Cinemeta, ya emitido).
    /// De un canal o la ruleta (V2): lo de a medias se guarda para retomarlo, pero terminado no mueve tu orden
    /// (`LibraryEntry+Channel.swift`), salvo que el canal haya puesto justo el episodio que te tocaba.
    func saveLocally(_ event: ProgressEvent) async {
        let position = LibraryRules.finite(event.position), duration = LibraryRules.finite(event.duration)
        let done = event.finished || LibraryRules.finished(position: position, duration: duration, kind: event.kind)
        let existing = store.entry(event.metaID)
        // Un especial (temporada 0) de una serie que ya llevas es un desvío, como el canal: verlo no mueve dónde vas. Antes
        // tu «Sigue T2 E5» pasaba al especial y, terminado, la serie salía de Seguir viendo (revisión del 30 nov 2026).
        let special = event.kind == "series" && LibraryRules.isSpecial(event.videoID) && existing?.videoID != nil
        let channel = (event.channel || special) && event.kind == "series" && !(existing?.isYourTurn(event.videoID) ?? false)
        if channel { channelSeconds[event.videoID, default: 0] += event.watched }
        let channelWatched = channelSeconds[event.videoID] ?? 0
        // Zapear un canal de una serie que no tienes no la mete en tu biblioteca.
        if channel, existing == nil, !done, channelWatched < LibraryEntry.channelMinWatched { return }
        var next: String?
        if done, !channel, event.kind == "series", let info = try? await cinemeta.meta(kind: event.kind, id: event.metaID) {
            next = CinemetaParsing.nextEpisode(info, after: event.videoID, now: event.at)
        }
        store.update(event.metaID, make: { LibraryMerge.make(event.metaID, kind: event.kind, name: event.originalTitle) }) { e in
            if e.name.isEmpty { e.name = event.originalTitle }
            if channel {
                if done { e.channelFinished(videoID: event.videoID, at: event.at) }
                else { e.channelProgress(videoID: event.videoID, position: position, duration: duration, watched: channelWatched, at: event.at) }
                return
            }
            if done { e.finish(videoID: event.videoID, next: next, at: event.at); return }
            if e.isChannelEpisode(event.videoID) {   // retomaste (desde la ficha) uno del canal a medias: sigue siendo del canal
                e.channelProgress(videoID: event.videoID, position: position, duration: duration, watched: 0, at: event.at); return
            }
            e.detour = nil   // otro episodio, en tu orden: los del canal se olvidan
            e.videoID = event.videoID; e.position = position; e.duration = duration; e.fraction = nil
            e.nextUp = false; e.hiddenAt = nil; e.updatedAt = event.at
        }
        announceChange()
    }

    nonisolated func announceChange() { NotificationCenter.default.post(name: LocalLibrary.changed, object: nil) }

    // MARK: Trakt
    private func scrobble(_ event: ProgressEvent, _ phase: PlaybackPhase) async {
        guard let trakt, trakt.linked else { return }
        guard let target = TraktTarget(videoID: event.videoID, kind: event.kind) else {
            // Sin IMDb (un complemento con sus propios ids) Trakt no lo reconoce: se dice una vez, al empezar, en vez de callar.
            if case .started = phase { scrobbleLog?.recordFailure("«\(Self.scrobbleTitle(event))» no tiene ficha de IMDb: Trakt no lo puede registrar.") }
            return
        }
        guard event.duration > 0 else { return }
        let now = clock()
        switch phase {
        case .started:
            afterBackup.remove(event.videoID)
            await send(.start, event, target)
        case .tick:
            // Respaldo cada 5 minutos: `start` y, 2 s después, `pause` (una entrada nueva con la hora de ahora). Una pausa sola
            // no mueve `paused_at` y otro aparato la creería vieja.
            guard now.timeIntervalSince(lastTraktWrite[event.videoID] ?? now) >= TraktProgressRule.backupEvery else {
                if lastTraktWrite[event.videoID] == nil { lastTraktWrite[event.videoID] = now }
                return
            }
            await checkpoint(event, target)
        case .paused, .background:
            await restartAfterBackup(event, target)
            await send(.pause, event, target)
        case .stopped:
            await restartAfterBackup(event, target)
            lastTraktWrite[event.videoID] = nil
            await send(.stop, event, target)
        }
    }

    /// Después de un respaldo Trakt cree que está en pausa: un `start` (y 2 s) para que la pausa o el cierre cuenten como nuevos.
    private func restartAfterBackup(_ event: ProgressEvent, _ target: TraktTarget) async {
        guard afterBackup.remove(event.videoID) != nil else { return }
        if await send(.start, event, target) { await sleep(TraktProgressRule.backupGap) }
    }

    /// `start` + 2 s + `pause`, con el avance real (con su tope). Sin red, tu avance queda en la cola.
    func checkpoint(_ event: ProgressEvent, _ target: TraktTarget) async {
        do { try await sendCheckpoint(event, target) }
        catch let error as TraktError { scrobbleLog?.recordFailure(error.description); if TraktQueue.retry(error) { queue(progress: event) } }
        catch { scrobbleLog?.recordFailure("\(error)") }
    }

    /// Lo mismo, lanzando el error (la cola decide si lo reintenta).
    /// Sin Trakt no se da por mandado: lanza (se reintenta), nunca regresa como si hubiera llegado.
    func sendCheckpoint(_ event: ProgressEvent, _ target: TraktTarget) async throws {
        guard let trakt, trakt.linked else { throw TraktError.auth("Trakt sin conectar") }
        guard let percent = TraktProgressRule.percent(.pause, position: event.position, duration: event.duration, kind: event.kind, finished: event.finished) else { return }
        lastTraktWrite[event.videoID] = clock()
        try await trakt.scrobble(.start, target, progress: percent)
        await sleep(TraktProgressRule.backupGap)
        let result = try await trakt.scrobble(.pause, target, progress: percent)
        if result != .ignored { scrobbleLog?.recordSent(title: Self.scrobbleTitle(event), action: .pause, at: clock()) }
        afterBackup.insert(event.videoID)
        markPushed(event.metaID)
    }

    /// Un aviso a Trakt con las reglas de `TraktProgressRule`. Devuelve si llegó.
    @discardableResult
    private func send(_ action: ScrobbleAction, _ event: ProgressEvent, _ target: TraktTarget) async -> Bool {
        guard let trakt else { return false }
        let done = TraktProgressRule.done(position: event.position, duration: event.duration, kind: event.kind, finished: event.finished)
        guard let percent = TraktProgressRule.percent(action, position: event.position, duration: event.duration, kind: event.kind, finished: event.finished) else { return true }
        lastTraktWrite[event.videoID] = clock()
        do {
            let result = try await trakt.scrobble(action, target, progress: percent)
            // 409 = ya estaba registrado: no es un error. Menos de 1 % (422) no cuenta como aviso.
            if result != .ignored { scrobbleLog?.recordSent(title: Self.scrobbleTitle(event), action: action, at: clock()) }
            if action != .start { markPushed(event.metaID) }
            return true
        } catch let error as TraktError {
            scrobbleLog?.recordFailure(error.description)
            guard TraktQueue.retry(error), action != .start else { return false }
            // Sin conexión: lo visto se sube después con su fecha real; tu avance, solo si Trakt no tiene uno más nuevo.
            if action == .stop && done { enqueue(trakt: .init(target: target, at: event.at)) } else { queue(progress: event) }
            return false
        } catch {
            scrobbleLog?.recordFailure("\(error)")
            return false
        }
    }

    /// Este teléfono le acaba de mandar su avance a Trakt: lo que Trakt devuelva en un rato es el mismo, no algo nuevo.
    func markPushed(_ metaID: String) {
        let now = clock().timeIntervalSince1970
        guard store.entry(metaID) != nil else { return }
        store.update(metaID, make: { LibraryEntry(metaID: metaID, kind: "movie", name: "") }) { $0.pushedAt = now }
    }

    /// «The Office T2 · E5» o «Dune»: cómo se dice lo último que se mandó.
    static func scrobbleTitle(_ event: ProgressEvent) -> String {
        guard event.kind == "series", let target = TraktTarget(videoID: event.videoID, kind: "series"),
              let season = target.season, let episode = target.episode else { return event.originalTitle }
        return "\(event.originalTitle) T\(season) · E\(episode)"
    }

    func enqueue(trakt item: PendingWork.TraktWatched) {
        pending.update { work in
            // El mismo título cerrado dos veces sin red es UN visionado, no dos.
            work.traktWatched.removeAll { $0.target == item.target && abs($0.at - item.at) < 12 * 3600 }
            work.traktWatched.append(item)
        }
    }

    /// Tu avance para Trakt, en la cola: solo el último de cada video cuenta.
    func queue(progress event: ProgressEvent) {
        pending.update { work in
            work.traktProgress.removeAll { $0.videoID == event.videoID }
            work.traktProgress.append(event)
        }
    }
}
