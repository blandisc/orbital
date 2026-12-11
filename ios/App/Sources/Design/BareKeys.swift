import SwiftUI
import UIKit

/// Teclas sueltas, sin ⌘ (1, 2, 3, espacio), para una pantalla abierta con teclado en la Mac y el iPad. En la Mac,
/// `keyboardShortcut` y `onKeyPress` sin modificador no llegaban (10 dic 2026, Decide por mí); un `UIKeyCommand` con
/// prioridad sobre el sistema sí. Solo mientras la vista está en pantalla; no le quita el teclado a un campo de texto.
struct BareKeys: UIViewRepresentable {
    let keys: [String]
    let action: (String) -> Void

    func makeUIView(context: Context) -> KeyView { KeyView() }
    func updateUIView(_ view: KeyView, context: Context) { view.keys = keys; view.action = action }

    final class KeyView: UIView {
        var keys: [String] = []
        var action: (String) -> Void = { _ in }
        override var canBecomeFirstResponder: Bool { true }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { DispatchQueue.main.async { [weak self] in self?.becomeFirstResponder() } }
        }
        override var keyCommands: [UIKeyCommand]? {
            keys.map { key in
                let c = UIKeyCommand(input: key, modifierFlags: [], action: #selector(pressed(_:)))
                c.wantsPriorityOverSystemBehavior = true
                return c
            }
        }
        @objc private func pressed(_ command: UIKeyCommand) { if let input = command.input { action(input) } }
    }
}
