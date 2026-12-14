import Foundation
import OrbitalCore

/// La línea de una tecla que la TV recibió y no tomó (`remote_truth`), en palabras: la muestra `RemoteLinkLine` y la prueban
/// `TVNowRefusalLineTests` (cada `Refusal`, con tecla y sin ella), por eso vive aquí y no en la app.
public enum RefusalWords {
    /// La línea de una tecla que no llegó: cuál, y lo que dijo la TV (`detail`) o a dónde fue.
    /// Primero nuestras palabras (traducidas) para un `target` conocido; lo que dijo la TV solo si no lo es. Con la tecla y
    /// sin otra razón, solo «Abajo no llegó» (no «Abajo no llegó · La TV no tomó la tecla»).
    public static func line(_ refusal: TVNowModel.Refusal, key: OrbitalRemote.InputAction?) -> String {
        let name = key.flatMap(keyName)
        let why: String? = switch refusal {
        case .other: words("other")
        case .game: words("game")
        case .offline: words("offline")
        case .said(let detail): detail
        case .unknown: name == nil ? words("") : nil
        }
        guard let name else { return why ?? words("") }
        guard let why else { return String(localized: "\(name) no llegó") }
        return String(localized: "\(name) no llegó · \(why)")
    }

    public static func keyName(_ key: OrbitalRemote.InputAction) -> String? {
        switch key {
        case .up: String(localized: "Arriba")
        case .down: String(localized: "Abajo")
        case .left: String(localized: "Izquierda")
        case .right: String(localized: "Derecha")
        case .select: String(localized: "Elegir")
        case .back: String(localized: "Atrás")
        case .home: String(localized: "Inicio")
        case .menu: String(localized: "Menú")
        case .search: String(localized: "Buscar")
        case .options: String(localized: "Opciones")
        // Como se llaman sus teclas en el control (saltan 5 en la fila de la TV).
        case .pageleft: String(localized: "5 títulos a la izquierda")
        case .pageright: String(localized: "5 títulos a la derecha")
        case .alt, .prevsection, .nextsection, .refresh: nil
        }
    }

    public static func words(_ target: String) -> String {
        switch target {
        case "other": String(localized: "Otra app está al frente en la TV: Inicio trae Orbital")
        case "game": String(localized: "El juego está al frente: solo Inicio llega")
        case "offline": String(localized: "La pantalla de la TV no está lista")
        default: String(localized: "La TV no tomó la tecla")
        }
    }
}
