import SwiftUI

/// Las dos preguntas que se quedan como diálogo del sistema (`docs/ios-interfaz.md` § «Las preguntas son tarjetas de la
/// app»): confirmar algo corto que borra, quita o desconecta (sí o no), y pedir un nombre (el campo de texto del sistema).
/// Las pantallas usan estas recetas; la excepción al sistema vive solo aquí.
extension View {
    /// Confirmación corta y destructiva: título siempre visible, el botón destructivo y el de dejarlo como está.
    func dsConfirm<A: View, M: View>(_ title: Text, isPresented: Binding<Bool>,
                                     @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        confirmationDialog(title, isPresented: isPresented, titleVisibility: .visible, actions: actions, message: message)   // ds-exception: la receta de confirmar (sí o no corto)
    }

    /// La misma, sin texto de apoyo.
    func dsConfirm<A: View>(_ title: Text, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View {
        dsConfirm(title, isPresented: isPresented, actions: actions) { EmptyView() }
    }

    /// La misma sobre un elemento: se abre cuando `item` tiene algo y se cierra vaciándolo.
    func dsConfirm<T, A: View, M: View>(_ title: Text, item: Binding<T?>,
                                        @ViewBuilder actions: @escaping (T) -> A, @ViewBuilder message: @escaping (T) -> M) -> some View {
        let shown = Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        let current = item.wrappedValue
        return dsConfirm(title, isPresented: shown) {
            if let current { actions(current) }
        } message: {
            if let current { message(current) }
        }
    }

    /// Pide un nombre: el campo de texto del sistema con sus botones (crear o guardar, y dejarlo).
    func dsNamePrompt<A: View, M: View>(_ title: LocalizedStringKey, isPresented: Binding<Bool>,
                                        @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        alert(title, isPresented: isPresented, actions: actions, message: message)   // ds-exception: la receta de pedir un nombre (el campo de texto del sistema)
    }

    /// La misma, sin texto de apoyo.
    func dsNamePrompt<A: View>(_ title: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> A) -> some View {
        dsNamePrompt(title, isPresented: isPresented, actions: actions) { EmptyView() }
    }
}
