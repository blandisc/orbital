import SwiftUI
import OrbitalCore

/// Qué partes del logotipo se ven: completo, solo la palabra (iPhone angosto) o solo el planeta (con algo en la TV, junto a la hora).
enum LogoParts: Equatable { case full, word, mark }

/// La entrada de la app (arranque en frío): sobre el fondo de la app, el anillo se dibuja sobre el planeta, las letras de
/// «orbital» suben una tras otra y la luna cae a su lugar con un rebote corto; luego el logotipo vuela y se encoge hasta
/// donde vive el de Inicio (arriba a la izquierda) mientras Inicio aparece debajo. Si Inicio no está a la vista, se desvanece
/// en su lugar. Con «Reducir movimiento», quieto desde el primer cuadro y un fundido. Los mismos tiempos que la TV y la computadora.
/// EN-A (Fer, 14 dic 2026): el reloj arranca con Inicio ya armado (antes Inicio se armaba a la par y se comía la primera
/// mitad), el fondo se abre con Inicio ya con lo suyo (antes se veía a medio cargar y se reacomodaba después), el destino
/// se lee al despegar y sigue al logotipo de verdad (antes aterrizaba ~40 pt abajo y saltaba), y al llegar se cruza con él.
/// En un iPhone angosto (sin el planeta en Inicio) aterriza la palabra y el planeta se desvanece en el vuelo.
struct LaunchSplash: View {
    /// Dónde está el logotipo de Inicio y si Inicio ya está listo: se lo pasa la raíz (la pieza no lee el estado de la app).
    let ui: AppUI
    let finished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false
    @State private var lettersUp = false
    @State private var moonIn = false
    /// El planeta entra entero (con su anillo dibujándose): antes el anillo solo, a medio trazo, parecía una ruedita de carga.
    @State private var markIn = false
    @State private var leaving = false
    /// El fondo se abre un poco después de que el logotipo arranca: Inicio aparece cuando el logotipo ya va llegando, sin encimarse.
    @State private var revealed = false
    /// El de Inicio ya está debajo: el que voló se desvanece encima.
    @State private var handedOff = false
    /// Dónde termina: el logotipo de Inicio al despegar, y si se mueve mientras vuela, lo sigue.
    @State private var goal: Goal?
    /// Lo que mide quieto en el centro: toda la marca, la palabra y el planeta.
    @State private var natural = CGRect.zero
    @State private var wordRect = CGRect.zero
    @State private var markRect = CGRect.zero
    private let size = DS.Splash.wordSize

    private static let space = "entrada"

    struct Goal: Equatable { var frame: CGRect; var parts: LogoParts }

    var body: some View {
        let flight = flight
        ZStack {
            DS.bg.opacity(revealed ? 0 : 1)
            wordmark
                .scaleEffect(flight.scale)
                .offset(flight.offset)
                .opacity(handedOff || leaving && goal == nil ? 0 : 1)
        }
        // Por dentro de `ignoresSafeArea`: así empieza en la esquina de la ventana y mide igual que Inicio en `.global`
        // (por fuera empezaba bajo la hora y aterrizaba ~60 pt abajo).
        .coordinateSpace(.named(Self.space))
        .ignoresSafeArea()
        .allowsHitTesting(!revealed)
        .accessibilityHidden(true)
        .onChange(of: ui.homeLogoFrame) { _, frame in
            // Inicio se movió mientras volaba: el mismo resorte cambia de destino desde donde va (no brinca).
            guard leaving, !handedOff, let frame, goal != nil else { return }
            withAnimation(DS.Splash.leave) { goal = Goal(frame: frame, parts: ui.homeLogoParts) }
        }
        .task { await run() }
    }

    /// Cuánto se encoge y a dónde se mueve para que lo que se ve en Inicio caiga encima de él: la marca escala desde su centro,
    /// así que la parte que aterriza (toda, la palabra o el planeta) acaba en `centro + (suyo − centro) × escala`.
    private var flight: (scale: CGFloat, offset: CGSize) {
        guard leaving, let goal, natural.width > 0 else { return (1, .zero) }
        let anchor = goal.parts == .full ? natural : goal.parts == .word ? wordRect : markRect
        guard anchor.width > 0 else { return (1, .zero) }
        let scale = goal.frame.width / anchor.width
        let landsX = natural.midX + (anchor.midX - natural.midX) * scale
        let landsY = natural.midY + (anchor.midY - natural.midY) * scale
        return (scale, CGSize(width: goal.frame.midX - landsX, height: goal.frame.midY - landsY))
    }

    private var wordmark: some View {
        let mark = size * DS.Brand.markScale, unit = mark / DS.Brand.box
        // Con «Reducir movimiento», todo puesto desde el primer cuadro.
        let still = reduceMotion
        return HStack(alignment: .center, spacing: size * DS.Brand.markGap) {
            ZStack {
                MarkPlanet()
                MarkRing().mask { MarkRingSpine().trim(from: 0, to: drawn || still ? 1 : 0).stroke(style: MarkRingSpine.reveal(unit)) }
            }
            .frame(width: mark, height: mark)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { if !leaving { markRect = $0 } }
            .scaleEffect(markIn || still ? 1 : DS.Splash.markFrom)
            // En el vuelo se va lo que Inicio no lleva (el planeta en un iPhone angosto).
            .opacity((markIn || still) && !(leaving && goal?.parts == .word) ? 1 : 0)
            HStack(alignment: .firstTextBaseline, spacing: size * DS.Brand.moonGap) {
                HStack(spacing: size * DS.Brand.tracking) {
                    ForEach(Array("orbital".enumerated()), id: \.offset) { i, letter in
                        Text(verbatim: String(letter)).font(DS.Brand.wordFont(size))
                            .opacity(lettersUp || still ? 1 : 0)
                            .offset(y: lettersUp || still ? 0 : size * DS.Splash.letterRise)
                            .animation(still ? nil : DS.Splash.letter.delay(Double(i) * DS.Splash.letterStagger), value: lettersUp)
                    }
                }
                Circle().fill(DS.brandMoon)
                    .frame(width: size * DS.Brand.moon, height: size * DS.Brand.moon)
                    .alignmentGuide(.firstTextBaseline) { $0.height + size * DS.Brand.moonRise }
                    .scaleEffect(moonIn || still ? 1 : DS.Brand.moonFromScale)
                    .offset(x: moonIn || still ? 0 : size * DS.Brand.moonFromX, y: moonIn || still ? 0 : size * DS.Brand.moonFromY)
                    .opacity(moonIn || still ? 1 : 0)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { if !leaving { wordRect = $0 } }
            .opacity(leaving && goal?.parts == .mark ? 0 : 1)
        }
        .foregroundStyle(DS.text)
        .fixedSize()
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { if !leaving { natural = $0 } }
    }

    private func run() async {
        // 1 · El reloj arranca con Inicio armado (su logotipo ya dijo dónde está y llegó lo suyo) y la app desocupada, con tope.
        // Sin esperar lo suyo, Inicio lo pintaba a media entrada y se comía ~0.5 s del principio (medido en Release el 15 dic).
        await wait(until: { ui.homeLogoFrame != nil && ui.homeReady }, upTo: DS.Splash.waitMax)
        Perf.mark("splash.pose")
        if reduceMotion {
            _ = await Task.nap(for: .seconds(DS.Splash.still))
            await wait(until: { ui.homeReady || ui.homeLogoFrame == nil }, upTo: DS.Splash.contentWait)
            ui.splashCovers = false; ui.splashing = false   // Inicio ya en su lugar, debajo del fundido
            withAnimation(.easeOut(duration: DS.Splash.fade)) { revealed = true; handedOff = true }
            _ = await Task.nap(for: .seconds(DS.Splash.fade))
            Perf.mark("splash.done")
            return finished()
        }
        // 2 · Todo en el mismo primer cuadro: el planeta crece mientras su anillo se traza y las letras suben detrás (se enciman a
        // propósito: una sola entrada, no tres pasos). La luna cae y se asienta antes del vuelo.
        _ = await Task.nap(for: .seconds(DS.Splash.start))
        withAnimation(DS.Splash.markIn) { markIn = true }
        withAnimation(.easeOut(duration: DS.Splash.ring)) { drawn = true }
        lettersUp = true
        _ = await Task.nap(for: .seconds(DS.Splash.moonAt - DS.Splash.start))
        withAnimation(DS.Splash.moon) { moonIn = true }
        _ = await Task.nap(for: .seconds(DS.Splash.leaveAt - DS.Splash.moonAt))
        // 3 · El vuelo, con Inicio ya con lo suyo (quieto, con tope) y el destino leído ahora, no al armar la pantalla. Si
        // Inicio no está a la vista (abrió en otra pantalla), no hay a quién esperar.
        await wait(until: { ui.homeReady || ui.homeLogoFrame == nil }, upTo: DS.Splash.contentWait)
        Perf.mark("splash.leave")
        goal = ui.homeLogoFrame.map { Goal(frame: $0, parts: ui.homeLogoParts) }
        ui.splashCovers = false   // Inicio se pinta ya, todavía debajo del fondo opaco que empieza a abrirse
        withAnimation(DS.Splash.leave) { leaving = true }
        withAnimation(DS.Splash.reveal) { revealed = true }
        _ = await Task.nap(for: .seconds(DS.Splash.leaveSeconds))
        // 4 · El de Inicio aparece debajo, en el mismo lugar, y el que voló se desvanece encima.
        ui.splashing = false
        withAnimation(.easeOut(duration: DS.Splash.handoff)) { handedOff = true }
        _ = await Task.nap(for: .seconds(DS.Splash.handoff))
        Perf.mark("splash.done")
        finished()
    }

    /// Espera, cuadro a cuadro, a que se cumpla `ready` y la app quede desocupada (`DS.Splash.quietFrames` cuadros seguidos a
    /// tiempo), o a que pase `cap`. Si la app está ocupada pintando Inicio, la espera no regresa hasta que lo suelta: así la
    /// marca no se mueve a tirones.
    private func wait(until ready: () -> Bool, upTo cap: Double) async {
        let start = Date()
        var quiet = 0
        while Date().timeIntervalSince(start) < cap {
            let tick = Date()
            _ = await Task.nap(for: DS.Splash.poll)
            // Se cuentan desde que se cumple `ready`: lo que trae (Inicio con lo suyo) se pinta justo después.
            quiet = ready() && Date().timeIntervalSince(tick) < DS.Splash.onTime ? quiet + 1 : 0
            if quiet >= DS.Splash.quietFrames { return }
        }
    }
}
