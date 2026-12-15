import SwiftUI
import OrbitalCore

// «Audio y subtítulos» en renglones con palomita (S1, Fernando, 11 nov 2026: «Me gusta tu propuesta S1»). Antes eran cápsulas
// y acordeones que se partían en dos filas desalineadas y medían distinto; ahora todo es un renglón de la misma pieza, como la
// TV (renglones con ✓) y como la página «Versión» del mismo panel. La regla vive en `docs/ios-interfaz.md` § «Opciones que se
// eligen» y la cuida `DesignRulesTests+Subtitles`.

/// Lo que va a la izquierda de un renglón: un símbolo o la bandera del idioma, siempre en la misma columna fija.
enum SubtitleLead: Equatable {
    case symbol(String)
    case flag(String)
    /// Las banderas que ya trae un nombre («🇲🇽» de «🇲🇽 Latino»): las pistas de audio (OL-A: la bandera en la columna, no
    /// junto a un ícono de bocina).
    case flags(String)

    /// Un nombre con sus banderas al principio: las banderas a la columna y el nombre solo; sin banderas, el símbolo.
    static func split(_ name: String, or symbol: String) -> (lead: SubtitleLead, label: String) {
        let rest = LanguageFlags.withoutFlags(name)
        let flags = String(name.dropLast(rest.count)).trimmingCharacters(in: .whitespaces)
        return flags.isEmpty || !name.hasSuffix(rest) ? (.symbol(symbol), name) : (.flags(flags), rest)
    }
}

/// Lo que va a la derecha, en la columna fija de la palomita: nada, la palomita (lo elegido), la ruedita (cargando o buscando)
/// o la flechita (abre otra lista).
enum SubtitleMark: Equatable { case none, check, loading, opens }

/// Un renglón de «Audio y subtítulos»: ícono o bandera, el nombre y su segunda línea gris, y a la derecha la palomita o los
/// pasos («−» «+»). Alto mínimo de un objetivo táctil; con o sin bandera, elegido o no, mide y se alinea igual (las dos columnas
/// son fijas). `below` es una segunda fila del mismo renglón, alineada con el nombre (‹ 1 de 2 › de las versiones).
struct DSListRow: View {
    let lead: SubtitleLead
    let title: Text
    var detail: Text?
    var mark: SubtitleMark = .none
    /// Apagado (sin conexión): se ve tenue y no se toca.
    var dimmed = false
    /// El nombre lleva una flechita: tocarlo abre una lista (las versiones del idioma puesto).
    var opensList = false
    var identifier: String?
    var action: (() -> Void)?
    var trailing: AnyView?
    var below: AnyView?
    /// VoiceOver: lo elegido, lo que dice además del nombre, la pista, «−»/«+» como control ajustable y las versiones
    /// anterior y siguiente como acciones (el renglón es un solo elemento: «Español, seleccionado, versión 1 de 2»).
    var selected = false
    var spoken: String?
    var hint: LocalizedStringKey?
    var adjust: ((Int) -> Void)?
    var versionStep: ((Int) -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Dónde empieza el texto (la raya entre renglones y la segunda fila arrancan ahí).
    static let textInset = DS.Space.s2 + DS.PlayerPanel.rowLead + DS.Space.s2

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: DS.Space.s2) {
                main
                if let trailing { trailing }
            }
            if let below {
                below.padding(.leading, Self.textInset - DS.Space.s2).padding(.bottom, DS.Space.s2)   // arriba ya lleva el aire del renglón; abajo, el mismo s2
            }
        }
        .padding(.horizontal, DS.Space.s2)
        .accessibilityElement(children: .contain)
    }

    /// El ícono, el nombre y su segunda línea (y la palomita): un botón si hace algo; si no, solo dice.
    @ViewBuilder private var main: some View {
        if let action, !dimmed {
            Button(action: action) { label }.buttonStyle(.plain).modifier(SpokenRow(row: self))
        } else {
            label.modifier(SpokenRow(row: self))
        }
    }

    private var label: some View {
        DSRowShape(metrics: .panel) { leadView } content: {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                titleText.recipe(.labelLarge, color: dimmed ? DS.textFaint : DS.text)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 2).fixedSize(horizontal: false, vertical: true)
                if let detail {
                    detail.recipe(.footnote, color: dimmed ? DS.textFaint : DS.textMuted)
                        .lineLimit(typeSize.isAccessibilitySize ? 4 : 2).fixedSize(horizontal: false, vertical: true)
                }
            }
        } trailing: { if trailing == nil { markView } }
        .contentShape(Rectangle())
    }

    private var titleText: Text {
        guard opensList else { return title }
        let chevron = Text(Image(systemName: "chevron.right")).font(DS.TextRecipe.caption.font).foregroundStyle(DS.textMuted)
        return Text("\(title) \(chevron)")
    }

    @ViewBuilder private var leadView: some View {
        Group {
            switch lead {
            case .symbol(let symbol):
                Image(systemName: symbol).font(DS.TextRecipe.label.font).foregroundStyle(dimmed ? DS.textFaint : DS.textMuted)
            case .flag(let code):
                if let flag = Text.flagMark(code) { flag.font(DS.TextRecipe.label.font).opacity(dimmed ? DS.Opacity.dimmed : 1) }
                else { Image(systemName: "globe").font(DS.TextRecipe.label.font).foregroundStyle(DS.textMuted) }
            case .flags(let flags):
                Text.withFlagImages(flags).font(DS.TextRecipe.label.font).opacity(dimmed ? DS.Opacity.dimmed : 1).accessibilityHidden(true)
            }
        }
        .frame(width: DS.PlayerPanel.rowLead)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var markView: some View {
        Group {
            switch mark {
            case .none: Color.clear
            case .check: Image(systemName: DS.Symbol.done).font(DS.TextRecipe.label.font).foregroundStyle(DS.brandMoon)
            case .loading: ProgressView().dsControlSize(.small).tint(DS.textMuted)
            case .opens: Image(systemName: "chevron.right").font(DS.TextRecipe.badge.font).foregroundStyle(DS.textMuted)
            }
        }
        .frame(width: DS.PlayerPanel.rowMark)
        .accessibilityHidden(true)
    }
}

/// Lo que VoiceOver dice y hace con el renglón (ver `DSListRow.spoken`).
private struct SpokenRow: ViewModifier {
    let row: DSListRow
    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(row.selected ? .isSelected : [])
            .accessibilityValue(Text(verbatim: row.spoken ?? ""))
            .accessibilityHint(row.hint.map { Text($0) } ?? Text(verbatim: ""))
            .accessibilityIdentifier(row.identifier ?? "")
            .modifier(Adjustable(adjust: row.adjust, versionStep: row.versionStep))
    }
}

/// «−»/«+» como control ajustable (deslizar arriba o abajo con VoiceOver) y ‹ › como acciones, solo donde los hay.
private struct Adjustable: ViewModifier {
    let adjust: ((Int) -> Void)?
    let versionStep: ((Int) -> Void)?
    func body(content: Content) -> some View {
        if let adjust {
            content.accessibilityAdjustableAction { adjust($0 == .increment ? 1 : -1) }
        } else if let versionStep {
            content
                .accessibilityAction(named: Text("Versión anterior")) { versionStep(-1) }
                .accessibilityAction(named: Text("Versión siguiente")) { versionStep(1) }
        } else { content }
    }
}

/// «−» y «+» (o ‹ ›): dos botones redondos de marco fijo, del mismo tamaño. Mantener presionado repite (sincronía, tamaño).
/// Sin vibrar: el reproductor no vibra mientras ves (Fernando, 29 oct 2026).
struct SubtitleSteps: View {
    let back: String
    let forward: String
    let backLabel: LocalizedStringKey
    let forwardLabel: LocalizedStringKey
    var canBack = true
    var canForward = true
    var repeats = false
    /// Lo que va entre los dos («1 de 2»); nil: van juntos.
    var value: Text?
    var backID: String?
    var forwardID: String?
    let step: (Int) -> Void

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            DSIconButton(symbol: back, label: backLabel, size: .regular, steady: true, repeats: repeats) { step(-1) }
                .disabled(!canBack).accessibilityIdentifier(backID ?? "")
            if let value {
                value.recipe(.footnote, color: DS.text).monospacedDigit().lineLimit(1).fixedSize()
                    .frame(minWidth: DS.Size.touchTarget)
            }
            DSIconButton(symbol: forward, label: forwardLabel, size: .regular, steady: true, repeats: repeats) { step(1) }
                .disabled(!canForward).accessibilityIdentifier(forwardID ?? "")
        }
    }
}

/// Una pestaña de arriba de «Audio y subtítulos» (`DockTabs`).
enum SubtitleDockTab: Hashable { case heard, read, version }

/// OL-A (Fer, 14 dic 2026: «la tarjeta se ve cruda»; eligió OL-A): las pestañas de «Audio y subtítulos», sobre la misma
/// superficie de la tarjeta (sin fichas ni anillo). De pie, «Audio» y «Subtítulos» con lo que tienes puesto debajo, en gris y
/// en una línea («🇲🇽 Latino», «Solo carteles»); acostado, una sola barra «Audio | Subtítulos | Versión» (sin pestañas dentro
/// de pestañas). La elegida lleva la raya turquesa debajo, que viaja de una a otra. No vibra (el reproductor no vibra).
struct DockTabs: View {
    struct Tab: Identifiable {
        let id: SubtitleDockTab
        let label: LocalizedStringKey
        var detail: String?
        /// Por qué (en «Subtítulos»: «Tu audio ya va en español»): no se ve en la pestaña, pero VoiceOver lo dice con lo puesto.
        var why: String?
        let identifier: String
    }
    let tabs: [Tab]
    @Binding var selection: SubtitleDockTab
    /// Acostado: lo puesto no se ve bajo el nombre (la barra queda de un renglón), pero VoiceOver lo sigue diciendo.
    var showsDetail = true
    @Namespace private var markSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: DS.Space.s4) {
            ForEach(tabs) { tab in
                let on = selection == tab.id
                Button { withAnimation(DS.Motion.base(reduceMotion)) { selection = tab.id } } label: {
                    VStack(alignment: .leading, spacing: DS.Space.s1) {
                        Text(tab.label).recipe(.labelLarge, color: on ? DS.text : DS.textMuted).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
                        if showsDetail, let detail = tab.detail {
                            Text.flagged(detail).recipe(.footnote, color: DS.textMuted).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
                                .contentTransition(.opacity)
                        }
                        ZStack {
                            Color.clear
                            // Con «Reducir movimiento» no viaja: se enciende en la nueva.
                            if on { RoundedRectangle(cornerRadius: DS.Filter.tabMarkHeight / 2, style: .continuous).fill(DS.brandMoon).matchedGeometryEffect(id: reduceMotion ? AnyHashable(tab.id) : AnyHashable("mark"), in: markSpace) }
                        }
                        .frame(height: DS.Filter.tabMarkHeight)
                    }
                    .fixedSize()
                    .frame(minHeight: DS.Size.touchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerHover(.highlight)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(tab.label))
                .accessibilityValue(Text(verbatim: [tab.detail.map(LanguageFlags.withoutFlags), tab.why].compactMap { $0 }.joined(separator: ", ")))
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier(tab.identifier)
            }
        }
    }
}

/// OL-A: la fila de arriba de «Audio y subtítulos» y de su página «Versión»: las pestañas y, a la derecha, «?» y «Listo». Si no
/// caben en un renglón (letra muy grande), «?» y «Listo» van arriba. Una sola pieza para las dos páginas (revisión de
/// 2ab239464, punto 3: en «Versión» acostada faltaba el «?» y no se acomodaba a la letra).
struct DockTopBar: View {
    let tabs: AnyView
    var help: AnyView?
    let done: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: DS.Space.s2) { tabs; Spacer(minLength: DS.Space.s2); actions }
            VStack(alignment: .leading, spacing: DS.Space.s1) { HStack(spacing: DS.Space.s2) { Spacer(minLength: 0); actions }; tabs }
        }
    }

    private var actions: some View {
        HStack(spacing: DS.Space.s2) {
            if let help { help }
            Button(action: done) { Text("Listo").font(DS.TextRecipe.label.font) }
                .dsPrimaryButton(size: .small)
                .accessibilityIdentifier("subtitle-dock-done")
        }
    }
}

/// SI-A + OL-A: un botón del pie de «Audio y subtítulos» (Tiempo, Tamaño, Una línea, Versión): el círculo de vidrio de los
/// botones del reproductor y de la pausa (`PlayerCircleGlyph`) con su nombre debajo, todos del mismo ancho. `active`: el que
/// está abierto (su nombre en blanco; turquesa solo la palomita y la raya de la pestaña). Sin acción, apagado.
struct ToolButton: View, Identifiable {
    let id: String
    let title: String
    let symbol: String
    var active = false
    /// Lo que VoiceOver dice además del nombre («Normal», la versión del video).
    var value: String?
    /// El nombre completo para VoiceOver («Sincronizar con una línea»); nil: el mismo `title`.
    var spoken: String?
    let action: (() -> Void)?

    var body: some View {
        Button { action?() } label: {
            VStack(spacing: DS.Space.s1) {
                PlayerCircleGlyph(symbol: symbol)
                Text(verbatim: title).recipe(.caption, color: active ? DS.text : DS.textMuted)
                    .lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .opacity(action == nil ? DS.Opacity.dimmed : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .pointerHover(.lift)
        .accessibilityLabel(Text(verbatim: spoken ?? title))
        .accessibilityValue(Text(verbatim: value ?? ""))
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}
