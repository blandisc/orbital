import SwiftUI
import UIKit
import CoreImage
import OrbitalCore
import OrbitalModels

// Las piezas del catálogo de Orbital para iPhone. Una pantalla se arma con estas; si falta una, se agrega aquí.
// Equivalencias con la TV: Chip, Badge, Progress, SectionHead, Card (PosterCard), FeatureTile (HeroCard), Mosaic (`Design/Mosaic.swift` ↔ `foryou-mosaic`), Button, Sheet.


/// El indicador de brillo o de volumen al deslizar por la orilla del video (Fernando, 11 dic 2026: «una repensada»). Una
/// columna de vidrio oscuro que se llena desde abajo, como los controles del iPhone; el ícono va adentro, abajo, y cambia de
/// color donde lo cubre el relleno.
/// - Volumen: la bocina con sus ondas según el nivel; en cero, tachada.
/// - Brillo: el sol. La parte de abajo de la columna es lo que Orbital oscurece **por debajo del
///   mínimo del iPhone** (`floor`): una raya señala hasta dónde llega el sistema y, al pasarla, el relleno se
///   vuelve turquesa, el sol se vuelve luna y la marca brilla. Así se ve que ese oscuro extra es de Orbital.
struct DSGestureIndicator: View {
    let kind: VerticalGesture
    let value: Double   // 0…1, lo que se ve lleno
    /// El largo de la columna: más corta cuando el video es bajito (en vertical va dentro de la imagen).
    var barHeight: CGFloat = DS.Gesture.indicatorBarHeight
    /// Brillo: dónde queda (0…1, desde abajo) el mínimo del iPhone; debajo, lo que oscurece Orbital.
    var floor: Double = DS.Gesture.extraDimFloorShare
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var level: Double { min(1, max(0, value)) }
    /// Brillo por debajo del mínimo del iPhone.
    private var extraDark: Bool { kind == .brightness && level < floor }
    private var fillTint: Color { extraDark ? DS.live : DS.text }

    private var symbol: String {
        switch kind {
        case .volume: return level <= 0 ? "speaker.slash.fill" : "speaker.wave.3.fill"
        case .brightness:
            return extraDark ? "moon.fill" : "sun.max.fill"   // el sol chico («sun.min») se ve como un punto a este tamaño
        }
    }

    var body: some View {
        let width = DS.Gesture.indicatorWidth
        let filled = barHeight * level
        let icon = Image(systemName: symbol, variableValue: kind == .volume ? level : nil)
            .font(DS.TextRecipe.labelLarge.font)
            .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
            .frame(width: width, height: width)
        // Cada capa ocupa toda la columna y se apoya abajo: el relleno crece desde la base y el ícono queda al pie.
        ZStack {
            // La zona de Orbital (brillo): un turquesa muy tenue bajo la marca del mínimo del iPhone.
            if kind == .brightness {
                DS.live.opacity(DS.Gesture.extraDimZone).frame(height: barHeight * floor).frame(maxHeight: .infinity, alignment: .bottom)
            }
            // El relleno, con el ícono en negro donde lo cubre (dos íconos, uno recortado por el relleno).
            fillTint.frame(height: filled).frame(maxHeight: .infinity, alignment: .bottom)
            icon.foregroundStyle(DS.text).padding(.bottom, DS.Space.s1).frame(maxHeight: .infinity, alignment: .bottom)
            icon.foregroundStyle(DS.backdropDeep).padding(.bottom, DS.Space.s1).frame(maxHeight: .infinity, alignment: .bottom)
                .mask { Rectangle().frame(height: filled).frame(maxHeight: .infinity, alignment: .bottom) }
        }
        .frame(width: width, height: barHeight)
        .clipShape(RoundedRectangle(cornerRadius: DS.Gesture.indicatorRadius, style: .continuous))
        // El vidrio atrás y el relleno encima, con la misma forma y sin margen: el color llega al borde (14 dic 2026, el mismo
        // anillo oscuro que tenía el ×2 cuando el relleno iba dentro del vidrio).
        .background {
            RoundedRectangle(cornerRadius: DS.Gesture.indicatorRadius, style: .continuous).fill(.clear)
                .glassEffect(.regular.tint(DS.scrimStrong), in: RoundedRectangle(cornerRadius: DS.Gesture.indicatorRadius, style: .continuous))
        }
        // Una orilla oscura: con el brillo hasta arriba sobre una escena blanca, la columna llena no se perdía en el fondo.
        .overlay {
            RoundedRectangle(cornerRadius: DS.Gesture.indicatorRadius, style: .continuous)
                .strokeBorder(DS.backdropDeep.opacity(DS.Gesture.indicatorRim), lineWidth: DS.Stroke.regular)
        }
        .overlay(alignment: .bottom) {
            // La marca del mínimo del iPhone: una raya sola, sin dibujito al lado (Fer, 13 dic 2026: «no me encanta que el
            // brillo tenga el icono del iPhone a un lado»). Lo que dice que ese oscuro es de Orbital ya está en la columna: el
            // turquesa y la luna.
            if kind == .brightness {
                Capsule().fill(extraDark ? DS.live : DS.text.opacity(DS.Gesture.floorMarkRest))
                    .frame(width: width + DS.Gesture.floorMarkOverhang * 2, height: DS.Gesture.floorMarkThickness)
                    // La misma orilla oscura: sobre una escena blanca, la marca se borraba.
                    .shadow(color: DS.backdropDeep.opacity(DS.Gesture.floorMarkHalo), radius: DS.Stroke.selected)
                    .offset(y: -barHeight * floor + DS.Gesture.floorMarkThickness / 2)
            }
        }
        .environment(\.colorScheme, .dark)
        .shadow(DS.Elevation.medium)
        .animation(DS.Motion.fast(reduceMotion), value: extraDark)
        .animation(DS.Motion.fast(reduceMotion), value: symbol)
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

/// El aviso del ×2, rehecho desde cero (Fernando, 11 dic 2026: «muy parecido a como está en X… que parezca hecho por un
/// profesional»). Una sola cápsula de vidrio oscuro, como la de X: «2×» y una hilera de tres chevrones que avanzan en ola,
/// siempre hacia adelante, mientras el video va rápido.
/// - Al aparecer, el número sube de «1×» a «2×» (rueda de dígitos) y la ola arranca desde apagada.
/// - Mientras mantienes y mueves el dedo, la cápsula se llena por dentro de izquierda a derecha: un líquido turquesa
///   traslúcido con su orilla de luz; llena, se estira un poco y el candado cae adentro (`SpeedLock`), en lugar de la ola.
/// - Fijo y manteniendo, el candado se abre, el líquido se vacía y vuelve la ola; al soltar se va todo. Fijo, tocarlo lo quita.
/// Con «Reducir movimiento», la ola se queda quieta, el número no rueda y el candado solo cambia con un fundido.
struct DSSpeedPill: View {
    /// Se quedó fijo en ×2 (se llenó).
    var locked = false
    /// Mientras mantienes: cuánto lleva lleno (0…1), al fijar o al quitar.
    var progress: Double = 0
    /// El dedo sigue puesto.
    var holding = false
    /// Ya estaba fijo y pusiste el dedo para quitarlo: el candado se abre y el líquido se vacía.
    var unlocking = false

    init(locked: Bool = false, progress: Double = 0, holding: Bool = false, unlocking: Bool = false) {
        self.locked = locked; self.progress = progress; self.holding = holding; self.unlocking = unlocking
        _startsFull = State(initialValue: unlocking)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// El número rueda de «1×» a «2×» al aparecer.
    @State private var shown = false
    /// Apareció ya fijo (pusiste el dedo para quitarlo): el candado ya estaba ahí, no cae otra vez como si se fijara.
    @State private var bornLocked: Bool?

    /// Lo lleno: todo cuando quedó fijo; si no, lo que lleva el dedo (o lo que queda al vaciarse).
    private var level: Double { locked && !unlocking ? 1 : min(1, max(0, progress)) }
    /// Hasta dónde llega el líquido: lleno de orilla a orilla desde `speedLiquidFullAt` (casi lleno asomaba una media luna del
    /// vidrio sin color a la derecha, el mismo margen oscuro que Fer pidió quitar; revisión del 14 dic 2026).
    private var reach: Double { SpeedLiquid.reach(level) }
    /// Lo que se ve: lleno el primer cuadro si el aviso nace mientras lo quitas (estaba escondido), para que se vacíe desde
    /// la orilla y no salga ya vacío; si no, lo que lleva el dedo.
    private var visibleReach: Double { FastForwardRing.visible(startsFull: startsFull, reach: reach) }
    @State private var startsFull: Bool
    /// El candado en vez de la ola: fijo y sin el dedo encima para quitarlo.
    private var showsLock: Bool { locked }

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Text(verbatim: shown || reduceMotion ? "2×" : "1×")
                .font(DS.TextRecipe.cardTitle.font).monospacedDigit().foregroundStyle(DS.text)
                .contentTransition(.numericText(value: shown ? 2 : 1))
            // La ola o el candado, nunca los dos: al fijarse la ola se encoge y se apaga mientras el candado cae en su lugar;
            // al quitarlo, el candado se abre y se va, y la ola vuelve.
            ZStack(alignment: .leading) {
                // La ola se va rápido y el candado entra hasta que ya se fue: antes los dos se enciman un instante (crítica del 11 dic).
                // Fija, la ola deja de ocupar lugar y la cápsula se ciñe al candado: si no, sobraba aire a la derecha (11 dic).
                SpeedChevrons(running: !showsLock)
                    .opacity(showsLock ? 0 : 1)
                    .scaleEffect(showsLock ? DS.PlayerPanel.speedLockBirth : 1, anchor: .leading)
                    .frame(width: showsLock ? 0 : nil, alignment: .leading)
                    // Al quitar el candado, la ola vuelve cuando él ya se fue (tampoco se enciman de regreso).
                    .animation(showsLock ? DS.Motion.fast(reduceMotion) : DS.Motion.fast(reduceMotion)?.delay(DesignTokens.Motion.fast), value: showsLock)
                if showsLock {
                    SpeedLock(unlocking: unlocking, arrives: !(bornLocked ?? locked))
                        .transition(.asymmetric(insertion: (reduceMotion ? AnyTransition.opacity : .scale(scale: DS.PlayerPanel.speedLockBirth, anchor: .leading).combined(with: .opacity))
                                                    .animation(DS.Motion.speedMorph(reduceMotion)?.delay(DesignTokens.Motion.fast)),
                                                removal: AnyTransition.opacity.animation(DS.Motion.fast(reduceMotion))))
                }
            }
        }
        .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s2)
        .background(alignment: .leading) {
            // El vidrio va atrás y el líquido encima de él, con su misma forma y sin margen: así el color llega a la orilla del
            // vidrio. Con el líquido detrás del vidrio, la orilla del vidrio quedaba oscura y se veía un anillo negro entre el
            // color y el borde (Fer, 14 dic 2026: «en vez de que el vidrio sea el que agarre color, hay un margen… como negro»).
            // El vidrio mismo también se tiñe según lo lleno: lleno o fijo, es vidrio turquesa hasta el borde.
            ZStack(alignment: .leading) {
                Capsule().fill(.clear)
                    .glassEffect(.regular.tint(DS.scrimStrong.mix(with: DS.live, by: visibleReach * DS.PlayerPanel.speedGlassTint)).interactive(locked && !holding), in: Capsule())
                    // El vidrio dibuja su contorno oscuro ~1 pt por fuera de su forma: era la raya negra alrededor del color (y, con
                    // un trazo encima, un aro doble). Recortado a su cápsula, el color termina en una sola orilla, la del vidrio.
                    .clipShape(Capsule())
                // El líquido: un degradado turquesa traslúcido (el vidrio se sigue viendo a través), con su orilla de luz.
                SpeedLiquid(reach: visibleReach)
            }
            // Al quitarlo, líquido y tinte se vacían juntos desde lleno con `unlockRing` (lineal), aunque los cambios lleguen
            // juntos; el resorte del candado (`speedMorph`) solo al llenarse o al volver a fijo, si no el tinte rebotaba.
            .animation(unlocking ? DS.Motion.unlockRing(reduceMotion) : DS.Motion.speedMorph(reduceMotion), value: unlocking)
        }
        // El vidrio se desvanece al irse: con la transición de siempre se quitaba de un cuadro a otro (crítica del 11 dic).
        .glassEffectTransition(.materialize)
        .animation(DS.Motion.speedMorph(reduceMotion), value: locked)
        .animation(DS.Motion.speedMorph(reduceMotion), value: unlocking)
        .environment(\.colorScheme, .dark)   // vidrio oscuro siempre: sobre una escena clara el blanco se perdía (crítica del 3 dic)
        .onAppear { if bornLocked == nil { bornLocked = locked } }
        .onChange(of: locked) { if !locked { bornLocked = false } }   // ya se quitó: si se vuelve a fijar, el candado cae
        .task {
            // Nació mientras lo quitas (el aviso estaba escondido): el primer cuadro va lleno y se vacía con el tiempo del candado.
            guard startsFull else { return }
            withAnimation(DS.Motion.unlockRing(reduceMotion)) { startsFull = false }
        }
        .task {
            // Ya iba fijo (pusiste el dedo para quitarlo): no hay de dónde rodar, ya estaba en 2×.
            guard !reduceMotion, !shown, !locked else { shown = true; return }
            _ = await Task.nap(for: .seconds(DS.PlayerPanel.SpeedChevronKeys.rollDelay))
            withAnimation(DS.Motion.speedMorph(reduceMotion)) { shown = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Velocidad 2×"))
        .accessibilityValue(locked ? Text("Fija") : Text(verbatim: ""))
        .accessibilityHint(locked && !holding ? Text("Toca para volver a la velocidad normal") : Text(verbatim: ""))
        .accessibilityIdentifier(locked ? "speed-pill-locked" : "speed-pill")
    }
}

/// El líquido del ×2. Anima lo que se ve (`reach`, `Animatable`): un cambio de lleno a vacío ya se ve bajar desde la orilla
/// cuadro a cuadro, no un ancho que se encoge en línea recta (revisión del 14 dic 2026). Nace y se va como un círculo, con el
/// fundido solo en el último tramo; nunca más angosto que su alto.
struct SpeedLiquid: View, Animatable {
    var reach: Double
    nonisolated var animatableData: Double {
        get { reach }
        set { reach = newValue }
    }

    /// Hasta dónde llega lo que lleva el dedo: de orilla a orilla desde `speedLiquidFullAt`. Nunca menos de vacío ni más de
    /// lleno, aunque un resorte se pase.
    static func reach(_ level: Double) -> Double { FastForwardRing.reach(level: level, full: DS.PlayerPanel.speedLiquidFullAt) }

    var body: some View {
        let reach = min(1, max(0, reach))
        GeometryReader { box in
            LinearGradient(colors: [DS.live.opacity(DS.PlayerPanel.speedLiquidTop), DS.live.opacity(DS.PlayerPanel.speedLiquidBottom)],
                           startPoint: .top, endPoint: .bottom)
                .overlay(alignment: .trailing) {
                    // La orilla: una línea de luz turquesa que avanza con el dedo y se apaga al verse lleno.
                    Capsule().fill(DS.live.opacity(FastForwardRing.edgeLight(reach: reach, strength: DS.PlayerPanel.speedLiquidEdge, from: DS.PlayerPanel.speedLiquidEdgeFrom)))
                        .frame(width: DS.PlayerPanel.speedLiquidEdgeWidth)
                        .padding(.vertical, DS.Space.s1)
                }
                // Nace como un círculo en la orilla y se estira: con el ancho proporcional, al empezar salía una rayita
                // suelta pegada a la orilla (crítica del 11 dic). Aparece con un fundido corto.
                .frame(width: FastForwardRing.liquidWidth(width: box.size.width, height: box.size.height, reach: reach))
                .clipShape(Capsule())
                .opacity(min(1, reach / DS.PlayerPanel.speedLiquidFadeIn))
        }
        .clipShape(Capsule())
        .allowsHitTesting(false)
    }
}

/// Los tres chevrones del ×2, como el ▶▶ de X: una ola de luz que los recorre de izquierda a derecha, sin parar, y cada uno
/// avanza un poco al prenderse (adelante, adelante, adelante). Dibujados a mano (no un símbolo): trazo redondo y fino, del
/// mismo peso que el «2×». La ola nace apagada al aparecer y se detiene con «Reducir movimiento».
struct SpeedChevrons: View {
    var running = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var born = Date()
    private typealias SpeedChevronKeys = DS.PlayerPanel.SpeedChevronKeys

    var body: some View {
        TimelineView(.animation(paused: reduceMotion || !running)) { clock in
            let t = clock.date.timeIntervalSince(born)
            HStack(spacing: SpeedChevronKeys.spacing) {
                ForEach(0..<SpeedChevronKeys.count, id: \.self) { i in
                    let glow = reduceMotion ? SpeedChevronKeys.restGlow : SpeedChevronKeys.glow(t: t, index: i)
                    SpeedChevron()
                        .stroke(DS.text, style: StrokeStyle(lineWidth: SpeedChevronKeys.stroke, lineCap: .round, lineJoin: .round))
                        .frame(width: SpeedChevronKeys.width, height: SpeedChevronKeys.height)
                        .opacity(SpeedChevronKeys.dim + (1 - SpeedChevronKeys.dim) * glow)
                        .offset(x: SpeedChevronKeys.push * glow)
                }
            }
            // Al nacer, la hilera se enciende en un instante (no de golpe).
            .opacity(reduceMotion ? 1 : min(1, t / SpeedChevronKeys.fadeIn))
        }
        .accessibilityHidden(true)
    }
}

/// Un chevrón «›» que apunta adelante.
struct SpeedChevron: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return path
    }
}

/// El candado dentro del aviso del ×2, animado cuadro por cuadro (10 dic 2026), como lo haría un animador:
/// - al fijarse, entra abierto desde arriba y chico, se estira al caer (anticipación), aplasta al tocar fondo, el arco se
///   cierra con un clic justo en el golpe y se asienta con un rebote corto;
/// - al quitarlo, se inclina hacia atrás, el arco salta abierto y el cuerpo se levanta un poco, como al girar una llave.
/// Con «Reducir movimiento», solo cambia el símbolo con un fundido.
struct SpeedLock: View {
    var unlocking: Bool
    /// Cae y se cierra (se acaba de fijar). En `false` ya estaba fijo al aparecer el aviso: se queda cerrado en su lugar.
    var arrives = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var closed = false
    @State private var landing = 0

    struct Pose { var scaleX: CGFloat = 1, scaleY: CGFloat = 1, y: CGFloat = 0, tilt: Double = 0, opacity: Double = 1 }

    // Ocupa siempre lo del candado abierto (el más ancho): al abrirse, la cápsula ya no se ensancha (revisión de 40610ebf4).
    var body: some View { Image(systemName: "lock.open.fill").font(DS.TextRecipe.label.font).hidden().overlay { lock } }

    private var lock: some View {
        Image(systemName: unlocking || (arrives && !closed) ? "lock.open.fill" : "lock.fill")
            .font(DS.TextRecipe.label.font).foregroundStyle(DS.live)
            .contentTransition(DS.Motion.lockSymbol(reduceMotion))   // sin encogerse: el golpe lo da el aplastado
            .keyframeAnimator(initialValue: arrives && !reduceMotion ? Pose(scaleX: SpeedLockKeys.birth, scaleY: SpeedLockKeys.birth, y: -SpeedLockKeys.drop, opacity: 0) : Pose(), trigger: landing) { content, pose in
                content.scaleEffect(x: pose.scaleX, y: pose.scaleY, anchor: .bottom).offset(y: pose.y)
                    .rotationEffect(.degrees(pose.tilt), anchor: .bottom).opacity(pose.opacity)
            } keyframes: { _ in
                // Tres tiempos en cada pista (caer, golpe, asentarse). Lo que cambia según el momento son los valores
                // (`plan`), no las pistas: el constructor de cuadros no acepta un `if` entre pistas.
                let p = plan
                KeyframeTrack(\.opacity) { LinearKeyframe(1, duration: p.fall * SpeedLockKeys.fadeShare) }
                KeyframeTrack(\.y) {
                    CubicKeyframe(p.y.0, duration: p.fall); CubicKeyframe(p.y.1, duration: p.squash); SpringKeyframe(p.y.2, duration: p.settle)
                }
                KeyframeTrack(\.scaleY) {
                    CubicKeyframe(p.sy.0, duration: p.fall); CubicKeyframe(p.sy.1, duration: p.squash); SpringKeyframe(p.sy.2, duration: p.settle)
                }
                KeyframeTrack(\.scaleX) {
                    CubicKeyframe(p.sx.0, duration: p.fall); CubicKeyframe(p.sx.1, duration: p.squash); SpringKeyframe(p.sx.2, duration: p.settle)
                }
                KeyframeTrack(\.tilt) {
                    CubicKeyframe(p.tilt.0, duration: p.fall); CubicKeyframe(p.tilt.1, duration: p.squash); SpringKeyframe(p.tilt.2, duration: p.settle)
                }
            }
            .animation(DS.Motion.lockOpen(reduceMotion), value: unlocking)
            .task {
                guard arrives else { closed = true; if unlocking { landing += 1 }; return }   // ya estaba fijo: no cae; si ya lo estás quitando, gira la llave
                landing += 1
                // El arco se cierra justo cuando el candado toca fondo (el golpe); con «Reducir movimiento», enseguida.
                if !reduceMotion, !unlocking { _ = await Task.nap(for: .seconds(SpeedLockKeys.fall)) }
                closed = true
            }
            .onChange(of: unlocking) { landing += 1 }
    }

    /// Los valores de cada cuadro: entrar (cae estirado, aplasta al tocar, rebota y se asienta), girar la llave al quitarlo
    /// (se inclina, se levanta y se agranda un poco) o, con «Reducir movimiento», quedarse quieto en su lugar.
    private struct Plan {
        var fall: TimeInterval, squash: TimeInterval, settle: TimeInterval
        var y: (CGFloat, CGFloat, CGFloat), sy: (CGFloat, CGFloat, CGFloat), sx: (CGFloat, CGFloat, CGFloat), tilt: (Double, Double, Double)
    }
    private var plan: Plan {
        let k = (fall: SpeedLockKeys.fall, squash: SpeedLockKeys.squash, settle: SpeedLockKeys.settle)
        if reduceMotion { return Plan(fall: k.fall, squash: 0, settle: 0, y: (0, 0, 0), sy: (1, 1, 1), sx: (1, 1, 1), tilt: (0, 0, 0)) }
        if unlocking {
            let s = SpeedLockKeys.unlockScale, t = SpeedLockKeys.unlockTilt
            return Plan(fall: k.fall, squash: k.squash, settle: k.settle, y: (-SpeedLockKeys.unlockLift, -SpeedLockKeys.unlockLift, -SpeedLockKeys.unlockLift),
                        sy: (s, s, s), sx: (s, s, s), tilt: (t, t * SpeedLockKeys.unlockRest, t * SpeedLockKeys.unlockRest))
        }
        return Plan(fall: k.fall, squash: k.squash, settle: k.settle, y: (0, -SpeedLockKeys.bounce, 0),
                    sy: (SpeedLockKeys.stretch, SpeedLockKeys.squashY, 1), sx: (1 / SpeedLockKeys.stretch, 1 / SpeedLockKeys.squashY, 1),
                    tilt: (-SpeedLockKeys.wobble, SpeedLockKeys.wobble * SpeedLockKeys.unlockRest, 0))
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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            if let symbol, !typeSize.isAccessibilitySize { Image(systemName: symbol).font(DS.TextRecipe.labelLarge.font).foregroundStyle(DS.text).accessibilityHidden(true) }
            VStack(spacing: 0) {
                Text(text).font(DS.TextRecipe.labelLarge.font).foregroundStyle(DS.text).contentTransition(.numericText()).lineLimit(2).minimumScaleFactor(DS.Size.statScale)
                if let detail, !typeSize.isAccessibilitySize { detail.recipe(.caption).lineLimit(2).minimumScaleFactor(DS.Size.statScale) }
            }
            .fixedSize(horizontal: false, vertical: true)   // con letra muy grande quedaba «…»: sin ícono ni detalle, dos renglones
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
            Capsule().fill(.clear).glassEffect(dark ? .regular.tint(DS.scrimStrong) : .regular, in: DS.Toast.shape(bigType: typeSize.isAccessibilitySize)).allowsHitTesting(false)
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
