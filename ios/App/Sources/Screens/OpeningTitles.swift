import SwiftUI
import OrbitalCore

/// Abre la ficha de un estado (`openTitle`): en el panel si lo hay; si no, encima de la pila de la pestaña (`AppUI.pushTitle`).
/// Antes era `navigationDestination(item:)`, y con una ficha abierta así, tocar una sugerencia (B) abría B y volvía a poner A
/// encima: «Atrás» enseñaba B (Fer, 5 dic 2026). Esa forma no se mezcla con las que empujan por valor; ahora todo es la pila.
private struct OpeningTitles: ViewModifier {
    @Binding var item: TitleRoute?
    @Environment(\.titlePanel) private var panel

    func body(content: Content) -> some View {
        content
            .onChange(of: item) { _, route in
                guard let route else { return }
                if let panel { panel(route) } else { AppEnvironment.shared.ui.pushTitle = route }
                item = nil
            }
    }
}

extension View {
    /// Receta: la ficha que pide `item` (en el panel en iPad y Mac; a pantalla completa en el iPhone).
    func openingTitles(item: Binding<TitleRoute?>) -> some View { modifier(OpeningTitles(item: item)) }
}
