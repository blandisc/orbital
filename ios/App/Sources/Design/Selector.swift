import SwiftUI

/// El selector de Orbital, la misma pieza en toda la app (SL1, Fernando, 13 nov 2026: «vamos con el selector unificado»).
/// Elige **qué ves aquí**: un riel de vidrio con las opciones a lo ancho y la elegida rellena (el blanco de la marca, que viaja
/// de una a otra). Las pestañas subrayadas (`DSTextTabs`) quedan solo para **moverte entre partes** (Biblioteca, la ficha, el
/// reproductor); el tipo (Todo · Películas · Series) es su tamaño compacto, la pastilla `DSKindFilter`, que dice el nombre de
/// lo elegido (KT1).
///
/// - `full`: ícono, cifra y nombre (Guardado: «Mi lista · 11»). Si no caben, se van los nombres; el ícono y la cifra nunca.
/// - `regular`: nombre, con su ícono si lo trae (Decide por mí, Lo que ves, Ajustes, Versión). Si no cabe a lo ancho, se
///   desliza entero en vez de cortarse.
///
/// Antes eran cinco caras: pestañas con cifra (`DSCountTabs`), el segmentado de iOS (`DSSegmented`), pestañas subrayadas para
/// elegir y otra para el tipo en Mi media. `testOneSelectorEverywhere` cuida que no vuelvan.
struct DSSelector<ID: Hashable>: View {
    struct Option {
        let id: ID
        let title: Text
        var symbol: String?
        /// La cifra junto al ícono (`full`). `.some(nil)`: todavía llega (sale «–», del mismo ancho: el riel no brinca).
        var count: Int??
        var identifier: String?

        init(id: ID, title: Text, symbol: String? = nil, count: Int?? = nil, identifier: String? = nil) {
            self.id = id; self.title = title; self.symbol = symbol; self.count = count; self.identifier = identifier
        }
    }
    enum Size { case full, regular }

    /// Solo nombres, en el orden dado (Ajustes, el filtro avanzado, Tu Orbital): lo que antes era el segmentado de iOS.
    init(choices: [(ID, LocalizedStringKey)], selection: Binding<ID>) {
        self.init(options: choices.map { Option(id: $0.0, title: Text($0.1)) }, selection: selection)
    }

    init(options: [Option], selection: Binding<ID>, size: Size = .regular, adapts: Bool = true) {
        self.options = options; _selection = selection; self.size = size; self.adapts = adapts
    }

    let options: [Option]
    @Binding var selection: ID
    var size: Size = .regular
    /// En falso, sin `ViewThatFits`: una sola forma (con letra de accesibilidad, solo íconos si los hay). Para encabezados que se
    /// miden muy seguido, como el de una hoja que cambia de alto (Decide por mí): ahí medir varias formas en cada pasada colgaba
    /// la app (como `DSTextTabs.adapts`).
    var adapts = true
    /// De orilla a orilla, sin el tope de ancho: cuando lo de arriba y lo de abajo ya ocupan todo el ancho (el filtro avanzado,
    /// FS-A, Fer, 15 dic 2026: en el Duo abierto quedaban «pegados a un lado»).
    var fills = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var mark

    var body: some View {
        Group {
            if adapts { fitted } else { track(names: !(typeSize.isAccessibilitySize && options.allSatisfy { $0.symbol != nil }), equal: true) }
        }
        .dsFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }

    private var fitted: some View {
        // El tope va por fuera: si el listón parejo trajera el suyo, siempre «cabría» y sus nombres se achicarían a distintos
        // tamaños («En tu iPhone» más chico que «Favoritos», Duo abierto, 2 dic 2026). Así, si no cabe, se desliza.
        ViewThatFits(in: .horizontal) {
            track(names: true, equal: true, capped: false)
            if options.allSatisfy({ $0.symbol != nil }) { track(names: false, equal: true, capped: false) }
            ScrollView(.horizontal, showsIndicators: false) { track(names: true, equal: false) }   // sin flechas: selector que no cabe
                .rowEdge(.bleeds)   // lo que crece al picarlo (o al dejarlo apretado) no se corta en la orilla del listón
        }
        .frame(maxWidth: cap, alignment: .leading)
    }

    private var cap: CGFloat { fills ? .infinity : DS.Fold.splits ? min(DS.Size.segmentedMax, DS.Fold.half) : DS.Size.segmentedMax }

    /// El mismo selector, de orilla a orilla (`fills`).
    func filling() -> Self { var copy = self; copy.fills = true; return copy }

    private var cellRadius: CGFloat { size == .full ? DS.Radius.lg : DS.Radius.pill }

    private func track(names: Bool, equal: Bool, capped: Bool = true) -> some View {
        SelectorTrack(spacing: DS.Space.s1 / 2, equal: equal, strict: size == .regular) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in cell(option, names: names, equal: equal) }
        }
        .padding(DS.Space.s1 / 2)
        .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: cellRadius + DS.Space.s1 / 2, style: .continuous))
        // El Duo abierto: el selector cabe en la mitad izquierda; antes «Listas» caía en el pliegue (30 nov 2026).
        .frame(maxWidth: equal && capped ? cap : nil, alignment: .leading)
        .fixedSize(horizontal: !equal, vertical: false)
    }

    private func cell(_ option: Option, names: Bool, equal: Bool) -> some View {
        let on = option.id == selection
        let shape = RoundedRectangle(cornerRadius: cellRadius, style: .continuous)
        return Button { withAnimation(DS.Motion.fold(reduceMotion)) { selection = option.id } } label: {
            label(option, names: names, on: on)
                .foregroundStyle(on ? DS.bg : DS.textMuted)
                .padding(.vertical, size == .full ? DS.Space.s1 : DS.Space.s2)
                .padding(.horizontal, DS.Space.s2)
                .frame(maxWidth: equal ? .infinity : nil, minHeight: DS.Size.touchTarget)
                .background {
                    if on { shape.fill(DS.text).matchedGeometryEffect(id: "mark", in: mark) }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityName(option))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(option.identifier ?? "")
    }

    @ViewBuilder private func label(_ option: Option, names: Bool, on: Bool) -> some View {
        switch size {
        case .full:
            VStack(spacing: 0) {
                HStack(spacing: DS.Space.s1) {
                    if let symbol = option.symbol { Image(systemName: symbol).imageScale(.small).accessibilityHidden(true) }
                    if let count = option.count {
                        Group { if let count { Text(count, format: .number) } else { Text(verbatim: "–") } }
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                }
                .font(DS.TextRecipe.cardTitle.font)
                .lineLimit(1)   // con letra de accesibilidad, «11» se partía en «1/1» (Duo cerrado, 27 nov 2026)
                .minimumScaleFactor(DS.Size.statScale)
                if names { weighted(option.title, on: on).font(DS.TextRecipe.footnote.font) }
            }
        case .regular:
            HStack(spacing: DS.Space.s1) {
                if let symbol = option.symbol { Image(systemName: symbol).accessibilityHidden(true) }
                if names { weighted(option.title, on: on) }
            }
            .font(DS.TextRecipe.label.font)
        }
    }

    /// La elegida en seminegrita (la negrita es solo del título más grande, D2-B / OI-4); la gruesa escondida guarda el lugar
    /// para que nada brinque al cambiar.
    private func weighted(_ title: Text, on: Bool) -> some View {
        ZStack {
            title.fontWeight(DS.Weight.strong).hidden()   // ds-exception: la elegida se distingue por el peso
            title.fontWeight(on ? DS.Weight.strong : DS.Weight.plain)   // ds-exception: la elegida se distingue por el peso
        }
        .lineLimit(1)
        // Si su parte queda angosta (el Duo cerrado: «Rendimiento» en la tarjeta de la consola), el nombre se achica tantito
        // en vez de cortarse en «Rendimien…».
        .minimumScaleFactor(DS.Size.statScale)
    }

    private func accessibilityName(_ option: Option) -> Text {
        guard let count = option.count, let count else { return option.title }
        return Text("\(option.title), \(count)")
    }
}

/// El listón del selector. Parejo, cada celda mide lo que la más ancha y su ancho ideal es ese por el número de celdas: así
/// `ViewThatFits` sabe si caben todas sin achicar ningún nombre. Con una `HStack`, el ideal era la suma de los nombres y
/// «En tu iPhone» salía más chico que «Favoritos» (Duo abierto, 2 dic 2026). El completo (`strict` en falso, con números)
/// sigue achicando el nombre si hace falta: su número es lo que se lee.
private struct SelectorTrack: Layout {
    var spacing: CGFloat
    var equal: Bool
    var strict = true

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideals = subviews.map { $0.sizeThatFits(.unspecified) }
        let gaps = spacing * CGFloat(max(subviews.count - 1, 0))
        let height = ideals.map(\.height).max() ?? 0
        let natural = equal && strict ? (ideals.map(\.width).max() ?? 0) * CGFloat(subviews.count) + gaps
                            : ideals.map(\.width).reduce(0, +) + gaps
        guard equal, let width = proposal.width, width.isFinite else { return CGSize(width: natural, height: height) }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let gaps = spacing * CGFloat(max(subviews.count - 1, 0))
        let share = (bounds.width - gaps) / CGFloat(max(subviews.count, 1))
        var x = bounds.minX
        for subview in subviews {
            let width = equal ? share : subview.sizeThatFits(.unspecified).width
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}
