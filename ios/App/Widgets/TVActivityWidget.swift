import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit
import OrbitalCore

/// «Viendo en la TV» en la pantalla bloqueada y en la isla: qué pone tu Orbital, cuánto va (la barra avanza sola), a qué hora
/// termina, y pausa y ±10 s sin desbloquear. Tocarla abre el control.
struct TVLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TVActivityAttributes.self) { context in
            TVLockCard(state: context.state)
            .environment(\.locale, Locale(identifier: context.state.language))
            .environment(\.colorScheme, .dark)
            .activityBackgroundTint(DS.scrimStrong)
            .activitySystemActionForegroundColor(DS.paper)
            .widgetURL(WidgetLink.remoteURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ActivityPoster(file: context.state.poster, width: DS.Widget.islandTVPoster, placeholder: "tv").padding(.leading, DS.Space.s1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TVSymbol(paused: context.state.paused)
                        .padding(.trailing, DS.Space.s2)
                        .padding(.vertical, DS.Space.s1)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: context.state.title).font(DS.font(.md, weight: .semibold)).lineLimit(1)
                        subtitle(context.state).font(DS.font(.sm)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.locale, Locale(identifier: context.state.language))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: DS.Space.s1) {
                        if !context.state.live { TVTimeline(state: context.state) }
                        TVButtons(state: context.state, size: DS.Widget.islandKey, wide: true)
                    }
                    .padding(.horizontal, DS.Space.s1)
                }
            } compactLeading: {
                TVSymbol(paused: context.state.paused)
            } compactTrailing: {
                ring(context.state)
            } minimal: {
                TVSymbol(paused: context.state.paused)
            }
            .widgetURL(WidgetLink.remoteURL)
        }
    }

    /// «T1 · E4 · termina a las 23:21», «En pausa» o el canal en vivo.
    private func subtitle(_ state: TVActivityAttributes.ContentState) -> Text {
        let parts = state.detail.isEmpty ? Text("") : Text(verbatim: state.detail + " · ")
        if state.paused { return Text("\(parts)En pausa") }
        if state.live { return Text("\(parts)En vivo") }
        let time = state.end.formatted(Date.FormatStyle(locale: Locale(identifier: state.language)).hour().minute())
        return Text("\(parts)termina a las \(time)")
    }

    /// En la isla cerrada: un anillo chico que se llena solo.
    @ViewBuilder private func ring(_ state: TVActivityAttributes.ContentState) -> some View {
        Group {
            if state.paused || state.live || state.end <= state.start {
                ProgressView(value: state.live ? 1 : state.fraction)
            } else {
                ProgressView(timerInterval: state.start...state.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            }
        }
        .progressViewStyle(.circular)
        .tint(state.paused ? DS.onArtSecondary : DS.brandMoon)
        .frame(width: DS.Widget.compactRing, height: DS.Widget.compactRing)
    }
}

/// Se separa el episodio de la hora para que la información siga cabiendo en una pantalla angosta.
struct TVLockCard: View {
    let state: TVActivityAttributes.ContentState

    var body: some View {
        HStack(alignment: .bottom, spacing: DS.Space.s2 + DS.Space.s1) {
            ActivityPoster(file: state.poster, width: state.live ? DS.Widget.activityPoster + DS.Space.s1 : DS.Widget.tvPoster, placeholder: "tv")
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                HStack(spacing: DS.Space.s2) {
                    OrbitalSeal(paused: state.paused).fixedSize()
                    Spacer(minLength: 0)
                    if state.paused { Text("En pausa") }
                    else if state.live { Text("En vivo") }
                    else if state.duration > 0 {
                        let time = state.end.formatted(Date.FormatStyle(locale: Locale(identifier: state.language)).hour().minute())
                        ViewThatFits(in: .horizontal) {
                            Text("termina a las \(time)")
                            Label(time, systemImage: "clock")
                        }
                    }
                }
                .font(DS.font(.sm, weight: .medium)).foregroundStyle(DS.onArtSecondary).lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                    Text(verbatim: state.title).font(DS.font(.lg, weight: .semibold)).foregroundStyle(DS.paper)
                    if !state.detail.isEmpty && state.detail != state.title {
                        Text(verbatim: state.detail).font(DS.font(.sm, weight: .medium)).foregroundStyle(DS.onArtSecondary)
                            .layoutPriority(state.live ? 0 : 1)
                    }
                }.lineLimit(1)
                if !state.live && state.duration > 0 { TVTimeline(state: state) }
                TVButtons(state: state)
                    .padding(.bottom, -(DS.Space.s2 / 2))   // Compensa media diferencia entre la cara visible y el área táctil.
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DS.Space.s2 + DS.Space.s1)
    }
}


/// La línea de tiempo: la barra (quieta en pausa; si no, avanza sola) con lo que va a la izquierda y lo que falta a la derecha.
private struct TVTimeline: View {
    var state: TVActivityAttributes.ContentState
    var body: some View {
        let moving = !state.paused && state.end > state.start
        let clockWidth = state.duration >= 3600 ? DS.Widget.timerWidth : DS.Widget.minuteWidth
        HStack(spacing: DS.Space.s2) {
            Group {
                if moving { Text(timerInterval: state.start...state.end, countsDown: false) } else { Text(verbatim: clock(state.position)) }
            }
            .frame(width: clockWidth, alignment: .leading)
            Group {
                if moving {
                    ProgressView(timerInterval: state.start...state.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                } else {
                    ProgressView(value: state.fraction)
                }
            }
            .tint(state.paused ? DS.onArtSecondary : DS.brandMoon)
            HStack(spacing: 0) {
                Text(verbatim: "−")
                if moving { Text(timerInterval: state.start...state.end, countsDown: true).multilineTextAlignment(.leading) } else { Text(verbatim: clock(max(0, state.duration - state.position))) }
            }
            .frame(width: clockWidth, alignment: .trailing)
        }
        .font(DS.font(.sm, weight: .medium)).monospacedDigit()
        .foregroundStyle(DS.onArtSecondary)
        .lineLimit(1)
    }

    /// «1:02:11» o «12:03».
    private func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded()), h = s / 3600, m = s / 60 % 60, r = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
    }
}

/// La cara de la tecla es más baja que el área de toque. La isla conserva su altura limitada.
private struct TVButtons: View {
    var state: TVActivityAttributes.ContentState
    var size: CGFloat = DS.Widget.tvKey
    var wide = false
    var body: some View {
        HStack(spacing: DS.Space.s2) {
            if !state.live { key("gobackward.10", action: "back", label: Text("−10 s")) }
            key(state.paused ? "play.fill" : "pause.fill", action: "toggle", label: state.paused ? Text("Seguir viendo") : Text("Pausa"), solid: true)
            if !state.live { key("goforward.10", action: "forward", label: Text("+10 s")) }
        }
        .frame(maxWidth: .infinity)
        .buttonStyle(.plain)
    }

    private func key(_ symbol: String, action: String, label: Text, solid: Bool = false) -> some View {
        Button(intent: TVControlIntent(action: action)) {
            ZStack {
                let shape = RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                shape.fill(solid ? DS.onArtSecondary : DS.paper.opacity(DS.Widget.islandKeyFill))
                    .overlay { shape.strokeBorder(DS.hairline, lineWidth: DS.Size.hairline) }
                    .frame(height: wide ? size : size - DS.Space.s2)
                HStack(spacing: DS.Space.s1) {
                    Image(systemName: symbol)
                        .font(DS.font(.lg, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                    if state.live && !wide { label.font(DS.font(.md, weight: .semibold)).lineLimit(1) }
                }.foregroundStyle(solid ? DS.backdropDeep : DS.paper)
            }
            .frame(maxWidth: .infinity).frame(height: size)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}


/// La luna se apaga al pausar. En la isla compacta queda solo la marca.
struct OrbitalSeal: View {
    var paused = false


    var body: some View {
        HStack(spacing: DS.Space.s1) {
            Image("orbital.mark")
                .font(DS.font(.sm, weight: .semibold))
                .foregroundStyle(paused ? DS.onArtSecondary : DS.brandMoon)
            Text("En tu TV").font(DS.font(.sm, weight: .semibold)).foregroundStyle(paused ? DS.onArtSecondary : DS.accent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(paused ? Text("En tu TV, en pausa") : Text("En tu TV"))
    }
}

private struct TVSymbol: View {
    let paused: Bool
    var body: some View {
        Image(systemName: paused ? "tv" : "play.tv.fill")
            .resizable().scaledToFit()
            .frame(width: DS.Widget.compactRing, height: DS.Widget.compactRing)
            .padding(DS.Space.s1 / 2)
            .foregroundStyle(paused ? DS.onArtSecondary : DS.brandMoon)
            .accessibilityLabel(paused ? Text("En tu TV, en pausa") : Text("En tu TV"))
    }
}
