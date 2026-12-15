import SwiftUI
import OrbitalCore

/// Tirar para actualizar con la marca de Orbital (en vez de la ruedita del sistema), pulida el 15 dic 2026 (Fer: «pule ese
/// ícono que sale cuando jalas para actualizar»):
/// - Mientras jalas, todo sigue al dedo: el planeta crece, su anillo se dibuja de una punta a la otra y la luna entra por detrás
///   del planeta y recorre su órbita hasta su lugar (adelante a la derecha), al que llega justo en el umbral.
/// - En el umbral la marca da un saltito (y el teléfono un toque suave): ya puedes soltar.
/// - Mientras actualiza, la luna da vueltas calmadas en su órbita inclinada, como el anillo; por detrás del planeta se ve más
///   chica y más tenue, así que la vuelta tiene fondo (no es una ruedita plana).
/// - Al terminar, la luna frena hasta detenerse, se asienta con el resorte de la entrada (EN-A) y luego el contenido regresa
///   mientras la marca se desvanece encogiéndose apenas.
/// Con «Reducir movimiento», la luna no gira ni recorre nada: está en su lugar y el planeta late despacio con un fundido. Solo
/// esta vista se repinta cuadro a cuadro (`TimelineView`), nunca la pantalla. VoiceOver tiene la acción «Actualizar» y dice
/// «Actualizando» al empezar.
struct RefreshOrbit: View {
    /// 0…1: cuánto has jalado hacia el umbral.
    let pull: CGFloat
    let refreshing: Bool
    /// Cuándo empezó a girar la luna y cuándo empezó a frenar (lo lleva `RefreshPull`).
    var spunAt: Date? = nil
    var settledAt: Date? = nil
    /// Cuentan las veces que se llegó al umbral y que la luna se asentó: disparan el saltito de cada una.
    var arms = 0
    var lands = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    /// Ya pasó el jalón: gira, frena o se va (el ángulo sale del reloj, no del dedo).
    private var released: Bool { refreshing || pull == 0 }

    var body: some View {
        let size = DS.Refresh.mark
        let unit = size / DS.Brand.box
        let spins = refreshing && !reduceMotion && spunAt != nil
        TimelineView(.animation(paused: !spins)) { context in
            let place = moon(at: context.date, size: size)
            ZStack {
                MarkPlanet()
                MarkRing().mask { MarkRingSpine().trim(from: 0, to: released ? 1 : pull).stroke(style: MarkRingSpine.reveal(unit)) }
                Circle().fill(DS.brandMoon).frame(width: DS.Refresh.moon, height: DS.Refresh.moon)
                    .keyframeAnimator(initialValue: CGFloat(1), trigger: lands) { moon, grown in moon.scaleEffect(grown) } keyframes: { _ in
                        KeyframeTrack {   // la luna se asienta: espera a que frene y da el saltito del umbral
                            LinearKeyframe(1, duration: DS.Refresh.settle)
                            SpringKeyframe(bump, duration: DS.Refresh.popIn)
                            SpringKeyframe(1, spring: DS.Splash.moonSpring)
                        }
                    }
                    .scaleEffect(place.scale)
                    .opacity(place.opacity)
                    .offset(place.offset)
                    .zIndex(place.front ? 1 : -1)   // delante o detrás del planeta (que va en 0)
            }
        }
        .foregroundStyle(DS.text)
        .frame(width: size, height: size)
        .opacity(released ? (reduceMotion && dim ? DS.Opacity.dimmed : 1) : min(1, pull * DS.Refresh.fadeIn))
        // Con «Reducir movimiento» no crece ni se encoge: solo aparece y se va con la opacidad.
        .scaleEffect(released || reduceMotion ? 1 : DS.Refresh.startScale + (1 - DS.Refresh.startScale) * pull)
        .keyframeAnimator(initialValue: CGFloat(1), trigger: arms) { mark, grown in mark.scaleEffect(grown) } keyframes: { _ in
            KeyframeTrack {   // el saltito del umbral: sube rápido y vuelve con el resorte de la luna de la entrada
                SpringKeyframe(bump, duration: DS.Refresh.popIn)
                SpringKeyframe(1, spring: DS.Splash.moonSpring)
            }
        }
        // Encima del arte (la portada de Inicio): una sombra suave para que se lea sobre un cielo claro.
        .shadow(DS.Elevation.low)
        .onChange(of: refreshing && reduceMotion, initial: true) { _, pulses in
            guard pulses else { dim = false; return }
            withAnimation(DS.Refresh.pulsing) { dim = true }   // el latido con «Reducir movimiento»
        }
        .accessibilityHidden(true)
    }

    /// Lo que crece en cada saltito (el umbral y la luna al asentarse). Con «Reducir movimiento», nada.
    private var bump: CGFloat { reduceMotion ? 1 : DS.Refresh.pop }

    /// Dónde va la luna (grados sobre su órbita: 0 a la derecha, 90 al frente). Mientras jalas, recorre `sweep` hasta su lugar;
    /// mientras actualiza, gira parejo; al terminar frena hasta detenerse en `settle` (frenado constante, sin brinco).
    private func angle(at now: Date) -> Double {
        let speed = 360 / DS.Refresh.lap
        guard !reduceMotion, released, let spunAt else { return reduceMotion ? DS.Refresh.home : DS.Refresh.home - DS.Refresh.sweep * Double(1 - pull) }
        guard let settledAt else { return DS.Refresh.home + speed * now.timeIntervalSince(spunAt) }
        let braking = min(max(0, now.timeIntervalSince(settledAt)), DS.Refresh.settle)
        return DS.Refresh.home + speed * settledAt.timeIntervalSince(spunAt) + speed * (braking - braking * braking / (2 * DS.Refresh.settle))
    }

    private func moon(at now: Date, size: CGFloat) -> (offset: CGSize, scale: CGFloat, opacity: Double, front: Bool) {
        let a = angle(at: now) * .pi / 180, tilt = DS.Brand.ringTilt * .pi / 180
        let r = size * DS.Refresh.orbit
        let x = cos(a) * r, y = sin(a) * r * DS.Refresh.orbitSquash
        // 0 detrás del planeta, 1 al frente: detrás, más chica y más tenue.
        let depth = (sin(a) + 1) / 2
        // Mientras jalas, se asoma desde `moonShows` y crece desde lo chica que cae en la entrada.
        let shown = released ? 1 : min(1, max(0, (pull - DS.Refresh.moonShows) / (1 - DS.Refresh.moonShows)))
        let grow = DS.Brand.moonFromScale + (1 - DS.Brand.moonFromScale) * shown
        return (CGSize(width: x * cos(tilt) - y * sin(tilt), height: x * sin(tilt) + y * cos(tilt)),
                grow * (DS.Refresh.backScale + (1 - DS.Refresh.backScale) * depth),
                Double(shown) * (DS.Refresh.backOpacity + (1 - DS.Refresh.backOpacity) * depth),
                sin(a) >= 0)
    }
}

/// Cuánto se jala y si está actualizando: lo lleva la lista (`orbitalRefreshable`) y lo pinta su hueco (`RefreshOrbitSlot`).
@MainActor @Observable final class RefreshPull {
    /// 0…1 hacia el umbral, y los puntos jalados.
    var pull: CGFloat = 0
    var distance: CGFloat = 0
    var refreshing = false
    /// La vuelta de la luna: cuándo empezó a girar y cuándo empezó a frenar al terminar (nil: todavía no frena).
    var spunAt: Date?
    var settledAt: Date?
    /// Las veces que se llegó al umbral y que la luna se asentó (disparan sus saltitos).
    var arms = 0
    var lands = 0
    /// Lo que tapa la barra de arriba (en una `List` la luna se pinta en la lista misma, debajo de esa barra).
    var top: CGFloat = 0
    /// MO1: cuánto más hay que jalar para pasar de «actualizar» a una puerta (la portada de Explorar abre el mosaico), y si ya
    /// se pasó con el dedo puesto (al soltar entra en vez de actualizar). Sin puerta, nil.
    var beyond: CGFloat?
    var door = false
    /// 0…1 de «actualizar» a la puerta: la luna se apaga y lo que abre la puerta (la portada) se endereza con esto.
    var doorProgress: CGFloat {
        guard let beyond, beyond > DS.Refresh.threshold else { return 0 }
        return min(1, max(0, (distance - DS.Refresh.threshold) / (beyond - DS.Refresh.threshold)))
    }
    /// Se soltó pasada la puerta: lo que se abre se queda abierto mientras la orilla regresa.
    var entering = false
    /// El contenido de la lista (`refreshOrbitHost`), para saber si algo es lo primero de arriba.
    nonisolated static var page: String { "refresh-page" }
}

/// El arte de orilla a orilla que abre una lista (la portada de Inicio) llega a la barra quieto: cubre el aire de arriba de la
/// página (`above`), así entre la barra y el arte no se asoma el fondo (Fer, 14 dic 2026). Al jalar para actualizar ya no se
/// estira: se va con el contenido y arriba se abre un hueco vacío donde sale la marca de Orbital; al terminar, el arte regresa
/// a su lugar (BM-2, Fer, 15 dic 2026: «que salga el símbolo de Orbital… un espacio vacío donde salga y que luego la imagen
/// regrese»). Solo si es lo primero de la lista. El carrusel que lo contiene no debe recortar hacia arriba (`heroClip`).
private struct ReachesBar: ViewModifier {
    let above: CGFloat

    func body(content: Content) -> some View {
        content.visualEffect { [above] view, proxy in
            let leads = proxy.frame(in: .named(RefreshPull.page)).minY <= above + 1
            return view.scaleEffect(leads ? 1 + above / max(1, proxy.size.height) : 1, anchor: .bottom)
        }
    }
}

/// Lo que sube detrás de la barra (el muro de Explorar) se apaga mientras jalas y mientras la luna gira: arriba queda el hueco
/// vacío con la marca, como en las demás pantallas; al terminar, vuelve (BM-2). `height`: cuánto sube sobre su lugar. Sigue al
/// dedo (no es una animación), así que vale igual con «Reducir movimiento».
private struct PullClearsAbove: ViewModifier {
    let height: CGFloat
    @Environment(RefreshPull.self) private var state: RefreshPull?

    func body(content: Content) -> some View {
        // Lo que queda de lo que sube: sigue al dedo (cuánto jalas), no es un valor a mano.
        let kept = 1 - (state?.refreshing == true ? 1 : (state?.pull ?? 0))
        content.mask(alignment: .top) {
            VStack(spacing: 0) {
                Rectangle().opacity(kept).frame(height: height)
                Rectangle()
            }
        }
    }
}

/// El hueco de la luna, en el contenido de la lista (no alrededor de la lista: una capa encima o detrás de ella le impedía
/// a iOS esconder la barra de búsqueda al desplazar). Mientras jalas, la luna va al centro del espacio vacío que se abre arriba;
/// mientras actualiza, el contenido baja un poco y la luna gira en ese hueco. Siempre al frente (no recibe toques): detrás, el
/// muro de Explorar la tapaba (BM-2, 15 dic 2026; en Inicio iba al frente desde RF1).
private struct RefreshOrbitHost: ViewModifier {
    @Environment(RefreshPull.self) private var state: RefreshPull?

    func body(content: Content) -> some View {
        let refreshing = state?.refreshing ?? false
        // El hueco mientras actualiza se abre corriendo el contenido, no cambiando su alto: así, al regresar, la página no se
        // vuelve a acomodar entera (en Inicio se trababa el regreso, Fernando, 25 nov 2026).
        content
            .coordinateSpace(.named(RefreshPull.page))   // `reachesBar`: ¿el arte es lo primero de la lista?
            .offset(y: refreshing ? DS.Refresh.slot : 0)
            .overlay(alignment: .top) { moon }
    }

    @ViewBuilder private var moon: some View {
        if let state { RefreshOrbitSlot(state: state, top: 0) }
    }
}

/// El hueco de la marca: lo único que lee el jalón cuadro a cuadro (la pantalla no se repinta mientras jalas). Mientras jalas, la
/// marca va al centro del espacio que se abre arriba; mientras actualiza, al centro del hueco (`slot`). Se va desvaneciéndose y
/// encogiéndose apenas, mientras el contenido regresa.
private struct RefreshOrbitSlot: View {
    let state: RefreshPull
    /// Lo que tapa la barra de arriba, en una `List` (la marca se pinta detrás de la lista).
    var top: CGFloat
    /// En una `List` el espacio que se abre al jalar queda debajo de la orilla de arriba; en el contenido, encima.
    var below = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let refreshing = state.refreshing
        if state.pull > 0 || refreshing {
            let pulling = (state.distance - DS.Refresh.mark) / 2
            RefreshOrbit(pull: state.pull, refreshing: refreshing, spunAt: state.spunAt, settledAt: state.settledAt, arms: state.arms, lands: state.lands)
                .opacity(refreshing ? 1 : 1 - state.doorProgress)   // más allá, la luna cede a la puerta
                .offset(y: top + (refreshing ? (DS.Refresh.slot - DS.Refresh.mark) / 2 : below ? pulling : -pulling - DS.Refresh.mark))
                .allowsHitTesting(false)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: DS.Refresh.leaveScale)))
        }
    }
}

private struct RefreshOrbitListHost: ViewModifier {
    @Environment(RefreshPull.self) private var state: RefreshPull?

    func body(content: Content) -> some View {
        let refreshing = state?.refreshing ?? false
        content
            .contentMargins(.top, refreshing ? DS.Refresh.slot : 0, for: .scrollContent)
            .background(alignment: .top) { if let state { RefreshOrbitSlot(state: state, top: state.top, below: true) } }
    }
}

private struct OrbitalRefreshable: ViewModifier {
    let action: @Sendable () async -> Void
    /// MO1: la puerta más allá de «actualizar» (cuánto hay que jalar y qué abre). Sin ella, solo actualiza.
    var beyond: CGFloat?
    var onBeyond: (() -> Void)?
    /// Si en este momento hay algo que traer de internet (Biblioteca, solo con Trakt). Apagado, jalar solo rebota.
    var enabled = true
    @State private var state = RefreshPull()
    @State private var armed = false
    @State private var interacting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .environment(state)
            // Cuánto se jala por encima del inicio (en puntos), sin contar la barra de arriba.
            .onScrollGeometryChange(for: CGFloat.self) { geo in geo.contentInsets.top } action: { _, top in state.top = top }
            .onScrollGeometryChange(for: CGFloat.self) { geo in max(0, -(geo.contentOffset.y + geo.contentInsets.top)) } action: { _, distance in
                guard enabled else { return }   // sin nada que traer, ni luna ni toque: solo el rebote de la lista
                state.distance = distance
                state.pull = min(1, distance / DS.Refresh.threshold)
                // Solo con el dedo puesto, y nunca al entrar por la puerta: el rebote de la lista al soltar volvía a armarla, se
                // actualizaba y el mosaico recién sembrado se rearmaba con otros pósters un segundo después (11 dic 2026).
                if distance >= DS.Refresh.threshold, !state.refreshing, interacting, !state.entering { armed = true }
                // La puerta solo con el dedo puesto: lo que la inercia estira al regresar no abre nada.
                if interacting, let beyond { state.door = distance >= beyond }
            }
            .onChange(of: beyond, initial: true) { _, new in state.beyond = new }
            // Se actualiza al soltar (no en cuanto llega al umbral, como el sistema): da tiempo de arrepentirse. Soltar pasada
            // la puerta entra en vez de actualizar.
            .onScrollPhaseChange { _, phase in
                interacting = phase == .interacting
                if !interacting, state.door, let onBeyond {
                    state.door = false
                    armed = false
                    state.entering = true
                    onBeyond()
                    return
                }
                guard armed, phase != .interacting else { return }
                armed = false
                start()
            }
            .dsFeedback(.impact(flexibility: .soft), trigger: armed) { old, new in !old && new }   // llegaste al umbral
            .onChange(of: armed) { old, new in if !old && new { state.arms += 1 } }   // y la marca da su saltito
            .accessibilityAction(named: Text("Actualizar")) { start() }
    }

    private func start() {
        guard enabled, !state.refreshing else { return }
        state.spunAt = .now
        state.settledAt = nil
        withAnimation(DS.Motion.snap(reduceMotion) ?? DS.Motion.fade) { state.refreshing = true }
        AccessibilityNotification.Announcement(String(localized: "Actualizando")).post()   // la luna no se ve con VoiceOver: se dice
        Task {
            // RF3 (25 nov 2026, «acaba muy rápido el refresh… le das para abajo y se cierra inmediatamente»): la luna da al menos
            // `minimumSpin`, aunque lo de la red llegue antes; si no, parecía que no había pasado nada.
            let started = ContinuousClock.now
            await action()
            #if DEBUG
            if Demo.has("-demo-refresh-slow") { _ = await Task.nap(for: DS.Refresh.minimumSpin * 4) }   // una red lenta: la luna sigue girando
            #endif
            let left = DS.Refresh.minimumSpin - (ContinuousClock.now - started)
            if left > .zero { _ = await Task.nap(for: left) }
            // La luna frena, se asienta con su saltito y entonces regresa el contenido (sin corte). Quieta con «Reducir movimiento».
            if !reduceMotion {
                state.settledAt = .now
                state.lands += 1
                _ = await Task.nap(for: .seconds(DS.Refresh.settle) + DS.Refresh.settleHold)
            }
            withAnimation(DS.Motion.snap(reduceMotion) ?? DS.Motion.fade) { state.refreshing = false }
        }
    }
}

extension View {
    /// Tirar para actualizar con la marca de Orbital (`RefreshOrbit`), en lugar de `.refreshable`, en la lista. Su contenido
    /// lleva `.refreshOrbitHost()`, donde se pinta la luna.
    ///
    /// Solo donde lo de la pantalla viene de internet y cambia sin que tú hagas nada (Inicio, Explorar, Juegos, lo tuyo de
    /// Trakt). Lo que vive en el aparato no se jala (Fer, 15 dic 2026: «aparece en En este iPhone… no tiene sentido»):
    /// `testPullToRefreshOnlyWhereSomethingComesFromTheInternet` lleva la lista.
    func orbitalRefreshable(_ action: @escaping @Sendable () async -> Void) -> some View { modifier(OrbitalRefreshable(action: action)) }
    /// Lo mismo, solo mientras `when` (Biblioteca: con Trakt trae tus listas; sin él, solo son puertas).
    func orbitalRefreshable(when enabled: Bool, _ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(OrbitalRefreshable(action: action, enabled: enabled))
    }
    /// MO1: lo mismo, con una puerta más allá: jalar poco actualiza; jalar hasta `beyond` (con el dedo puesto) y soltar llama
    /// `onBeyond` y no actualiza (la portada de Explorar abre el mosaico). `beyond` nil: sin puerta.
    func orbitalRefreshable(beyond: CGFloat?, onBeyond: @escaping () -> Void, _ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(OrbitalRefreshable(action: action, beyond: beyond, onBeyond: onBeyond))
    }
    /// El arte que abre la lista llega a la barra quieto y al jalar deja el hueco de la luna (`ReachesBar`). nil: no cubre.
    @ViewBuilder func reachesBar(above: CGFloat?) -> some View {
        if let above { modifier(ReachesBar(above: above)) } else { self }
    }
    /// Lo que sube `height` sobre su lugar se apaga al jalar y deja el hueco de la luna (`PullClearsAbove`).
    func pullClearsAbove(_ height: CGFloat) -> some View { modifier(PullClearsAbove(height: height)) }
    /// Donde se pinta la luna de `orbitalRefreshable`: el contenido de la lista (lo de adentro del `ScrollView`).
    func refreshOrbitHost() -> some View { modifier(RefreshOrbitHost()) }
    /// Lo mismo en una `List` (Descargas, Historial, Series que sigues): la luna detrás de la lista y, mientras actualiza, la
    /// lista baja su hueco. Una sola carga en toda la app (Fernando, 23 nov 2026: en Descargas salía la ruedita del sistema).
    func orbitalRefreshableList(_ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(RefreshOrbitListHost()).orbitalRefreshable(action)
    }
}

