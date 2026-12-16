import Foundation
import OrbitalCore

/// Volver de segundo plano: rearmar el video donde iba (o seguir si nunca se soltó) y qué hacer si el motor no puede.
extension PlayerModel {
    // MARK: volver de segundo plano
    static let foregroundStallSeconds: TimeInterval = 8
    /// El motor está rearmando el video en el mismo punto (lo dice «cargando»): se le da este rato más antes de pedirlo de nuevo.
    static let foregroundRearmSeconds: TimeInterval = 12
    /// El reloj corre cada segundo mientras la app vive: un hueco así de largo estando fuera es que iOS la congeló.
    static let frozenGapSeconds: TimeInterval = 5

    func noteIfFrozenAway(now: Date) {
        guard inBackground, !frozenAway, let last = lastTick, now.timeIntervalSince(last) >= Self.frozenGapSeconds else { return }
        frozenAway = true
    }

    /// Ya sonaba y se detuvo a esperar datos (Real-Debrid o la red se atoraron): pasado este tiempo se pide otra vez en el mismo
    /// punto. Antes se quedaba cargando para siempre; si la nueva petición tampoco arranca, su plazo prueba otra versión.
    static let bufferingStallSeconds: TimeInterval = 20

    func checkBufferingStall(now: Date) async {
        guard hasPlayed, phase == .playing, snapshot.state == .buffering || snapshot.state == .loading, acceptingSnapshots, !retrying, !reconnecting,
              foregroundCheck == nil, playRequest == nil, !closing else { bufferingSince = nil; return }
        guard let since = bufferingSince else { bufferingSince = now; return }
        guard now.timeIntervalSince(since) >= Self.bufferingStallSeconds else { return }
        bufferingSince = nil
        if await stalledWaitSwitches(now: now) { return }   // SL-1: era la espera de más: otra versión, no la misma otra vez
        Self.note("en búfer \(Int(now.timeIntervalSince(since))) s en \(Int(snapshot.position)) s: se pide otra vez · \(engine.playbackDiagnostics)")
        startReload(at: snapshot.position, resume: true)
    }

    /// La app pasó a segundo plano de verdad (no solo el Centro de control): se recuerda si iba sonando.
    public func appDidEnterBackgroundFully() {
        guard !closing else { return }
        inBackground = true; backgroundAt = clock(); backgroundNudged = false
        guard hasPlayed, phase == .playing, !closing else { return }
        backgrounded = true
        resumeOnForeground = snapshot.state == .playing || snapshot.state == .buffering
        backgroundPosition = snapshot.position   // al volver, el motor ya soltó el video y dice 0: este es el punto de verdad
        Self.note("a segundo plano en \(Int(backgroundPosition)) s")
    }

    /// De vuelta al frente: el motor rearma su video (lo soltó en segundo plano); si no puede, o si el video no vuelve a
    /// avanzar, se vuelve a pedir la misma fuente en el mismo punto (con enlace nuevo si el de Real-Debrid caducó).
    public func appDidBecomeActive() async {
        let away = backgroundAt.map { max(0, clock().timeIntervalSince($0)) } ?? 0
        let wasAway = inBackground
        if wasAway { noteIfFrozenAway(now: clock()) }   // antes de soltar `inBackground`: el reloj puede no haber corrido aún
        let frozen = frozenAway
        inBackground = false; backgroundAt = nil; frozenAway = false; backgroundNudged = false
        if wasAway, !closing {
            // El tiempo fuera no cuenta contra la versión: el plazo de arranque corre desde que vuelves.
            if let deadline = startupDeadline { startupDeadline = deadline.addingTimeInterval(away) }
            if let check = foregroundCheck { foregroundCheck = (check.deadline.addingTimeInterval(away), check.position) }
            // Tampoco contra el play que tocaste justo antes de salir: su plazo corre desde que vuelves (8 dic 2026, compilación
            // 3368: play al volver, 4 s y otra vez fuera; el plazo se cumplió estando fuera y al regresar se pidió la película
            // entera otra vez, con la pantalla de carga).
            if let request = playRequest { playRequest = (request.at.addingTimeInterval(away), request.position) }
            bufferingSince = nil
            if let recovery = pendingRecovery {
                pendingRecovery = nil; backgrounded = false; foregroundPending = false
                switch recovery {
                case .reload(let position, let resume): startReload(at: position, resume: resume, returning: true)
                case .anotherSource(let why):
                    // Ya sonaba y se cortó estando fuera (iOS congela la app y corta sus conexiones): eso no dice nada de la
                    // versión. Se pide la misma en el mismo punto; solo lo que nunca llegó a sonar prueba otra.
                    if hasPlayed {
                        Self.note("al volver: se cortó estando fuera (\(stripURLs(why).prefix(60))); se pide la misma versión, sin tacharla")
                        startReload(at: max(snapshot.position, backgroundPosition, lastGoodPosition), resume: true, returning: true)
                    } else { _ = retryWithAnotherSource(why) }
                }
                return
            }
            // Una carga que no llegó a sonar y se quedó congelada fuera: se pide otra vez en el mismo punto, sin esperar el plazo.
            // Solo si de verdad estuviste fuera un rato: una salida de un segundo (el Centro de notificaciones, girar) no la
            // congela, y pedirla otra vez mataba la carga buena a media apertura y tachaba la versión (Fer, 5 dic 2026,
            // compilación 3201: «sigue pasando que cuando me salgo se vuelve a cargar»; la 4K pasó sola a una 1080p).
            if !backgrounded, !hasPlayed, phase == .preparing, acceptingSnapshots, !retrying, source != nil,
               away >= Self.foregroundStallSeconds {
                Self.note("la carga se quedó congelada \(Int(away)) s fuera: se pide otra vez en \(Int(loadTarget)) s")
                startReload(at: loadTarget, resume: true, returning: true)
                return
            }
        }
        guard backgrounded else { return }
        Self.note("de vuelta a la app (sonaba: \(resumeOnForeground)\(frozen ? ", la app estuvo congelada" : ""), \(Int(away)) s fuera)")
        // Volviste justo mientras se cambiaba de versión: todavía no hay qué rearmar. Se queda pendiente y se revisa en cuanto la
        // versión nueva esté lista (`tick`); antes se olvidaba y la pantalla quedaba negra con el play sin responder.
        if !closing, !acceptingSnapshots || retrying { foregroundPending = true; return }
        backgrounded = false
        guard hasPlayed, phase == .playing, !closing else { return }
        let resume = resumeOnForeground
        let position = max(snapshot.position, backgroundPosition)   // antes: el 0 del motor y se volvía a cargar desde el principio
        let mine = generation
        // Sin aviso al volver: casi siempre el video sigue donde estaba. Solo si de verdad hay que pedirlo otra vez
        // (el motor no pudo rearmarlo, o no avanzó en el plazo) se dice que está cargando.
        // El plazo corre desde antes de rearmar: si el motor se colgaba rearmando (un enlace caducado tras mucho rato fuera), nada
        // lo revisaba y cargaba para siempre.
        if resume { foregroundCheck = (clock().addingTimeInterval(Self.foregroundStallSeconds), position) }
        if position > 0 { skipAnchor = position }
        // En pausa, rearmar es cosa del motor: tú ves el cuadro donde ibas y el play, sin la ruedita. Si tocas play mientras,
        // entonces sí se enseña la carga (ya querías verlo) y suena en cuanto el video está listo.
        playWantedWhileRestoring = false
        restoringQuietly = !resume
        let restored = await engine.restoreAfterBackground(resume: resume, frozen: frozen)
        restoringQuietly = false
        let wanted = playWantedWhileRestoring
        playWantedWhileRestoring = false
        guard mine == generation, !closing else { return }
        if !restored { foregroundCheck = nil; return await reloadCurrentSource(at: position, resume: resume || wanted || playRequest != nil, returning: true) }
        // El motor terminó de rearmar en pausa y tocaste play mientras: suena sin otro toque. Aunque el aviso de «ya avanza»
        // haya borrado `playRequest` a media carga (antes se perdía y había que tocar dos veces).
        if !resume, wanted || playRequest != nil { await engine.play() }
        if hasPlayed { updateSkipIntro(snapshot) }   // en pausa el motor ya no avisa: el botón se decide con lo de ahora
    }

    /// El plazo tras volver: el video tenía que avanzar y no lo hizo (negro o congelado) → se pide de nuevo.
    func checkForegroundStall(now: Date) {
        guard let check = foregroundCheck, !retrying, !reconnecting else { return }
        if snapshot.state == .paused { foregroundCheck = nil; reconnecting = false; return }   // lo pausaste tú
        if snapshot.state == .playing, snapshot.position > check.position + 0.5 { foregroundCheck = nil; reconnecting = false; return }
        guard now >= check.deadline else { return }
        // El motor está rearmando el video ahí mismo (tras congelarse la app): pedirlo de nuevo ahora mataría ese rearmado a
        // medias. Se le da un rato más, una sola vez; si tampoco, entonces sí.
        if snapshot.state == .loading, !rearmExtended {
            rearmExtended = true
            foregroundCheck = (now.addingTimeInterval(Self.foregroundRearmSeconds), check.position)
            return
        }
        foregroundCheck = nil; rearmExtended = false
        Self.note("al volver: el video no avanzó en \(Int(Self.foregroundStallSeconds)) s, se pide de nuevo")
        startReload(at: max(check.position, snapshot.position, backgroundPosition), resume: true, returning: true)
    }

    /// Una carga por haber vuelto a la app que no abrió: se intenta una vez más la misma versión; si tampoco, se dice que se
    /// cortó y tú decides (reintentar). Nunca se tacha ni se pasa sola a otra: salir y volver no dice nada de la versión
    /// (Fer, 5 dic 2026, compilación 3201: la 4K pasó sola a una 1080p latina).
    func retrySameAfterReturn(_ why: String) -> Task<Void, Never>? {
        startupDeadline = nil
        guard !returnRetried else {
            returnReload = false; returnRetried = false
            Self.note("al volver: la misma versión no abrió dos veces (\(stripURLs(why).prefix(60))); no se tacha ni se cambia sola")
            generation += 1; acceptingSnapshots = false   // la carga colgada ya no cuenta: al soltarla no prueba otra versión
            let engine = engine
            Task { await engine.stop() }
            fail("No pude retomar el video. La versión dejó de responder.", .sourceDied)
            return nil
        }
        returnRetried = true
        Self.note("al volver: no abrió (\(stripURLs(why).prefix(60))); se intenta otra vez la misma versión, sin tacharla")
        let position = max(loadTarget, snapshot.position, backgroundPosition)
        let task = Task { [weak self] in await self?.reloadCurrentSource(at: position, resume: true, returning: true) ?? () }
        transition = task
        return task
    }

    /// Vuelve a abrir la fuente que sonaba en el mismo punto: la descarga, tu copia (enlace nuevo) o la de Real-Debrid
    /// (con la lista renovada si ya caducó). Si tampoco abre, se prueba otra fuente como en cualquier corte.
    /// Pide el video otra vez sin esperar a que cargue (para el reloj: él tiene que seguir revisando el plazo).
    func startReload(at position: Double, resume: Bool, returning: Bool = false) {
        if inBackground {
            // Suena con la pantalla apagada (el Duo cerrado) y se atoró: la app sigue viva, así que se intenta ahí mismo,
            // sin abrir el video otra vez (eso necesita la pantalla): pedir el mismo punto reabre la conexión y sigue con lo
            // bajado. Una sola vez; si tampoco avanza, se pide de nuevo al volver (10 dic 2026, Fer: «dale a lo no hecho»).
            if resume, resumeOnForeground, !frozenAway, !backgroundNudged {
                backgroundNudged = true
                Self.note("atorado con la pantalla apagada en \(Int(position)) s: se pide el mismo punto sin salir de segundo plano")
                playRequest = (clock(), position)   // si tampoco avanza, su plazo lo deja para cuando vuelvas
                let engine = engine
                Task { await engine.seek(to: position); await engine.play() }
                return
            }
            pendingRecovery = .reload(at: position, resume: resume); return   // al volver
        }
        transition = Task { [weak self] in await self?.reloadCurrentSource(at: position, resume: resume, returning: returning) }
    }

    /// `returning`: se pide por haber vuelto a la app (no porque fallara sonando); si no abre, no se tacha (`retrySameAfterReturn`).
    func reloadCurrentSource(at position: Double, resume: Bool, returning: Bool = false) async {
        guard let request, !closing else { return }
        if !returning { returnRetried = false }
        rememberChoice(anyTime: true)   // lo que pusiste en el primer minuto vuelve al rearmar (14 dic 2026)
        reconnecting = true
        generation += 1
        let mine = generation
        acceptingSnapshots = false
        var url: URL?
        if let file = request.localFile { url = file }
        else if let current = source {
            if request.ownCopy, !sourceChoices.contains(where: { $0.key == current.key }), let own = await ownSource?(request.videoID, current.index) {
                source = own; url = own.playbackURL
            } else {
                // Primero el mismo enlace, sin volver a buscar (Fernando, 3 dic 2026: «que si regresas se reproduzca de
                // inmediato»): casi siempre sigue sirviendo y, en 4K, así se reusa lo ya bajado. Si no abre, abajo se busca
                // de nuevo y se prueba la misma versión con enlace fresco antes de tacharla.
                let pick = sourceChoices.first(where: { $0.key == current.key }) ?? current
                source = pick; url = pick.playbackURL
            }
        }
        guard mine == generation, !closing else { return }
        if position > 0 { skipAnchor = position }
        await engine.stop()   // suelta lo que el motor estuviera abriendo (si se colgó, la carga nueva no queda detrás)
        guard mine == generation, !closing else { return }
        startLoading()
        returnReload = returning
        phase = .preparing
        restoringInPlace = !resume
        guard let url else { await retryWithAnotherSource()?.value; return }
        do {
            try await loadVideo(url, at: position)
            if !resume, mine == generation { await engine.pause() }
        } catch {
            guard mine == generation, !closing else { return }
            if await reloadWithFreshLink(at: position, resume: resume, generation: mine) { return }
            guard mine == generation else { return }
            await retryWithAnotherSource()?.value
        }
    }

    /// El enlace de antes ya no abrió: se buscan las versiones otra vez y se prueba la misma con su enlace nuevo.
    func reloadWithFreshLink(at position: Double, resume: Bool, generation mine: Int) async -> Bool {
        guard let request, request.localFile == nil, let current = source else { return false }
        let prefs = titlePrefs.languages(for: request.metaID, settings: settings.value, onCellular: onCellular()).prefs
        guard let fresh = try? await finder.find(kind: request.kind, videoID: request.videoID, prefs: prefs, fresh: true),
              mine == generation, !closing, let pick = fresh.first(where: { $0.key == current.key }),
              let url = pick.playbackURL, url != current.playbackURL else { return false }
        sourceChoices = fresh; choicesAt = clock()
        source = pick
        // La elegiste tú: en la lista nueva tiene otro número (la huella sigue igual).
        if self.request?.sourceIndex == current.index { self.request?.sourceIndex = pick.index }
        Self.note("al volver: el enlace de antes no abrió, se prueba con uno nuevo")
        do {
            try await loadVideo(url, at: position)
            if !resume, mine == generation { await engine.pause() }
            return true
        } catch { return false }
    }
}

extension PlayerModel {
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
}
