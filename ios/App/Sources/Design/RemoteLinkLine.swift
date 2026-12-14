import SwiftUI
import OrbitalCore

/// CT-C (Fer, 14 dic 2026): la línea de arriba del control. Dice siempre qué cree el iPhone que hay en la TV y qué tan al día
/// está, para no tener que adivinar si «se trabó»:
/// - **al día**: punto turquesa, «Reproduciendo en la TV · al día»;
/// - **esperando**: una orden sin «recibido» pasado medio segundo, punto ámbar;
/// - **sin noticias**: «Sin noticias de la TV hace 9 s», punto ámbar (el control saca su pad básico);
/// - **se cayó**: qué tramo falló (el internet del iPhone, el túnel, la TV) con «Intentar ya»; se pone al día solo al volver.
struct RemoteLinkLine: View {
    enum State: Equatable { case connecting, fresh, waiting, stale(since: Date), down(ConnectionIssue?) }
    let state: State
    /// Lo que cree que hay en la TV («Reproduciendo en la TV»).
    let what: Text
    /// Los controles de la TV con su pila (IN2-A), al final de la línea: van aquí y no en un renglón aparte.
    var players: [OrbitalRemote.ConnectedPlayer]? = nil
    let retry: () -> Void

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Circle().fill(dot).frame(width: DS.Remote.linkDot, height: DS.Remote.linkDot).accessibilityHidden(true)
            label.font(DS.TextRecipe.footnote.font).foregroundStyle(state == .fresh ? DS.textMuted : DS.text).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
            Spacer(minLength: DS.Space.s2)
            if case .down = state {
                Button("Intentar ya", action: retry).dsSecondaryButton().dsControlSize(.small)
                    .accessibilityIdentifier("remote-link-retry")
            } else if state == .connecting {
                DSSpinner(small: true)
            } else if let players, !players.isEmpty {
                RemoteControllers(players: players)
            }
        }
        // Del alto de un botón solo cuando trae «Intentar ya»; si no, del de su renglón (el control del Duo cerrado no cabía).
        .frame(minHeight: isDown ? DS.Size.touchTarget : nil)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("remote-link")
        .animation(DS.Motion.fade, value: state)
    }

    private var isDown: Bool { if case .down = state { true } else { false } }

    private var dot: Color {
        switch state {
        case .fresh: DS.fresh   // el turquesa del puntito del logo
        case .connecting: DS.textFaint
        case .waiting, .stale: DS.warning
        case .down: DS.danger
        }
    }

    @ViewBuilder private var label: some View {
        switch state {
        case .connecting: Text("Conectando con tu Orbital…")
        case .fresh: Text("\(what) · al día")
        case .waiting: Text("Esperando a que la TV confirme…")
        case .stale(let since):
            // Cuenta sola cada segundo: así se nota que el iPhone sigue esperando, no que se congeló.
            TimelineView(.periodic(from: since, by: 1)) { context in
                Text("Sin noticias de la TV hace \(max(0, Int(context.date.timeIntervalSince(since)))) s").monospacedDigit()
            }
        case .down(let issue): Self.down(issue)
        }
    }

    /// Qué tramo falló, en una línea.
    static func down(_ issue: ConnectionIssue?) -> Text {
        switch issue {
        case .noInternet: Text("El iPhone no tiene internet")
        case .tunnelDown: Text("No llego a tu casa: el túnel no contesta")
        case .orbitalDown: Text("La TV no contesta: puede estar apagada")
        case .tokenChanged: Text("La TV ya no reconoce este iPhone")
        case nil: Text("La TV no contesta")
        }
    }
}
