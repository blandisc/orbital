import Foundation
import OrbitalCore

/// La línea de una tecla que la TV recibió y no tomó (`remote_truth`), en palabras: la muestra `RemoteLinkLine` y la prueban
/// `TVNowRefusalLineTests` (cada `Refusal`, con tecla y sin ella), por eso vive aquí y no en la app.
public enum RefusalWords {
    /// La línea de una tecla que no llegó: cuál, y lo que dijo la TV (`detail`) o a dónde fue.
    /// Primero nuestras palabras (traducidas) para un `target` conocido; lo que dijo la TV solo si no lo es. Con la tecla y
    /// sin otra razón, solo «Abajo no llegó» (no «Abajo no llegó · La TV no tomó la tecla»).
    /// La tecla se llama como en el control: primero como la nombra la TV en su pie (`legend`), luego como en el reproductor
    /// viendo una serie (`episodes`: ahí «Episodio anterior» manda `pageleft`, no «5 títulos a la izquierda»; con una película
    /// en el reproductor las de saltar siguen siendo «5 títulos»), y si no, la de siempre.
    public static func line(_ refusal: TVNowModel.Refusal, key: OrbitalRemote.InputAction?, legend: [String: String] = [:],
                            episodes: Bool = false) -> String {
        let name = key.flatMap { key in
            legendName(key, in: legend).map { String(localized: String.LocalizationValue($0)) } ?? (episodes ? episodeKeyName(key) : nil) ?? keyName(key)
        }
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

    /// El nombre que la TV le da a una tecla en su pie: el de su sentido (`pageleft`, en el reproductor) o, para las de saltar,
    /// el de las dos (`page`: «Saltar 5», «Grupo», «Otra consola», «Categoría»…). Lo usan la tecla del control y su aviso.
    public static func legendName(_ key: OrbitalRemote.InputAction, in legend: [String: String]) -> String? {
        legend[key.rawValue] ?? (key == .pageleft || key == .pageright ? legend["page"] : nil)
    }

    /// Viendo una serie, las teclas de saltar cambian de episodio (como las del control ahí).
    static func episodeKeyName(_ key: OrbitalRemote.InputAction) -> String? {
        switch key {
        case .pageleft: String(localized: "Episodio anterior")
        case .pageright: String(localized: "Siguiente episodio")
        default: nil
        }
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
        // Como se llaman sus teclas en el control cuando la TV no dice otra cosa (CF-A: saltan 5 en la fila de la TV).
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
