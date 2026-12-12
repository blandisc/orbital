import Foundation
#if canImport(UIKit)
import GameController
import SwiftUI
import UIKit

/// Con mando no hay botones en la pantalla: el botón de inicio del mando (el del logotipo) regresa a Orbital, y al conectarlo
/// (o al abrir el juego con él ya conectado) un aviso dice «Para volver a Orbital, pica ⌂» con el dibujo de ese botón (Fer,
/// 11 dic 2026: «un botón que sea como el regresar a Orbital y que salga una notificación que diga para regresar a Orbital
/// pica esto»). Lo mismo que hace Orbital en sus juegos de dentro (`GamePads.onHome`). Cada app de consola lo llama una vez
/// cuando el juego lo abrió Orbital; los juegos que abres desde la app misma no cambian.
@MainActor public enum BotonDeInicio {
    private static var vigilante: NSObjectProtocol?
    private static var ventana: UIWindow?

    public static func empezar() {
        guard vigilante == nil else { return }
        vigilante = NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { nota in
            MainActor.assumeIsolated { if let mando = nota.object as? GCController { tomar(mando) } }
        }
        // El mando que ya estaba conectado al abrir: se dice una vez.
        if let mando = GCController.controllers().first(where: { $0.extendedGamepad != nil && !$0.isSnapshot }) { tomar(mando) }
    }

    /// Le pide a iOS el botón de inicio de ese mando (iOS lo usa para su propio menú de juegos) y avisa cómo volver.
    static func tomar(_ mando: GCController) {
        guard let inicio = mando.extendedGamepad?.buttonHome, !mando.isSnapshot else { return }
        inicio.preferredSystemGestureState = .alwaysReceive
        inicio.pressedChangedHandler = { _, _, apretado in
            guard apretado else { return }
            Task { @MainActor in PausaOrbital.abrirOrbital() }
        }
        avisar(nombre: mando.vendorName ?? "Mando", simbolo: inicio.sfSymbolsName ?? "house.circle")
    }

    static func avisar(nombre: String, simbolo: String) {
        guard let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        ventana?.isHidden = true
        let v = PassthroughWindow(windowScene: escena)
        v.windowLevel = .alert + 1
        let host = UIHostingController(rootView: AvisoDeMando(nombre: nombre, simbolo: simbolo))
        host.view.backgroundColor = .clear
        v.rootViewController = host
        v.isHidden = false
        ventana = v
        UIAccessibility.post(notification: .announcement, argument: "\(nombre) conectado. Para volver a Orbital, pica el botón de inicio del mando")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            guard ventana === v else { return }
            UIView.animate(withDuration: 0.25, animations: { v.alpha = 0 }) { _ in v.isHidden = true; if ventana === v { ventana = nil } }
        }
    }
}

/// Una ventana que no se queda con los toques: el juego sigue debajo.
private final class PassthroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}

/// El aviso, como el de Orbital (`DSToastPill` oscuro): arriba al centro, el mando, su nombre y cómo volver.
struct AvisoDeMando: View {
    let nombre: String
    let simbolo: String

    var body: some View {
        VStack {
            HStack(spacing: 10) {
                Image(systemName: "gamecontroller.fill").font(.system(size: 18, weight: .semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(nombre) conectado").font(.system(size: 15, weight: .semibold))
                    Text("Para volver a Orbital, pica \(Image(systemName: simbolo))").font(.system(size: 13)).opacity(0.8)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Capsule().fill(.black.opacity(0.78)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
            .padding(.top, 12)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}
#endif
