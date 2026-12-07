import SwiftUI
import CoreText
import OrbitalCore
import OrbitalModels

// Las entradas de Orbital (plan del motor de recomendación, 3 dic 2026, «Fer decidió y dónde van»). Reglas comunes:
// UX-1 una sola señal de «ya lo viste» (`WatchedLine`); sin aro de foco en el iPhone (Fernando, 3 dic 2026: «ese selector blanco… está horrible», no tiene sentido con el dedo); el logo es el
// título; solo se mueve lo enfocado; el velo va solo donde hay letras; cada imagen con su filo de luz (`entradaEdge`);
// números alineados con la unidad más tenue; todo respeta movimiento reducido. En el iPhone, «enfocada» es la primera
// de la fila (la que queda en el margen al deslizar: `scrollPosition`).

extension View {
    /// El filo de luz de 1 px alrededor de una imagen.
    func entradaEdge(radius: CGFloat = DS.Radius.card) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(DS.text.opacity(DS.Entrada.edgeOpacity), lineWidth: DS.Entrada.edge))
    }

}

/// UX-1: la única señal de «ya lo viste» (o cuánto llevas): una línea clara bajo el arte.
struct WatchedLine: View {
    var fraction: Double = 1
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(DS.text.opacity(DS.Entrada.watchedTrackOpacity))
                if fraction > 0 { Capsule().fill(DS.text).frame(width: max(DS.Entrada.watchedLine, geo.size.width * min(1, fraction))) }
            }
        }
        .frame(height: DS.Entrada.watchedLine)
        .accessibilityHidden(true)
    }
}

/// Un número con su unidad más tenue («42 min»): el número en cifras alineadas.
struct NumberUnit: View {
    let number: String
    let unit: String
    var body: some View {
        Text("\(Text(verbatim: number)) \(Text(verbatim: unit).foregroundStyle(DS.text.opacity(DS.Entrada.unitOpacity)))")
            .recipe(.data, color: DS.text)
    }
}

/// EN4: la cifra de un puesto como contorno; enfocada, se rellena. El contorno sale de la letra misma (Core Text).
struct RankNumber: View {
    /// Cuánto se mete el póster sobre la cifra: igual para todas (antes el «1» y el «10» tenían su propio número a mano).
    static func tuck(_ rank: Int) -> CGFloat {
        GlyphShape(text: "\(rank)", size: DS.Size.rankNumber, tracking: DS.Size.rankTracking).bounds.width * DS.Entrada.rankTuck
    }
    let rank: Int
    var filled = false
    var tint: Color?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let shape = GlyphShape(text: "\(rank)", size: DS.Size.rankNumber, tracking: DS.Size.rankTracking)
        // Un neón: el contorno en el color de la plataforma (turquesa si no hay) y su brillo. Enfocada, se rellena y brilla entera.
        let color = tint ?? DS.eyebrow
        ZStack {
            shape.fill(color.opacity(DS.PlatformFan.numberTint)).opacity(filled ? 1 : 0)
            shape.stroke(color, lineWidth: DS.Entrada.rankOutline)
        }
        .neon(color, lit: filled)
        .frame(width: shape.bounds.width, height: shape.bounds.height)
        .padding(DS.Entrada.rankOutline)   // el trazo no se recorta en la orilla
        .animation(DS.Motion.base(reduceMotion), value: filled)
        .accessibilityHidden(true)
    }
}

/// El dibujo de un texto como forma (para trazar su contorno).
struct GlyphShape: Shape {
    let text: String
    let size: CGFloat
    var tracking: CGFloat = 0

    private var path: CGPath {
        let font = UIFont.systemFont(ofSize: size, weight: .bold)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .kern: tracking]))
        let out = CGMutablePath()
        for run in (CTLineGetGlyphRuns(line) as? [CTRun]) ?? [] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count), points = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &points)
            for (g, p) in zip(glyphs, points) {
                if let glyph = CTFontCreatePathForGlyph(font, g, nil) {
                    // Cada letra en una sola pieza: el «2» y el «4» vienen en piezas encimadas y el contorno dibujaba sus uniones.
                    out.addPath(glyph.normalized(), transform: CGAffineTransform(translationX: p.x, y: p.y))
                }
            }
        }
        // Core Text dibuja hacia arriba: se voltea y se pega a la esquina.
        let box = out.boundingBoxOfPath
        var flip = CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: -box.minX, y: -box.maxY)
        return out.copy(using: &flip) ?? out
    }
    var bounds: CGRect { path.boundingBoxOfPath }
    func path(in rect: CGRect) -> Path { Path(path) }
}

/// EN2: paisaje con el logo como título. Enfocado, el logo sube y aparece el porqué en turquesa.
struct EntradaLandscape: View {
    let title: String
    let wide: String?
    let logo: String?
    var reason: Text?
    var focused = false
    var width: CGFloat = DS.Entrada.landscapeWidth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            PosterView(url: wide, title: title, aspect: DS.Poster.stillAspect).accessibilityHidden(true)
            ArtVeil(kind: .bottom, at: 0.5, strength: .soft)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                TitleLogo(url: logo, title: title)
                    .frame(maxWidth: width * DS.Entrada.logoWidthShare, maxHeight: DS.Entrada.logoHeight, alignment: .bottomLeading)
                    .onArt()   // sin logo, el nombre va claro sobre el arte
                if let reason, focused {
                    reason.recipe(.eyebrow, color: DS.eyebrow).lineLimit(1)
                        .transition(DS.Motion.appear(reduceMotion))
                }
            }
            .padding(DS.Space.s2)
        }
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
        .entradaEdge()
        .frame(width: width)
        .animation(DS.Motion.base(reduceMotion), value: focused)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityHint(reason ?? Text(verbatim: ""))
    }
}

/// El dato junto al logo de una entrada: «2021 · 2 h 35 min» (sin duración, solo el año; sin nada, nil).
func yearAndRuntime(_ year: Int?, _ runtime: Int?) -> String? {
    let time = runtime.map { $0 >= 60 ? ($0 % 60 == 0 ? "\($0 / 60) h" : "\($0 / 60) h \($0 % 60) min") : "\($0) min" }
    let bits = [year.map(String.init), time].compactMap { $0 }
    return bits.isEmpty ? nil : bits.joined(separator: " · ")
}
