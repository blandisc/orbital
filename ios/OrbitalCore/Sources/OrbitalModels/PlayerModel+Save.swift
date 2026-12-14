import Foundation
import OrbitalCore

/// Guardar dónde vas: el aviso de progreso y su envío en orden (aparte de PlayerModel, FileBudgetTests).
extension PlayerModel {
    // MARK: guardado
    func event() -> ProgressEvent? {
        guard let r = request else { return nil }
        let known = snapshot.duration > 0 ? snapshot.duration : CinemetaParsing.runtimeSeconds(r.meta.map { CinemetaParsing.describe($0).runtime } ?? "")
        return ProgressEvent(kind: r.kind, metaID: r.metaID, videoID: r.videoID, originalTitle: r.originalTitle, position: Self.positionToSave(LibraryRules.finite(snapshot.position), lastGood: lastGoodPosition),
                             duration: LibraryRules.finite(known), watched: 0, at: clock().timeIntervalSince1970, channel: r.offTheRecord)
    }

    /// Cada aviso reserva los segundos vistos que le tocan (dos avisos a la vez no cuentan los mismos segundos dos veces) y los
    /// devuelve si no se pudieron guardar ni encolar.
    /// `sendReport` arma el aviso ya (con el video y el segundo de ahora) y lo manda aparte: cambiar de episodio no espera a la red.
    func report(_ phase: PlaybackPhase) async { await sendReport(phase)?.value }
    @discardableResult func sendReport(_ phase: PlaybackPhase) -> Task<Void, Never>? {
        // Un archivo que te pasaron y no se reconoció («file:…»): no es un título de Stremio, no se guarda nada allá. Un canal
        // de Inicio o la ruleta sí (V2): a medias se retoma, terminado no mueve tu orden (`event.channel`).
        guard var event = event(), !event.metaID.hasPrefix("file:") else { return nil }
        let reserved: Double
        if case .started = phase { reserved = 0 } else { reserved = watchedUnsaved; watchedUnsaved -= reserved }
        event.watched = reserved
        if case .stopped = phase { finalReported = true }
        // la versión del canal no es «la tuya»; lo que tocaste tú se guarda aunque salgas en el primer minuto (14 dic 2026)
        if case .started = phase {} else if !event.channel { rememberChoice(anyTime: subtitleChosenByYou) }
        let watch = self.watch, previous = pendingSave, videoID = event.videoID
        let task = Task { [weak self] in
            await previous?.value   // en orden: el «terminé» de un episodio antes que el «empecé» del siguiente
            let outcome = await watch.report(event, phase: phase)
            guard let self else { return }
            if case .started = phase { return }
            if outcome.saved { lastSave = clock() } else if request?.videoID == videoID { watchedUnsaved += reserved }
        }
        pendingSave = task
        return task
    }
}
