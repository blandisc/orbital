import ActivityKit
import Foundation

/// La forma de «Jugando» de versiones anteriores (UX1-B), que ya no se prende (JG-A, 3 dic 2026). Se queda solo para que
/// `GamePlayingActivity.endLeftovers` encuentre y apague la que dejó prendida una instalación vieja.
#if !targetEnvironment(macCatalyst)
extension GameActivityAttributes: ActivityAttributes {}
#endif
struct GameActivityAttributes: Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var title: String
        var since: Date
        var language: String
    }
}
