import SwiftUI

/// TR-A (Fernando, 3 dic 2026): la caja de un juego en órbita mientras abre, la misma pantalla de carga de la TV
/// (`orbital/web/js/components/launch-overlay.js`). La caja al centro con el brillo del color de su arte; el satélite de la
/// marca la rodea y va pintando la órbita (una estela que se apaga detrás de él, no un anillo dibujado); pasa por detrás de la
/// caja chico y tenue, y por delante grande y brillante; y todo flota apenas. `revealing`: el juego está por entrar; la caja
/// se acerca y se va y la órbita se abre y se apaga. Con «Reducir movimiento» (y en las pruebas, `-demo-no-idle`), quieta.
struct LaunchOrbit<Cover: View>: View {
    let coverWidth: CGFloat
    /// Ancho / alto de la caja (`GameConsole.boxAspect`).
    let coverAspect: CGFloat
    var accent: Color
    var revealing = false
    @ViewBuilder let cover: Cover
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var floating = false

    private var still: Bool { reduceMotion || Demo.noIdle || !ThisDevice.ambientMotion }
    private var orbitWidth: CGFloat { coverWidth + DS.Games.launchOrbitExtra }

    var body: some View {
        ZStack {
            // El brillo del color del arte alrededor de la caja (se desvanece antes de su orilla).
            DSGlow(tone: accent, strength: DS.Games.launchGlowOpacity)
                .frame(width: coverWidth + DS.Games.launchGlow * 2, height: coverWidth / coverAspect + DS.Games.launchGlow * 2)
                .opacity(revealing ? 0 : 1)
            orbit(front: false)
            cover
                .frame(width: coverWidth, height: coverWidth / coverAspect)
                .clipShape(.rect(cornerRadius: DS.Radius.lg, style: .continuous))
                .scaleEffect(revealing ? DS.Games.launchRevealScale : 1)
                .opacity(revealing ? 0 : 1)
            orbit(front: true)
        }
        .frame(width: orbitWidth, height: max(coverWidth / coverAspect, orbitWidth * DS.Games.launchOrbitSquash * 2))
        .offset(y: floating ? -DS.Games.launchFloat : 0)
        .animation(DS.Games.launchFloatMotion(still), value: floating)
        .onAppear { floating = !still }
        .accessibilityHidden(true)
    }

    /// La mitad de atrás (debajo de la caja) o la de enfrente (encima): el satélite y su estela cruzan de una a otra.
    private func orbit(front: Bool) -> some View {
        TimelineView(.animation(paused: still)) { context in
            let turn = still ? DS.Games.launchStillTurn
                : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: DS.Games.launchOrbitPeriod)
                    / DS.Games.launchOrbitPeriod * 2 * .pi - .pi / 2
            Canvas { g, size in draw(&g, size: size, turn: turn, front: front) }
        }
        // Con orilla: el brillo del satélite no se corta en el borde del lienzo.
        .frame(width: orbitWidth + DS.Games.launchSatellite * 4, height: orbitWidth + DS.Games.launchSatellite * 4)
        .scaleEffect(revealing ? DS.Games.launchRevealOrbitScale : 1)
        .opacity(revealing ? 0 : 1)
        .allowsHitTesting(false)
    }

    /// `turn`: dónde va el satélite (radianes; arriba, atrás de la caja, es -π/2). Enfrente es la mitad de abajo de la elipse.
    private func draw(_ g: inout GraphicsContext, size: CGSize, turn: Double, front: Bool) {
        let a = orbitWidth / 2, b = a * DS.Games.launchOrbitSquash
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let tilt = DS.Games.launchOrbitTilt * .pi / 180
        func point(_ angle: Double) -> CGPoint {
            let x = a * cos(angle), y = b * sin(angle)
            return CGPoint(x: center.x + x * cos(tilt) - y * sin(tilt), y: center.y + x * sin(tilt) + y * cos(tilt))
        }
        func depth(_ angle: Double) -> Double { (sin(angle) + 1) / 2 }
        func scale(_ d: Double) -> CGFloat { DS.Games.launchDepthScale.lowerBound + (DS.Games.launchDepthScale.upperBound - DS.Games.launchDepthScale.lowerBound) * d }
        func shine(_ d: Double) -> Double { DS.Games.launchDepthOpacity.lowerBound + (DS.Games.launchDepthOpacity.upperBound - DS.Games.launchDepthOpacity.lowerBound) * d }

        // La estela: encendida junto al satélite y apagándose hacia atrás.
        let steps = DS.Games.launchTailSteps
        let span = DS.Games.launchTail * 2 * .pi
        let tail = DS.paper.mix(with: accent, by: DS.Games.launchTailTint)
        for i in 0..<steps {
            let from = turn - span + span * Double(i) / Double(steps)
            let to = turn - span + span * Double(i + 1) / Double(steps)
            guard (sin((from + to) / 2) >= 0) == front else { continue }
            let fade = Double(i + 1) / Double(steps)
            var path = Path()
            path.move(to: point(from)); path.addLine(to: point(to))
            g.stroke(path, with: .color(tail.opacity(fade * fade * shine(depth(to)))),
                     style: StrokeStyle(lineWidth: DS.Games.launchTailLine * scale(depth(to)), lineCap: .butt))
        }
        // El satélite, con su brillo del color del arte.
        guard (sin(turn) >= 0) == front else { return }
        let d = depth(turn), r = DS.Games.launchSatellite / 2 * scale(d), p = point(turn)
        func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)) }
        var glow = g
        glow.addFilter(.blur(radius: r * DS.Games.launchSatelliteGlow))
        glow.fill(disc(r * DS.Games.launchSatelliteGlow), with: .color(accent.opacity(shine(d))))
        g.fill(disc(r), with: .color(DS.paper.opacity(shine(d))))
    }
}

/// La barra de carga de la TV: una pista y un barrido de luz que la recorre (no sabemos cuánto falta: no se finge un
/// porcentaje). Quieta, un tramo encendido.
struct LaunchSweep: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let bar = DS.Games.launchBar
        let lit = bar.width * DS.Games.launchSweepShare
        let still = reduceMotion || Demo.noIdle || !ThisDevice.ambientMotion   // en la Mac, quieta
        TimelineView(.animation(paused: still)) { context in
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: DS.Games.launchSweep) / DS.Games.launchSweep
            // Entra y sale despacio, rápido a la mitad (la curva del barrido de la TV).
            let tail: Double = pow(2 - 2 * t, 2)   // aparte: con Xcode 26.3 (la CI) «/» era ambiguo en una sola línea
            let eased: Double = t < 0.5 ? 2 * t * t : 1 - tail / 2
            let centered: CGFloat = (bar.width - lit) / 2, swept: CGFloat = -lit + (bar.width + lit) * CGFloat(eased)   // CGFloat y Double separados: Xcode 26.3
            let x = still ? centered : swept
            Capsule().fill(DS.paper.opacity(DS.Opacity.faint))
                .overlay(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [.clear, DS.paper, .clear], startPoint: .leading, endPoint: .trailing))
                        .frame(width: lit).offset(x: x)
                }
                .clipShape(Capsule())
        }
        .frame(width: bar.width, height: bar.height)
        .accessibilityHidden(true)
    }
}
