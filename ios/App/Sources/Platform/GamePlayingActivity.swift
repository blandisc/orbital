@preconcurrency import ActivityKit
import Foundation

/// Prende y apaga «Jugando» (`GameActivityAttributes`). Una a la vez: al abrir otro juego, la anterior se apaga.
@MainActor
enum GamePlayingActivity {
    static func start(_ title: String, since: Date) {
        #if !targetEnvironment(macCatalyst)
        guard ThisDevice.supportsLiveActivities, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end()
        let state = GameActivityAttributes.ContentState(title: title, since: since, language: Locale.current.language.languageCode?.identifier ?? "es")
        _ = try? Activity.request(attributes: GameActivityAttributes(),
                                  content: .init(state: state, staleDate: since.addingTimeInterval(GameActivityAttributes.staleAfter)))
        #endif
    }

    /// Al volver a Orbital (o al arrancar, por si se quedó prendida).
    static func end() {
        #if !targetEnvironment(macCatalyst)
        for activity in Activity<GameActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        #endif
    }
}
