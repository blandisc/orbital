import SwiftUI
import OrbitalCore
import OrbitalModels

/// CT-C (Fer, 14 dic 2026): la línea de arriba del control. Dice siempre qué cree el iPhone que hay en la TV y qué tan al día
/// está, para no tener que adivinar si «se trabó»:
/// - **al día**: solo lo que hay, «Reproduciendo en la TV», sin punto ni «Al día» (15 dic 2026); al volver a la app, el mismo
///   texto se recorre con una luz mientras se pone al día (`dsLoadingSheen`), sin «Poniéndose al día…» ni ruedita;
/// - **esperando**: una orden sin «recibido» pasado medio segundo, solo el punto ámbar;
/// - **no la tomó**: la TV recibió la tecla pero otra cosa está al frente («El juego está al frente: solo Inicio llega»);
/// - **sin noticias**: «Sin noticias de la TV hace 9 s», punto ámbar (el control saca su pad básico);
/// - **se cayó**: qué tramo falló (el internet del iPhone, el túnel, la TV) con «Intentar ya»; se pone al día solo al volver.
struct RemoteLinkLine: View {
    enum State: Equatable { case connecting, catchingUp, fresh, waiting, stale(since: Date), down(ConnectionIssue?)
        /// La TV recibió la tecla pero no la tomó (`remote_truth`): cuál y por qué, en palabras (`RefusalWords.line`).
        case refused(String) }
    let state: State
    /// Lo que cree que hay en la TV («Reproduciendo en la TV»).
    let what: Text
    /// Los controles de la TV con su pila (IN2-A), al final de la línea: van aquí y no en un renglón aparte.
    var players: [OrbitalRemote.ConnectedPlayer]? = nil
    /// Teclas tiradas por no amontonarse (`TVNowModel.droppedKeys`): el punto se pone ámbar un momento, sin vibrar.
    var dropped = 0
    let retry: () -> Void
    @State private var flashing = false

    var body: some View {
        // Si el estado y lo de la derecha no caben en un renglón (Duo cerrado, letra grande), lo de la derecha baja: el estado
        // nunca se queda sin lugar ni la hoja se ensancha y se corta de lado (los controles van a su tamaño, `fixedSize`).
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Space.s2) { stateLabel(lines: 1); Spacer(minLength: DS.Space.s2); trailing }
            VStack(alignment: .leading, spacing: DS.Space.s1) { stateLabel(lines: 2); trailing }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Del alto de un botón solo cuando trae «Intentar ya»; si no, del de su renglón (el control del Duo cerrado no cabía).
        .frame(minHeight: isDown ? DS.Size.touchTarget : nil)
        .accessibilityElement(children: .contain)
        .accessibilityValue(state == .waiting ? Text("Esperando a la TV") : Text(verbatim: ""))
        .accessibilityIdentifier("remote-link")
        .animation(DS.Motion.fade, value: state)
        .animation(DS.Motion.fade, value: flashing)
        // VoiceOver se entera cuando la TV deja de contestar o se cae (no de cada respuesta).
        .onChange(of: kind) { _, new in
            switch state {
            case .stale: AccessibilityNotification.Announcement(String(localized: "Sin noticias de la TV")).post()
            case .down(let issue): AccessibilityNotification.Announcement(Self.downWords(issue)).post()
            case .refused(let target): AccessibilityNotification.Announcement(target).post()
            default: _ = new
            }
        }
        .onChange(of: dropped) { _, _ in
            flashing = true
            Task { @MainActor in _ = await Task.nap(for: .seconds(DS.Remote.droppedFlash)); flashing = false }
        }
    }

    private func stateLabel(lines: Int) -> some View {
        // Sin puntito cuando todo va bien (Fer, 15 dic 2026: «no me encanta el puntito»): sale solo si hay algo que ver
        // (esperando, sin noticias, se cayó), después del texto, así el texto no se mueve cuando aparece.
        HStack(spacing: DS.Space.s2) {
            label.font(DS.TextRecipe.footnote.font).foregroundStyle(calm ? DS.textMuted : DS.text)
                .lineLimit(lines).minimumScaleFactor(DS.Size.statScale)
                .dsLoadingSheen(state == .connecting || state == .catchingUp)
            if let dot { Circle().fill(dot).frame(width: DS.Remote.linkDot, height: DS.Remote.linkDot).transition(.opacity).accessibilityHidden(true) }
        }
    }

    @ViewBuilder private var trailing: some View {
        if case .down = state {
            Button("Intentar ya", action: retry).dsSecondaryButton().dsControlSize(.small)
                .accessibilityIdentifier("remote-link-retry")
        } else if let players, !players.isEmpty {
            RemoteControllers(players: players)
                .dynamicTypeSize(...DS.Remote.controllersTypeMax)   // van a su tamaño (`fixedSize`): más grandes ensanchaban la hoja del Duo cerrado
        }
    }

    private var isDown: Bool { if case .down = state { true } else { false } }
    private var calm: Bool { state == .fresh || state == .waiting || state == .catchingUp || state == .connecting }
    /// El tipo de estado, sin la hora: lo que cambia y vale la pena anunciar.
    private var kind: Int {
        switch state { case .connecting: 0; case .catchingUp: 1; case .fresh: 2; case .waiting: 3; case .stale: 4; case .down: 5; case .refused: 6 }
    }

    private var dot: Color? {
        if flashing { return DS.warning }
        switch state {
        case .fresh, .connecting, .catchingUp: return nil   // todo bien o ya con su ruedita: nada que avisar
        case .waiting, .stale, .refused: return DS.warning   // esperando el «recibido»: solo cambia el punto, el texto se queda
        case .down: return DS.danger
        }
    }

    @ViewBuilder private var label: some View {
        switch state {
        case .connecting: Text("Conectando con tu Orbital…")
        // El estado primero: es lo que se busca de un vistazo.
        // Solo lo que hay en la TV (Fer, 15 dic 2026: «no se entiende eso del día, mejor quítalo»): mientras se pone al día,
        // el mismo texto se recorre con una luz (`dsLoadingSheen`) en vez de decirlo.
        case .fresh, .waiting, .catchingUp: what
        case .stale(let since):
            // Cuenta sola cada segundo: así se nota que el iPhone sigue esperando, no que se congeló. Pasado un minuto, en minutos.
            TimelineView(.periodic(from: since, by: 1)) { context in
                let seconds = max(0, Int(context.date.timeIntervalSince(since)))
                (seconds < 60 ? Text("Sin noticias de la TV hace \(seconds) s") : Text("Sin noticias de la TV hace \(seconds / 60) min")).monospacedDigit()
            }
        case .down(let issue): Self.down(issue)
        case .refused(let words): Text(verbatim: words)
        }
    }

    /// Qué tramo falló, en una línea.
    static func down(_ issue: ConnectionIssue?) -> Text { Text(verbatim: downWords(issue)) }
    static func downWords(_ issue: ConnectionIssue?) -> String {
        switch issue {
        case .noInternet: String(localized: "El iPhone no tiene internet")
        case .tunnelDown: String(localized: "No llego a tu casa: el túnel no contesta")
        case .orbitalDown: String(localized: "La TV no contesta: puede estar apagada")
        case .tokenChanged: String(localized: "La TV ya no reconoce este iPhone")
        case nil: String(localized: "La TV no contesta")
        }
    }
}
