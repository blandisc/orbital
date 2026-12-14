import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Cualquier toque en la ventana de Orbital, sin quitárselo a nadie (nunca se reconoce: avisa y falla). Lo usa la pausa que
/// espera al catálogo para saber que ya estás haciendo otra cosa.
final class AnyTouch: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private static var current: AnyTouch?
    private var onTouch: (() -> Void)?

    static func watch(_ onTouch: @escaping () -> Void) {
        stop()
        // En frío, la dirección llega antes de que la ventana sea la principal: `AppWindows` da la primera de la escena.
        guard let window = AppWindows.keyWindow else { return }
        let watcher = AnyTouch(target: nil, action: nil)
        watcher.onTouch = onTouch
        watcher.cancelsTouchesInView = false
        watcher.delaysTouchesBegan = false
        watcher.delaysTouchesEnded = false
        watcher.delegate = watcher
        window.addGestureRecognizer(watcher)
        current = watcher
    }

    static func stop() {
        guard let watcher = current else { return }
        current = nil
        watcher.onTouch = nil   // un toque que ya iba en camino tampoco avisa
        watcher.view?.removeGestureRecognizer(watcher)
    }

    /// El dedo del primer toque y dónde empezó: solo se mide ese (octava revisión del 14 dic 2026). Un toque o un
    /// desplazamiento en Orbital cuentan; lo que empieza en la franja de abajo (la del gesto de iOS para ir al inicio) no.
    private weak var finger: UITouch?
    private var startedInBottomStrip = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        // Se queda en `.possible` hasta que termine (nunca se reconoce: no le quita el toque a nadie).
        guard finger == nil, let touch = touches.first, let view else { return }
        finger = touch
        startedInBottomStrip = touch.location(in: view).y > view.bounds.maxY - view.safeAreaInsets.bottom
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }   // otro dedo: se sigue esperando al primero
        defer { self.finger = nil; state = .failed }
        guard !startedInBottomStrip, let touched = onTouch else { return }
        // Después de que el toque siga su camino, y solo con Orbital al frente (no un toque que llegó al irse).
        DispatchQueue.main.async { [weak self] in
            guard UIApplication.shared.applicationState == .active, let self, self.onTouch != nil else { return }
            self.onTouch = nil
            touched()
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        finger = nil
        state = .failed   // iOS se llevó el toque (un gesto del sistema): no cuenta
    }

    override func reset() {
        super.reset()
        finger = nil
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
