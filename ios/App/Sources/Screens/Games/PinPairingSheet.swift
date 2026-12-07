import OrbitalCore
import SwiftUI

/// SD-A: la hoja de «Emparejar con PIN». Dice en cada paso qué hacer (ir a Ajustes, escribir el PIN) y enseña el PIN grande.
/// Los pasos los lleva `PinPairingRunner`; aquí solo se pintan. Cerrar la hoja con un emparejamiento en curso no lo corta
/// (Fer va a Ajustes y vuelve): se cancela con el botón.
struct PinPairingSheet: View {
    var runner: PinPairingRunner
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: DS.Space.s4) {
            Image(systemName: icon).font(DS.TextRecipe.display.font).foregroundStyle(tint).accessibilityHidden(true)
            Text(title).font(DS.TextRecipe.title.font).multilineTextAlignment(.center)
            if case .pin(let pin) = runner.step {
                Text(PinPairing.spaced(pin)).font(DS.TextRecipe.stat.font).foregroundStyle(DS.accent)
                    .accessibilityIdentifier("pin-pairing-pin").accessibilityLabel(Text("PIN \(pin.map(String.init).joined(separator: " "))"))
            }
            Text(detail).font(DS.TextRecipe.body.font).foregroundStyle(DS.textMuted).multilineTextAlignment(.center)
            actions
        }
        .padding(.horizontal, DS.Space.gutter).padding(.bottom, DS.Space.sheetBottom).padding(.top, DS.Space.s8)
        .frame(maxWidth: .infinity)
        .background(DS.bg)
        .interactiveDismissDisabled(runner.isRunning)
        .fittedSheet()
    }

    @ViewBuilder private var actions: some View {
        switch runner.step {
        case .done:
            Button { dismiss() } label: { Text("Listo").frame(maxWidth: .infinity) }.dsPrimaryButton().dsControlSize(.large)
        case .failed(.noEngine):
            Button { dismiss() } label: { Text("Cerrar").frame(maxWidth: .infinity) }.dsGlassButton().dsControlSize(.large)
        case .failed:
            Button { runner.start() } label: { Text("Intentar otra vez").frame(maxWidth: .infinity) }.dsPrimaryButton().dsControlSize(.large)
            Button { dismiss() } label: { Text("Cerrar").frame(maxWidth: .infinity) }.dsGlassButton().dsControlSize(.large)
        case .idle, .starting, .waitingForSettings, .pin, .saving:
            if case .waitingForSettings = runner.step, let url = URL(string: UIApplication.openSettingsURLString) {
                Button { UIApplication.shared.open(url) } label: { Text("Abrir Ajustes").frame(maxWidth: .infinity) }
                    .dsPrimaryButton().dsControlSize(.large)
            }
            Button { runner.cancel() } label: { Text("No emparejar ahora").frame(maxWidth: .infinity) }.dsGlassButton().dsControlSize(.large)
                .disabled(runner.step == .saving)
        }
    }

    private var icon: String {
        switch runner.step {
        case .done: "checkmark.circle"
        case .failed: "exclamationmark.triangle"
        case .pin: "number.circle"
        default: "iphone.gen3.radiowaves.left.and.right"
        }
    }

    private var tint: Color {
        switch runner.step {
        case .done: DS.accent
        case .failed: DS.warning
        default: DS.textMuted
        }
    }

    private var title: LocalizedStringKey {
        switch runner.step {
        case .idle, .starting: "Preparando el emparejamiento…"
        case .waitingForSettings: "Abre Modo desarrollador y toca «Orbital»"
        case .pin: "Escribe este PIN"
        case .saving: "Guardando…"
        case .done: "Emparejado"
        case .failed(let failure): Self.failureTitle(failure)
        }
    }

    private var detail: LocalizedStringKey {
        switch runner.step {
        case .idle, .starting: "Un momento."
        case .waitingForSettings: "En Ajustes, abre Privacidad y seguridad, luego Modo desarrollador. Orbital sigue esperando aunque salgas de la app."
        case .pin: "En Modo desarrollador, donde tocaste «Orbital». También te llegó en una notificación."
        case .saving: "Ya casi."
        case .done: "El modo rápido ya puede preparar tus juegos de Switch y Xbox."
        case .failed(let failure): Self.failureDetail(failure)
        }
    }

    static func failureTitle(_ failure: PinPairing.Failure) -> LocalizedStringKey {
        switch failure {
        case .timedOut: "Pasaron 5 minutos"
        case .cancelled: "Lo cancelaste"
        case .network: "Orbital no pudo anunciarse"
        case .notSaved: "No se pudo guardar"
        case .noEngine: "Falta el motor del modo rápido"
        case .other: "No se pudo emparejar"
        }
    }

    static func failureDetail(_ failure: PinPairing.Failure) -> LocalizedStringKey {
        switch failure {
        case .timedOut: "El iPhone no se conectó a tiempo. Vuelve a intentarlo y toca «Orbital» en Modo desarrollador."
        case .cancelled: "No se guardó nada. Puedes intentarlo otra vez cuando quieras."
        case .network: "Revisa que Orbital tenga permiso de red local (en Ajustes, abre Orbital), y que estés en wifi."
        case .notSaved: "El iPhone se emparejó, pero Orbital no pudo guardar el archivo. Intenta otra vez."
        case .noEngine: "Esta instalación de Orbital no trae el motor. Importa el archivo de emparejamiento de StikDebug."
        case .other: "Intenta otra vez. Si sigue igual, importa el archivo de emparejamiento de StikDebug."
        }
    }
}
