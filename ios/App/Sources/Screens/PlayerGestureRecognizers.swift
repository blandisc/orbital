import SwiftUI
import UIKit

/// Los gestos del reproductor que van con los reconocedores de iOS (conviven con los de SwiftUI).
struct TwoFingerTap: UIGestureRecognizerRepresentable {
    let action: () -> Void
    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
        let tap = UITapGestureRecognizer()
        tap.numberOfTouchesRequired = 2
        tap.numberOfTapsRequired = 1
        return tap
    }
    func handleUIGestureRecognizerAction(_ recognizer: UITapGestureRecognizer, context: Context) {
        if recognizer.state == .ended { action() }
    }
}

/// El pellizco del video con el reconocedor de iOS (Fernando, 8 nov: «no funciona el pellizco»): el `MagnifyGesture` de
/// SwiftUI nunca llegaba a terminar (en la bitácora no había ni un cambio de zoom), con el toque de dos dedos y el arrastre
/// encima. Este convive con ellos.
struct VideoPinch: UIGestureRecognizerRepresentable {
    let changed: (Double) -> Void
    let ended: (Double) -> Void
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }
    func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer {
        let pinch = UIPinchGestureRecognizer()
        pinch.delegate = context.coordinator
        pinch.cancelsTouchesInView = false
        return pinch
    }
    func handleUIGestureRecognizerAction(_ recognizer: UIPinchGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .changed: changed(Double(recognizer.scale))
        case .ended: ended(Double(recognizer.scale))
        case .cancelled, .failed: ended(1)
        default: break
        }
    }
}

/// El ×2 con el reconocedor de iOS (Fer, 3202: «cuando dejas picado la mitad de un segundo se quita»). Los gestos de SwiftUI
/// (pulsación larga + arrastre sin distancia) se podían terminar solos al empezar otro arrastre con el dedo temblando, y el
/// ×2 se iba aunque el dedo siguiera puesto. Este avisa «empezó» a los 0,3 s, sigue el movimiento del dedo desde donde estaba
/// al empezar (el anillo parte de 0 ahí) y solo avisa «terminó» cuando el dedo de verdad se levanta (o iOS cancela el toque).
struct FastForwardHold: UIGestureRecognizerRepresentable {
    let minimumDuration: TimeInterval
    let allowableMovement: CGFloat
    let began: () -> Void
    /// Cuánto se movió el dedo (a lo ancho y a lo alto) desde donde estaba al empezar el ×2.
    let moved: (CGSize) -> Void
    let ended: () -> Void
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var start: CGPoint = .zero
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }
    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = minimumDuration
        press.allowableMovement = allowableMovement   // antes de reconocerse; ya reconocido, el dedo se mueve libre
        press.cancelsTouchesInView = false
        press.delegate = context.coordinator
        return press
    }
    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let at = recognizer.location(in: recognizer.view), from = context.coordinator.start
        switch recognizer.state {
        case .began: context.coordinator.start = at; began()
        case .changed: moved(CGSize(width: at.x - from.x, height: at.y - from.y))
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}
