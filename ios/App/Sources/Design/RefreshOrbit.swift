import SwiftUI
import OrbitalCore

/// Tirar para actualizar con la marca de Orbital (en vez de la ruedita del sistema): mientras jalas, el anillo del planeta se
/// dibuja de una punta a la otra; al soltar pasado el umbral, la luna orbita alrededor del planeta hasta que termina. Con
/// «Reducir movimiento», la luna no gira: el planeta late despacio con un fundido. Al terminar se va con un fundido. VoiceOver
/// tiene la acción «Actualizar» y dice «Actualizando» al empezar.
struct RefreshOrbit: View {
    /// 0…1: cuánto has jalado hacia el umbral.
    let pull: CGFloat
    let refreshing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turn = false

    var body: some View {
        let size = DS.Refresh.mark
        let unit = size / DS.Brand.box
        ZStack {
            MarkPlanet()
            MarkRing().mask { MarkRingSpine().trim(from: 0, to: refreshing ? 1 : pull).stroke(style: MarkRingSpine.reveal(unit)) }
            if refreshing && !reduceMotion {
                // La luna sobre una elipse inclinada como el anillo: un círculo que gira, aplastado e inclinado.
                Circle().fill(DS.brandMoon).frame(width: DS.Refresh.moon, height: DS.Refresh.moon)
                    .offset(y: -size * DS.Refresh.orbit)
                    .rotationEffect(.degrees(turn ? 360 : 0))
                    .scaleEffect(x: 1, y: DS.Refresh.orbitSquash)
                    .rotationEffect(.degrees(DS.Brand.ringTilt))
            }
        }
        .foregroundStyle(DS.text)
        .frame(width: size, height: size)
        .opacity(refreshing ? (reduceMotion && turn ? DS.Opacity.dimmed : 1) : min(1, pull * 1.5))
        // Con «Reducir movimiento» no crece ni se encoge: solo aparece y se va con la opacidad.
        .scaleEffect(refreshing || reduceMotion ? 1 : DS.Refresh.startScale + (1 - DS.Refresh.startScale) * pull)
        // Encima del arte (la portada de Inicio): una sombra suave para que se lea sobre un cielo claro.
        .shadow(DS.Elevation.low)
        .onChange(of: refreshing, initial: true) { _, now in
            guard now else { turn = false; return }
            withAnimation(reduceMotion ? .easeInOut(duration: DS.Refresh.pulse).repeatForever() : .linear(duration: DS.Refresh.lap).repeatForever(autoreverses: false)) { turn = true }   // ds-exception: la luna da vueltas parejas
        }
        .accessibilityHidden(true)
    }
}

/// Cuánto se jala y si está actualizando: lo lleva la lista (`orbitalRefreshable`) y lo pinta su hueco (`RefreshOrbitSlot`).
@MainActor @Observable final class RefreshPull {
    /// 0…1 hacia el umbral, y los puntos jalados.
    var pull: CGFloat = 0
    var distance: CGFloat = 0
    var refreshing = false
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
        let refreshing = state?.refreshing ?? false
        if let state, state.pull > 0 || refreshing {
            RefreshOrbit(pull: state.pull, refreshing: refreshing)
                .opacity(refreshing ? 1 : 1 - state.doorProgress)   // más allá, la luna cede a la puerta
                .offset(y: refreshing ? DS.Space.s2 : -(state.distance + DS.Refresh.mark) / 2)
                .allowsHitTesting(false)
        }
    }
}

private struct RefreshOrbitListHost: ViewModifier {
    @Environment(RefreshPull.self) private var state: RefreshPull?

    func body(content: Content) -> some View {
        let refreshing = state?.refreshing ?? false
        content
            .contentMargins(.top, refreshing ? DS.Refresh.slot : 0, for: .scrollContent)
            .background(alignment: .top) {
                if let state, state.pull > 0 || refreshing {
                    RefreshOrbit(pull: state.pull, refreshing: refreshing)
                        .offset(y: state.top + (refreshing ? DS.Space.s2 : (state.distance - DS.Refresh.mark) / 2))
                        .allowsHitTesting(false)
                }
            }
    }
}

private struct OrbitalRefreshable: ViewModifier {
    let action: @Sendable () async -> Void
    /// MO1: la puerta más allá de «actualizar» (cuánto hay que jalar y qué abre). Sin ella, solo actualiza.
    var beyond: CGFloat?
    var onBeyond: (() -> Void)?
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
            .accessibilityAction(named: Text("Actualizar")) { start() }
    }

    private func start() {
        guard !state.refreshing else { return }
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
            withAnimation(DS.Motion.snap(reduceMotion) ?? DS.Motion.fade) { state.refreshing = false }
        }
    }
}

extension View {
    /// Tirar para actualizar con la marca de Orbital (`RefreshOrbit`), en lugar de `.refreshable`, en la lista. Su contenido
    /// lleva `.refreshOrbitHost()`, donde se pinta la luna.
    func orbitalRefreshable(_ action: @escaping @Sendable () async -> Void) -> some View { modifier(OrbitalRefreshable(action: action)) }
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

