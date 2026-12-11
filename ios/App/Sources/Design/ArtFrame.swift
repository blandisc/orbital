import SwiftUI

/// MO/PN (Fernando, 3 dic 2026: «un marco más bonito… algo artístico… que puedas ir adaptando dependiendo de la paleta de
/// colores de lo que está dentro»): el marco de las entradas especiales. Toma los dos colores del arte de adentro
/// (`ArtTint`, la misma cuenta que el fondo de la ficha) y con ellos pinta un paspartú: un filo de luz que da la vuelta con
/// los dos tonos y un brillo suave del color del arte. Un solo filo: sin segunda línea ni marcas de esquina (Fernando, 4 dic:
/// «tienen un doble marco… elimina el que es como esquinas duras»). Cada película trae su marco; ninguno es igual a otro.
struct ArtFrame: ViewModifier {
    enum Style {
        /// Una noche de cine: el brillo del arte.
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
                }
                // En la GPU (10 dic 2026): el filo con degradado circular lo pintaba el procesador en el hilo de la pantalla
                // (`CGContextDrawConicGradient`, ~0.12 s al bajar Explorar en la Mac).
                .drawingGroup()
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

/// Las líneas de una tele vieja.
private struct Scanlines: View {
    var body: some View {
        Canvas(rendersAsynchronously: true) { ctx, size in   // fuera del hilo de la pantalla
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: DS.ArtFrame.scanline)), with: .color(DS.text))
                y += DS.ArtFrame.scanline * 3
            }
        }
        .accessibilityHidden(true)
    }
}
