import SwiftUI

// La deriva del muro de Explorar (la portada del mosaico, `ParaTiB.swift`): la vista que aloja cada columna y la baja con
// Core Animation. Vive aparte para que `ParaTiB.swift` quepa en su tope de líneas.
// Solo baja si `CoreDrift` la prende (`enabled`): la portada la deja quieta con «Reducir movimiento» y en la Mac
// (`ThisDevice.ambientMotion`, en `ParaTiB.swift`).

/// La vista de `CoreDrift`: aloja la tira de SwiftUI y anima su capa hacia abajo, sin fin.
final class DriftView: UIView {
    let host: UIHostingController<AnyView>
    var key: [String] = []
    private let contentHeight: CGFloat, loop: CGFloat, duration: Double, phase: Double, rising: Bool
    private var enabled = false, running = false
    private static let animationKey = "orbital.coverDrift"

    init(_ content: AnyView, contentHeight: CGFloat, loop: CGFloat, duration: Double, phase: Double, rising: Bool) {
        host = UIHostingController(rootView: content)
        self.contentHeight = contentHeight; self.loop = loop; self.duration = duration; self.phase = phase; self.rising = rising
        host.safeAreaRegions = []   // el muro no se recorre por la barra ni la isla: va de orilla a orilla
        host.view.backgroundColor = .clear
        host.view.isUserInteractionEnabled = false
        host.view.accessibilityElementsHidden = true
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        clipsToBounds = true
        addSubview(host.view)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        host.view.frame = CGRect(x: 0, y: 0, width: bounds.width, height: contentHeight)
    }

    /// Al volver a la ventana la animación sigue ahí; si iOS la quitó, se vuelve a poner. El controlador del muro se cuelga del
    /// de la pantalla (como pide UIKit: tamaño de letra, apariencia y cambios de ventana; auditoría del 31 oct, B8) una sola vez
    /// y se descuelga al irse el muro (`deinit`): antes cada cambio de pestaña acomodaba otra vez ~200 pósters en el hilo
    /// principal (Fernando, 1 nov 2026: «Explorar cambia lento»).
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, let parent = owningController, host.parent !== parent {
            if host.parent != nil { host.willMove(toParent: nil); host.removeFromParent() }
            parent.addChild(host)
            host.didMove(toParent: parent)
        }
        sync()
    }

    deinit {
        MainActor.assumeIsolated { [host] in
            guard host.parent != nil else { return }
            host.willMove(toParent: nil)
            host.removeFromParent()
        }
    }

    /// El controlador más cercano hacia arriba (el de SwiftUI que pinta esta pantalla).
    private var owningController: UIViewController? {
        var next = superview?.next
        while let responder = next {
            if let controller = responder as? UIViewController { return controller }
            next = responder.next
        }
        return nil
    }

    /// A cuántos puntos por segundo baja ahora (negativo si sube; cero si está quieta).
    var fall: CGFloat {
        guard enabled, running, duration > 0 else { return 0 }
        return (rising ? -1 : 1) * loop / CGFloat(duration)
    }

    func set(enabled: Bool, running: Bool) {
        guard enabled != self.enabled || running != self.running else { return }
        (self.enabled, self.running) = (enabled, running)
        sync()
    }

    private func sync() {
        let layer = host.view.layer
        guard enabled else {
            layer.removeAnimation(forKey: Self.animationKey)
            (layer.speed, layer.timeOffset, layer.beginTime) = (1, 0, 0)
            layer.transform = CATransform3DMakeTranslation(0, -loop * CGFloat(phase), 0)
            return
        }
        if layer.animation(forKey: Self.animationKey) == nil, window != nil {
            layer.transform = CATransform3DIdentity
            let fall = CABasicAnimation(keyPath: "transform.translation.y")
            fall.fromValue = rising ? 0 : -loop
            fall.toValue = rising ? -loop : 0
            fall.duration = duration
            fall.timeOffset = duration * phase
            fall.repeatCount = .infinity
            fall.timingFunction = CAMediaTimingFunction(name: .linear)
            fall.isRemovedOnCompletion = false   // sobrevive a que la app pase al fondo
            layer.add(fall, forKey: Self.animationKey)
        }
        // Pausa y reanuda en el mismo punto (el reloj de la capa se detiene; nada brinca al volver a la vista).
        if running, layer.speed == 0 {
            let pausedAt = layer.timeOffset
            (layer.speed, layer.timeOffset, layer.beginTime) = (1, 0, 0)
            layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - pausedAt
        } else if !running, layer.speed != 0 {
            let now = layer.convertTime(CACurrentMediaTime(), from: nil)
            (layer.speed, layer.timeOffset) = (0, now)
        }
    }
}
