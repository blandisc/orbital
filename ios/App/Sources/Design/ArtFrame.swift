import SwiftUI

/// MO/PN (Fernando, 3 dic 2026: «un marco más bonito… algo artístico… que puedas ir adaptando dependiendo de la paleta de
/// colores de lo que está dentro»): el marco de las entradas especiales. Toma los dos colores del arte de adentro
/// (`ArtTint`, la misma cuenta que el fondo de la ficha) y con ellos pinta un paspartú: un filo de luz que da la vuelta con
/// los dos tonos, una segunda línea fina por dentro (como un cuadro de galería), marcas en las esquinas y un brillo suave del
/// color del arte. Cada película trae su marco; ninguno es igual a otro.
struct ArtFrame: ViewModifier {
    enum Style {
        /// Una noche de cine: el brillo del arte y las marcas de esquina.
        case cinema
        /// La nostalgia (una entrada de «momento»): líneas de televisión vieja y un grano cálido encima del paspartú.
        case keepsake
    }
    let art: String?
    var style: Style = .cinema
    @State private var tint = ArtTint()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let colors = tint.colors ?? .neutral
        let shape = RoundedRectangle(cornerRadius: DS.ArtFrame.radius, style: .continuous)
        content
            .padding(DS.ArtFrame.mat)
            .background {
                ZStack {
                    // El paspartú: el tono oscuro del arte que se hunde hacia abajo.
                    colors.tint
                    ArtVeil(kind: .bottom, at: 0, strength: .soft)
                    if style == .keepsake { Scanlines().opacity(DS.ArtFrame.scanlineOpacity) }
                }
                .clipShape(shape)
            }
            .overlay {
                ZStack {
                    // El filo que da la vuelta con los dos tonos.
                    shape.strokeBorder(AngularGradient(colors: [colors.accent, colors.tint, colors.accent.opacity(DS.ArtFrame.faint), colors.accent], center: .center), lineWidth: DS.ArtFrame.rule)
                    // La segunda línea, por dentro: el cuadro de galería.
                    RoundedRectangle(cornerRadius: DS.ArtFrame.radius - DS.ArtFrame.inset, style: .continuous)
                        .strokeBorder(colors.accent.opacity(DS.ArtFrame.faint), lineWidth: DS.Entrada.edge)
                        .padding(DS.ArtFrame.inset)
                    CornerMarks().stroke(colors.accent, style: StrokeStyle(lineWidth: DS.ArtFrame.rule, lineCap: .round))
                        .padding(DS.ArtFrame.inset * 2)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .glow(colors.accent, .soft)
            .animation(DS.Motion.tint(reduceMotion), value: tint.colors)
            .task(id: art) { await tint.load(art) }
    }
}

extension View {
    /// El marco artístico de una entrada especial, con los colores de `art`.
    func artFrame(_ art: String?, style: ArtFrame.Style = .cinema) -> some View { modifier(ArtFrame(art: art, style: style)) }
}

/// Las cuatro marcas de las esquinas (como las de un negativo de cine).
private struct CornerMarks: Shape {
    func path(in r: CGRect) -> Path {
        let l = DS.ArtFrame.mark
        var p = Path()
        for (corner, dx, dy) in [(CGPoint(x: r.minX, y: r.minY), 1.0, 1.0), (CGPoint(x: r.maxX, y: r.minY), -1.0, 1.0),
                                 (CGPoint(x: r.minX, y: r.maxY), 1.0, -1.0), (CGPoint(x: r.maxX, y: r.maxY), -1.0, -1.0)] {
            p.move(to: CGPoint(x: corner.x + dx * l, y: corner.y))
            p.addLine(to: corner)
            p.addLine(to: CGPoint(x: corner.x, y: corner.y + dy * l))
        }
        return p
    }
}

/// Las líneas de una tele vieja.
private struct Scanlines: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: DS.ArtFrame.scanline)), with: .color(DS.text))
                y += DS.ArtFrame.scanline * 3
            }
        }
        .accessibilityHidden(true)
    }
}
