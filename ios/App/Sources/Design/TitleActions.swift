import SwiftUI
import OrbitalCore

/// El anillo de avance de una descarga (como la App Store): se llena con el color que le den. Es el mismo en el círculo de
/// Descargar de la ficha y en la fila de cada episodio.
struct DownloadRing: View {
    let fraction: Double
    var tint: Color = DS.accent
    var lineWidth: CGFloat = DS.TitleAction.ring
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(DS.hairline, lineWidth: lineWidth)
            Circle().trim(from: 0, to: max(0.02, min(1, fraction)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : DS.Motion.steady, value: fraction)
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Descargando"))
        .accessibilityValue(Text(verbatim: "\(Int(fraction * 100)) %"))
    }
}

/// La tarjeta de acción, una sola pieza para toda la app: ícono arriba y el nombre abajo, en UN renglón. En la ficha (Guardar,
/// Descargar, Vista, Tráiler), en «Mi media» (Ver, Descargar) y en las teclas del control (`style: .key`). Llena su parte del
/// renglón; activa (Guardada, Vista, Lista) se tiñe de su color; con `progress`, el ícono lleva el anillo de la descarga. Es
/// solo la etiqueta: quien la usa la pone en un `Button`, un `Link` o un `Menu`.
///
/// Aire parejo (Fernando, 11 nov 2026): el contenido lleva el mismo relleno arriba y abajo (`DS.ActionTile`, un solo
/// `padding(.vertical, …)`) y queda al centro del alto mínimo. F1 (Fernando, 12 nov 2026: «descargar y tráiler tiene mucho
/// espacio vacío abajo»): ya no hay renglón de estado debajo del nombre; el estado lo dice el propio nombre y el ícono
/// («Guardada» con el marcador lleno) y el detalle va al tocar. Así todas miden lo mismo sin reservar huecos. Reglas en
/// docs/ios-interfaz.md § «Aire parejo» y § «Las acciones de un título».
struct ActionTileLabel: View {
    enum Style { case title, key }
    var style: Style = .title
    /// Una tecla del control: el nombre debajo del ícono (lo de siempre), al lado (el Duo cerrado, `DS.Remote.tight`) o solo
    /// el ícono (la fila de cinco en el Duo cerrado). Pasar de una a otra se anima (`AnyLayout`).
    enum KeyShape: Equatable { case stacked, inline, icon }
    var keyShape: KeyShape = .stacked
    let title: Text
    let symbol: String
    var active = false
    var progress: Double?
    var tint: Color = DS.accent
    /// DB1: cuántos tienes (los episodios de una serie en el iPhone), en la esquina.
    var badge: Int? = nil
    /// PU3-A (Fernando, 10 dic 2026): encendida, solo el ícono toma el color; el marco queda igual que el de sus vecinas.
    /// Así una fila con «Favorito» y «En el iPhone» se lee como una sola fila y no como tres estilos.
    var quietFrame = false
    /// JL-B (15 dic 2026): el nombre parte en dos renglones antes que cortarse («Ajustes para jugar» en la fila del juego). Va
    /// en una `ActionTileRow(wraps: true)`, que sabe que esta tarjeta puede partir su nombre.
    var wraps = false
    /// En una `ActionTileRow(wraps: true)` todas llenan el alto de la fila, con el ícono arriba (una parte su nombre en dos).
    @Environment(\.actionTilesFillRow) private var fillsRow
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Cuánto crece la letra del ícono (Dynamic Type).
    @ScaledMetric(relativeTo: .headline) private var iconScale: CGFloat = 1

    private var metrics: DS.ActionTile.Metrics { style == .key ? DS.ActionTile.key : DS.ActionTile.title }
    /// El color del arte suele ser claro: en el modo claro se oscurece para que «Guardada» se lea sobre el papel.
    private var ink: Color { scheme == .light ? tint.mix(with: DS.backdropDeep, by: DS.TitleAction.lightDeepen) : tint }

    /// A1 (Fernando, 18 nov 2026): en la Mac, círculo con el nombre debajo, siempre visible (`\.roundActionTiles`).
    @Environment(\.roundActionTiles) private var round

    var body: some View {
        if round && style == .title { roundBody } else { tileBody }
    }

    /// A1: el ícono en un círculo y el nombre chico debajo (dice el estado: «Guardada», «45 %»). Sin tarjeta: la columna baja
    /// de alto y el arte respira. No es una cápsula de texto.
    private var roundBody: some View {
        let tint = ink
        return VStack(spacing: DS.Space.s2) {
            ZStack {
                Circle().fill(active ? tint.opacity(DesignTokens.Opacity.track) : DS.fill)
                Circle().strokeBorder(active ? tint.opacity(DesignTokens.Opacity.faint) : DS.hairline, lineWidth: DS.Size.hairline)
                if let progress { DownloadRing(fraction: progress, tint: tint, lineWidth: DS.TitleAction.ringSmallLine).padding(DS.Space.s2) }
                Image(systemName: symbol).font(iconFont)
                    .foregroundStyle(active ? tint : DS.text)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: active)
            }
            .frame(width: DS.ActionTile.round * iconScale, height: DS.ActionTile.round * iconScale)
            names
        }
        .contentShape(Rectangle())
    }

    private var tileBody: some View {
        let tint = ink
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
        let layout = style == .key && keyShape != .stacked ? AnyLayout(HStackLayout(spacing: DS.Space.s2)) : AnyLayout(VStackLayout(spacing: DS.ActionTile.gap))
        return layout {
            ZStack {
                if let progress { DownloadRing(fraction: progress, tint: tint, lineWidth: DS.TitleAction.ringSmallLine) }
                Image(systemName: symbol).font(iconFont)
                    .foregroundStyle(active ? tint : DS.text)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: active)   // «Vista», «Guardada»: se encienden con un salto, no solo cambian
            }
            // Su caja, la misma en toda la fila (los íconos quedan a la misma altura): crece con la letra (con letra grande el
            // ícono se salía y tocaba la orilla de arriba); su orilla (`iconRim`) no, para que no sobre aire arriba del ícono.
            .frame(width: style == .title ? iconBox : nil, height: iconBox)
            names
        }
        // El nombre no toca la orilla (12 nov 2026: «Guardada» y «Descargar» la tocaban con letra grande en el SE): una tecla
        // parte en dos antes; en la ficha, si los cuatro ya no caben así, la fila pasa a 2×2.
        .padding(.horizontal, DS.Space.s1)
        .padding(.vertical, metrics.pad)
        // Una tecla llena el alto de su fila (la fila lleva `fixedSize`): todas miden lo mismo aunque una parta su nombre en dos.
        .frame(maxWidth: .infinity, minHeight: metrics.minHeight, maxHeight: style == .key || fillsRow ? .infinity : nil, alignment: fillsRow ? .top : .center)
        .dsCard(translucent: true, fill: active && !quietFrame ? tint.opacity(DesignTokens.Opacity.track) : nil)
        .overlay(shape.strokeBorder(style == .key ? .clear : active && !quietFrame ? tint.opacity(DesignTokens.Opacity.faint) : DS.hairline, lineWidth: DS.Size.hairline))
        .overlay(alignment: .topTrailing) {
            if let badge, badge > 0 {
                Text(verbatim: "\(badge)").recipe(.badge, color: DS.onPrimary).monospacedDigit()
                    .padding(.horizontal, DS.Space.s1).background(tint, in: Capsule()).padding(DS.Space.s1)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(shape)
    }

    private var iconBox: CGFloat { (metrics.icon - DS.ActionTile.iconRim) * iconScale + DS.ActionTile.iconRim }

    private var iconFont: Font {
        if style == .key { return DS.TextRecipe.cardTitle.font }   // como las teclas de siempre
        return (progress == nil ? DS.TextRecipe.cardTitle : DS.TextRecipe.caption).font.weight(DS.Weight.strong)   // ds-exception: es el trazo del ícono, no letra
    }

    @ViewBuilder private var names: some View {
        switch style {
        case .key:
            // Completo o solo el ícono (I3, 10 nov): con letra grande en un renglón de cinco, «5 atr…» no decía nada. Con letra
            // normal el nombre parte en dos renglones si no cabe (revisión 2 del 11 nov: «−5 en la fila» se salía de la tecla).
            if !typeSize.isAccessibilitySize, keyShape != .icon {
                title.recipe(.caption, color: DS.textMuted).lineLimit(keyShape == .inline ? 1 : 2).multilineTextAlignment(.center)
                    .minimumScaleFactor(DS.Size.statScale).fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        case .title:
            // Un solo renglón, siempre (F1): nada de estado debajo. Mide lo que mide su nombre completo (no se encoge a medias):
            // así la fila de la ficha sabe cuándo ya no caben los cuatro y pasa a 2×2, en vez de achicar solo «Descargar».
            // Con letra de accesibilidad la ficha ya va en 2×2 y ahí sí se encoge si hace falta.
            if wraps {
                title.font(DS.TextRecipe.badge.font).foregroundStyle(active ? DS.text : DS.textMuted).lineLimit(2).multilineTextAlignment(.center)
                    .minimumScaleFactor(DS.Size.statScale).fixedSize(horizontal: false, vertical: true)
            } else {
            title.font(DS.TextRecipe.badge.font).foregroundStyle(active ? DS.text : DS.textMuted).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
                .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
                .contentTransition(.numericText())
            }
        }
    }
}

/// A1: una fila cuyos extremos tocan las orillas (el primero a la izquierda, el último a la derecha) y el aire repartido en
/// medio; cada uno mide lo suyo.
struct SpreadRow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let need = sizes.reduce(0) { $0 + $1.width }
        return CGSize(width: max(proposal.width ?? need, need), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let gap = subviews.count > 1 ? max(0, bounds.width - sizes.reduce(0) { $0 + $1.width }) / CGFloat(subviews.count - 1) : 0
        var x = bounds.minX
        for (view, size) in zip(subviews, sizes) {
            view.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + gap
        }
    }
}

extension EnvironmentValues {
    /// A1: las acciones de la ficha como círculos con nombre (la Mac, con puntero); en iPhone e iPad, mosaicos para el dedo.
    @Entry var roundActionTiles = false
    /// Lo pone `ActionTileRow(wraps: true)`: sus tarjetas llenan el alto de la fila.
    @Entry var actionTilesFillRow = false
}

/// La fila de tarjetas de acción: todas del mismo ancho, el que pide el nombre más largo. Si así no caben, dice que no (mide
/// más de lo que le dan) y quien la usa pasa a 2×2 con `ViewThatFits`. Un `HStack` repartía el ancho según cada nombre
/// (12 nov 2026, SE con letra XXXL: «Guardada» y «Descargar» anchas, «Vista» y «Tráiler» angostas).
struct ActionTileRow: Layout {
    var spacing: CGFloat = DS.Space.s2
    /// JL-B (15 dic 2026): la tarjeta marcada con `ActionTileWraps` puede partir su nombre en dos renglones; si ni así caben,
    /// la fila se acomoda sola una debajo de otra (sin `ViewThatFits`), cada una a todo lo ancho. Con esto se pone
    /// `.environment(\.actionTilesFillRow, true)` para que todas midan lo mismo.
    var wraps = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let gaps = spacing * CGFloat(subviews.count - 1)
        if wraps, let width = proposal.width {
            if sideBySide(width, subviews) {
                let each = (width - gaps) / CGFloat(subviews.count)
                return CGSize(width: width, height: subviews.map { $0.sizeThatFits(ProposedViewSize(width: each, height: nil)).height }.max() ?? 0)
            }
            let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
            return CGSize(width: width, height: heights.reduce(0, +) + gaps)
        }
        let need = (subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0) * CGFloat(subviews.count) + gaps
        let width = proposal.width.map { max($0, need) } ?? need
        let each = (width - gaps) / CGFloat(subviews.count)
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: each, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        if wraps, !sideBySide(bounds.width, subviews) {
            var y = bounds.minY
            for view in subviews {
                let height = view.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
                view.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: height))
                y += height + spacing
            }
            return
        }
        let each = (bounds.width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + CGFloat(index) * (each + spacing), y: bounds.minY), anchor: .topLeading,
                       proposal: ProposedViewSize(width: each, height: bounds.height))
        }
    }

    /// Caben lado a lado: cada nombre en un renglón dentro de su parte, o en dos la que puede partirse.
    private func sideBySide(_ width: CGFloat, _ subviews: Subviews) -> Bool {
        let each = (width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
        return subviews.allSatisfy { view in
            view.sizeThatFits(.unspecified).width <= each * (view[ActionTileWraps.self] ? DS.ActionTile.wrapShare : 1)
        }
    }
}

/// La tarjeta de una `ActionTileRow(wraps: true)` que puede partir su nombre en dos renglones (`ActionTileLabel(wraps: true)`).
struct ActionTileWraps: LayoutValueKey {
    static let defaultValue = false
}

/// «Ya la tienes»: al descargar una fuente de algo que ya tienes (o que se está bajando). Una hoja con estilo de la app, no un
/// diálogo del sistema: las dos versiones lado a lado y tres salidas — bajar también esta (quedan las dos), cambiarla, o dejarla.
struct DownloadVersionSheet: View {
    /// La que tienes: calidad y peso (o «Bajando 40 %»).
    let current: (label: String, detail: Text)
    /// La que elegiste.
    let new: (label: String, detail: Text)
    let keepBoth: () -> Void
    let replace: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            HStack(spacing: DS.Space.s2) {
                Image(systemName: "checkmark.circle.fill").font(DS.TextRecipe.section.font).foregroundStyle(DS.good)
                DSSheetHeader(title: Text("Ya la tienes"), subtitle: Text("Puedes guardar varias versiones del mismo título."))
            }
            HStack(spacing: DS.Space.s2) {
                version(Text("La que tienes"), current)
                Image(systemName: "arrow.right").font(DS.TextRecipe.label.font).foregroundStyle(DS.textFaint)
                version(Text("La que elegiste"), new)
            }
            .fixedSize(horizontal: false, vertical: true)   // las dos tarjetas del mismo alto, aunque una diga más
            VStack(spacing: DS.Space.s2) {
                // Las dos opciones del mismo tamaño (alto fijo, no el que cada estilo le da).
                Button(action: keepBoth) { option(Label("Bajar también esta", systemImage: "plus.square.on.square"), fill: DS.primary, ink: DS.onPrimary) }
                    .buttonStyle(.plain)
                Button(action: replace) { option(Label("Cambiarla por esta", systemImage: "arrow.triangle.2.circlepath"), fill: DS.fillStrong, ink: DS.text) }
                    .buttonStyle(.plain)
                Button(action: cancel) { Text("Dejar la que tengo").frame(maxWidth: .infinity, minHeight: DS.Size.touchTarget) }
                    .buttonStyle(.plain).foregroundStyle(DS.textMuted)
            }
            .font(DS.TextRecipe.labelLarge.font)
        }
        .dsSheetContent()
    }

    /// Una opción: la misma cápsula para las dos (solo cambia el color).
    private func option(_ label: Label<Text, Image>, fill: Color, ink: Color) -> some View {
        label.foregroundStyle(ink)
            .frame(maxWidth: .infinity, minHeight: DS.Remote.keyHeight)
            .background(fill, in: Capsule())
            .contentShape(Capsule())
    }

    private func version(_ title: Text, _ v: (label: String, detail: Text)) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            title.recipe(.caption)
            Text(verbatim: v.label).recipe(.cardTitle).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
            v.detail.recipe(.footnote).lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(DS.Space.s2)
        .dsCard(translucent: true)
    }
}
