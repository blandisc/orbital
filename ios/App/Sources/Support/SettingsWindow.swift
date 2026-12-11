import SwiftUI
import UIKit

/// AJ-C (Fernando, 11 dic 2026): en la Mac, Ajustes vive en su propia ventana, como en Mail o Safari. Antes se empujaba dentro
/// de la ventana principal y abrirla congelaba ~0.8 s (Inicio se reacomodaba detrás). iPhone e iPad: igual que siempre (la pila).
/// ⌘, con la ventana ya abierta la trae al frente; cerrarla no toca la ventana principal.
@MainActor enum SettingsWindow {
    /// El nombre de su escena (`WindowGroup(id:)` en `OrbitalApp`).
    static let id = "ajustes"
    /// La escena de Ajustes, si está abierta (la anota la misma ventana al aparecer).
    fileprivate(set) static weak var scene: UIWindowScene?
    /// Pedida y todavía sin aparecer: una segunda orden no abre otra ventana.
    private static var requested = false

    /// Abre la ventana de Ajustes o, si ya está abierta, la trae al frente.
    static func open(_ openWindow: OpenWindowAction) {
        if let scene {
            UIApplication.shared.requestSceneSessionActivation(scene.session, userActivity: nil, options: nil, errorHandler: nil)
        } else if !requested {
            requested = true
            openWindow(id: id)
        }
    }

    /// La cierra (sin tocar la ventana principal). La usan las mediciones (`MacDrive closesettings`).
    static func close() {
        guard let scene else { return }
        UIApplication.shared.requestSceneSessionDestruction(scene.session, options: nil, errorHandler: nil)
    }

    /// Una lección abierta desde Ajustes terminó con un botón de Ajustes («Ordenar mis idiomas»…): esta ventana, al frente.
    static func showSettings() {
        guard let scene else { return }
        UIApplication.shared.requestSceneSessionActivation(scene.session, userActivity: nil, options: nil, errorHandler: nil)
    }

    /// Lo que se abre desde Ajustes y vive en la ventana principal (una lección, la guía): esa ventana al frente.
    static func showMain() {
        guard let main = AppWindows.scenes.first(where: { $0 !== scene }) else { return }
        UIApplication.shared.requestSceneSessionActivation(main.session, userActivity: nil, options: nil, errorHandler: nil)
    }

    /// La primera vez, del tamaño `DS.Mac.settingsWindow` (se fija un instante y se suelta, como `AppWindows.openWideOnce`).
    fileprivate static func adopt(_ newScene: UIWindowScene) {
        guard scene !== newScene else { return }
        scene = newScene
        requested = false
        guard let limits = newScene.sizeRestrictions else { return }
        let key = "mac.settings.sized"
        limits.minimumSize = WindowMetrics.minimum
        guard !UserDefaults.standard.bool(forKey: key) || Demo.isOn else { return }
        UserDefaults.standard.set(true, forKey: key)
        limits.minimumSize = DS.Mac.settingsWindow
        limits.maximumSize = DS.Mac.settingsWindow
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            limits.minimumSize = WindowMetrics.minimum
            limits.maximumSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        }
    }
}

/// Lo que dibuja la ventana de Ajustes: la misma `SettingsView` de la Mac (lista y página), con su pila para lo que se abre.
struct SettingsWindowRoot: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        NavigationStack { SettingsView() }
            .background(SceneReader { SettingsWindow.adopt($0) })
            .onAppear { env.applyAppearance() }
            // Una lección o la guía se abren en la ventana principal: que se vea.
            .onChange(of: env.ui.openLesson) { _, lesson in if lesson != nil { SettingsWindow.showMain() } }
            .onChange(of: env.ui.showingGuide) { _, shows in if shows { SettingsWindow.showMain() } }
    }
}

/// Avisa en qué escena quedó la vista (para anotar la ventana de Ajustes).
private struct SceneReader: UIViewRepresentable {
    let found: (UIWindowScene) -> Void
    func makeUIView(context: Context) -> Probe { Probe(found: found) }
    func updateUIView(_ view: Probe, context: Context) {}
    final class Probe: UIView {
        let found: (UIWindowScene) -> Void
        init(found: @escaping (UIWindowScene) -> Void) { self.found = found; super.init(frame: .zero); isUserInteractionEnabled = false }
        required init?(coder: NSCoder) { nil }
        override func didMoveToWindow() { if let scene = window?.windowScene { found(scene) } }
    }
}
