import SwiftUI

// SD2-A (Fernando, 26 nov 2026): una sola fila para toda la app. Antes cada pantalla armaba la suya (Ajustes, «Guardar en…»,
// versiones, subtítulos, control) con su propio ícono, aire y alto; ahora todas salen de aquí y miden igual.
// `DesignTests.testNoNewRowsCardsOrSheetsOutsideTheCatalog` impide crear otra.

/// Lo de la izquierda de cualquier fila: el ícono en su color (en su columna, para que los nombres queden alineados), el nombre
/// y, debajo, el detalle en gris. Es el `label` de los renglones de lista del sistema (Ajustes, menús, interruptores).
struct DSRowLabel: View {
    let title: Text
    var detail: Text?
    var symbol: String?
    /// `symbol` es un símbolo propio del catálogo de la app (la dona de Los Simpson), no uno del sistema.
    var custom = false
    var tint: Color = DS.textMuted
    /// El logo de una plataforma en la columna del ícono (Tus plataformas, FR-5 A), en vez de `symbol`.
    var logo: String?
    @ScaledMetric(relativeTo: .headline) private var glyph = DS.SettingsLook.rowGlyph
    @ScaledMetric(relativeTo: .headline) private var iconWidth = DS.SettingsLook.rowIcon

    var body: some View {
        if let logo {
            Label { name } icon: { DSPlatformLogo(url: logo).frame(maxWidth: iconWidth, maxHeight: glyph).frame(width: iconWidth).accessibilityHidden(true) }
        } else if let symbol {
            Label { name } icon: {
                // Todos en la misma caja: un símbolo ancho (el control de «Juegos») se achica a lo ancho en vez de salirse.
                (custom ? Image(symbol) : Image(systemName: symbol)).resizable().scaledToFit().font(DS.TextRecipe.cardTitle.font)
                    .foregroundStyle(tint)
                    .frame(maxWidth: iconWidth, maxHeight: glyph)
                    .frame(width: iconWidth)
            }
        } else { name }
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: 0) {   // como el subtítulo de un renglón del sistema
            title.foregroundStyle(DS.text)
            if let detail { detail.recipe(.footnote, color: DS.textMuted) }
        }
    }
}

/// Las medidas de cada clase de renglón (`DSRowShape`).
struct DSRowMetrics {
    var insets: EdgeInsets
    var gap: CGFloat = DS.Space.s2
    var minHeight: CGFloat? = DS.Size.touchTarget
    var height: CGFloat?
    /// El renglón de una tarjeta de lista (`DSRow`): aire parejo alrededor.
    static let card = DSRowMetrics(insets: EdgeInsets(top: DS.Space.s2, leading: DS.Space.s2, bottom: DS.Space.s2, trailing: DS.Space.s2))
    /// Un renglón de un panel («Audio y subtítulos», «Versión»): el aire a lo alto; a lo ancho lo pone el panel.
    static let panel = DSRowMetrics(insets: EdgeInsets(top: DS.Space.s2, leading: 0, bottom: DS.Space.s2, trailing: 0), gap: 0)
    /// Un renglón de un menú (el «⋯» del reproductor): el aire a lo ancho.
    static let menu = DSRowMetrics(insets: EdgeInsets(top: 0, leading: DS.Space.s2, bottom: 0, trailing: DS.Space.s2))
    /// Un renglón de la escena de una lección: alto fijo, como el dibujo.
    static let lesson = DSRowMetrics(insets: EdgeInsets(top: 0, leading: DS.Space.s4, bottom: 0, trailing: DS.Space.s4), minHeight: nil, height: DS.Lesson.row)
}

/// El esqueleto de todos los renglones de la app (Fernando, 9 dic 2026, «todo el sistema de diseño»): lo de la izquierda, el
/// texto, el aire y lo de la derecha, siempre en ese orden y con el mismo hueco. `DSRow`, `DSListRow`, `PlayerMenuRow` y
/// `LessonRow` son envolturas finas que solo eligen sus medidas (`DSRowMetrics`); los de Ajustes (`SettingsRow`,
/// `SettingsMenuRow`) son renglones de lista del sistema y comparten la columna del ícono con `DSRowLabel`.
struct DSRowShape<Lead: View, Content: View, Trailing: View>: View {
    var metrics: DSRowMetrics
    var alignLeadToTitle = false
    @ViewBuilder var lead: Lead
    @ViewBuilder var content: Content
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            if alignLeadToTitle {
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) { lead; content }
            } else {
                lead
                content
            }
            Spacer(minLength: metrics.gap)
            trailing
        }
        .padding(metrics.insets)
        .frame(height: metrics.height)
        .frame(minHeight: metrics.minHeight)
    }
}

/// Una fila que se toca por sí sola (fuera de una lista del sistema): su ícono, el nombre y, a la derecha, lo que dice cómo
/// está (palomita, flecha). Todo el renglón se toca y nunca mide menos que un objetivo táctil.
struct DSRow: View {
    enum Accessory: Equatable { case none, chevron, check(Bool) }

    let title: Text
    var detail: Text?
    var symbol: String?
    var tint: Color = DS.textMuted
    var accessory: Accessory = .none
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Cuenta tus toques en una fila con palomita: lo único que la hace vibrar. Que la palomita cambie porque llegó una lista o
    /// se cargó lo guardado (abrir «Guardar en…») no vibra (5 dic 2026).
    @State private var taps = 0

    var body: some View {
        Button { if case .check = accessory { taps += 1 }; action() } label: {
            DSRowShape(metrics: .card) {
                if let symbol { PanelIcon(symbol: symbol, color: tint) }
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    title.recipe(.labelLarge, color: DS.text).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)   // con letra grande no se corta
                    if let detail { detail.recipe(.footnote, color: DS.textMuted).lineLimit(2) }
                }
            } trailing: { trailing }
            .dsCard(.row, translucent: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked ? .isSelected : [])
        .dsFeedback(.selection, trigger: taps)
    }

    private var checked: Bool { if case .check(true) = accessory { true } else { false } }

    @ViewBuilder private var trailing: some View {
        switch accessory {
        case .none: EmptyView()
        case .chevron: Image(systemName: "chevron.right").font(DS.TextRecipe.footnote.font).foregroundStyle(DS.textFaint)
        case .check(let on): DSCheckMark(on: on)
        }
    }
}

/// La casilla de una lista donde marcas varias («Guardar en…», Tus plataformas en Ajustes y en la guía, la lista de Decide
/// por mí, las lecciones): llena en el turquesa de lo prendido (el de la guía al elegir plataformas y el de los interruptores,
/// J3) o vacía en tenue. Fernando, 7 dic 2026: la palomita de Tus plataformas salía blanca y cada lista marcaba con otro color
/// (papel, texto, turquesa). Una sola pieza: ninguna lista pinta su palomita a mano (`DesignRulesTests.testMarkedListsUseOneCheck`).
struct DSCheckMark: View {
    let on: Bool
    var body: some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle")
            .font(DS.TextRecipe.title.font.weight(DS.Weight.plain))   // ds-exception: la casilla del sistema va en peso regular, como en Ajustes de iOS
            .foregroundStyle(on ? DS.fresh : DS.textFaint)   // `fresh`: el turquesa que se lee en los dos modos
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }
}
