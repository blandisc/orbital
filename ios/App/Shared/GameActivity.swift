import ActivityKit
import Foundation

/// «Jugando» (UX1-B): mientras juegas en la app de una consola, la isla y la pantalla bloqueada dicen qué juegas y cuánto
/// llevas. Orbital la prende al abrir el juego y la apaga al volver; el reloj corre solo (no se actualiza: la app del juego es
/// otra y no puede tocarla). Si no vuelves, iOS la da por vieja a las `GameActivityAttributes.staleAfter`.
#if !targetEnvironment(macCatalyst)
extension GameActivityAttributes: ActivityAttributes {}
#endif
struct GameActivityAttributes: Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var title: String
        var since: Date
        var language: String
    }

    static let staleAfter: TimeInterval = 4 * 60 * 60
}
