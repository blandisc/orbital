import SwiftUI

// El aire de una hoja según dónde se abre: abajo como hoja (iPhone, iPad, Mac) o en la mitad derecha del Duo abierto
// (`DuoSideSheet`, Screens/AppSheet.swift). Salió de `Projection.swift` (tope de 600 renglones; 30 nov 2026).

extension EnvironmentValues {
    /// La hoja va en la mitad derecha del Duo abierto (`DuoSideSheet`): sin asa ni barra de inicio debajo, su aire de arriba y
    /// de abajo es el de los lados.
    @Entry var inSidePanel = false
}

/// En el panel del Duo el alto lo da su contenido (`FitsItsContent`): el alto medido de la hoja, que trae el aire del asa, dejaba
/// un hueco arriba.
struct FittedFormSizing: ViewModifier {
    let idealHeight: CGFloat?
    @Environment(\.inSidePanel) private var panel

    func body(content: Content) -> some View {
        content.frame(idealHeight: panel ? nil : idealHeight).presentationSizing(.form.fitted(horizontal: false, vertical: true))
    }
}

struct SheetContent: ViewModifier {
    let sides: Bool, bottom: Bool
    @Environment(\.inSidePanel) private var panel

    func body(content: Content) -> some View {
        // En el panel, el margen de una hoja de iPhone (el de la app en el Duo abierto es mucho más ancho).
        content.padding(.horizontal, sides ? (panel ? DS.Space.s4 : DS.Space.gutter) : 0)
            .padding(.top, panel ? DS.Space.s4 : DS.Space.sheetTop)
            .padding(.bottom, bottom ? DS.Space.s4 : 0)
            .escapeCloses()
    }
}
