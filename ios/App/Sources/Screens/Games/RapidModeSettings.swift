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
    @State private var pairing = false
    @State private var showsInfo = false
    /// Por qué no se pudo usar el archivo: no es de emparejamiento, o Orbital no lo pudo leer (dos arreglos distintos).
    @State private var importFailed: ImportFailure?
    enum ImportFailure { case notPairing, unreadable }
    /// Sube al importar: vuelve a mirar el aparato dentro de `.task` (se cancela solo), sin un `Task` suelto.
    @State private var probeAgain = 0
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if let state, state != .notIncluded {
                Section {
                    LabeledContent {
                        Text(Self.status(state)).foregroundStyle(state == .ready ? DS.accent : DS.textMuted)
                    } label: {
                        HStack(spacing: 0) {
                            Label("Modo rápido", systemImage: "bolt")
                            DSInfoButton(label: "Qué es el modo rápido") { showsInfo = true }.accessibilityIdentifier("rapid-mode-info-button")
                                .appSheet(isPresented: $showsInfo) { RapidModeInfoSheet() }
                                .task { if Demo.isOn, Demo.has("-demo-rapid-info") { _ = await Task.nap(for: DS.Games.demoLaunch); showsInfo = true } }   // capturas de la ⓘ
                        }
                    }
                    if case .problem(let problem) = state {
                        Button { act(problem.fix) } label: { Label(Self.fixTitle(problem.fix), systemImage: Self.fixIcon(problem.fix)) }
                        // SD-A: con el PIN como arreglo, importar el archivo de StikDebug queda como segunda opción.
                        if problem == .notPaired {
                            Button { act(.importPairing) } label: { Label(Self.fixTitle(.importPairing), systemImage: Self.fixIcon(.importPairing)) }
                        }
                    }
                } header: { Text("Tus consolas") } footer: {   // edición: el modo rápido solo existe en Ultra (con `.notIncluded` la sección no sale)
                    Text(Self.footer(state, importFailed))
                }
            }
        }
        .task(id: [phase == .active ? 1 : 0, probeAgain]) {
            guard phase == .active else { return }
            state = await RapidModeProbe.state()
            // Con el modo rápido listo, la VPN de Orbital se deja instalada aquí, donde la pregunta de iOS tiene sentido, y no
            // en el telón del primer juego (10 dic 2026).
            #if DEBUG
            if Demo.isOn { return }   // la demostración no instala la VPN de verdad
            #endif
            if state == .ready { await LocalTunnel.install(); await DeveloperImage.ensure() }
        }
        .appSheet(isPresented: $pairing, onDismiss: { PinPairingRunner.shared.reset(); probeAgain += 1 }) {
            PinPairingSheet(runner: PinPairingRunner.shared)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.propertyList, .data]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { importFailed = .unreadable; probeAgain += 1; return }
            importFailed = RapidMode.savePairingFile(data) ? nil : .notPairing
            probeAgain += 1
        }
    }

    /// El pie de «Tus consolas»: si el último archivo falló, por qué; si no, el estado del modo rápido.
    static func footer(_ state: RapidMode.State, _ failure: ImportFailure?) -> LocalizedStringKey {
        switch failure {
        case .notPairing: "Ese archivo no es de emparejamiento. Búscalo en StikDebug, en la sección Emparejamiento."
        case .unreadable: "No se pudo abrir el archivo. Cópialo a «En mi iPhone» en Archivos y elígelo de ahí."
        case nil: footer(state)
        }
    }

    private func act(_ fix: RapidMode.Fix) {
        switch fix {
        case .pairWithPIN: importFailed = nil; PinPairingRunner.shared.start(); pairing = true
        case .importPairing: importFailed = nil; importing = true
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
        case .ready, .notIncluded: "Al tocar «Jugar», Orbital prepara el juego y lo abre rápido, sin otras apps."
        case .problem(.notPaired): "Orbital se empareja con tu iPhone con un PIN. Se hace una sola vez. Si ya tienes un archivo de emparejamiento, también puedes importarlo."
        case .problem(.noWiFi): "El modo rápido necesita wifi. Mientras, los juegos abren más lento."
        case .problem(.noVPN): "Esta versión de Orbital no trae su propia VPN. Mientras, los juegos abren más lento."
        }
    }

    static func fixTitle(_ fix: RapidMode.Fix) -> LocalizedStringKey {
        switch fix {
        case .pairWithPIN: "Emparejar con PIN"
        case .importPairing: "Importar archivo de emparejamiento"
        case .openWiFi: "Abrir Ajustes"
        case .openStikDebug: "Abrir StikDebug"
        }
    }

    static func fixIcon(_ fix: RapidMode.Fix) -> String {
        switch fix {
        case .pairWithPIN: "number.circle"
        case .importPairing: "square.and.arrow.down"
        case .openWiFi: "wifi"
        case .openStikDebug: "bolt"
        }
    }
}
