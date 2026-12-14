import Foundation

/// Si la app no se soltó, se cierra y se abre otra vez, una sola vez y solo si queda tiempo (12 dic 2026). Antes de abrirla
/// otra vez se avisa con el paso `Pasos.reabrir`: Orbital deja el pedido otra vez en el buzón, porque la app lo tomó (y lo
/// borró) la primera vez y la segunda abría sin saber qué juego (revisión del 14 dic 2026).
public enum Reabrir {
    /// Lo que debe quedar de tiempo para intentarlo otra vez.
    public static let margen: TimeInterval = 15

    /// `abrir(intento)` abre la app y la atiende; da nil si quedó lista o el problema. `antes`: justo antes de reabrir.
    public static func correr(limite: Date, ahora: () -> Date = Date.init, antes: () -> Void,
                              abrir: (Int) -> String?) -> String? {
        var problema: String?
        for intento in 0..<2 {
            problema = abrir(intento)
            guard intento == 0, problema == Soltar.problema, limite.timeIntervalSince(ahora()) > margen else { break }
            antes()
        }
        return problema
    }
}

/// Los pasos que ve el telón, siempre hacia adelante: al reabrir, «imagen», «tunel»… se repetían y el telón regresaba
/// (revisión del 14 dic 2026). `reabrir` no es de progreso: siempre pasa (Orbital deja el pedido otra vez).
public final class Pasos: @unchecked Sendable {
    public static let orden = ["imagen", "tunel", "abierta", "preparando", "suelta"]
    public static let reabrir = "reabrir"
    private let lock = NSLock()
    private var ultimo = -1
    private let decir: (String) -> Void

    public init(_ decir: @escaping (String) -> Void) { self.decir = decir }

    public func paso(_ nombre: String) {
        let pasa: Bool = lock.withLock {
            guard let i = Self.orden.firstIndex(of: nombre) else { return true }
            guard i > ultimo else { return false }
            ultimo = i
            return true
        }
        if pasa { decir(nombre) }
    }
}
