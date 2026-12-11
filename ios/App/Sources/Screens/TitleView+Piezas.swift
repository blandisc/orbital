import SwiftUI

// Piezas aparte de la ficha (`TitleView`): cada una lee una sola cosa, para que la ficha entera no se vuelva a armar.
// Separadas de `TitleView.swift` el 11 dic 2026 por su tope de líneas.

/// Cierra la pantalla cuando `closing` se vuelve verdadero. Aparte para que solo esta pieza lea `dismiss`, que cambia con cada
/// movimiento de la navegación (V9).
struct DismissWhen: ViewModifier {
    let closing: Bool
    @Environment(\.dismiss) private var dismiss
    func body(content: Content) -> some View {
        content.onChange(of: closing) { _, close in if close { dismiss() } }
    }
}

/// Lo de adentro de la ficha en su propia vista: SwiftUI lo arma en su turno y no dentro del cuerpo de `TitleView`, que es
/// grande y se copia en cada cierre (ver `framed`).
struct TitleLayoutHost: View {
    let make: () -> AnyView
    var body: some View {
        #if MAC_DRIVE
        let _ = MacDrive.body("host")
        #endif
        make()
    }
}
