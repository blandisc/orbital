import SwiftUI
import CoreText
import OrbitalCore
import OrbitalModels

// Las entradas de Orbital (plan del motor de recomendación, 3 dic 2026, «Fer decidió y dónde van»). Reglas comunes:
// UX-1 una sola señal de «ya lo viste» (`WatchedLine`); AR-1 foco con aro blanco y aire (`entradaFocus`); el logo es el
// título; solo se mueve lo enfocado; el velo va solo donde hay letras; cada imagen con su filo de luz (`entradaEdge`);
// números alineados con la unidad más tenue; todo respeta movimiento reducido. En el iPhone, «enfocada» es la primera
// de la fila (la que queda en el margen al deslizar: `scrollPosition`).

extension EnvironmentValues {
    /// La entrada enfocada de una fila (su id; nil: la primera). La pone la fila con `scrollPosition`.
    @Entry var entradaFocusID: String? = nil
}

extension View {
    /// El filo de luz de 1 px alrededor de una imagen.
    func entradaEdge(radius: CGFloat = DS.Radius.md) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(DS.text.opacity(DS.Entrada.edgeOpacity), lineWidth: DS.Entrada.edge))
    }

    /// AR-1: el aro blanco con aire alrededor de lo enfocado.
    func entradaFocus(_ focused: Bool, radius: CGFloat = DS.Radius.md) -> some View {
        modifier(EntradaFocusRing(focused: focused, radius: radius))
    }
}

extension View {
    /// La fila dice cuál es su entrada enfocada (`entradaFocusID`): la primera que se ve completa. Va en el `ScrollView`.
    func entradaFocusTracking() -> some View { modifier(EntradaFocusTracking()) }
}

private struct EntradaFocusTracking: ViewModifier {
    @State private var focus: String?
    func body(content: Content) -> some View {
        content
            .onScrollTargetVisibilityChange(idType: String.self, threshold: DS.Entrada.visibleShare) { focus = $0.first }
            .environment(\.entradaFocusID, focus)
    }
}

private struct EntradaFocusRing: ViewModifier {
    let focused: Bool
    let radius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        let out = DS.Entrada.ring + DS.Entrada.ringAir
        content.overlay {
            RoundedRectangle(cornerRadius: radius + out, style: .continuous)
                .strokeBorder(DS.text, lineWidth: DS.Entrada.ring)
                .padding(-out)
                .opacity(focused ? 1 : 0)
                .allowsHitTesting(false)
        }
        .animation(DS.Motion.base(reduceMotion), value: focused)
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

/// «termina a las 22:41» (a la 1, «termina a la 1:05»; las palabras de design/vocabulario.json): la hora a la que acabarías si empiezas ahora. La hora en cifras alineadas.
struct EndsAt: View {
    let minutes: Int
    var onArt = false
    /// DT-A: bajo «Seguir viendo» la hora de terminar es el porqué, en turquesa.
    var tint: Color? = nil
    @Environment(\.locale) private var locale
    var body: some View {
        TimelineView(.everyMinute) { context in
            let end = context.date.addingTimeInterval(TimeInterval(minutes * 60))
            let time = Strings.date(end, .time, language: locale.language.languageCode?.identifier ?? "es")
            let one = Calendar.current.component(.hour, from: end) % 12 == 1
            (one ? Text("termina a la \(time)") : Text("termina a las \(time)")).recipe(.data, color: tint ?? (onArt ? DS.text : DS.textMuted)).lineLimit(1)
        }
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
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
        .entradaEdge()
        .entradaFocus(focused)
        .frame(width: width)
        .animation(DS.Motion.base(reduceMotion), value: focused)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityHint(reason ?? Text(verbatim: ""))
    }
}

/// EN6: la saga en mosaico. La que sigue en grande con su logo, «Ver …» y la hora de término; las vistas en chico con su
/// línea; arriba, «2 de 3 vistas». Solo sale si faltan una o dos (`Saga.pick`).
struct SagaMosaic: View {
    let saga: Saga
    let open: (SagaPart) -> Void
    @Environment(\.titleName) private var titleName

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            DSSectionHead(title: Text(verbatim: saga.name), trailing: Text("\(saga.watchedCount) de \(saga.total) vistas").monospacedDigit(),
                          eyebrow: Text("Para terminar la saga"), quiet: true)
                .padding(.horizontal, DS.Space.gutter)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: DS.Space.s2) {
                    next
                    ForEach(saga.parts.filter(\.watched)) { p in
                        Button { open(p) } label: {
                            VStack(alignment: .leading, spacing: DS.Space.s1) {
                                PosterView(url: String(format: ForYou.metahubBackground, p.imdb), title: name(p), aspect: DS.Poster.stillAspect,
                                           fallback: String(format: ForYou.metahubPoster, p.imdb))
                                    .entradaEdge()
                                WatchedLine()   // UX-1: la vista lleva su línea, nada más
                                Text(verbatim: name(p)).recipe(.caption, color: DS.textMuted).lineLimit(1)
                            }
                            .frame(width: DS.Entrada.sagaSmallWidth)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("\(name(p)), vista"))
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .rowEdge(.bleeds)
            .pagingArrows()   // C4: ‹ › con el puntero
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-saga")
    }

    private func name(_ p: SagaPart) -> String { titleName(p.title, id: p.imdb, kind: "movie") }

    /// La que sigue: grande, con su logo, «Ver …» y a qué hora terminas.
    private var next: some View {
        let p = saga.next
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            Button { open(p) } label: {
                ZStack(alignment: .bottomLeading) {
                    PosterView(url: String(format: ForYou.metahubBackground, p.imdb), title: name(p), aspect: DS.Poster.stillAspect,
                               fallback: String(format: ForYou.metahubPoster, p.imdb))
                        .accessibilityHidden(true)
                    ArtVeil(kind: .bottom, at: 0.5, strength: .soft)
                    TitleLogo(url: titleName.logo(String(format: ForYou.metahubLogo, p.imdb), for: p.title, id: p.imdb, kind: "movie"), title: name(p))
                        .frame(maxWidth: DS.Entrada.sagaWideWidth * DS.Entrada.logoWidthShare, maxHeight: DS.Entrada.logoHeight, alignment: .bottomLeading)
                        .onArt()   // sin logo, el nombre va claro sobre el arte
                        .padding(DS.Space.s2)
                }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                .entradaEdge()
                .entradaFocus(true)   // la que sigue es la enfocada
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: name(p)))
            HStack(spacing: DS.Space.s2) {
                Button { open(p) } label: { Label { Text("Ver").lineLimit(1) } icon: { Image(systemName: "play.fill") } }
                    .dsPrimaryButton().dsControlSize(.small)
                    .accessibilityIdentifier("saga-play")
                if let runtime = p.runtime { EndsAt(minutes: runtime) }
            }
        }
        .frame(width: DS.Entrada.sagaWideWidth)
    }
}
