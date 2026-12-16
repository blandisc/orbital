import Foundation
import OrbitalCore

/// SL-1 en el iPhone (Fernando, 14 dic 2026: decidió SL-1 también aquí; la TV ya lo tenía): lo que el reproductor lleva
/// contado de este video.
struct SlowWatch {
    var diagnosticStart: Date?
    /// Cuándo terminó cada espera del búfer a media reproducción.
    var waits: [Date] = []
    /// Desde cuándo espera ahora (nil: no espera).
    var waitStart: Date?
    /// Lo que el motor llevaba bajado, cada segundo (lo más reciente al final).
    var samples: [(at: Date, bytes: Int)] = []
    /// El último salto que pediste: la carga que le sigue no cuenta.
    var seekAt: Date?
    /// Ya se cambió (o se intentó) por lenta: una vez por video.
    var switched = false
    /// Lo más que se espera la lista fresca de versiones (las pruebas lo achican).
    var refreshLimit = SlowVersion.refreshLimit

    /// La versión de la última carga (su huella).
    var loadedKey: String?
    /// El último cambio de versión fue el automático (SL-1): si no abre y se vuelve a la de antes, esa no queda como «tuya».
    var automaticSwitch = false

    /// Otra carga. Si es otra versión, sus esperas empiezan de cero, como en la TV; si es la misma otra vez (el búfer atorado
    /// 20 s, volver a la app), siguen contando: si no, la que peor se traba nunca cambiaría. «Ya se cambió» es por video.
    mutating func newLoad(_ key: String?) {
        diagnosticStart = nil; waitStart = nil
        guard key != loadedKey else { return }
        loadedKey = key; waits = []; samples = []
    }
}

/// Una versión que se traba seguido se cambia sola por otra en el mismo idioma y el mismo segundo (las cifras y la regla en
/// `SlowVersion`, iguales que la TV). Nunca vibra: solo el aviso «Busco otra versión más rápida».
extension PlayerModel {
    /// Cada segundo, lo bajado (para medir la velocidad cuando se trabe). Solo con el video en marcha.
    func sampleSpeed(now: Date) async {
        guard hasPlayed, phase == .playing, !slow.switched, !inBackground else { return }
        await noteBytes(now: now)
    }

    private func noteBytes(now: Date) async {
        guard let bytes = await engine.receivedBytes() else { return }
        if let last = slow.samples.last, bytes < last.bytes { slow.samples = [] }   // otro archivo: el contador empezó de nuevo
        slow.samples.append((now, bytes))
        slow.samples.removeAll { now.timeIntervalSince($0.at) > SlowVersion.speedWindow * 2 }
    }

    /// Lo que dice el motor: una espera del búfer empieza (sonaba y se detuvo a llenar) o termina (vuelve a sonar).
    func watchWaits(from old: EngineState, to new: EngineState, now: Date) async {
        // También en versiones elegidas a mano y si pausa interrumpe la espera antes de que vuelva el audio.
        if hasPlayed, new == .buffering, old != .buffering {
            slow.diagnosticStart = now
            Self.note("inicio de búfer en \(Int(snapshot.position)) s · \(engine.playbackDiagnostics)")
        } else if new != .buffering, let start = slow.diagnosticStart {
            slow.diagnosticStart = nil
            let elapsed = String(format: "%.2f", now.timeIntervalSince(start))
            let result = switch new { case .failed: "error"; default: String(describing: new) }
            Self.note("fin de búfer tras \(elapsed) s · \(result) · \(engine.playbackDiagnostics)")
        }
        guard !slow.switched else { return }
        if new == .buffering, old == .playing {
            let afterSeek = slow.seekAt.map { now.timeIntervalSince($0) < SlowVersion.afterSeek } ?? false
            slow.waitStart = countsAsWait && !afterSeek ? now : nil
            if slow.waitStart != nil { await noteBytes(now: now) }   // la velocidad se mide desde que empezó a esperar
            return
        }
        guard new != .buffering else { return }
        guard let start = slow.waitStart else { return }
        slow.waitStart = nil
        guard new == .playing else { return }
        _ = await recordWait(since: start, now: now)
    }

    /// El búfer lleva 20 s atorado y se va a pedir la misma versión otra vez (`checkBufferingStall`): esa espera también cuenta.
    /// true si con ella ya iba lenta y se cambia de versión (entonces no se recarga la misma).
    func stalledWaitSwitches(now: Date) async -> Bool {
        guard !slow.switched, let start = slow.waitStart else { return false }
        slow.waitStart = nil
        return await recordWait(since: start, now: now, stalled: true)
    }

    /// Una espera que terminó (o que se dio por atorada): se anota y, si ya son demasiadas a poca velocidad, se cambia.
    /// `stalled`: el video sigue atorado; si al final no se cambia de versión, se recarga la misma (no se queda 20 s más).
    private func recordWait(since start: Date, now: Date, stalled: Bool = false) async -> Bool {
        // Saltaste (o arrastraste la barra) a media espera: esa carga es del salto, no de la versión.
        if let seek = slow.seekAt, seek >= start, seek <= now { return false }
        guard countsAsWait, now.timeIntervalSince(start) >= SlowVersion.minimumWait else { return false }
        slow.waits = SlowVersion.recent(slow.waits, now: now) + [now]
        await noteBytes(now: now)
        let mbps = SlowVersion.mbps(slow.samples, now: now)
        Self.note(String(format: "esperó al búfer %.1f s en %d s (%d en 2 min, %@ Mbps)", now.timeIntervalSince(start), Int(snapshot.position),
                         slow.waits.count, mbps.map { String(format: "%.1f", $0) } ?? "?"))
        guard SlowVersion.tooSlow(waits: slow.waits, now: now, mbps: mbps) else { return false }
        slow.switched = true
        let position = snapshot.position
        transition = Task { [weak self] in await self?.switchForSpeed(at: position, stalled: stalled) }
        return true
    }

    /// Una espera de verdad del video en marcha: no al arrancar, ni al volver a la app, ni con una descarga o tu copia (esas
    /// no tienen otra versión en la lista).
    private var countsAsWait: Bool {
        hasPlayed && playbackSettled && phase == .playing && acceptingSnapshots && !retrying && !reconnecting && !restoringQuietly
            && foregroundCheck == nil && !inBackground && !closing && request?.localFile == nil && request?.ownCopy != true
            && !playingYourPick   // lo que eliges no se cambia solo (como `offerVersionInYourLanguage`)
    }

    /// El idioma que suena ahora (con su variante: latino no es castellano); sin pista conocida, el que pediste.
    func heardForSpeed() -> String {
        if let track = snapshot.audioTracks.first(where: { $0.id == snapshot.selectedAudio }),
           let code = Self.realAudio([track], source: source).first {
            // «spa» sin variante: si pediste latino (o castellano), es esa; si no, castellano contaría como «el mismo idioma».
            if code == "es", let wanted = wantedForSpeed(), wanted.hasPrefix("es-") { return wanted }
            return code
        }
        return wantedForSpeed() ?? settings.value.audio
    }

    private func wantedForSpeed() -> String? {
        guard let request else { return nil }
        return titlePrefs.languages(for: request.metaID, settings: settings.value, onCellular: onCellular()).prefs.wanted
    }

    /// Cambia a otra versión del mismo idioma, en el segundo donde iba. Si los enlaces ya son viejos, se pide la lista otra vez
    /// con tope (`SlowVersion.refreshLimit`); si no llega, se usa la que había. Si no hay otra en este idioma, se queda la que va
    /// (y si estaba atorada, `stalled`, se pide la misma otra vez, como sin SL-1).
    func switchForSpeed(at position: Double, stalled: Bool = false) async {
        guard let request, let current = source, !closing else { return }
        let mine = generation
        let language = heardForSpeed()
        if clock().timeIntervalSince(choicesAt) > Self.choicesLifetime {
            let prefs = titlePrefs.languages(for: request.metaID, settings: settings.value, onCellular: onCellular()).prefs
            let finder = finder, kind = request.kind, videoID = request.videoID
            let fresh: [Source]? = await Deadline.within(slow.refreshLimit, or: nil) {
                // Sin lista fresca se usa la que había; el porqué queda en la bitácora.
                do { return try await finder.find(kind: kind, videoID: videoID, prefs: prefs, fresh: true) } catch {
                    Self.note("versión lenta: no llegó la lista fresca (\(error.localizedDescription)); uso la que había")
                    return nil
                }
            }
            guard mine == generation, !closing else { return }
            if let fresh, !fresh.isEmpty { sourceChoices = fresh; choicesAt = clock() }
        }
        let titlePrefs = titlePrefs
        guard let other = SlowVersion.alternative(sourceChoices, current: current, language: language, skip: retrySkip,
                                                  checked: { titlePrefs.checkedAudio($0) }) else {
            Self.note("va lenta y no hay otra versión en \(language): se queda esta")
            if stalled, mine == generation, !closing { startReload(at: position, resume: true) }
            return
        }
        Self.note("va lenta: cambio a otra en \(language) en \(Int(position)) s: \(other.release.prefix(100))")
        await switchSource(to: other.index, automatic: other)
        // No se pudo poner (ya no estaba o sin enlace) y seguía atorada: la misma otra vez.
        if stalled, generation == mine, source?.key == current.key, !closing { startReload(at: position, resume: true) }
    }
}
