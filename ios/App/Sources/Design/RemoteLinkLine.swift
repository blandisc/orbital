import SwiftUI
import OrbitalCore
import OrbitalModels

/// CT-C (Fer, 14 dic 2026): la línea de arriba del control. Dice siempre qué cree el iPhone que hay en la TV y qué tan al día
/// está, para no tener que adivinar si «se trabó»:
/// - **al día**: punto turquesa, «Al día · Reproduciendo en la TV» (el estado primero; «Poniéndose al día…» al volver);
/// - **esperando**: una orden sin «recibido» pasado medio segundo, solo el punto ámbar;
/// - **no la tomó**: la TV recibió la tecla pero otra cosa está al frente («El juego está al frente: solo Inicio llega»);
/// - **sin noticias**: «Sin noticias de la TV hace 9 s», punto ámbar (el control saca su pad básico);
/// - **se cayó**: qué tramo falló (el internet del iPhone, el túnel, la TV) con «Intentar ya»; se pone al día solo al volver.
struct RemoteLinkLine: View {
    enum State: Equatable { case connecting, catchingUp, fresh, waiting, stale(since: Date), down(ConnectionIssue?)
        /// La TV recibió la tecla pero no la tomó (`remote_truth`): cuál y por qué, en palabras (`refusedLine`).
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
        HStack(spacing: DS.Space.s2) {
            Circle().fill(dot).frame(width: DS.Remote.linkDot, height: DS.Remote.linkDot).accessibilityHidden(true)
            label.font(DS.TextRecipe.footnote.font).foregroundStyle(calm ? DS.textMuted : DS.text)
                .lineLimit(lines).minimumScaleFactor(DS.Size.statScale)
        }
    }

    @ViewBuilder private var trailing: some View {
        if case .down = state {
            Button("Intentar ya", action: retry).dsSecondaryButton().dsControlSize(.small)
                .accessibilityIdentifier("remote-link-retry")
        } else if state == .connecting || state == .catchingUp {
            DSSpinner(small: true)
        } else if let players, !players.isEmpty {
            RemoteControllers(players: players)
                .dynamicTypeSize(...DS.Remote.controllersTypeMax)   // van a su tamaño (`fixedSize`): más grandes ensanchaban la hoja del Duo cerrado
        }
    }

    private var isDown: Bool { if case .down = state { true } else { false } }
    private var calm: Bool { state == .fresh || state == .waiting }
    /// El tipo de estado, sin la hora: lo que cambia y vale la pena anunciar.
    private var kind: Int {
        switch state { case .connecting: 0; case .catchingUp: 1; case .fresh: 2; case .waiting: 3; case .stale: 4; case .down: 5; case .refused: 6 }
    }

    private var dot: Color {
        if flashing { return DS.warning }
        switch state {
        case .fresh: return DS.fresh   // el turquesa del puntito del logo
        case .connecting, .catchingUp: return DS.textFaint
        case .waiting, .stale, .refused: return DS.warning   // esperando el «recibido»: solo cambia el punto, el texto se queda
        case .down: return DS.danger
        }
    }

    @ViewBuilder private var label: some View {
        switch state {
        case .connecting: Text("Conectando con tu Orbital…")
        // El estado primero: es lo que se busca de un vistazo.
        case .fresh, .waiting: Text("Al día · \(what)")
        case .catchingUp: Text("Poniéndose al día…")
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
    /// A dónde fue la tecla que la TV no tomó, en palabras.
    /// La línea de una tecla que no llegó: cuál, y lo que dijo la TV (`detail`) o a dónde fue.
    /// Primero nuestras palabras (traducidas) para un `target` conocido; lo que dijo la TV solo si no lo es. Con la tecla y
    /// sin otra razón, solo «Abajo no llegó» (no «Abajo no llegó · La TV no tomó la tecla»).
    static func refusedLine(_ refusal: TVNowModel.Refusal, key: OrbitalRemote.InputAction?) -> String {
        let name = key.flatMap(keyName)
        let why: String? = switch refusal {
        case .other: refusedWords("other")
        case .game: refusedWords("game")
        case .offline: refusedWords("offline")
        case .said(let detail): detail
        case .unknown: name == nil ? refusedWords("") : nil
        }
        guard let name else { return why ?? refusedWords("") }
        guard let why else { return String(localized: "\(name) no llegó") }
        return String(localized: "\(name) no llegó · \(why)")
    }

    static func keyName(_ key: OrbitalRemote.InputAction) -> String? {
        switch key {
        case .up: String(localized: "Arriba")
        case .down: String(localized: "Abajo")
        case .left: String(localized: "Izquierda")
        case .right: String(localized: "Derecha")
        case .select: String(localized: "Elegir")
        case .back: String(localized: "Atrás")
        case .home: String(localized: "Inicio")
        case .menu: String(localized: "Menú")
        case .search: String(localized: "Buscar")
        case .options: String(localized: "Opciones")
        case .pageleft: String(localized: "Anterior")
        case .pageright: String(localized: "Siguiente")
        case .alt, .prevsection, .nextsection, .refresh: nil
        }
    }

    static func refusedWords(_ target: String) -> String {
        switch target {
        case "other": String(localized: "Otra app está al frente en la TV: Inicio trae Orbital")
        case "game": String(localized: "El juego está al frente: solo Inicio llega")
        case "offline": String(localized: "La pantalla de la TV no está lista")
        default: String(localized: "La TV no tomó la tecla")
        }
    }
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
