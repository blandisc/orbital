import Foundation
import OrbitalCore

/// En qué va la sincronía automática (SU-A) del subtítulo de internet puesto.
public enum SubtitleAutoSyncState: Equatable, Sendable {
    case idle
    /// Oyendo la película: cuánto lleva de lo que necesita (0–1), para la raya de avance.
    case listening(Double)
    /// Lo puso a tiempo solo: lo que movió (s).
    case adjusted(Double)
    /// No pudo decidir (se rindió o no hubo voz suficiente): Ajustes ofrece «Acomodar solo».
    case unsure
}

/// SU-A (Fernando, 7 dic 2026): como ST2 en la TV, un subtítulo bajado de internet se pone a tiempo solo. Se oye la película
/// (el audio del motor, sin otra conexión), se busca el retraso que mejor empata con las frases y, si es claro, se pone con un
/// aviso. «Tu sincronía manda»: si mueves la sincronía o cambias de subtítulo, se deja de oír y no se toca nada. Las reglas
/// viven en `SubtitleAutoSync` (OrbitalCore), las mismas que la TV.
extension PlayerModel {
    /// Lo movió solo y sigue así (para «+2,5 s · ajustado solo» en el panel).
    public var autoAdjusted: Bool {
        if case .adjusted = autoSync { return subtitleDelay != 0 }
        return false
    }

    /// Cuánto lleva oído (0–1), para la raya de avance.
    public var autoSyncProgress: Double {
        if case .listening(let p) = autoSync { return p }
        return 0
    }

    /// «Acomodar solo» (Ajustes, cuando no pudo decidir): vuelve a oír el subtítulo de internet puesto.
    public func listenAgain() {
        guard let source = autoSyncSource, source.ticket == subtitleTicket else { autoSync = .idle; return }
        startAutoSync(url: source.url, ticket: source.ticket, force: true)
    }

    func stopAutoSync() {
        autoSyncTask?.cancel(); autoSyncTask = nil
        autoSync = .idle; autoSyncSource = nil; autoSyncRetrying = false
    }

    /// Empieza a oír para el subtítulo recién puesto (`ticket`: el turno en que se eligió). `force`: «Acomodar solo» (lo pediste tú).
    func startAutoSync(url: URL, ticket: Int, force: Bool = false) {
        autoSyncTask?.cancel()
        autoSyncSource = (url, ticket)
        autoSync = force ? .listening(0) : .idle
        autoSyncRetrying = force
        let mine = generation, delay = subtitleDelay
        autoSyncTask = Task { [weak self] in
            guard let self else { return }
            guard let text = await self.subtitleText(url) else { self.autoSync = force ? .unsure : .idle; self.autoSyncRetrying = false; return }
            await self.listen(text: text, ticket: ticket, generation: mine, delay: delay)
            self.autoSyncRetrying = false
        }
    }

    /// Sigue puesto ese subtítulo, es el mismo video y nadie movió la sincronía.
    private func still(ticket: Int, generation mine: Int, delay: Double) -> Bool {
        !Task.isCancelled && ticket == subtitleTicket && mine == generation && subtitleDelay == delay
    }

    private func listen(text: String, ticket: Int, generation mine: Int, delay: Double) async {
        var listener = SubtitleSyncListener(subtitle: text)
        guard listener.usable, still(ticket: ticket, generation: mine, delay: delay) else { return }
        let began = clock()
        autoSync = .listening(0)
        var outcome: SubtitleSyncListener.Outcome?
        // El motor cierra el flujo al recargar (cambio de audio o de subtítulo): mientras siga aplicando, se pide otro.
        while outcome == nil, still(ticket: ticket, generation: mine, delay: delay) {
            guard let stream = await engine.voiceTap() else { autoSync = .idle; return }   // AVPlayer: no se hace nada
            var first = true, got = false
            for await chunk in stream {
                guard still(ticket: ticket, generation: mine, delay: delay) else { break }
                got = true
                if first { Self.note(String(format: "sincronía automática: oyendo desde %.1f s", chunk.time)) }
                // El motor marca «no sigue al anterior» hasta en huecos mínimos entre trozos; un salto de verdad (adelantar o
                // regresar) lo detecta la escucha por el tiempo, como la TV (más de 3 s o hacia atrás).
                outcome = listener.feed(chunk.samples, at: chunk.time, discontinuity: first,
                                        now: clock().timeIntervalSince(began), sampleRate: chunk.sampleRate)
                first = false
                if outcome != nil { break }
                let shown = (listener.progress * 100).rounded() / 100
                if Int(shown * 100) % 25 == 0, case .listening(let was) = autoSync, was != shown { Self.note("sincronía automática: \(Int(shown * 100)) % oído") }
                if autoSync != .listening(shown) { autoSync = .listening(shown) }
            }
            if outcome == nil { Self.note(String(format: "sincronía automática: el motor cerró el audio (%.0f %% oído)", listener.progress * 100)) }
            if outcome == nil, clock().timeIntervalSince(began) >= SubtitleAutoSync.giveUp { outcome = .unsure }
            if !got, outcome == nil {   // sin audio todavía (cargando): se espera un poco antes de volver a pedirlo
                do { try await Task.sleep(for: .seconds(1)) } catch { Self.note("sincronía automática: se dejó de oír"); return }
            }
        }
        guard still(ticket: ticket, generation: mine, delay: delay), let outcome else {
            if ticket != subtitleTicket || mine != generation || subtitleDelay != delay { autoSync = .idle }
            return
        }
        switch outcome {
        case .fix(let shift):
            Self.note("sincronía automática: \(shift) s")
            setSubtitleDelay(delay + shift, automatic: true)   // se recuerda para esta versión, como el manual
            autoSync = .adjusted(shift)
            notice = .subtitlesAdjusted(shift)
        case .inSync: autoSync = .idle
        case .unsure: autoSync = .unsure
        }
    }

    /// Baja (o lee) el archivo del subtítulo para saber los tiempos de sus frases.
    @Sendable public static func downloadSubtitleText(_ url: URL) async -> String? {
        do {
            let data = url.isFileURL ? try Data(contentsOf: url) : try await URLSession.shared.data(from: url).0
            return String(decoding: data, as: UTF8.self)
        } catch {
            Log.network.error("sincronía automática: no se pudo leer el subtítulo: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
