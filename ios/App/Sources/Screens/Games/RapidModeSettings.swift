import OrbitalCore
import SwiftUI
import UniformTypeIdentifiers

/// Ajustes › Juegos › Modo rápido (JT-1): si Orbital ya puede preparar los juegos de Switch y Xbox sin pasar por
/// StikDebug y, si no, qué falta y su arreglo. Solo en Ultra y en el iPhone; en las demás no aparece.
struct RapidModeSection: View {
    /// Empieza con lo que se sabe al instante (edición, emparejamiento, VPN): si empezara vacío, el `Group` no tendría nada
    /// y su `.task` nunca correría (así no salía en la 3002). La revisión completa (wifi) llega en `.task`.
    @State private var state: RapidMode.State? = RapidModeProbe.quickState()
    @State private var importing = false
    @State private var importFailed = false
    /// Sube al importar: vuelve a mirar el aparato dentro de `.task` (se cancela solo), sin un `Task` suelto.
    @State private var probeAgain = 0
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if let state, state != .notIncluded {
                Section {
                    LabeledContent {
                        Text(Self.status(state)).foregroundStyle(state == .ready ? DS.accent : DS.textMuted)
                    } label: { Label("Modo rápido", systemImage: "bolt") }
                    if case .problem(let problem) = state {
                        Button { act(problem.fix) } label: { Label(Self.fixTitle(problem.fix), systemImage: Self.fixIcon(problem.fix)) }
                    }
                } header: { Text("Switch y Xbox") } footer: {
                    Text(importFailed ? "Ese archivo no es de emparejamiento. Búscalo en StikDebug, en la sección Emparejamiento."
                                      : Self.footer(state))
                }
            }
        }
        .task(id: [phase == .active ? 1 : 0, probeAgain]) { if phase == .active { state = await RapidModeProbe.state() } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.propertyList, .data]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do { importFailed = !RapidMode.savePairingFile(try Data(contentsOf: url)) } catch { importFailed = true }
            probeAgain += 1
        }
    }

    private func act(_ fix: RapidMode.Fix) {
        switch fix {
        case .importPairing: importFailed = false; importing = true
        case .openWiFi: if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        case .openStikDebug: GameMissing.openStikDebug()
        }
    }

    static func status(_ state: RapidMode.State) -> LocalizedStringKey {
        switch state {
        case .ready, .notIncluded: "Listo"
        case .problem(.notPaired): "Falta emparejar"
        case .problem(.noWiFi): "Falta wifi"
        case .problem(.noVPN): "Falta la VPN"
        }
    }

    static func footer(_ state: RapidMode.State) -> LocalizedStringKey {
        switch state {
        case .ready, .notIncluded: "Al tocar «Jugar», Orbital prepara el juego y lo abre, sin pasar por StikDebug."
        case .problem(.notPaired): "Orbital necesita el archivo de emparejamiento de StikDebug. Se pide una sola vez."
        case .problem(.noWiFi): "El modo rápido necesita wifi. Mientras, los juegos se abren con StikDebug, como antes."
        case .problem(.noVPN): "Prende la VPN en StikDebug y regresa. Mientras, los juegos se abren con StikDebug, como antes."
        }
    }

    static func fixTitle(_ fix: RapidMode.Fix) -> LocalizedStringKey {
        switch fix {
        case .importPairing: "Importar el emparejamiento"
        case .openWiFi: "Abrir Ajustes"
        case .openStikDebug: "Abrir StikDebug"
        }
    }

    static func fixIcon(_ fix: RapidMode.Fix) -> String {
        switch fix {
        case .importPairing: "square.and.arrow.down"
        case .openWiFi: "wifi"
        case .openStikDebug: "bolt"
        }
    }
}
