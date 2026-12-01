import SwiftUI

/// Gestos que da iOS 27 y que antes armábamos a mano o no había (1 dic 2026). En iOS 26 y con el Xcode de la CI (26.3) no
/// hacen nada: todo queda como hoy.
///
/// Arrastrar pósters para ordenarlos (`reorderable`) se probó el 1 dic 2026 en «Mi lista» y SwiftUI de iOS 27.2 cierra la
/// app al soltar («Unexpected identifier type. Expected String, got String»): no se usa hasta que Apple lo arregle.

extension View {
    /// Deslizar una fila para sus acciones fuera de una `List` (iOS 27, `swipeActionsContainer`). En iOS 26 la fila no se
    /// desliza y sus acciones siguen en el menú al mantener el dedo.
    @ViewBuilder func swipesRows() -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { swipeActionsContainer() } else { self }
        #else
        self
        #endif
    }
}
