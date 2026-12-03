@preconcurrency import ActivityKit
import Foundation

/// «Jugando» en la pantalla bloqueada ya no existe (JG-A, Fernando, 3 dic 2026: «Jugando Pikmin» se quedaba ahí mucho tiempo
/// sin aportar). Orbital no ve cuándo cierras la app de la consola, así que solo podía apagarla al volver. Queda esto para
/// apagar la que dejó una versión anterior; `GameRulesTests` falla si alguien vuelve a pedir una.
@MainActor
enum GamePlayingActivity {
    static func endLeftovers() {
        #if !targetEnvironment(macCatalyst)
        for activity in Activity<GameActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        #endif
    }
}
