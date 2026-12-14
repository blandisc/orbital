import Foundation
#if canImport(SwiftUI)
import CoreGraphics
import SwiftUI

/// El botón de Orbital dentro de los juegos: la misma pieza en las cinco consolas (GBA, GB/GBC y DS dentro de Orbital; Xbox
/// y GameCube en sus apps). Fer, 14 dic 2026: «pulir el botoncito de orbital para que siempre aparezca … que aparezca un
/// botón muy pequeño, elegante, minimalista, transparente». Se ve chico (la marca de Orbital en un círculo de vidrio) y se
/// toca en 44 pt, abajo a la derecha, donde no hay botones de la piel. Lo usan `GameOrbitalButton` (Orbital) y
/// `BotonOrbital` (las apps de consola); `BotonOrbitalTests` y `DesignRulesTests.testOneOrbitalButtonInEveryGame` lo cuidan.
public enum BotonOrbitalMedida {
    /// Lo que se toca: 44 pt, como cualquier botón.
    public static let toque: CGFloat = 44
    /// Lo que se ve: un círculo de vidrio de 30 pt con la marca de 16 pt.
    public static let circulo: CGFloat = 30
    public static let marca: CGFloat = 16
    /// Transparente pero a la vista: se lee sobre un juego claro y sobre negro, y no le gana al juego.
    public static let reposo: Double = 0.62
    /// De la orilla de la zona segura (y de la piel) a lo que se toca.
    public static let aire: CGFloat = 4
}

/// La marca de Orbital (planeta, anillo y luna), con las mismas medidas que la de la piel (`marca(en:)` de
/// `OrbitalDeltaMotor/Piel/vidrio.swift`) y el símbolo `orbital.mark` de la app.
public struct FormaMarcaOrbital: Shape {
    public init() {}

    public func path(in caja: CGRect) -> Path {
        let lado = min(caja.width, caja.height)
        let s = lado / 32, cx = caja.midX - lado / 2, cy = caja.midY - lado / 2
        let center = 16.0, planetR = 7.2, ringR = 14.51, tilt = -18.8 * Double.pi / 180
        func p(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: cx + (center + x * cos(tilt) - y * sin(tilt)) * s, y: cy + (center + x * sin(tilt) + y * cos(tilt)) * s)
        }
        let (outer, inner, gap, moonR, planetW) = (4.96, 2.34, 1.8, 1.98, 2.8)
        let ring = CGMutablePath(); let c = 0.55 * ringR
        ring.move(to: p(-ringR, 0))
        ring.addCurve(to: p(ringR, 0), control1: p(-c, outer / 0.75), control2: p(c, outer / 0.75))
        ring.addCurve(to: p(-ringR, 0), control1: p(c, inner / 0.75), control2: p(-c, inner / 0.75))
        ring.closeSubpath()
        let o = CGPoint(x: cx + center * s, y: cy + center * s)
        let circle = CGPath(ellipseIn: CGRect(x: o.x - planetR * s, y: o.y - planetR * s, width: 2 * planetR * s, height: 2 * planetR * s),
                            transform: nil)
        let hole = ring.copy(strokingWithWidth: gap * s, lineCap: .round, lineJoin: .round, miterLimit: 10).union(ring)
        let planet = circle.copy(strokingWithWidth: planetW * s, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
            .subtracting(hole).union(ring)
        let k = planetR / 160, t = -49 * Double.pi / 180
        let m = p(570 * cos(t) * k, 223 * sin(t) * k)
        var path = Path(planet)
        path.addEllipse(in: CGRect(x: m.x - moonR * s, y: m.y - moonR * s, width: 2 * moonR * s, height: 2 * moonR * s))
        return path
    }
}

/// Lo que se ve y se toca. La acción abre la pausa de Orbital (dentro de Orbital) o vuelve a Orbital con ella abierta (las
/// apps de consola).
public struct BotonOrbitalVista: View {
    let accion: () -> Void

    public init(accion: @escaping () -> Void) { self.accion = accion }

    public var body: some View {
        Button(action: accion) {
            FormaMarcaOrbital()
                .fill(Color.white)
                .frame(width: BotonOrbitalMedida.marca, height: BotonOrbitalMedida.marca)
                .frame(width: BotonOrbitalMedida.circulo, height: BotonOrbitalMedida.circulo)
                .modifier(VidrioDelBoton())
                .opacity(BotonOrbitalMedida.reposo)
                .frame(width: BotonOrbitalMedida.toque, height: BotonOrbitalMedida.toque)
                .contentShape(Rectangle())
        }
        .buttonStyle(BotonOrbitalEstilo())
        .accessibilityLabel(Text(verbatim: "Pausa de Orbital"))
        .accessibilityHint(Text(verbatim: "Abre la pausa: seguir, guardar o volver a Orbital"))
    }
}

/// Vidrio oscuro, como la pausa: se lee sobre un juego claro (el blanco solo se perdía) y sobre negro.
private struct VidrioDelBoton: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS) && compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(Color.black.opacity(0.35)), in: Circle())
        } else {
            content.background(Circle().fill(.ultraThinMaterial)).environment(\.colorScheme, .dark)
        }
        #else
        content.background(Circle().fill(Color.black.opacity(0.45)))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
        #endif
    }
}

/// Al tocarlo se prende entero un instante: dice «te oí» sin moverse de lugar.
private struct BotonOrbitalEstilo: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 1 / BotonOrbitalMedida.reposo : 1)
    }
}
#endif
