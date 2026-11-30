import ActivityKit
import SwiftUI
import WidgetKit
import OrbitalCore

/// «Jugando» en la pantalla bloqueada y en la isla (UX1-B): el sello de Orbital, el juego y cuánto llevas, que corre solo.
/// Tocarla regresa a Orbital (y ahí se apaga).
struct GameLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GameActivityAttributes.self) { context in
            HStack(alignment: .center, spacing: DS.Space.s4) {
                Image(systemName: "gamecontroller.fill").font(DS.font(.xl, weight: .semibold)).foregroundStyle(DS.accent)
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    GameSeal()
                    Text(verbatim: context.state.title).font(DS.font(.lg, weight: .semibold)).foregroundStyle(DS.paper).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                GameClock(since: context.state.since).font(DS.font(.lg, weight: .semibold)).foregroundStyle(DS.paper)
            }
            .padding(DS.Space.s4)
            .environment(\.locale, Locale(identifier: context.state.language))
            .environment(\.colorScheme, .dark)
            .activityBackgroundTint(DS.scrim)
            .activitySystemActionForegroundColor(DS.paper)
            .widgetURL(WidgetLink.gamesURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "gamecontroller.fill").font(DS.font(.lg)).foregroundStyle(DS.accent).padding(.leading, DS.Space.s1)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: context.state.title).font(DS.font(.md, weight: .semibold)).lineLimit(1)
                        Text("Tu avance va a la TV al salir").font(DS.font(.sm)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.locale, Locale(identifier: context.state.language))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    GameClock(since: context.state.since).font(DS.font(.md, weight: .semibold)).padding(.trailing, DS.Space.s1)
                }
            } compactLeading: {
                Image(systemName: "gamecontroller.fill").foregroundStyle(DS.accent)
            } compactTrailing: {
                GameClock(since: context.state.since).font(DS.font(.sm, weight: .semibold)).frame(maxWidth: DS.Widget.islandClock)
            } minimal: {
                Image(systemName: "gamecontroller.fill").foregroundStyle(DS.accent)
            }
            .widgetURL(WidgetLink.gamesURL)
        }
    }
}

/// Cuánto llevas jugando: corre solo desde que abriste el juego.
private struct GameClock: View {
    let since: Date
    var body: some View {
        Text(timerInterval: since...Date.distantFuture, countsDown: false).monospacedDigit().multilineTextAlignment(.trailing)
    }
}

private struct GameSeal: View {
    var body: some View {
        HStack(spacing: DS.Space.s1) {
            Image("orbital.mark").font(DS.font(.sm, weight: .semibold)).foregroundStyle(DS.accent)
            Text("Jugando").font(DS.font(.sm, weight: .semibold)).foregroundStyle(DS.accent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Jugando, en Orbital"))
    }
}
