import Foundation
import OrbitalCore

/// Saltar la intro o el resumen (IntroDB), la cuenta de «Siguiente episodio» y pasar al que sigue.
extension PlayerModel {
    // MARK: intro y siguiente episodio
    func loadSegmentsIfNeeded() {
        guard let videoID = request?.videoID, segmentsFor != videoID else { return }
        segmentsFor = videoID
        segments = nil
        guard let fetch = skipSegments else { return }   // sin quien los dé: no hay tramos que saltar
        Task { [weak self] in
            // Un tropiezo de red (o el límite de 6 s) no deja el video sin «Saltar intro»: se pide otra vez antes de rendirse.
            var found = await fetch(videoID)
            let wait = self?.segmentRetryWait
            for delay in self?.segmentRetryDelays ?? [] where found == nil {
                await wait?(delay)
                guard let self, self.request?.videoID == videoID, self.phase != .closed else { return }
                found = await fetch(videoID)
            }
            guard let self, self.request?.videoID == videoID else { return }
            // Sin marcas: la próxima carga del mismo video (otra fuente, volver a abrirlo) las vuelve a pedir.
            if found == nil { self.segmentsFor = nil; Self.note("saltar intro: sin marcas para \(videoID)"); return }
            self.segments = found
            Self.note("saltar intro: marcas \(Self.describe(found))")
            // El botón sale en cuanto llegan, sin esperar al siguiente aviso del motor (en pausa no llega ninguno).
            if self.playbackSettled { self.updateSkipIntro(self.snapshot) }
        }
    }

    /// «Saltar intro» / «Saltar resumen»: primero los capítulos del archivo; si no los trae, las marcas de la comunidad.
    func updateSkipIntro(_ s: EngineSnapshot) {
        defer { skipFloats = skipIntroTo != nil && skipIntroTo == skipFloatEnd && s.position < skipFloatUntil }
        if demoPinned { return }
        // Un salto atrás que no pediste es el motor rearmándose (al sumar un subtítulo de internet pasa un momento por 0:00), no
        // donde vas: como al volver a la app, hasta que la posición regresa a donde ibas no hay botón (Fernando, 29 nov 2026:
        // «Saltar resumen» a la mitad de un episodio de Los Anillos de Poder, cuyo resumen va del 0:00 al 2:27).
        // Un salto que pediste tú (la barra, ±10): hasta que el motor llega, los cuadros de antes no cuentan como «tu posición».
        if let wanted = skipUserTarget {
            if abs(s.position - wanted) <= Self.skipAnchorTolerance { skipUserTarget = nil; skipLastPosition = s.position } else { skipLastPosition = nil }
        } else {
            if skipAnchor == nil, let last = skipLastPosition, s.position < last - Self.skipAnchorTolerance { skipAnchor = last }
            skipLastPosition = s.position
        }
        // Cargando o rearmando al volver de segundo plano, la posición pasa un momento por 0 (o por el inicio): ahí no
        // aplica (salía «Saltar intro» a media película al regresar a la app).
        // Y hasta que el video corre de verdad (`playbackSettled`, lo mismo que quita la carga del botón grande): el motor dice
        // «suena» con casi nada en el búfer y el botón salía con el video aún cargando (30 oct).
        // Tampoco mientras el video se llena o espera a arrancar tras un salto (la carga del botón grande): «Saltar intro» con
        // el video aún cargando no tiene qué saltar (Fernando, 12 nov 2026: «que no salga hasta que ya esté cargada la serie»).
        let loadingNow = s.state == .loading || s.state == .buffering || awaitingPlayback || phase == .preparing || !hasPlayed
        if loadingNow || !playbackSettled || reconnecting || backgrounded || restoringQuietly { skipIntroTo = nil; return }
        // De vuelta a la app, el motor rearmado dice un momento 0:00 y luego, en pausa, ya no avisa: el botón salía con la intro
        // ya pasada y se quedaba (31 oct). Hasta que la posición coincide con donde ibas, no hay botón.
        if let anchor = skipAnchor {
            let stale = s.state == .playing && (skipAnchorAt.map { clock().timeIntervalSince($0) >= Self.skipAnchorLimit } ?? true)
            if stale { skipAnchor = nil }
            else {
                guard abs(s.position - anchor) <= Self.skipAnchorTolerance else { skipIntroTo = nil; return }
                if s.state == .playing { skipAnchor = nil }   // ya corre desde ahí: de aquí en adelante la posición es de verdad
            }
        }
        // Lo tocaste y el salto va en camino: mientras el motor siga en la intro no se vuelve a ofrecer (en 4K el salto tarda
        // un momento y el botón regresaba, como si no hubiera hecho nada; Fernando, 3 dic 2026, Los Anillos de Poder).
        if let pressed = skipPressedTo {
            if s.position >= pressed - Self.skipAnchorTolerance || skipUserTarget == nil || skipUserTarget != pressed { skipPressedTo = nil }
            else { skipIntroTo = nil; return }
        }
        let sorted = s.chapters.sorted { $0.time < $1.time }
        for (i, chapter) in sorted.enumerated() where PlaybackRules.chapterKind(chapter.title) == .intro {
            let end = i + 1 < sorted.count ? sorted[i + 1].time : s.duration
            if s.position >= chapter.time && s.position < end - 1 { skipKind = .intro; skipIntroTo = end; skipStart = chapter.time; return }
        }
        for (kind, range) in [(SkipKind.recap, segments?.recap), (.intro, segments?.intro)] {
            if let range, s.position >= range.lowerBound, s.position < range.upperBound - 1 {
                if skipIntroTo != range.upperBound { Self.note("saltar \(kind == .recap ? "resumen" : "intro"): ofrecido en \(Int(s.position)) s → \(Int(range.upperBound)) s") }
                skipKind = kind; skipIntroTo = range.upperBound; skipStart = range.lowerBound; return
            }
        }
        skipIntroTo = nil
    }

    /// Lo que IntroDB dio, para la bitácora («intro 338–413 · resumen 6–205»).
    static func describe(_ s: SkipSegments?) -> String {
        guard let s else { return "ninguna" }
        let parts = [("intro", s.intro), ("resumen", s.recap), ("créditos", s.credits)].compactMap { name, r in
            r.map { "\(name) \(Int($0.lowerBound))–\(Int($0.upperBound))" }
        }
        return parts.isEmpty ? "ninguna" : parts.joined(separator: " · ")
    }

    /// Cuántos segundos de video se queda «Saltar intro» solo en pantalla (Fernando, 5 dic 2026: «que solamente dure en
    /// pantalla unos segundos y después desaparezca»). Un tropiezo de carga a media intro no vuelve a empezar la cuenta: es
    /// por tramo (su final), no por cada vez que el botón regresa.
    public static let skipFloatSeconds: Double = 8

    func startSkipFloat() {
        guard let end = skipIntroTo, end != skipFloatEnd else { return }
        skipFloatEnd = end
        skipFloatUntil = snapshot.position + Self.skipFloatSeconds
        skipFloats = true
    }

    /// Cuánto puede seguir puesta el ancla de «volver a la app» con el video ya sonando.
    static let skipAnchorLimit: TimeInterval = 8

    /// Cuánto de la intro (o del resumen) ya pasó, de 0 a 1: la raya del botón.
    /// Cuántos segundos dura el tramo que se salta (para que el botón se llene de corrido entre un aviso y otro del motor).
    public var skipSpan: Double? {
        guard let end = skipIntroTo, let start = skipStart, end > start else { return nil }
        return end - start
    }

    public var skipProgress: Double {
        guard let end = skipIntroTo, let start = skipStart, end > start else { return 0 }
        return min(1, max(0, (snapshot.position - start) / (end - start)))
    }

    /// Qué tanto puede diferir la posición del motor rearmado de donde ibas (cae en el cuadro clave anterior).
    static let skipAnchorTolerance: Double = 5

    public func skipIntro() async {
        guard let target = skipIntroTo else { return }
        Self.note("saltar intro: tocado en \(Int(snapshot.position)) s → \(Int(target)) s")
        skipIntroTo = nil   // se va en cuanto lo tocas (antes se quedaba hasta que el salto terminaba)
        skipPressedTo = target
        await seek(to: target)
    }

    func nextEpisodeIDIgnoringLocal() -> String? {
        guard let request, request.kind == "series", let meta = request.meta else { return nil }
        return CinemetaParsing.nextEpisode(meta, after: request.videoID)
    }

    /// El siguiente episodio. Viendo un archivo descargado solo cuenta si el siguiente también está descargado.
    func nextEpisodeID() -> String? {
        guard let next = nextEpisodeIDIgnoringLocal() else { return nil }
        if request?.localFile != nil && nextLocal == nil { return nil }
        return next
    }

    func evaluateUpNext(_ s: EngineSnapshot, now: Date) async {
        if demoPinned { return }
        // El que sigue ya se calculó al abrir (`nextUp`): leer los episodios de la ficha en cada aviso del motor (10 por segundo)
        // recorría la serie entera cada vez (cientos de episodios en Los Simpson) en el hilo principal.
        guard let next = nextUp?.videoID, s.duration > 0, let request else { return }
        let remaining = s.duration - s.position
        if remaining <= PlaybackRules.upNextLookahead && !preloadedNext && request.localFile == nil {
            preloadedNext = true  // que al llegar el momento ya esté buscada la fuente
            let prefs = titlePrefs.languages(for: request.metaID, settings: settings.value, onCellular: onCellular()).prefs
            let finder = finder
            // Y si no arranca al instante, se le pide ya a Real-Debrid (R8, R9-B: 3 min antes del final, como la TV).
            Task { [weak self] in
                let found = try? await finder.find(kind: request.kind, videoID: next, prefs: prefs)
                if let found { await self?.rememberNextSources(next, found) }
                await self?.requestNextIfNeeded(next, found: found, remaining: remaining, prefs: prefs)
            }
        }
        let current = s.chapters.sorted { $0.time < $1.time }.last { $0.time <= s.position }
        // «Opening Credits» al principio no son los créditos del final: solo cuentan en la segunda mitad.
        // Los créditos: por capítulo del archivo o por la marca de la comunidad (IntroDB).
        let inCredits = ((current.map { PlaybackRules.chapterKind($0.title) == .credits } ?? false) || (segments?.credits.map { s.position >= $0.lowerBound } ?? false))
            && s.position > s.duration / 2
        let near = PlaybackRules.shouldShowUpNext(position: s.position, duration: s.duration, inCredits: inCredits)
        if upNext == nil && !upNextDismissed && near {
            let (label, title) = episodeText(next)
            let downloading = nextDownloading(next)
            // Real-Debrid lo está bajando: no cuenta hacia atrás (no hay qué poner todavía).
            upNextDeadline = downloading == nil ? now.addingTimeInterval(PlaybackRules.upNextCountdown) : nil
            upNext = UpNext(videoID: next, label: label, title: title, secondsLeft: downloading == nil ? Int(PlaybackRules.upNextCountdown) : 0,
                            thumbnail: episodeThumbnail(next), downloading: downloading)
            if downloading == nil { warmNextEpisode(next) }
        } else if var card = upNext, card.downloading != nil, card.downloading != nextDownloading(card.videoID) {
            card.downloading = nextDownloading(card.videoID)   // cuánto lleva, al día (o ya está: vuelve la cuenta atrás)
            if card.downloading == nil { upNextDeadline = now.addingTimeInterval(PlaybackRules.upNextCountdown); card.secondsLeft = Int(PlaybackRules.upNextCountdown) }
            upNext = card
        } else if upNext != nil && !near && remaining > PlaybackRules.upNextAt + 5 {
            upNext = nil; upNextDeadline = nil          // retrocediste lejos del final: la tarjeta ya no aplica
        }
    }

    func rememberNextSources(_ next: String, _ found: [Source]) {
        guard nextUp?.videoID == next else { return }
        nextSources = (next, found)
        if upNext?.videoID == next, upNext?.downloading == nil { warmNextEpisode(next) }   // la tarjeta salió antes que la búsqueda
    }

    /// S7 (6 dic): con la tarjeta «Siguiente episodio» en pantalla, se resuelve el enlace de la versión que va a sonar y se bajan
    /// sus primeros MB (lo mismo que hace la ficha, `StreamWarmup`; solo con Wi-Fi, lo cuida `EnginePrewarm`). Una vez por episodio.
    func warmNextEpisode(_ next: String) {
        guard warmedNext != next, let request, request.localFile == nil, let sources = nextSources, sources.videoID == next else { return }
        let resume = titlePrefs.resumeChoice(metaID: request.metaID, videoID: next)?.source
        let family = titlePrefs.lastChoice(metaID: request.metaID)?.binge
        guard let (url, parallel) = Self.nextToWarm(sources.found, resume: resume, family: family) else { return }
        warmedNext = next
        if StreamWarmup.warm(url, parallel: parallel) { Self.note("siguiente episodio: calentando su principio") }
    }

    /// Qué enlace calentar del siguiente episodio: la versión que elegiría el reproductor, solo si arranca al instante.
    static func nextToWarm(_ found: [Source], resume: String?, family: String?) -> (URL, Bool)? {
        guard let ready = SourcesModel.toPlay(found, resume: resume, family: family), ready.instant, let url = ready.playbackURL else { return nil }
        return (url, ready.resolution == "4K")
    }

    /// Si el siguiente no arranca al instante y «Pedir solo el siguiente episodio» está prendido, se le pide a Real-Debrid
    /// (R8). Uno solo por video.
    func requestNextIfNeeded(_ next: String, found: [Source]?, remaining: TimeInterval, prefs: Preferences) async {
        guard let found, let requests = debridRequests, let request, request.videoID != next, rd.requestedNext != next, requests.canRequest else { return }
        let already = requests.request(metaID: request.metaID, videoID: next)?.state.isActive ?? false
        guard PlaybackRules.shouldRequestNext(remaining: remaining, enabled: settings.value.autoRequestNextEpisode,
                                              nextHasInstant: found.contains(where: \.instant), alreadyRequested: already) else { return }
        rd.requestedNext = next
        let pending = found.first { !$0.instant }
        let numbers = episodeNumbers(next)
        _ = await requests.request(kind: request.kind, metaID: request.metaID, videoID: next, title: request.displayTitle,
                                   season: numbers?.season, episode: numbers?.episode, prefs: prefs, preferred: pending?.torrent,
                                   language: pending.flatMap { Streams.playingLanguage($0, prefs)?.code },
                                   release: pending.flatMap { $0.release.isEmpty ? nil : $0.release })
    }

    /// Cuánto lleva el siguiente episodio en Real-Debrid, si se pidió y sigue en camino.
    func nextDownloading(_ next: String) -> Int? {
        guard let request, let found = debridRequests?.request(metaID: request.metaID, videoID: next), found.state.isActive else { return nil }
        return found.percent
    }

    public func useLocalizedMeta(_ meta: JSON, for videoID: String) {
        guard request?.videoID == videoID else { return }
        localizedMeta = meta
    }

    public func episodeText(_ videoID: String) -> (String, String) {
        guard let found = indexedEpisodes()[videoID] else { return ("", "") }
        return (found.label, found.title)
    }

    public func episodeThumbnail(_ videoID: String) -> String? { indexedEpisodes()[videoID]?.thumbnail }

    /// Arma el índice de episodios la primera vez que se pide tras llegar la ficha (o su traducción).
    private func indexedEpisodes() -> [String: (label: String, title: String, thumbnail: String?)] {
        if let episodeIndex { return episodeIndex }
        var index: [String: (label: String, title: String, thumbnail: String?)] = [:]
        if let meta = localizedMeta ?? request?.meta {
            for season in CinemetaParsing.seasons(meta) {
                for ep in season.episodes where index[ep.id] == nil { index[ep.id] = (episodeLabel(season.season, ep.episode), ep.title, nil) }
            }
        }
        // La imagen sale de la ficha original (la traducida no siempre la trae), como antes.
        if let meta = request?.meta {
            for season in CinemetaParsing.seasons(meta) {
                for ep in season.episodes {
                    if var found = index[ep.id] { if found.thumbnail == nil { found.thumbnail = ep.thumbnail; index[ep.id] = found } }
                    else { index[ep.id] = ("", "", ep.thumbnail) }
                }
            }
        }
        episodeIndex = index
        return index
    }

    #if DEBUG

    /// Solo para el modo demostración: pone el reproductor en un estado difícil de alcanzar en el simulador
    /// («skip-intro», «error», «upnext», «still-watching»).
    public func demoState(_ kind: String) {
        demoPinned = true
        switch kind {
        case "skip-intro": skipKind = .intro; skipIntroTo = snapshot.position + 60; skipStart = snapshot.position - 30
        case "error": fail("No pude abrir este video. La versión dejó de responder.", .sourceDied)
        case "no-sources": fail("No hay versiones en Real-Debrid para este título.", .noSources)
        case "upnext", "upnext-rd":
            guard let next = nextEpisodeIDIgnoringLocal() else { return }
            let (label, title) = episodeText(next)
            upNextDeadline = nil   // que no avance solo mientras se captura
            upNext = UpNext(videoID: next, label: label, title: title, secondsLeft: kind == "upnext" ? Int(PlaybackRules.upNextCountdown) - 3 : 0,
                            thumbnail: episodeThumbnail(next), downloading: kind == "upnext" ? nil : 63)
        case "still-watching":   // «¿Sigues viendo?» como tras tres episodios seguidos: en pausa, esperando la respuesta
            stillWatchingPrompt = true; upNextDeadline = nil
            Task { await engine.pause() }
        case "not-in-debrid": fail("Todavía no está en la nube.", .noSources); rd.lookupCause = (.notInDebrid(language: wantedLanguage.isEmpty ? "es-419" : wantedLanguage), nil)
        default: break
        }
    }

    #endif

    /// Pone otro episodio de la serie: desde «Episodios» o «Siguiente». El que dejas queda guardado donde ibas (visto si pasaste
    /// del 90 %) y el nuevo empieza desde el principio. Viendo un archivo descargado, solo otro descargado.
    public func playEpisode(_ videoID: String) async {
        guard !advancing, !closing, phase != .closed, let base = request, base.kind == "series", videoID != base.videoID else { return }
        userTouched()
        var local: LocalEpisode?
        if base.localFile != nil {
            guard let found = await findLocalEpisode(base.metaID, videoID) else { return }
            local = found
        }
        advancing = true
        upNext = nil; upNextDeadline = nil
        let task = Task { [weak self] in
            guard let self else { return }
            // El que dejas se calla ya y se guarda aparte: el elegido empieza a cargar sin esperar a la red (antes seguía sonando
            // el anterior mientras se guardaba en Stremio y Trakt).
            await engine.pause()
            let watched = LibraryRules.finished(position: snapshot.position, duration: snapshot.duration, kind: base.kind)
            if !finalReported { sendReport(.stopped(finished: watched)) }
            guard !closing, phase != .closed else { advancing = false; return }
            rememberChoice(anyTime: true)   // tus subtítulos del primer minuto también pasan al siguiente (13 dic 2026)
            var next = base
            next.videoID = videoID; next.fromStart = true; next.binge = source?.binge
            next.sourceIndex = nil; next.sourceKey = nil; next.ownIndex = nil   // la versión elegida era de este episodio
            next.audioLanguage = nil   // «Solo este episodio»: el siguiente vuelve al idioma de la serie
            let (label, title) = episodeText(videoID)
            next.episodeLabel = title.isEmpty ? label : "\(label) · \(title)"
            if let local { next.localFile = local.file; next.localSubtitles = local.subtitles; next.savedSubtitles = local.saved }
            advancing = false
            await begin(next)
        }
        transition = task
        await task.value
    }

    /// De estos episodios, cuáles se pueden poner ahora: todos, salvo viendo un archivo descargado (entonces solo los bajados).
    public func playableEpisodes(_ ids: [String]) async -> Set<String> {
        guard let request, request.localFile != nil else { return Set(ids) }
        var out = Set<String>()
        for id in ids where await findLocalEpisode(request.metaID, id) != nil { out.insert(id) }
        return out
    }

    public func cancelUpNext() { userTouched(); upNext = nil; upNextDeadline = nil; upNextDismissed = true }

    public func playNextNow() async { userTouched(); await advance(auto: false)?.value }

    public func confirmStillWatching() async {
        userTouched(); stillWatchingPrompt = false
        await advance(auto: false)?.value
    }

    /// Pasa al siguiente episodio. Es una sola transición a la vez (un «Ver ahora» y la cuenta atrás no la duplican) y corre aparte:
    /// quien la pide (el escucha del motor) no se queda esperando mientras se buscan las fuentes. Se puede esperar con `waitForTransition`.

    /// Pasa al siguiente episodio. Es una sola transición a la vez (un «Ver ahora» y la cuenta atrás no la duplican) y corre aparte:
    /// quien la pide (el escucha del motor) no se queda esperando mientras se buscan las fuentes. Se puede esperar con `waitForTransition`.
    @discardableResult
    func advance(auto: Bool) -> Task<Void, Never>? {
        guard !advancing, !closing, phase != .closed, let card = upNext, let request else { return transition }
        if auto && autoAdvances >= PlaybackRules.stillWatchingAfter {
            // Tres episodios seguidos sin tocar la pantalla: se pregunta antes de seguir (y lo visto ya queda guardado).
            stillWatchingPrompt = true; upNextDeadline = nil
            let saved = Task { if !finalReported { await report(.stopped(finished: true)) }; await engine.pause() }
            transition = saved
            return saved
        }
        advancing = true
        let task = Task { [weak self] in
            guard let self else { return }
            if snapshot.state != .ended { await engine.pause() }   // «Ver ahora» en los créditos: se calla ya
            if !finalReported { sendReport(.stopped(finished: true)) }   // aparte: el siguiente no espera a la red
            guard !closing, phase != .closed else { advancing = false; return }
            if request.localFile != nil, LibraryRules.finished(position: snapshot.position, duration: snapshot.duration, kind: request.kind) { onFinishedLocal?(request) }
            rememberChoice(anyTime: true)
            var next = request
            next.videoID = card.videoID; next.fromStart = true; next.binge = source?.binge
            next.sourceIndex = nil; next.sourceKey = nil; next.ownIndex = nil   // la versión elegida era de este episodio
            next.audioLanguage = nil   // «Solo este episodio»: el siguiente vuelve al idioma de la serie
            next.episodeLabel = card.title.isEmpty ? card.label : "\(card.label) · \(card.title)"   // si no, se queda el del episodio anterior
            if request.localFile != nil, let local = nextLocal { next.localFile = local.file; next.localSubtitles = local.subtitles; next.savedSubtitles = local.saved }
            if auto { autoAdvances += 1 }
            advancing = false
            await begin(next)
        }
        transition = task
        return task
    }

    /// Espera a que termine el cambio de episodio en curso (para las pruebas y para la vista).
    public func waitForTransition() async { await transition?.value; await pendingSave?.value }

    /// Un «final» a más de 90 s del final de verdad es la conexión que se cortó, no el episodio visto (como `CUT_MARGIN` en la consola).
    static let cutMargin = 90.0

    var endIsReal: Bool { snapshot.duration <= 0 || snapshot.position >= snapshot.duration - Self.cutMargin }

    func finishAndAdvance() async {
        // El siguiente lo está bajando Real-Debrid: no hay qué poner; se cierra como al final de una película (llega el aviso).
        let nextDownloading = upNext?.downloading != nil
        if nextEpisodeID() != nil && !upNextDismissed && !stillWatchingPrompt && !nextDownloading {
            if upNext == nil, let next = nextEpisodeID() { let (l, t) = episodeText(next); upNext = UpNext(videoID: next, label: l, title: t, secondsLeft: 0) }
            advance(auto: true)
        } else {
            if !finalReported { await report(.stopped(finished: endIsReal)) }
            phase = .closed
            await engine.stop()
        }
    }
}

extension PlayerModel.Phase {
    /// La pantalla de un error o de un pedido está abierta (IOS-16: la tarjeta del siguiente episodio no va encima).
    public var isFailed: Bool { if case .failed = self { return true }; return false }
}
