import SwiftUI

/// La ⓘ discreta que explica lo de al lado: un solo ícono (`DS.Symbol.info`), en gris, con el toque de 44 pt. Abre una hoja
/// con la explicación (`appSheet`). Es el mismo botón de «Versión» y de Ajustes › Juegos › Modo rápido (4 dic 2026).
struct DSInfoButton: View {
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: DS.Symbol.info).font(DS.TextRecipe.section.font) }
            .buttonStyle(.plain).foregroundStyle(DS.textMuted)
            .frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)
            .contentShape(Rectangle())
            .accessibilityLabel(Text(label))
    }
}
