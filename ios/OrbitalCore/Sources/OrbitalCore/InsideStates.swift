import Foundation

/// DL-3 (2 dic 2026): los guardados rápidos de un juego que se juega dentro. Un momento exacto del juego (el estado del
/// emulador) con su foto, para volver ahí desde la pausa. Viven en `estados/` junto al ROM y no van a la TV: su emulador
/// es otro y no los abre; la partida del juego (`.sav`) sí va. Se quedan los últimos `keep`: al guardar otro, se borra el
/// más viejo.
public enum InsideStates {
    public static let folder = "estados"
    public static let keep = 3

    /// Un guardado: el estado, su foto y cuándo se tomó (sale del nombre, que es el momento en milisegundos).
    public struct Slot: Equatable, Sendable, Identifiable {
        public let state: URL
        public let photo: URL
        public let date: Date
        public var id: URL { state }
    }

    /// Los guardados que hay en la carpeta, el más nuevo primero. Ignora lo que no tenga nombre de momento.
    public static func slots(in files: [URL]) -> [Slot] {
        files.compactMap { url -> Slot? in
            guard url.pathExtension == "state", let ms = Int64(url.deletingPathExtension().lastPathComponent) else { return nil }
            return Slot(state: url, photo: url.deletingPathExtension().appendingPathExtension("jpg"),
                        date: Date(timeIntervalSince1970: Double(ms) / 1000))
        }
        .sorted { $0.date > $1.date }
    }

    /// El nombre (sin extensión) de un guardado tomado en `date`.
    public static func name(at date: Date) -> String { String(Int64((date.timeIntervalSince1970 * 1000).rounded())) }

    /// Los que sobran después de guardar uno nuevo: los más viejos, pasando de `keep`.
    public static func extra(_ slots: [Slot]) -> [Slot] { Array(slots.dropFirst(keep)) }
}
