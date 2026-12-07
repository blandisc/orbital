import Foundation

/// Constantes de reproducción (las mismas que `playback.py`).
public enum PlaybackRules {
    public static let startupTimeout: TimeInterval = 45      // s sin imagen: esa fuente no sirve, se prueba otra
    /// Cada cuánto se guarda en el teléfono lo que llevas (a Trakt sigue yendo cada 5 min, `TraktProgressRule.backupEvery`).
    /// Era cada minuto: si la app se cerraba antes (Fernando, 23 nov 2026, al girar el iPhone), lo visto no llegaba a
    /// «Seguir viendo».
    public static let saveEvery: TimeInterval = 15
    public static let rememberChoiceAfter: Double = 60       // s vistos: desde ahí se recuerda la fuente y las pistas (como la TV)
    /// Al abrir: lo más que se espera a tu Orbital para saber con qué lo viste en otro aparato (sin respuesta, lo de aquí).
    public static let resumeSyncTimeout: Double = 1.5
    /// S4 (6 dic): lo más que se espera a Trakt para saber dónde ibas antes de abrir el video. Si contesta después, se abre con
    /// lo de este teléfono y luego se salta al punto de Trakt (`pendingResumeFraction` / `pendingResumeSeconds`).
    public static let resumeWaitLimit: Double = 1.0
    /// Un archivo descargado en el iPhone no espera a Trakt: abre con lo de aquí y Trakt, si llega, salta después.
    public static let resumeWaitLimitLocalFile: Double = 0
    /// Si el punto tardío de Trakt queda a menos de esto de donde ya se abrió, no se salta (sería un brinco inútil).
    public static let lateResumeMinJump: Double = 5
    public static let upNextLookahead: TimeInterval = 180    // s antes del final: se busca ya el siguiente episodio
    public static let upNextAt: TimeInterval = 30            // s antes del final (o al empezar los créditos): tarjeta
    public static let upNextCountdown: TimeInterval = 8
    public static let stillWatchingAfter = 3                 // episodios seguidos sin tocar la pantalla → «¿Sigues viendo?»
    public static let streamScrubInterval: UInt64 = 250_000_000   // ns entre búsquedas al arrastrar la barra de un video de internet
    public static let maxSourceRetries = 4                   // «otra fuente si falla»
    public static let nextEpisodeAt = 0.9                    // parte del episodio: desde ahí los controles ofrecen «Siguiente»
    public static let skipSeconds: Double = 10               // los botones y el doble toque de ±10 s
    public static let fastForwardRate: Float = 2             // mantener el dedo en el gesto de 2×
    /// Un salto de más de esto (adelantar, regresar, otra fuente) se le vuelve a avisar a Trakt: su «Viendo ahora»
    /// calcula a qué hora terminas con el avance del último aviso (como lo hace Infuse).
    public static let rescrobbleJump: Double = 30
    /// Menos de 1 % (lo abriste un momento): no ensucia «Seguir viendo».
    public static let continueMinProgress = 0.01
    /// Se abrió y cerró sin ver nada: no se toca tu biblioteca.
    public static let minWatchedToSave: TimeInterval = 20
    public static let minPositionToSave: TimeInterval = 60

    static let intro = try! NSRegularExpression(pattern: #"\b(intro|opening|op|recap|previously|resumen|anteriormente|apertura)\b"#, options: [.caseInsensitive])
    static let credits = try! NSRegularExpression(pattern: #"\b(credits?|ending|ed|outro|créditos|creditos)\b"#, options: [.caseInsensitive])

    public enum ChapterKind: Sendable, Equatable { case intro, credits }

    /// «intro» (se puede saltar), «credits» (aparece el siguiente episodio) o nil.
    public static func chapterKind(_ title: String) -> ChapterKind? {
        let range = NSRange(title.startIndex..., in: title)
        if credits.firstMatch(in: title, range: range) != nil { return .credits }
        if intro.firstMatch(in: title, range: range) != nil { return .intro }
        return nil
    }

    /// «Pedir solo el siguiente episodio» (R8, R9-B, como la TV): a `upNextLookahead` s del final (3 min), si el ajuste está
    /// prendido, el siguiente existe pero no arranca al instante y no está pedido ya, se le pide a Real-Debrid. Solo uno: el
    /// que sigue (no la temporada).
    public static func shouldRequestNext(remaining: TimeInterval, enabled: Bool, nextHasInstant: Bool, alreadyRequested: Bool) -> Bool {
        enabled && remaining <= upNextLookahead && !nextHasInstant && !alreadyRequested
    }

    /// ¿Toca mostrar «Siguiente episodio»? A `upNextAt` s del final, o al empezar los créditos.
    public static func shouldShowUpNext(position: TimeInterval, duration: TimeInterval, inCredits: Bool = false) -> Bool {
        guard duration > 0 else { return false }
        return inCredits || duration - position <= upNextAt
    }

    /// Minutos que faltan (0 si falta menos de uno): la interfaz arma «quedan 1 h 40 min» en su idioma.
    public static func minutesLeft(_ seconds: Double) -> Int { Vocabulary.minutesLeft(seconds: seconds) }

    /// «quedan 11 min» / «quedan 1 h 40 min» (vacío si falta menos de un minuto): ver `Vocabulary.timeLeft`.
    public static func timeLeft(_ seconds: Double) -> String { Vocabulary.timeLeft(seconds: seconds) }

    /// Código de pista («spa», «es-MX», «eng») → el de Ajustes («es», «en»); «» = sin subtítulos; nil si es otro idioma.
    public static func languageCode(_ code: String?) -> String? {
        if code == "" { return "" }
        let lower = (code ?? "").lowercased()
        if lower.hasPrefix("es") || lower.hasPrefix("spa") { return "es" }
        if lower.hasPrefix("en") { return "en" }
        return nil
    }
}

/// Lo que se sabe de lo que se está viendo, para guardar el avance. `originalTitle` es el nombre de Cinemeta
/// (en inglés), NUNCA el traducido: es lo que se escribe en tu cuenta de Stremio.
public struct ProgressEvent: Sendable, Equatable, Codable {
    public var kind: String
    public var metaID: String
    public var videoID: String
    public var originalTitle: String
    public var position: Double
    public var duration: Double
    public var watched: Double       // segundos vistos desde el guardado anterior
    public var at: Double            // cuándo ocurrió (epoch)
    public var finished: Bool        // se terminó (o se pasó al siguiente): se marca como visto aunque falte un poco
    /// Visto en un canal de Inicio o en la ruleta de Los Simpson (V2): lo de a medias se puede retomar, pero no mueve tu orden
    /// de la serie (`LibraryEntry.channelProgress`).
    public var channel: Bool

    public init(kind: String, metaID: String, videoID: String, originalTitle: String, position: Double, duration: Double, watched: Double, at: Double, finished: Bool = false,
                channel: Bool = false) {
        self.kind = kind; self.metaID = metaID; self.videoID = videoID; self.originalTitle = originalTitle
        self.position = position; self.duration = duration; self.watched = watched; self.at = at; self.finished = finished; self.channel = channel
    }

    /// Tolerante con lo guardado antes: un campo nuevo no hace perder la cola entera.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        kind = try c.decode(String.self, forKey: .kind); metaID = try c.decode(String.self, forKey: .metaID); videoID = try c.decode(String.self, forKey: .videoID)
        originalTitle = try c.decodeIfPresent(String.self, forKey: .originalTitle) ?? ""
        position = try c.decodeIfPresent(Double.self, forKey: .position) ?? 0; duration = try c.decodeIfPresent(Double.self, forKey: .duration) ?? 0
        watched = try c.decodeIfPresent(Double.self, forKey: .watched) ?? 0; at = try c.decodeIfPresent(Double.self, forKey: .at) ?? 0
        finished = try c.decodeIfPresent(Bool.self, forKey: .finished) ?? false
        channel = try c.decodeIfPresent(Bool.self, forKey: .channel) ?? false
    }
    enum Keys: String, CodingKey { case kind, metaID, videoID, originalTitle, position, duration, watched, at, finished, channel }
}

/// Dónde seguir: el segundo exacto (lo de este teléfono, o Trakt convertido con la duración conocida) o, si de Trakt solo se
/// sabe el porcentaje y aún no la duración, la fracción (0–1) para buscarla en cuanto el reproductor la diga.
public struct ResumePoint: Sendable, Equatable {
    public var seconds: Double
    public var fraction: Double?
    public init(seconds: Double = 0, fraction: Double? = nil) { self.seconds = seconds; self.fraction = fraction }
    public static let start = ResumePoint()
    // Al seguir donde ibas en otro aparato se sigue en el punto exacto, sin regresar unos segundos (D6-A, Fernando, 10 nov
    // 2026), como la TV (`latest_resume` en orbital/library/trakt.py). Antes el iPhone regresaba 10 s.

    /// El segundo donde seguir con una duración ya conocida (0 si no se sabe dónde).
    public func seconds(duration: Double) -> Double {
        guard let fraction else { return seconds }
        return duration > 0 ? fraction * duration : seconds
    }

    /// Lo MÁS RECIENTE entre este teléfono y la pausa de Trakt (`paused_at`, `progress`): así se sigue donde lo dejaste en
    /// otro aparato aunque aquí no se haya visto. El porcentaje de Trakt se vuelve segundos con la duración que este teléfono
    /// conoce de ese mismo video; sin ella, queda como fracción (el reproductor la usa con la duración del archivo).
    public static func latest(local entry: LibraryEntry?, videoID: String, trakt: TraktPlayback?) -> ResumePoint {
        let same = entry.map { $0.videoID == videoID && !$0.nextUp } ?? false
        var mine = ResumePoint.start
        if same, let entry, entry.position > 0,
           !LibraryRules.finished(position: entry.position, duration: entry.duration, kind: entry.kind) {
            mine = entry.fraction.map { ResumePoint(seconds: entry.position, fraction: $0) } ?? ResumePoint(seconds: entry.position)
        }
        guard let trakt else { return mine }
        // Lo de aquí es más nuevo (o es lo que este teléfono mismo le mandó a Trakt): manda aquí.
        if same, let entry, trakt.pausedAt.timeIntervalSince1970 <= entry.localStamp { return mine }
        let fraction = trakt.progress / 100
        // Casi nada, o ya casi visto (Trakt lo marca visto desde el 80 %): lo de aquí.
        guard fraction >= PlaybackRules.continueMinProgress, fraction < LibraryRules.watchedAt else { return mine }
        if same, let entry, entry.duration > 0, entry.fraction == nil {
            return ResumePoint(seconds: fraction * entry.duration)
        }
        return ResumePoint(seconds: 0, fraction: fraction)
    }
}

public enum PlaybackPhase: Sendable, Equatable {
    case started                  // empezó o reanudó
    case tick                     // cada minuto
    case paused
    /// La app se fue a segundo plano (el audio puede seguir sonando): se guarda y a Trakt se le manda una pausa.
    case background
    case stopped(finished: Bool)  // se cerró el reproductor (finished: llegó al final)
}

public struct ReportOutcome: Sendable, Equatable {
    /// Quedó guardado en el teléfono.
    public var saved = false
}


/// S4: el valor de una tarea si llega dentro de `seconds`; si no, nil (la tarea sigue y se puede leer después).
public enum ResumeWait {
    public static func value<T: Sendable>(of task: Task<T, Never>, within seconds: Double) async -> T? {
        let gate = Gate<T>()
        return await withCheckedContinuation { (done: CheckedContinuation<T?, Never>) in
            gate.set(done)
            Task { gate.finish(await task.value) }
            Task { if seconds > 0 { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }; gate.finish(nil) }
        }
    }

    private final class Gate<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T?, Never>?
        func set(_ c: CheckedContinuation<T?, Never>) { lock.withLock { continuation = c } }
        func finish(_ value: T?) {
            let c: CheckedContinuation<T?, Never>? = lock.withLock { let c = continuation; continuation = nil; return c }
            c?.resume(returning: value)
        }
    }
}
