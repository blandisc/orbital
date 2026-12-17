import SwiftUI
import UIKit
import CoreImage
import OrbitalCore
import OrbitalModels

// Las piezas del catálogo de Orbital para iPhone. Una pantalla se arma con estas; si falta una, se agrega aquí.
// Equivalencias con la TV: Chip, Badge, Progress, SectionHead, Card (PosterCard), FeatureTile (HeroCard), Mosaic (`Design/Mosaic.swift` ↔ `foryou-mosaic`), Button, Sheet.


/// Detalles de texto: «Ver todo», la etiqueta en cápsula, los estilos de `Text` y el desvanecido en los bordes.
extension VerticalAlignment {
    /// El centro del título de una sección: ahí se alinea lo de la derecha (aunque arriba haya una línea ámbar).
    private enum SectionTitle: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d[VerticalAlignment.center] } }
    static let sectionTitle = VerticalAlignment(SectionTitle.self)
}

extension Text {
    /// «Ver todo»: la flecha al final del título, dentro del mismo texto (un carácter más, unida a la última palabra), así
    /// queda centrada con las letras de su renglón y, si el título se parte, va al final del último renglón (Fernando, 2 nov
    /// 2026: «que todas las flechitas de los títulos estén bien centradas respecto al renglón»). En el gris de los datos.
    /// `tint`: sobre un fondo propio (la portada amarilla), la tinta de ese fondo; el gris ahí no se ve (~1.3:1, 15 dic 2026).
    /// VoiceOver no lee la flecha («Adelante»): quien la usa dice «Ver todo» en su pista (`ListOpenLink`) o es un botón.
    func withTitleChevron(tint: Color = DS.textMuted) -> Text {
        Text("\(self)\(Text(verbatim: "\u{00A0}"))\(Text(Image(systemName: "chevron.forward")).foregroundStyle(tint).accessibilityLabel(Text(verbatim: "")))")
    }
}

/// La flecha de «Ver todo» junto a un rótulo de sección (`DSSectionHead(level: .section)`), a la derecha de su línea y
/// centrada con ella. En un título, `Text.withTitleChevron()`.
struct DSTitleChevron: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .font(DS.TextRecipe.groupLabel.font)
            .foregroundStyle(DS.textMuted)
            .accessibilityLabel(Text("Ver todo"))
    }
}

/// La cápsula tenue de lo que va a la derecha de un título de sección («Todo ⌄»). «Ver todo» ya no es cápsula: es la flecha del título (`DSSectionHead`).
struct DSCapsuleLabel: View {
    let title: Text
    let symbol: String
    var symbolFirst = true
    /// Elegido (un filtro puesto): en papel, como las opciones en cápsula.
    var selected = false
    /// Todo el ancho que le den (varias en rejilla, todas parejas); si no, lo de su texto.
    var stretch = false
    /// Un glifo a la derecha además del de la izquierda (el ⌄ de un menú en una cápsula con ícono).
    var trailing: String?

    var body: some View {
        HStack(spacing: DS.HeaderControl.iconGap) {
            if symbolFirst { icon(symbol) }
            title.font(DS.TextRecipe.labelLarge.font).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
            if !symbolFirst { icon(symbol) }
            if let trailing { icon(trailing) }
        }
        .foregroundStyle(selected ? DS.onPrimary : DS.text)
        .padding(.horizontal, DS.HeaderControl.padding)
        .frame(maxWidth: stretch ? .infinity : nil)
        .frame(height: DS.HeaderControl.height)
        .background(selected ? DS.primary : DS.fillStrong, in: Capsule())
        .frame(minHeight: DS.Size.touchTarget)   // se ve de 32 pt; se toca en 44
        .contentShape(Rectangle())
        .alignmentGuide(.sectionTitle) { $0[VerticalAlignment.center] }
    }

    private func icon(_ name: String) -> some View { Image(systemName: name).font(DS.TextRecipe.label.font).imageScale(.small) }
}

extension Text {
    /// La bandera de un idioma antes de su nombre («🇲🇽 Latino»), con su espacio; VoiceOver no la lee (dice solo el nombre).
    /// Sin bandera conocida (el árabe, un código raro), nada. Varios idiomas, varias banderas («🇺🇸🇲🇽 Inglés + latino»).
    static func flag(_ codes: [String]) -> Text {
        let flagged = LanguageFlags.flagged("", codes)
        return flagged.isEmpty ? Text(verbatim: "") : withFlagImages(flagged + " ").accessibilityLabel(Text(verbatim: ""))
    }
    static func flag(_ code: String?) -> Text { flag(code.map { [$0] } ?? []) }

    /// Solo la bandera, sin el espacio de después, para la columna fija de un renglón (`DSListRow`): la imagen de español y
    /// los emojis de los demás salen del mismo lugar y del mismo tamaño. nil si el idioma no tiene bandera.
    static func flagMark(_ code: String) -> Text? {
        LanguageFlags.flag(code).map { withFlagImages($0).accessibilityLabel(Text(verbatim: "")) }
    }

    /// Un texto que ya trae sus banderas al principio («🇲🇽 Latino · 1080p»): igual a la vista, pero VoiceOver no las lee.
    static func flagged(_ string: String) -> Text {
        let rest = LanguageFlags.withoutFlags(string)
        guard rest.count < string.count, string.hasSuffix(rest) else { return withFlagImages(string) }
        return Text("\(withFlagImages(String(string.dropLast(rest.count))).accessibilityLabel(Text(verbatim: "")))\(Text(verbatim: rest))")
    }

    /// El español que no dice cuál (`LanguageFlags.mixedSpanish`) se dibuja con la bandera mitad España, mitad México.
    static func withFlagImages(_ string: String) -> Text {
        let parts = string.components(separatedBy: LanguageFlags.mixedSpanish)
        guard parts.count > 1 else { return Text(verbatim: string) }
        var text = Text(verbatim: parts[0])
        for part in parts.dropFirst() {
            text = Text("\(text)\(Text(Image("flag-esmx")).baselineOffset(DS.Flag.baseline))\(Text(verbatim: part))")
        }
        return text
    }
}

/// Una tira horizontal que no cabe (las temporadas de «Episodios»): en vez de cortarse en seco, se desvanece en la orilla
/// donde hay más. A la izquierda solo cuando ya la recorriste; a la derecha mientras quede algo por ver.
private struct HorizontalEdgeFade: ViewModifier {
    @State private var more = EdgeMore()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct EdgeMore: Equatable { var leading = false, trailing = false }

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: EdgeMore.self) { g in
                let x = g.across; return EdgeMore(leading: x.offset > 1, trailing: x.offset < x.end - 1)   // lo que se ve de verdad, como toda fila
            } action: { _, now in
                withAnimation(DS.Motion.base(reduceMotion)) { more = now }
            }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [more.leading ? .clear : .black, .black], startPoint: .leading, endPoint: .trailing).frame(width: DS.Size.edgeFade)
                    Color.black
                    LinearGradient(colors: [.black, more.trailing ? .clear : .black], startPoint: .leading, endPoint: .trailing).frame(width: DS.Size.edgeFade)
                }
            }
    }
}

extension View {
    /// Desvanece las orillas de un `ScrollView` horizontal que no cabe (ver `HorizontalEdgeFade`).
    func edgeFade() -> some View { modifier(HorizontalEdgeFade()) }

    /// FR-A (3 dic 2026): una franja que se desvanece arriba y abajo en la página (`share`: qué parte de cada orilla).
    func verticalFade(_ share: Double) -> some View {
        mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: share),
                                    .init(color: .black, location: 1 - share), .init(color: .clear, location: 1)],
                            startPoint: .top, endPoint: .bottom))
    }
}

/// Un renglón que, si no cabe, de vez en cuando se recorre para leerse completo (como el nombre de la canción en Música):
/// espera, avanza hasta el final, espera y regresa. Si cabe, es un texto normal. Con «Reducir movimiento» no se mueve: se
/// corta con «…».
struct MarqueeText: View {
    let title: String
    var recipe: DS.TextRecipe = .body
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @State private var full: CGFloat = 0
    @State private var box: CGFloat = 0
    @State private var shift: CGFloat = 0

    private struct Travel: Equatable {
        let title: String
        let distance: CGFloat
    }

    private var line: some View {
        Text(verbatim: title).recipe(recipe).lineLimit(1)
            .dsClamp("el título se desliza para leerse completo; con Reducir movimiento queda disponible para VoiceOver")
    }
    private var overflow: CGFloat { max(0, full - box) }
    private var fade: CGFloat { min(0.5, DS.Marquee.fade / max(box, 1)) }
    private var offset: CGFloat { direction == .leftToRight ? -shift : shift }

    var body: some View {
        if reduceMotion {
            line.truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // El texto completo se pinta encima de un renglón flexible. Su ancho nunca se le pide a la fila.
            line.hidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { box = $0 }
                .overlay(alignment: .leading) {
                    line.fixedSize(horizontal: true, vertical: false)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { full = $0 }
                        .offset(x: offset)
                }
                .clipped()
                .mask {
                    LinearGradient(stops: [.init(color: .black.opacity(shift > 0 ? 0 : 1), location: 0),
                                           .init(color: .black, location: overflow > 1 ? fade : 0),
                                           .init(color: .black, location: overflow > 1 ? 1 - fade : 1),
                                           .init(color: .black.opacity(overflow > 1 && shift < overflow ? 0 : 1), location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: title))
                .task(id: Travel(title: title, distance: overflow)) { await run(distance: overflow) }
        }
    }

    private func run(distance: CGFloat) async {
        shift = 0
        guard box > 0, distance > 1 else { return }
        let travel = Double(distance) / DS.Marquee.speed
        while !Task.isCancelled {
            guard await Task.nap(for: DS.Marquee.rest) else { return }
            withAnimation(DS.Marquee.travel(travel)) { shift = distance }
            guard await Task.nap(for: .seconds(travel) + DS.Marquee.hold) else { return }
            withAnimation(DS.Marquee.travel(travel)) { shift = 0 }
            guard await Task.nap(for: .seconds(travel)) else { return }
        }
    }
}
