import Foundation

/// Cómo está un juego, en una palabra, para su caja (EJ-A, Fernando 2 dic 2026: «vamos con las sugerencias»; Canvas
/// https://claude.ai/artifact/CngfiVNZ8MKCngPQDk8JTu). La caja lo pinta con un círculo en la esquina, la portada lo dice con
/// palabras y VoiceOver lo lee. Antes, en pausa, esperando wifi y sin red se veían igual («‖ 42 %»), una bajada que falló se
/// veía como uno que nunca se bajó y lo que solo vive en la TV no decía nada.
public enum GameShelfState: Equatable, Sendable {
    /// Vive en la TV y no hay cómo bajarlo a este iPhone.
    case tvOnly
    /// Todavía no corre en el iPhone (⊘); se puede intentar desde la ficha.
    case notYet
    /// Se puede bajar de la TV.
    case canDownload
    /// La TV prepara el juego la primera vez; empieza sola.
    case preparing
    case downloading(Double)
    /// Detenida por ti.
    case paused(Double)
    /// Con datos: sigue sola al tener wifi.
    case waitsWifi(Double)
    /// Se cortó la red: sigue sola al volver.
    case offline(Double)
    /// La bajada se detuvo por un problema (la ficha dice cuál y cómo seguir).
    case failed
    /// En tu iPhone y tu partida al día.
    case ready
    /// En tu iPhone, pero tu partida pide verla: jugaste aquí y en la TV sin juntarlas, o no llegó a la TV.
    case saveNeedsLook

    /// `placement` es dónde está; `note` la nota de quien baja («pausa», «espera wifi», «sin red»…); `failed`, que la bajada
    /// dejó un problema; `saveNeedsLook`, que la partida pide elegir o no se pudo mandar.
    public static func of(placement: PhoneGame.Placement, note: String, failed: Bool, playable: Bool, saveNeedsLook: Bool) -> GameShelfState {
        if !playable, placement != .phone, !isDownloading(placement) { return .notYet }
        switch placement {
        case .phone:
            if !playable { return .notYet }
            return saveNeedsLook ? .saveNeedsLook : .ready
        case .downloading(let done, let stopped):
            switch note {
            case "preparando": return .preparing
            case "espera wifi": return .waitsWifi(done)
            case "sin red", "sin conexión": return .offline(done)
            default: return stopped ? .paused(done) : .downloading(done)
            }
        case .tv(let downloadable):
            if failed { return .failed }
            return downloadable ? .canDownload : .tvOnly
        }
    }

    private static func isDownloading(_ placement: PhoneGame.Placement) -> Bool {
        if case .downloading = placement { return true }
        return false
    }

    /// Cuánto lleva bajado, si está bajando o detenida a medias.
    public var fraction: Double? {
        switch self {
        case .downloading(let d), .paused(let d), .waitsWifi(let d), .offline(let d): d
        case .preparing: 0
        default: nil
        }
    }

    /// Está a medias y quieta: hay que esperar o tocar algo (ámbar).
    public var halted: Bool {
        switch self { case .paused, .waitsWifi, .offline: true; default: false }
    }

    /// Se juega solo en la TV (sin bajada posible): en las cajas va sin marca y un poco apagado (CI-B, Fer, 15 dic 2026).
    public var onlyOnTV: Bool { self == .tvOnly || self == .notYet }
}
