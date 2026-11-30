import Foundation

/// Los identificadores de los avisos de tus pedidos a Real-Debrid, en un solo lugar: qué aviso abre la hoja de su pedido y
/// cuáles se quitan cuando el pedido se va.
public enum DebridNoticeID {
    public static let prefix = "debrid."
    /// «Ya está T1 E2».
    public static func ready(_ hash: String) -> String { prefix + hash }
    /// «Sigue sin bajar».
    public static func stalled(_ hash: String) -> String { prefix + "stalled." + hash }
    /// «Volví a pedir T1 E2».
    public static func retried(_ hash: String) -> String { prefix + "retried." + hash }
    /// «Ya apareció…» (de una ficha, no de un pedido).
    public static func appear(_ id: String) -> String { prefix + "appear." + id }

    /// Todos los de un pedido: al cancelarlo o borrarlo se van todos (antes «Volví a pedir» se quedaba y sonaba a las 8 de un
    /// pedido que ya no existía; revisión del 30 nov 2026).
    public static func all(_ hash: String) -> [String] { [ready(hash), stalled(hash), retried(hash)] }

    /// La huella del pedido cuyo aviso abre su hoja («Ya está…», «Sigue sin bajar»); nil si el aviso abre la ficha («Volví a
    /// pedir», «Ya apareció»). Antes «Volví a pedir» daba «retried.…» y abría una hoja vacía.
    public static func requestHash(_ identifier: String) -> String? {
        guard identifier.hasPrefix(prefix) else { return nil }
        let rest = identifier.dropFirst(prefix.count)
        if rest.hasPrefix("appear.") || rest.hasPrefix("retried.") { return nil }
        let hash = rest.hasPrefix("stalled.") ? rest.dropFirst("stalled.".count) : rest
        return hash.isEmpty ? nil : String(hash)
    }
}
