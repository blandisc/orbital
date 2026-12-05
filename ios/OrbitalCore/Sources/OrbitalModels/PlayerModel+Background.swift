import Foundation
import OrbitalCore

/// Volver de segundo plano: rearmar el video donde iba (o seguir si nunca se soltó) y qué hacer si el motor no puede.
extension PlayerModel {
    // MARK: volver de segundo plano
    static let foregroundStallSeconds: TimeInterval = 8

    /// Ya sonaba y se detuvo a esperar datos (Real-Debrid o la red se atoraron): pasado este tiempo se pide otra vez en el mismo
    /// punto. Antes se quedaba cargando para siempre; si la nueva petición tampoco arranca, su plazo prueba otra versión.
    static let bufferingStallSeconds: TimeInterval = 20

    func checkBufferingStall(now: Date) {
        guard hasPlayed, phase == .playing, snapshot.state == .buffering || snapshot.state == .loading, acceptingSnapshots, !retrying, !reconnecting,
              foregroundCheck == nil, playRequest == nil, !closing else { bufferingSince = nil; return }
        guard let since = bufferingSince else { bufferingSince = now; return }
        guard now.timeIntervalSince(since) >= Self.bufferingStallSeconds else { return }
        bufferingSince = nil
        Self.note("en búfer \(Int(now.timeIntervalSince(since))) s en \(Int(snapshot.position)) s: se pide otra vez")
        startReload(at: snapshot.position, resume: true)
    }

    /// La app pasó a segundo plano de verdad (no solo el Centro de control): se recuerda si iba sonando.
    public func appDidEnterBackgroundFully() {
        guard !closing else { return }
        inBackground = true; backgroundAt = clock()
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
        inBackground = false; backgroundAt = nil
        if wasAway, !closing {
            // El tiempo fuera no cuenta contra la versión: el plazo de arranque corre desde que vuelves.
            if let deadline = startupDeadline { startupDeadline = deadline.addingTimeInterval(away) }
            if let check = foregroundCheck { foregroundCheck = (check.deadline.addingTimeInterval(away), check.position) }
            bufferingSince = nil
            if let recovery = pendingRecovery {
                pendingRecovery = nil; backgrounded = false; foregroundPending = false
                switch recovery {
                case .reload(let position, let resume): startReload(at: position, resume: resume)
                case .anotherSource(let why): _ = retryWithAnotherSource(why)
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
                startReload(at: loadTarget, resume: true)
                return
            }
        }
        guard backgrounded else { return }
        Self.note("de vuelta a la app (sonaba: \(resumeOnForeground))")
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
        let restored = await engine.restoreAfterBackground(resume: resume)
        restoringQuietly = false
        let wanted = playWantedWhileRestoring
        playWantedWhileRestoring = false
        guard mine == generation, !closing else { return }
        if !restored { foregroundCheck = nil; return await reloadCurrentSource(at: position, resume: resume || wanted || playRequest != nil) }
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
        foregroundCheck = nil
        startReload(at: max(check.position, snapshot.position, backgroundPosition), resume: true)
    }

    /// Vuelve a abrir la fuente que sonaba en el mismo punto: la descarga, tu copia (enlace nuevo) o la de Real-Debrid
    /// (con la lista renovada si ya caducó). Si tampoco abre, se prueba otra fuente como en cualquier corte.
    /// Pide el video otra vez sin esperar a que cargue (para el reloj: él tiene que seguir revisando el plazo).
    func startReload(at position: Double, resume: Bool) {
        guard !inBackground else { pendingRecovery = .reload(at: position, resume: resume); return }   // al volver
        transition = Task { [weak self] in await self?.reloadCurrentSource(at: position, resume: resume) }
    }

    func reloadCurrentSource(at position: Double, resume: Bool) async {
        guard let request, !closing else { return }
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
        Self.note("al volver: el enlace de antes no abrió, se prueba con uno nuevo")
        do {
            try await loadVideo(url, at: position)
            if !resume, mine == generation { await engine.pause() }
            return true
        } catch { return false }
    }
}
