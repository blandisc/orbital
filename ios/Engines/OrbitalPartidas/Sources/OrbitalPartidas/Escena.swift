import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// La ventana de la app donde se pone algo (la pregunta, el telón, el aviso, el botoncito): la de la app, no una pantalla
/// externa ni la de CarPlay, y la que está al frente si hay varias (revisión del 14 dic 2026: con `connectedScenes.first`
/// la pregunta podía salir en una escena de atrás o en el monitor externo, donde nadie la ve).
enum Escena {
    /// De todas, la de la app que está al frente; si ninguna lo está todavía (al arrancar), la primera de la app.
    static func mejor<T>(_ todas: [T], deLaApp: (T) -> Bool, alFrente: (T) -> Bool) -> T? {
        let propias = todas.filter(deLaApp)
        return propias.first(where: alFrente) ?? propias.first
    }

    #if canImport(UIKit)
    @MainActor static var actual: UIWindowScene? {
        mejor(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene },
              deLaApp: { $0.session.role == .windowApplication }, alFrente: { $0.activationState == .foregroundActive })
    }
    #endif
}
