import SwiftUI
import UIKit
import CoreImage
import OrbitalCore
import OrbitalModels

// Las piezas del catálogo de Orbital para iPhone. Una pantalla se arma con estas; si falta una, se agrega aquí.
// Equivalencias con la TV: Chip, Badge, Progress, SectionHead, Card (PosterCard), FeatureTile (HeroCard), Mosaic (`Design/Mosaic.swift` ↔ `foryou-mosaic`), Button, Sheet.


/// Lo que se ve sobre el video: indicador de gesto, cargando, burbuja de búsqueda, píldora de velocidad y píldora de aviso.
/// El indicador de brillo o volumen sobre el video, como en Infuse: un ícono y una barra fina que sube o baja
/// con el valor, sobre vidrio nativo. Una sola pieza para los dos gestos (cambia el ícono y el valor).
struct DSGestureIndicator: View {
    let symbol: String
    let value: Double   // 0…1
    /// El largo de la barra: más corta cuando el video es bajito (en vertical va dentro de la imagen).
    var barHeight: CGFloat = DS.Gesture.indicatorBarHeight

    /// Mínimo: el ícono y una barra delgada, sin panel ni porcentaje. Una sombra suave lo separa de una imagen clara.
    var body: some View {
        VStack(spacing: DS.Space.s2) {
            Image(systemName: symbol).font(DS.TextRecipe.footnote.font).foregroundStyle(DS.text)
            ZStack(alignment: .bottom) {
                Capsule().fill(DS.track)
                Capsule().fill(DS.text).frame(height: barHeight * min(1, max(0, value)))
            }
            .frame(width: DS.Gesture.indicatorBarWidth, height: barHeight)
        }
        .shadow(DS.Elevation.medium)
        .accessibilityHidden(true)
    }
}

/// La única animación de carga del reproductor (abrir, buscar versión, volver a la app, llenar el búfer): una órbita delgada con una
/// luna turquesa que la recorre con su estela, la marca de Orbital sin textos. Con «Reducir movimiento», la luna late en su lugar.
struct DSLoader: View {
    var size: CGFloat = DS.Loader.size
    /// La órbita tenue de fondo; dentro del botón grande no va (la orilla del botón ya es la órbita).
    var showsTrack = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in   // quieto con «Reducir movimiento»: no repinta en balde
            let t = context.date.timeIntervalSinceReferenceDate
            let turn = reduceMotion ? DS.Loader.restTurn : t.truncatingRemainder(dividingBy: DS.Loader.seconds) / DS.Loader.seconds
            let angle = turn * 2 * .pi
            let radius = size / 2
            let trail = DS.Loader.trail
            ZStack {
                if showsTrack { Circle().stroke(DS.track, lineWidth: DS.Loader.ringWidth) }
                Circle().trim(from: 0, to: trail)
                    .stroke(AngularGradient(colors: [.clear, DS.live.opacity(DS.Loader.trailOpacity)], center: .center,
                                            startAngle: .zero, endAngle: .degrees(360 * Double(trail))),
                            style: StrokeStyle(lineWidth: DS.Loader.trailWidth, lineCap: .round))
                    .rotationEffect(.radians(angle) - .degrees(360 * Double(trail)))   // la punta de la estela, justo en la luna
                Circle().fill(DS.live)
                    .frame(width: DS.Loader.moon, height: DS.Loader.moon)
                    .glow(DS.live)
                    .opacity(reduceMotion ? DS.Loader.pulseMin + (1 - DS.Loader.pulseMin) * abs(sin(t * .pi / DS.Loader.seconds)) : 1)
                    .offset(x: radius * cos(angle), y: radius * sin(angle))
            }
            .frame(width: size, height: size)
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Cargando"))
    }
}

/// La burbuja de «buscar arrastrando»: el tiempo destino grande y, debajo, hacia dónde y cuánto saltas (▸▸ 1:20). Mide siempre lo
/// mismo de ancho (no brinca al pasar de 9:59 a 10:00) y el salto no se ve hasta que de verdad te mueves (sin «+0:00» al tocar).
struct DSSeekBubble: View {
    let time: String
    /// Segundos desde donde empezaste (negativo: hacia atrás).
    let delta: Double
    /// Cómo se dice un tramo («1:20»).
    var clock: (Double) -> String = { _ in "" }
    /// Pasando sobre un susto de la barra: cuál es (fuerte o leve, en su color, y lo que dice Where's The Jump). Va en su propia
    /// cápsula encima de la burbuja, para que la burbuja no cambie de alto ni tape la barra.
    var scare: JumpScare? = nil
    /// La imagen de ese minuto (de lo ya bajado), encima de la burbuja; nil: solo el minuto.
    var still: CGImage? = nil

    var body: some View {
        VStack(spacing: DS.Space.s1) {
            Text(time).font(DS.TextRecipe.section.font).foregroundStyle(DS.text).monospacedDigit()
            HStack(spacing: DS.Space.s1) {
                Image(systemName: delta < 0 ? "backward.fill" : "forward.fill").font(DS.TextRecipe.caption.font)
                Text(verbatim: clock(abs(delta))).font(DS.TextRecipe.footnote.font).monospacedDigit()
            }
            .foregroundStyle(DS.textMuted)
            .opacity(abs(delta) < 1 ? 0 : 1)
        }
        .frame(minWidth: DS.Gesture.seekBubbleWidth)
        .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s2)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        // Encima, sin mover la burbuja: la imagen del minuto y, más arriba, el susto.
        .overlay(alignment: .top) {
            VStack(spacing: DS.Space.s2) {
                if let scare { note(scare).transition(.opacity) }
                if let still {
                    Image(decorative: still, scale: 1).resizable()
                        .frame(width: DS.Gesture.seekStillWidth,
                               height: DS.Gesture.seekStillWidth * CGFloat(still.height) / CGFloat(max(still.width, 1)))
                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md))
                        .overlay(RoundedRectangle(cornerRadius: DS.Radius.md).stroke(DS.track, lineWidth: DS.Stroke.regular))
                        .shadow(DS.Elevation.medium)
                        .transition(.opacity)
                }
            }
            .alignmentGuide(.top) { $0[.bottom] + DS.Space.s2 }
        }
        .accessibilityHidden(true)
    }

    private func note(_ scare: JumpScare) -> some View {
        let tone = scare.major ? DS.danger : DS.warning
        return VStack(spacing: DS.Space.s1) {
            HStack(spacing: DS.Space.s2) {
                Circle().fill(tone).frame(width: DS.PlayerPanel.scareDot, height: DS.PlayerPanel.scareDot)
                (scare.major ? Text("Susto fuerte") : Text("Susto leve")).font(DS.TextRecipe.label.font).foregroundStyle(tone)
            }
            if !scare.text.isEmpty {
                Text(verbatim: scare.text).font(DS.TextRecipe.footnote.font).foregroundStyle(DS.text)
                    .multilineTextAlignment(.center).lineLimit(2)
            }
        }
        .frame(maxWidth: DS.PlayerPanel.scareNoteWidth)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s2)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
    }
}

/// El aviso del ×2 (Fernando, 10 dic 2026: «que sea un solo elemento… un pill que se expande un poquito, no que sean dos
/// separados»; «deja el acento de color, pero hazlo más liquid glass»). Una sola cápsula de vidrio:
/// - mientras mantienes y mueves el dedo, se llena por dentro de izquierda a derecha, como un líquido turquesa traslúcido;
/// - llena, la cápsula se estira un poco y el candado entra adentro, animado cuadro por cuadro (`SpeedLock`);
/// - fijo y manteniendo, el candado se abre, el líquido se vacía y el candado se va; queda solo «2×» mientras sigue el dedo
///   y al soltar se va todo. Fijo, tocar el aviso lo quita.
struct DSSpeedPill: View {
    /// Se quedó fijo en ×2 (se llenó).
    var locked = false
    /// Mientras mantienes: cuánto lleva lleno (0…1), al fijar o al quitar.
    var progress: Double = 0
    /// El dedo sigue puesto.
    var holding = false
    /// Ya estaba fijo y pusiste el dedo para quitarlo: el candado se abre y el líquido se vacía.
    var unlocking = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Lo lleno: todo cuando quedó fijo; si no, lo que lleva el dedo (o lo que queda al vaciarse).
    private var level: Double { locked && !unlocking ? 1 : min(1, max(0, progress)) }

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Text(verbatim: "2×").font(DS.TextRecipe.cardTitle.font).monospacedDigit().foregroundStyle(DS.text)
            if locked {
                SpeedLock(unlocking: unlocking)
                    .transition(reduceMotion ? .opacity : .scale(scale: DS.PlayerPanel.speedLockBirth, anchor: .leading).combined(with: .opacity))
            }
        }
        .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s2)
        .background(alignment: .leading) {
            // El líquido: un degradado turquesa traslúcido (el vidrio se sigue viendo a través), con su orilla redonda.
            GeometryReader { box in
                LinearGradient(colors: [DS.live.opacity(DS.PlayerPanel.speedLiquidTop), DS.live.opacity(DS.PlayerPanel.speedLiquidBottom)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(width: box.size.width * level)
                    .clipShape(Capsule())
            }
            .clipShape(Capsule())
        }
        .glassEffect(.regular.tint(DS.scrimStrong).interactive(locked && !holding), in: Capsule())
        .animation(DS.Motion.speedMorph(reduceMotion), value: locked)
        .environment(\.colorScheme, .dark)   // vidrio oscuro siempre: sobre una escena clara el blanco se perdía (crítica del 3 dic)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Velocidad 2×"))
        .accessibilityValue(locked ? Text("Fija") : Text(verbatim: ""))
        .accessibilityHint(locked && !holding ? Text("Toca para volver a la velocidad normal") : Text(verbatim: ""))
        .accessibilityIdentifier(locked ? "speed-pill-locked" : "speed-pill")
    }
}

/// El candado dentro del aviso del ×2, animado cuadro por cuadro (10 dic 2026), como lo haría un animador:
/// - al fijarse, entra abierto desde arriba y chico, se estira al caer (anticipación), aplasta al tocar fondo, el arco se
///   cierra con un clic justo en el golpe y se asienta con un rebote corto;
/// - al quitarlo, se inclina hacia atrás, el arco salta abierto y el cuerpo se levanta un poco, como al girar una llave.
/// Con «Reducir movimiento», solo cambia el símbolo con un fundido.
struct SpeedLock: View {
    var unlocking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var closed = false
    @State private var landing = 0

    struct Pose { var scaleX: CGFloat = 1, scaleY: CGFloat = 1, y: CGFloat = 0, tilt: Double = 0, opacity: Double = 1 }

    var body: some View {
        Image(systemName: unlocking || !closed ? "lock.open.fill" : "lock.fill")
            .font(DS.TextRecipe.label.font).foregroundStyle(DS.live)
            .contentTransition(DS.Motion.lockSymbol(reduceMotion))
            .keyframeAnimator(initialValue: Pose(scaleX: SpeedLockKeys.birth, scaleY: SpeedLockKeys.birth, y: -SpeedLockKeys.drop, opacity: 0), trigger: landing) { content, pose in
                content.scaleEffect(x: pose.scaleX, y: pose.scaleY, anchor: .bottom).offset(y: pose.y)
                    .rotationEffect(.degrees(pose.tilt), anchor: .bottom).opacity(pose.opacity)
            } keyframes: { _ in
                if reduceMotion {
                    KeyframeTrack(\.opacity) { LinearKeyframe(1, duration: SpeedLockKeys.settle) }
                    KeyframeTrack(\.scaleX) { LinearKeyframe(1, duration: 0) }
                    KeyframeTrack(\.scaleY) { LinearKeyframe(1, duration: 0) }
                    KeyframeTrack(\.y) { LinearKeyframe(0, duration: 0) }
                } else if unlocking {
                    // Girar la llave: se inclina, se levanta y se agranda un poco; queda así hasta que se va.
                    KeyframeTrack(\.tilt) { SpringKeyframe(SpeedLockKeys.unlockTilt, duration: SpeedLockKeys.fall); SpringKeyframe(SpeedLockKeys.unlockTilt * SpeedLockKeys.unlockRest, duration: SpeedLockKeys.settle) }
                    KeyframeTrack(\.y) { SpringKeyframe(-SpeedLockKeys.unlockLift, duration: SpeedLockKeys.fall) }
                    KeyframeTrack(\.scaleX) { SpringKeyframe(SpeedLockKeys.unlockScale, duration: SpeedLockKeys.fall) }
                    KeyframeTrack(\.scaleY) { SpringKeyframe(SpeedLockKeys.unlockScale, duration: SpeedLockKeys.fall) }
                    KeyframeTrack(\.opacity) { LinearKeyframe(1, duration: 0) }
                } else {
                    // Entrar: cae estirado, aplasta al tocar, rebota y se asienta.
                    KeyframeTrack(\.opacity) { LinearKeyframe(1, duration: SpeedLockKeys.fall * SpeedLockKeys.fadeShare) }
                    KeyframeTrack(\.y) {
                        CubicKeyframe(0, duration: SpeedLockKeys.fall)
                        CubicKeyframe(-SpeedLockKeys.bounce, duration: SpeedLockKeys.squash)
                        SpringKeyframe(0, duration: SpeedLockKeys.settle)
                    }
                    KeyframeTrack(\.scaleY) {
                        CubicKeyframe(SpeedLockKeys.stretch, duration: SpeedLockKeys.fall)
                        CubicKeyframe(SpeedLockKeys.squashY, duration: SpeedLockKeys.squash)
                        SpringKeyframe(1, duration: SpeedLockKeys.settle)
                    }
                    KeyframeTrack(\.scaleX) {
                        CubicKeyframe(1 / SpeedLockKeys.stretch, duration: SpeedLockKeys.fall)
                        CubicKeyframe(1 / SpeedLockKeys.squashY, duration: SpeedLockKeys.squash)
                        SpringKeyframe(1, duration: SpeedLockKeys.settle)
                    }
                    KeyframeTrack(\.tilt) {
                        CubicKeyframe(-SpeedLockKeys.wobble, duration: SpeedLockKeys.fall)
                        CubicKeyframe(SpeedLockKeys.wobble * SpeedLockKeys.unlockRest, duration: SpeedLockKeys.squash)
                        SpringKeyframe(0, duration: SpeedLockKeys.settle)
                    }
                }
            }
            .animation(DS.Motion.lockOpen(reduceMotion), value: unlocking)
            .task {
                landing += 1
                // El arco se cierra justo cuando el candado toca fondo (el golpe); con «Reducir movimiento», enseguida.
                if !reduceMotion, !unlocking { _ = await Task.nap(for: .seconds(SpeedLockKeys.fall)) }
                closed = true
            }
            .onChange(of: unlocking) { landing += 1 }
    }

    private typealias SpeedLockKeys = DS.PlayerPanel.SpeedLockKeys
}

/// Un aviso breve en una cápsula de vidrio (p. ej. el modo de zoom del reproductor al cambiarlo).
/// `detail`: un segundo renglón más tenue (p. ej. por qué está ahí esa versión de subtítulos).
/// `symbol`: un ícono delante, en lugar de palabras («⏩ ×3» mientras aceleras un juego, HB-B).
/// `action`: un botón al final («Deshacer» al volver a un momento del juego, MO-B); con él, la cápsula se toca.
struct DSToastPill: View {
    let text: LocalizedStringKey
    var detail: Text? = nil
    var symbol: String? = nil
    var action: Action? = nil
    /// Un botón de ícono a la derecha (círculo de vidrio), p. ej. ↺ «Deshacer» en «Orbital ajustó la imagen» (DH-B, 6 dic 2026).
    var iconAction: IconAction? = nil
    /// Sobre un juego: vidrio oscuro siempre, sin tomar el color del juego (la pausa es oscura; el aviso, igual).
    var dark = false

    struct Action {
        let title: LocalizedStringKey
        let run: () -> Void
    }

    struct IconAction {
        let symbol: String
        let label: LocalizedStringKey
        var identifier = ""
        let run: () -> Void
    }

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            if let symbol {
                Image(systemName: symbol).font(DS.TextRecipe.labelLarge.font).foregroundStyle(DS.text).accessibilityHidden(true)
            }
            VStack(spacing: 0) {
                Text(text).font(DS.TextRecipe.labelLarge.font).foregroundStyle(DS.text).contentTransition(.numericText())
                if let detail { detail.recipe(.caption).lineLimit(2) }
            }
            // Con ↺, el aviso solo toma toques en su botón: el resto deja pasar el toque al video.
            .allowsHitTesting(iconAction == nil)
            if let action {
                Button(action.title, action: action.run)
                    .font(DS.TextRecipe.labelLarge.font).foregroundStyle(DS.accent)
                    .frame(minHeight: DS.Size.touchTarget)
            }
            if let iconAction {
                Button(action: iconAction.run) {
                    Image(systemName: iconAction.symbol).font(DS.TextRecipe.labelLarge.font).foregroundStyle(DS.text)
                        .frame(width: DS.PlayerPanel.circle, height: DS.PlayerPanel.circle)
                        .glassEffect(.regular.interactive(), in: Circle())
                        .frame(minWidth: DS.Size.touchTarget, minHeight: DS.Size.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(iconAction.label))
                .accessibilityIdentifier(iconAction.identifier)
            }
        }
        .padding(.leading, DS.Space.s4).padding(.trailing, iconAction == nil ? DS.Space.s4 : DS.Space.s1)
        .padding(.vertical, action == nil && iconAction == nil ? DS.Space.s2 : 0)
        .background {
            // El vidrio va detrás y no toma toques (con ↺, solo se toca el botón).
            Capsule().fill(.clear).glassEffect(dark ? .regular.tint(DS.scrimStrong) : .regular, in: Capsule()).allowsHitTesting(false)
        }
        .environment(\.colorScheme, dark ? .dark : colorScheme)
        .accessibilityElement(children: action == nil && iconAction == nil ? .combine : .contain)
    }
}

/// ±10 s: UNA sola pieza por lado, en la orilla del video, para el botón y para el doble toque (antes el botón iba junto al botón
/// grande y la onda del doble toque salía en la orilla: dos cosas distintas para lo mismo). Quieta es la flecha en círculo con el
/// 10; al saltar (tocándola o con doble toque en su tercio) la media luna sale de la orilla detrás de ella y el glifo dice lo que
/// llevas sumado («+20 s»), como YouTube. Sin controles a la vista solo aparece mientras dura el salto.
struct DSSkipControl: View {
    let forward: Bool
    /// Lo sumado en el salto en curso; nil: quieta.
    var seconds: Int? = nil
    /// Los controles están a la vista: el botón se ve y se toca.
    var shown: Bool
    let action: () -> Void
    @State private var taps = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if seconds != nil {
                    Ellipse().fill(DS.fill)
                        .frame(width: geo.size.width * 2, height: geo.size.height * DS.Gesture.rippleHeight)
                        .offset(x: forward ? geo.size.width / 2 : -geo.size.width / 2)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
                Button { taps += 1; action() } label: {
                    glyph
                        .foregroundStyle(DS.text)
                        .shadow(DS.Elevation.high)   // sin fondo propio: va sobre la imagen (se lee aunque sea clara)
                        .frame(width: DS.PlayerPanel.sideButton, height: DS.PlayerPanel.sideButton)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .opacity(shown || seconds != nil ? 1 : 0)
                .allowsHitTesting(shown)
                .accessibilityLabel(forward ? Text("Adelantar 10 segundos") : Text("Retroceder 10 segundos"))
                .accessibilityValue(seconds.map { Text(verbatim: "\(forward ? "+" : "−")\($0) s") } ?? Text(verbatim: ""))
                .accessibilityIdentifier(forward ? "player-skip-forward" : "player-skip-back")
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    @ViewBuilder private var glyph: some View {
        if let seconds {
            VStack(spacing: DS.Space.s1) {
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { _ in Image(systemName: forward ? "arrowtriangle.forward.fill" : "arrowtriangle.backward.fill") }
                }
                .font(DS.TextRecipe.caption.font)
                .symbolEffect(.bounce, value: seconds)
                Text(verbatim: "\(forward ? "+" : "−")\(seconds) s").font(DS.TextRecipe.cardTitle.font).monospacedDigit()
                    .contentTransition(.numericText())
            }
        } else {
            Image(systemName: forward ? "goforward.10" : "gobackward.10")
                .font(.system(size: DS.PlayerPanel.skipGlyph, weight: .medium))   // ds-exception: el glifo se mide con el botón grande, no con Dynamic Type
                .symbolEffect(.rotate.byLayer, options: .speed(2), value: taps)
        }
    }
}

/// La agarradera del video en vertical: una cápsula de vidrio con la rayita, montada sobre el borde de abajo del video (mitad
/// dentro, mitad fuera), como la de las hojas de iOS. Dice dónde va el dedo para subir o bajar el video; mientras lo arrastras se
/// ilumina y crece un poco. No toma el toque: el arrastre lo lee la capa de gestos (`startsOnHandle`).
struct DSVideoHandle: View {
    /// Se está arrastrando el video.
    var active = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Capsule().fill(active ? DS.text : DS.textMuted)
            .frame(width: DS.PlayerPanel.handleBar, height: DS.PlayerPanel.handleBarHeight)
            .frame(width: DS.PlayerPanel.handleWidth, height: DS.PlayerPanel.handleHeight)
            .glassEffect(.regular, in: Capsule())
            .scaleEffect(active ? DS.PlayerPanel.handleLift : 1)
            .animation(DS.Motion.base(reduceMotion), value: active)
            .allowsHitTesting(false)
    }
}
