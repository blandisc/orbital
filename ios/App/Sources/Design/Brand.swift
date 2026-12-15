import SwiftUI
import OrbitalCore

/// La marca de Orbital, la misma de la TV (icons.js · mark) y del ícono: un planeta de contorno y un solo anillo, una pincelada
/// que lo cruza por delante de abajo a la izquierda a arriba a la derecha, gruesa al frente y en punta en las orillas. La luna no va aquí: es el punto de «orbital» (`OrbitalWordmark`) o, en el
/// ícono de la app, un punto aparte arriba a la derecha.
struct OrbitalMark: View {
    var size: CGFloat
    /// Al aparecer, el anillo se dibuja de una punta a la otra (como al arrancar la TV). Con «Reducir movimiento», quieto.
    var animated = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false

    var body: some View {
        let unit = size / DS.Brand.box
        ZStack {
            MarkPlanet()
            MarkRing().mask { MarkRingSpine().trim(from: 0, to: drawn || !animated || reduceMotion ? 1 : 0).stroke(style: MarkRingSpine.reveal(unit)) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .task {
            guard animated, !reduceMotion, !drawn else { return }
            withAnimation(.easeOut(duration: DS.Brand.drawSeconds)) { drawn = true }
        }
    }
}

/// El planeta: el aro centrado en la caja de 32, con el hueco limpio donde le pasa el anillo por delante (se rellena).
struct MarkPlanet: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = rect.width / DS.Brand.box
        let r = DS.Brand.planetRadius * unit
        let ring = MarkRing().path(in: rect)
        let gap = ring.strokedPath(StrokeStyle(lineWidth: DS.Brand.ringGap * unit, lineJoin: .round)).union(ring)
        return Path(ellipseIn: CGRect(x: rect.midX - r, y: rect.midY - r, width: 2 * r, height: 2 * r))
            .strokedPath(StrokeStyle(lineWidth: DS.Brand.planetStroke * unit)).subtracting(gap)
    }
}

/// Del centro de la caja, inclinado como el anillo: (x, y) en unidades de la caja de 32.
private func markPoint(_ rect: CGRect, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
    // Por partes y con tipo: en una sola expresión el Xcode de la CI no alcanzaba a revisarla a tiempo.
    let unit: CGFloat = rect.width / DS.Brand.box
    let a: Double = DS.Brand.ringTilt * .pi / 180
    let cosA = CGFloat(cos(a)), sinA = CGFloat(sin(a))
    let dx: CGFloat = (x * cosA - y * sinA) * unit
    let dy: CGFloat = (x * sinA + y * cosA) * unit
    return CGPoint(x: rect.midX + dx, y: rect.midY + dy)
}

/// El anillo: la pincelada de la TV (icons.js · mark), dos curvas que se juntan en punta en las orillas y se separan al frente.
struct MarkRing: Shape {
    func path(in rect: CGRect) -> Path {
        let r = DS.Brand.ringRadius, c = 0.55 * r, outer = DS.Brand.ringOuter / 0.75, inner = DS.Brand.ringInner / 0.75
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { markPoint(rect, x, y) }
        var path = Path()
        path.move(to: p(-r, 0))
        path.addCurve(to: p(r, 0), control1: p(-c, outer), control2: p(c, outer))
        path.addCurve(to: p(-r, 0), control1: p(c, inner), control2: p(-c, inner))
        path.closeSubpath()
        return path
    }
}

/// El trazo por el medio del anillo: al dibujarse (`trim`), descubre la pincelada de una punta a la otra.
struct MarkRingSpine: Shape {
    func path(in rect: CGRect) -> Path {
        let r = DS.Brand.ringRadius, c = 0.55 * r, mid = (DS.Brand.ringOuter + DS.Brand.ringInner) / 2 / 0.75
        var path = Path()
        path.move(to: markPoint(rect, -r, 0))
        path.addCurve(to: markPoint(rect, r, 0), control1: markPoint(rect, -c, mid), control2: markPoint(rect, c, mid))
        return path
    }

    static func reveal(_ unit: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: DS.Brand.ringReveal * unit, lineCap: .round) }
}

/// La marca con su nombre: el planeta, «orbital» en minúsculas (Sora SemiBold, la de la TV), y la luna (turquesa, `DS.brandMoon`) como punto
/// arriba a la derecha de la palabra. Al aparecer (`animated`), el anillo se dibuja y luego la luna cae en su lugar con un resorte corto; tocarla le da
/// un saltito. Con «Reducir movimiento», quieta.
struct OrbitalWordmark: View {
    /// El tamaño de la letra de «orbital».
    var size: CGFloat
    var animated = false
    /// Sin el planeta: solo la palabra y su luna (en un iPhone angosto no cabe todo en la barra de Inicio).
    var showsMark = true
    /// Sin la palabra: solo el planeta (la barra de la Mac en una ventana angosta, donde no cabe todo).
    var showsWord = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false
    @State private var hops = 0

    var body: some View {
        let still = !animated || reduceMotion
        HStack(alignment: .center, spacing: size * DS.Brand.markGap) {
            if showsMark || !showsWord { OrbitalMark(size: size * DS.Brand.markScale, animated: animated) }
            if showsWord {
            HStack(alignment: .firstTextBaseline, spacing: size * DS.Brand.moonGap) {
                Text(verbatim: "orbital").font(DS.Brand.wordFont(size)).tracking(size * DS.Brand.tracking)
                // La luna, en el turquesa de la marca (como la barra de la TV y el ícono).
                Circle().fill(DS.brandMoon)
                    .frame(width: size * DS.Brand.moon, height: size * DS.Brand.moon)
                    .alignmentGuide(.firstTextBaseline) { $0.height + size * DS.Brand.moonRise }
                    .scaleEffect(still || landed ? 1 : DS.Brand.moonFromScale)
                    .offset(x: still || landed ? 0 : size * DS.Brand.moonFromX, y: still || landed ? 0 : size * DS.Brand.moonFromY)
                    .opacity(still || landed ? 1 : 0)
                    .keyframeAnimator(initialValue: CGFloat(0), trigger: hops) { moon, lift in moon.offset(y: lift) } keyframes: { _ in
                        SpringKeyframe(-size * DS.Brand.moon, duration: DS.Brand.drawSeconds / 3)
                        SpringKeyframe(0, duration: DS.Brand.drawSeconds / 2)
                    }
            }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if !reduceMotion { hops += 1 } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Orbital"))
        .accessibilityAddTraits(.isHeader)
        .task {
            guard !still, !landed else { return }
            _ = await Task.nap(nanoseconds: UInt64(DS.Brand.moonDelay * 1e9))
            withAnimation(DS.Motion.fade) { landed = true }
        }
    }
}
