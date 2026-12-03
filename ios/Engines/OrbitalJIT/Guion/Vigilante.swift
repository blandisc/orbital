import Foundation
import os

/// El vigilante del modo rápido (3 dic 2026). Fer, tras el cuelgue de la 3004: «tener pantalla negra… ni siquiera me dejaba
/// reiniciar… no puede volver a pasar». La regla: **un juego nunca deja la pantalla negra esperando**.
///
/// Cuenta solo mientras la app está detenida esperando al depurador (o mientras el depurador se engancha): cada respuesta es
/// un `latido()`. Si pasan `espera` segundos (5) sin ninguno (el depurador no se pegó, la conexión se atoró), el vigilante
/// corta: `cortar` cierra la app desde una conexión aparte. Mientras la app corre por su cuenta (`enMarcha()`, tras mandarle
/// «c») no cuenta: ahí la pantalla no espera a nadie. Corre en su propio hilo; `cortar` se llama una sola vez y nunca después
/// de `parar()`.
public final class Vigilante: Sendable {
    /// Segundos sin respuesta del depurador antes de cerrar la app.
    public static let espera: TimeInterval = 5

    private let espera: TimeInterval
    private let cortar: @Sendable () -> Void
    /// `ultimo` nil: la app corre por su cuenta y no hay nada que vigilar.
    private struct Cuenta { var ultimo: Date? = Date(); var parado = false; var corto = false }
    private let cuenta = OSAllocatedUnfairLock(initialState: Cuenta())

    public init(espera: TimeInterval = Vigilante.espera, cortar: @escaping @Sendable () -> Void) {
        self.espera = espera
        self.cortar = cortar
    }

    /// Empieza a contar desde ahora.
    public func empezar() {
        cuenta.withLock { $0.ultimo = Date() }
        let hilo = Thread { [self] in vigilar() }
        hilo.name = "mx.iracheta.orbital.jit.vigilante"
        hilo.start()
    }

    /// La app sigue por su cuenta hasta su siguiente pausa: no se cuenta.
    public func enMarcha() {
        cuenta.withLock { $0.ultimo = nil }
    }

    /// El depurador contestó (o la app volvió a pararse y espera): se cuenta desde ahora.
    public func latido() {
        cuenta.withLock { $0.ultimo = Date() }
    }

    /// Terminó bien (o ya se cerró la app): deja de vigilar sin cortar.
    public func parar() {
        cuenta.withLock { $0.parado = true }
    }

    /// Si el vigilante tuvo que cerrar la app.
    public var cerro: Bool { cuenta.withLock { $0.corto } }

    private func vigilar() {
        let paso = min(0.25, espera / 4)
        while true {
            Thread.sleep(forTimeInterval: paso)
            let (seguir, vencido) = cuenta.withLock { c -> (Bool, Bool) in
                if c.parado { return (false, false) }
                guard let ultimo = c.ultimo, Date().timeIntervalSince(ultimo) > espera else { return (true, false) }
                c.corto = true; c.parado = true
                return (false, true)
            }
            if vencido { cortar() }
            if !seguir { return }
        }
    }
}
