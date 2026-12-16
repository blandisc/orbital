import UIKit

/// Un enlace de fuera (un widget, un aviso, el Centro de control) se ve: lo que tapaba la app (una lección, el control, una
/// hoja de versiones) se cierra antes; la ficha se abría debajo y no pasaba nada a la vista (revisión del 28 nov 2026). La guía
/// de la primera vez y el reproductor se quedan (`keep`). Devuelve si cerró algo (lo de abajo espera a que se vaya).
@MainActor enum LinkCovers {
    static func clear(keep: Bool, completion: (() -> Void)? = nil) -> Bool {
        guard !keep else { return false }
        guard let root = AppWindows.scenes.first(where: { $0.activationState == .foregroundActive })?.keyWindow?.rootViewController,
              root.presentedViewController != nil else { return false }
        root.dismiss(animated: true, completion: completion)
        return true
    }
}

/// Durante el cierre de una hoja solo se conserva el último destino pedido en esta ventana.
@MainActor final class CoverDestination {
    private var pending: (() -> Void)?

    func open(keep: Bool, _ action: @escaping () -> Void) {
        let waiting = pending != nil
        pending = action
        guard !waiting else { return }
        if !LinkCovers.clear(keep: keep, completion: { [weak self] in self?.finish() }) {
            finish()
        }
    }

    private func finish() {
        let action = pending
        pending = nil
        action?()
    }

    var isWaiting: Bool { pending != nil }
}
