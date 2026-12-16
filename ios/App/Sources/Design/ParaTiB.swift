import SwiftUI
import OrbitalModels
import OrbitalCore

// Las piezas de Para ti B (docs/producto/inicio-benchmark/para-ti/): los círculos para saltar a cada parte, la portada del mosaico y la
// puerta de «Decide por mí».

/// La portada de Para ti: un muro de pósters inclinado que se funde con el fondo. MO1 (Fernando, 13 nov 2026: «lo saquemos de
/// la barra de menú… y lo pongamos de manera creativa abajo»): es la puerta del mosaico, con su chapa (`MosaicDoorBadge`); se
/// hunde al tocarla (`DS.Motion.press`), se endereza y crece al abrir y hace el camino inverso al volver. La primera vez se
/// endereza sola un momento (nunca con «Reducir movimiento»); jalar solo actualiza (`pullOpens`). Sin piezas
/// (`count` 0) no se toca. Sube detrás de la barra, se apaga en las orillas, cambia de orden con pósters nuevos y se
/// desliza despacio en diagonal (quieto con «Reducir movimiento» o fuera de pantalla).
struct MosaicCover: View {
    /// Jalar hacia abajo más allá de «actualizar» ya no abre el mosaico: jalar solo actualiza. El mosaico se abre con su botón
    /// (la chapa y el toque en la portada). Fer, 11 dic 2026, apagó la puerta entera («deja de explorar, mejor apaga esa
    /// feature»); el 14 dic 2026 la volvió a prender sin el gesto: «lo que quiero que dejes apagado es que le das hacia abajo y
    /// que transiciona al mosaico, pero quiero que dejes el botón». El código del gesto se queda; se prende con `true`.
    static let pullOpens = false
    let posters: [String]
    /// El muro de la última vez (de qué pósters salió y su orden), en `ParaTiModel`: sobrevive a que la pantalla se vuelva
    /// a armar. El orden lo decide `CoverWall` (OrbitalModels, con pruebas).
    let memory: CoverWallMemory
    /// Cuántas piezas trae el mosaico (lo que dice la chapa). 0: la portada no es puerta.
    var count = 0
    /// Ya llegó lo que se sugiere: el aviso de la primera vez espera esto (si no, el muro se revolvía en medio del aviso).
    var settled = true
    let onWalk: () -> Void
    @State private var order: [String]
    @State private var onScreen = true
    /// 0…1: qué tan abierta (derecha y crecida) está, por un toque o por el aviso de la primera vez. Lo que se jala lo suma
    /// `CoverOpening`.
    @State private var opening: CGFloat
    @State private var walking: Task<Void, Never>?
    @State private var walkID = 0
    @State private var growing: UUID?
    /// MT4-A: dónde está la portada en la pantalla (su orilla izquierda y su ancho). Se mide la portada, que no se mueve, y no
    /// el muro: medir el muro mientras se recorría lo volvía a recorrer sin fin (Fernando, 25 nov 2026: «brinco al final»).
    @State private var coverFrame = CGRect.zero
    /// Cuántas columnas del muro ya están armadas. La primera vez entran una por una (`coverColumnStep`): armarlas todas
    /// juntas (unos 200 pósters, cada columna con su motor) trababa medio segundo el cambio a Explorar (17 nov 2026). Las
    /// siguientes veces, todas desde el primer cuadro.
    @State private var built = MosaicCover.firstBuilt
    @MainActor private static var builtColumns = 0
    @MainActor private static var firstBuilt: Int {
        #if DEBUG
        if MacSelfCheck.off.contains("steps") { return 99 }   // para comparar: todas de una vez
        #endif
        return builtColumns
    }
    @AppStorage(MosaicCover.hintKey) private var hintSeen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.perfTag) private var perfTag
    @Environment(RefreshPull.self) private var pull: RefreshPull?
    /// MT3: cuánto se abrió la puerta (al tocarla o al jalar): el muro baja hasta tapar la pantalla.
    private var reach: CGFloat {
        guard isDoor else { return 0 }
        return max(opening, (pull?.entering ?? false) ? 1 : (pull?.doorProgress ?? 0))
    }
    /// MT4-A: lo que hay que recorrer el muro para que sus columnas caigan justo donde van las del mosaico. El muro va
    /// centrado en la portada, así que se sabe dónde empieza sin medirlo. Siempre hacia la derecha (menos de una columna):
    /// con el número de columnas del muro, centrado queda a media columna exacta y medio punto de diferencia lo mandaba a un
    /// lado o al otro.
    private var alignShift: CGFloat {
        guard matchedWidth != nil, coverFrame.width > 0 else { return 0 }
        let pitch = columnWidth + DS.Space.s2
        let wallWidth = CGFloat(columns) * columnWidth + DS.Space.s2 * CGFloat(columns - 1)
        let start = coverFrame.minX + (coverFrame.width - wallWidth) / 2
        var d = (DS.Space.s2 - start).truncatingRemainder(dividingBy: pitch)
        if d < 0 { d += pitch }
        return d
    }
    /// Ya se vio que la portada se abre sola (una vez, en los ajustes locales).
    static let hintKey = "mosaic-door-hint-seen"
    /// Se abrió para entrar al mosaico: al volver, la portada sale derecha y se inclina (el camino inverso).
    @MainActor static var cameFromMosaic = false

    init(posters: [String], memory: CoverWallMemory, count: Int = 0, settled: Bool = true, onWalk: @escaping () -> Void) {
        self.posters = posters
        self.memory = memory
        self.count = count
        self.settled = settled
        self.onWalk = onWalk
        // Al volver del mosaico (o de otra pestaña) el muro de antes ya en el primer cuadro: sin un instante vacío.
        _order = State(initialValue: memory.order(for: posters, size: DS.ParaTiB.coverPosters))
        _opening = State(initialValue: MosaicCover.cameFromMosaic ? 1 : 0)
    }

    private var isDoor: Bool { count > 0 }

    /// Cómo entra y sale el mosaico: crece desde arriba (donde estaba la portada) con un fundido; con «Reducir movimiento»,
    /// solo el fundido.
    /// MT2 (25 nov 2026, «ánclala a los pósters… seamless entre los pósters que están en pantalla y los del mosaico»): el
    /// mosaico entra con el tamaño y la inclinación del muro (sus pósters del mismo ancho que los del muro) y se endereza y
    /// crece a su lugar mientras el muro hace lo mismo y se apaga: a medio camino coinciden.
    static func mosaicTransition(_ reduce: Bool) -> AnyTransition {
        // MT4-A: el mosaico arranca con los mismos pósters del muro en su mismo lugar: entra de golpe (sin fundido entre dos
        // muros) y se va con un fundido al volver.
        .asymmetric(insertion: .identity, removal: .opacity)
    }
    /// Lo que deja el mosaico (Explorar) se apaga y crece tantito, como si entraras: antes se quitaba de golpe.
    static func listsTransition(_ reduce: Bool) -> AnyTransition {
        // MT4-A: al entrar al mosaico, Explorar se quita de una vez (el mosaico ya es lo que se veía; con fundido se veía el
        // muro regresar encimado); al volver, entra con un fundido.
        .asymmetric(insertion: .opacity, removal: .identity)
    }
    /// El paso entre Explorar y el mosaico: un resorte suave y pausado.
    static func doorAnimation(_ reduce: Bool) -> Animation { DS.Motion.door(reduce) ?? DS.Motion.fade }

    var body: some View {
        Group {
            if isDoor {
                Button(action: walk) { cover }
                    .buttonStyle(MosaicDoorPress())
                    .accessibilityLabel(Text("Pasea por tus \(count)"))
                    .accessibilityHint(Text("Abre el mosaico"))
                    .accessibilityIdentifier("paraTi-walk-mosaic")
            } else {
                cover
            }
        }
        .overlay(alignment: .bottomTrailing) {
            // MT4-A: la chapa se apaga mientras se abre (no es del mosaico) y va más abajo, a la derecha y al margen derecho
            // (Fernando, 25 nov 2026). BM-1: botón propio, fuera del de la portada (un botón dentro de otro no se nombra).
            if isDoor { MosaicDoorBadge(count: count, action: walk).padding(.horizontal, DS.Space.gutter).offset(y: DS.ParaTiB.badgeDrop).opacity(Double(1 - reach)) }
        }
        .overlay { demoProbe }
        .onScrollVisibilityChange(threshold: DS.ParaTiB.coverVisibleFrom) { onScreen = $0 }
        // Otro muro solo cuando llegan pósters de verdad distintos; al volver del mosaico, el mismo de antes (Fernando,
        // 31 oct 2026: revolverlo otra vez pedía pósters nuevos y el muro se quedaba negro unos segundos).
        .onChange(of: posters) { order = memory.order(for: posters, size: DS.ParaTiB.coverPosters) }
        .task(id: isDoor && settled) { await returnOrHint() }
        .task(id: columns) { await buildColumns() }
        .onDisappear { walking?.cancel(); walking = nil; growing = nil }
    }

    /// El muro con su chapa. La chapa va anclada a la orilla de abajo de la portada, dentro de ella (no flota sobre lo demás).
    private var cover: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: DS.ParaTiB.coverHeight)
            .overlay(alignment: .bottom) {
                // El arte ocupa más que su marco (arriba y abajo) pero no ensancha la página: se recorta a los lados. Con su
                // propio alto (no con un margen negativo): la máscara y el recorte medían el marco de 300 y cortaban en seco
                // todo lo que subía detrás del título y la barra (Fernando, 31 oct 2026: «ahora no se ve bien»).
                // MT3 (25 nov 2026, «cuando le das para abajo los pósters se empiezan a poner vertical, desaparecen los otros
                // elementos y quedan esos pósters»): mientras se abre, el muro baja `doorReveal` sobre un fondo propio y tapa
                // «Decide por mí» y las listas; al soltar, el mosaico aparece en su lugar con un fundido.
                ZStack {
                    DS.bg.opacity(Double(reach))
                    // MT4-A: los pósters se quedan donde estaban (el marco crece hacia abajo; sin esto bajaban la mitad).
                    moving.modifier(CoverOpening(opening: opening, door: isDoor)).offset(y: -DS.ParaTiB.doorReveal * reach / 2)
                    veil.modifier(CoverOpening(opening: opening, door: isDoor, unveil: true))
                }
                .frame(height: DS.ParaTiB.coverBleedUp + DS.ParaTiB.coverHeight + DS.ParaTiB.coverBleedDown + DS.ParaTiB.doorReveal * reach)
                // BM-2 (Fer, 15 dic 2026): al jalar, lo que sube detrás de la barra se apaga y arriba queda el hueco vacío de la
                // marca de Orbital; al terminar de actualizar, vuelve.
                .pullClearsAbove(DS.ParaTiB.coverBleedUp)
                .mask { fade }
                .mask { mosaicEdge }
                .clipped()
                .offset(y: DS.ParaTiB.coverBleedDown + DS.ParaTiB.doorReveal * reach)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            // Solo lo de lado, y medido una vez por ancho: al deslizar la página la portada no se mueve a lo ancho, y leer la
            // ventana en cada cuadro costaba mientras deslizabas (26 nov 2026, como `RowEdgeClip`).
            .onGeometryChange(for: CGRect.self) { [coverFrame] g in
                if g.size.width == coverFrame.width { return coverFrame }
                let f = g.frame(in: .global); return CGRect(x: f.minX, y: 0, width: f.width, height: 0)
            } action: { coverFrame = $0 }
    }

    /// Tocarla: el muro se endereza y crece (`DS.Motion.grow`) y entonces entra el mosaico. Con «Reducir movimiento», de una vez.
    private func walk() {
        guard walking == nil else { return }
        guard let grow = DS.Motion.grow(reduceMotion) else { MosaicCover.cameFromMosaic = true; onWalk(); return }
        walkID += 1
        let id = walkID
        // La duración perceptual del resorte no es su último cuadro. El reloj solo rescata una animación
        // cuya terminación no llegó. Los dos caminos entregan el mismo muro una sola vez.
        walking = Task { @MainActor in
            guard await Task.nap(for: .seconds(DS.Motion.growDuration * 2)) else { return }
            finishWalk(id)
        }
        // La bienvenida ya pudo poner opening en 1 aunque las columnas sigan girando.
        // Volver a escribir 1 completaría una animación vacía antes de que termine la real.
        guard growing == nil else { return }
        if opening == 1 { finishWalk(id) } else { straighten(grow) }
    }

    private func straighten(_ grow: Animation) {
        let token = UUID()
        growing = token
        withAnimation(grow, completionCriteria: .removed) { opening = 1 } completion: {
            guard growing == token else { return }
            growing = nil
            if walking != nil { finishWalk(walkID) }
        }
    }

    private func finishWalk(_ id: Int) {
        guard id == walkID, walking != nil else { return }
        growing = nil
        walking?.cancel()
        walking = nil
        MosaicCover.cameFromMosaic = true
        MosaicHandoff.capture()
        onWalk()
    }

    /// De vuelta del mosaico, la portada se inclina otra vez (`DS.Motion.fold`). La primera vez, se endereza sola un momento y
    /// regresa, para enseñar que se abre: una sola vez, nunca con «Reducir movimiento» ni fuera de pantalla.
    private func returnOrHint() async {
        guard walking == nil else { return }
        if MosaicCover.cameFromMosaic || opening > 0 {
            MosaicCover.cameFromMosaic = false
            guard await Task.nap(for: DS.Motion.tabSettle), walking == nil else { return }
            growing = nil
            withAnimation(DS.Motion.fold(reduceMotion)) { opening = 0 }
            return
        }
        var forced = false, quiet = reduceMotion
        #if DEBUG
        forced = Demo.isOn && Demo.has("-demo-door-hint")   // capturas: el aviso aunque ya se haya visto
        quiet = quiet || (Demo.noIdle && !forced)
        #endif
        guard isDoor, settled, !quiet, !hintSeen || forced else { return }
        _ = await Task.nap(for: DS.ParaTiB.doorHintDelay)
        guard !Task.isCancelled, onScreen, opening == 0, let grow = DS.Motion.grow(reduceMotion) else { return }
        hintSeen = true
        straighten(grow)
        #if DEBUG
        // XCTest espera a que cese la animación antes de tocar. En demo podemos pedir la entrada
        // desde el primer cuadro del giro, sin depender de la velocidad del simulador.
        if forced && Demo.has("-demo-walk-during-hint") { walk() }
        #endif
        guard await Task.nap(for: DS.ParaTiB.doorHintHold), walking == nil else { return }
        growing = nil
        withAnimation(DS.Motion.fold(reduceMotion)) { opening = 0 }
    }

    /// Solo en el modo demo: qué muro se armó (cuántos pósters y los primeros), para que la prueba de interfaz compruebe que
    /// al volver del mosaico o de otra pestaña es el mismo (`MosaicUITests.testCoverWallAfterWalking`).
    @ViewBuilder private var demoProbe: some View {
        #if DEBUG
        if Demo.isOn {
            Color.clear
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(order.count) " + order.prefix(columns).map { $0.split(separator: "/").suffix(2).joined(separator: "/") }.joined(separator: ",")))
                .accessibilityValue(Text(verbatim: reduceMotion ? "reduced" : "normal"))
                .accessibilityIdentifier("paraTi-cover-wall")
                .allowsHitTesting(false)
        }
        #endif
    }

    /// El muro: una parrilla inclinada donde cada columna baja sola, cada una a su ritmo (Fernando, 31 oct 2026: «no debe ser
    /// uniforme»; antes el muro entero iba y venía de una pieza). Lo mueve Core Animation sobre las columnas ya pintadas
    /// (`CoreDrift`): SwiftUI no repinta nada en cada cuadro. Quieto con «Reducir movimiento» y en las pruebas
    /// (`-demo-no-idle`); fuera de pantalla se pausa donde iba.
    private var moving: some View {
        let columns = self.columns
        return HStack(spacing: DS.Space.s2) {
            ForEach(0..<columns, id: \.self) { c in
                let posters = column(c)
                if c >= built { Color.clear.frame(width: columnWidth, height: DS.ParaTiB.coverWallHeight) } else {
                CoreDrift(key: posters, content: AnyView(strip(posters).environment(\.perfTag, c == 0 ? perfTag : nil)),
                          contentHeight: loop * 2, loop: loop,
                          speed: DS.ParaTiB.coverPace[c % DS.ParaTiB.coverPace.count], phase: Double(c) * DS.ParaTiB.coverPhaseStep,
                          rising: DS.ParaTiB.coverAlternates && c % 2 == 1,
                          enabled: !still, running: onScreen)
                    .frame(width: columnWidth, height: DS.ParaTiB.coverWallHeight)
                    .transition(.opacity)
                }
            }
        }
        .frame(width: CGFloat(columns) * columnWidth + DS.Space.s2 * CGFloat(columns - 1), height: DS.ParaTiB.coverWallHeight)
        // MT4-A: dónde empieza el muro (sin la inclinación); al enderezarse se recorre lo que le falta para que sus columnas
        // caigan justo donde van las del mosaico (si no, al cambiar brincaban de lado).
        .offset(x: alignShift * reach)
        // MT4-A: en la puerta se endereza aquí mismo (un solo giro). Antes giraba aquí y se desgiraba en `CoverOpening` sobre
        // otro centro: derecho quedaba corrido de lado y el mosaico no podía tomar sus pósters (salían dos mosaicos).
        .rotationEffect(.degrees(DS.ParaTiB.coverTilt * (isDoor ? 1 - reach : 1)))
        // Al tocar la chapa el giro no seguía la animación (se enderezaba de golpe): se anima aquí con el mismo resorte.
        .animation(DS.Motion.grow(reduceMotion), value: opening)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Arma las columnas que faltan, una por paso, para que ninguna vuelta de la pantalla cargue con todas.
    private func buildColumns() async {
        while built < columns, !Task.isCancelled {
            withAnimation(DS.Motion.fade) { built += 1 }
            MosaicCover.builtColumns = max(MosaicCover.builtColumns, built)
            guard await Task.nap(for: DS.ParaTiB.coverColumnStep) else { return }
        }
    }

    /// Cuántas columnas lleva el muro en esta ventana: ocho, o más en ventana ancha, pero nunca más de `coverMaxColumns`; lo
    /// que falta para cubrir la ventana lo ponen columnas más anchas (`widen`), con menos renglones. En la Mac eran 13 columnas
    /// de 26 pósters (~340 a la vez) y cambiar de Inicio a Explorar se trababa (Fernando, 17 nov 2026: «está lentísimo»).
    private var needed: Int {
        if let w = matchedWidth {   // MT4-A: columnas del ancho del mosaico, en número impar (así quedan centradas igual)
            let n = Int(((WindowMetrics.column.width + 2 * DS.ParaTiB.coverTiltSlack) / (w + DS.Space.s2)).rounded(.up))
            return n % 2 == 0 ? n + 1 : n
        }
        return DS.ParaTiB.coverColumns(forWidth: WindowMetrics.column.width)
    }
    /// MT4-A: cada columna del muro mide lo que una del mosaico (así al enderezarse ya es el mosaico), en cualquier ventana.
    private var matchedWidth: CGFloat? {
        // También en ventana ancha (el Duo abierto, el iPad, la Mac): antes ahí el muro tenía sus propias columnas y el mosaico
        // abría con otros pósters de otro tamaño (Fer, 11 dic 2026: «que sean los mismos»).
        guard isDoor else { return nil }
        let width = WindowMetrics.column.width
        let count = CGFloat(Mosaic.columnCount(width: width, horizontalSizeClass: horizontalSizeClass))
        return (width - 2 * DS.Space.s2 - DS.Space.s2 * (count - 1)) / count
    }   // lo que le queda a la pantalla (sin el panel del control)
    private var columns: Int { min(needed, DS.ParaTiB.coverMaxColumns) }
    private var widen: CGFloat { matchedWidth.map { $0 / Self.columnWidth } ?? CGFloat(needed) / CGFloat(columns) }
    /// MT4-A: con columnas del ancho del mosaico, una vuelta cubre todo el alto del muro; si no, al abrirse se veía la misma
    /// tira repetida abajo (un segundo mosaico igual al de arriba; Fernando, 25 nov 2026).
    private var rows: Int {
        if matchedWidth != nil { return Int((DS.ParaTiB.coverWallHeight / (rowHeight + DS.Space.s2)).rounded(.up)) + 1 }
        return Int((Double(DS.ParaTiB.coverRows) / Double(widen)).rounded(.up))
    }
    private var columnWidth: CGFloat { Self.columnWidth * widen }
    /// MT4-A: con columnas del mosaico, el alto de cada póster es el del mosaico (entero, `MosaicFace.height`).
    private var rowHeight: CGFloat { matchedWidth != nil ? MosaicFace.height(width: columnWidth) : columnWidth / DS.Poster.aspect }
    private var loop: CGFloat { (rowHeight + DS.Space.s2) * CGFloat(rows) }

    private var still: Bool {
        #if DEBUG
        if Demo.noIdle { return true }
        #endif
        return reduceMotion || !ThisDevice.ambientMotion
    }

    /// El ancho de una columna del muro y lo que mide una vuelta de su tira (sus pósters una vez, con su separación).
    private static let columnWidth = (DS.ParaTiB.coverWall - DS.Space.s2 * CGFloat(DS.ParaTiB.coverColumns - 1)) / CGFloat(DS.ParaTiB.coverColumns)

    /// Los pósters de una columna: uno de cada `coverColumns` del orden del muro (así las vecinas no repiten).
    private func column(_ c: Int) -> [String] {
        guard !order.isEmpty else { return [] }
        return (0..<rows).map { order[(c + $0 * columns) % order.count] }
    }

    /// La tira de una columna, dos veces seguida: al bajar una vuelta entera queda igual que al principio y se repite sin corte.
    private func strip(_ posters: [String]) -> some View {
        VStack(spacing: DS.Space.s2) {
            ForEach(0..<(posters.count * 2), id: \.self) { i in
                if matchedWidth != nil {
                    // MT4-A: en la puerta, la misma pieza del mosaico (esquinas, orilla, recorte y hueco sin arte): al cambiar
                    // no cambia nada.
                    MosaicFace(url: posters[i % posters.count], title: "").frame(width: columnWidth, height: rowHeight)
                } else {
                    PosterView(url: posters[i % posters.count], title: "", maxPoints: DS.Image.mosaic * widen, decorative: true)
                }
            }
        }
        // Del alto exacto de la vuelta doble y pegada arriba: más corta, el controlador que la aloja la centraba y quedaba
        // unos puntos más abajo de donde el mosaico la esperaba (al cambiar, brincaba; Fer, 11 dic 2026).
        .frame(width: columnWidth, height: loop * 2, alignment: .top)
    }

    /// Las orillas: arriba sube mucho más que la pantalla y pasa detrás del título y la barra sin corte (al jalar para
    /// actualizar esa parte se apaga y deja el hueco de la luna, `pullClearsAbove`, 15 dic 2026); abajo se apaga
    /// hasta perderse bajo los círculos.
    private var fade: some View {
        let up = DS.ParaTiB.coverBleedUp, total = up + DS.ParaTiB.coverHeight + DS.ParaTiB.coverBleedDown
        // Abierta, arriba tampoco se oscurece: el mosaico va a pantalla completa, sin barra encima (Fer, 11 dic 2026).
        let underBar = DS.ParaTiB.coverUnderBar + (1 - DS.ParaTiB.coverUnderBar) * Double(reach)
        return LinearGradient(stops: [
            .init(color: .black.opacity(underBar), location: 0),
            .init(color: .black.opacity(underBar), location: (up - DS.ParaTiB.coverTitleZone) / total),
            .init(color: .black, location: up / total),
            .init(color: .black, location: (up + DS.ParaTiB.coverHeight * DS.ParaTiB.coverBaseAt) / total),
            // MT4-A: abierta, abajo ya no se apaga: los pósters de abajo son los del mosaico (antes se veían oscuros, un
            // «fondo falso», y se prendían de golpe al cambiar).
            .init(color: .black.opacity(Double(reach)), location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }

    /// MT4-A: al abrirse, lo que queda arriba del mosaico (detrás de la barra) se apaga como en el mosaico, con su mismo
    /// desvanecido; si no, al cambiar desaparecían de golpe los pósters de arriba.
    private var mosaicEdge: some View {
        GeometryReader { g in
            let box = g.frame(in: .global)
            let top = max(0, MosaicHandoff.mosaicTop - box.minY)
            let tall = WindowMetrics.column.height - MosaicHandoff.mosaicTop
            let fade = tall * DesignTokens.Opacity.hairline * 0.7
            // Abajo, el mismo desvanecido que el mosaico al pie de la pantalla (antes el muro seguía claro y el mosaico no).
            let foot = tall * DesignTokens.Opacity.hairline, bottom = WindowMetrics.column.height - box.minY
            let hidden = Color.black.opacity(Double(1 - reach))
            // MT4-A: las columnas del muro que caen fuera del mosaico (en las orillas) se apagan al abrirse; si no, quedaban
            // detrás como un segundo mosaico (Fernando, 25 nov 2026).
            let screen = WindowMetrics.column.width
            let left = max(0, DS.Space.s2 - box.minX), right = max(0, box.maxX - (screen - DS.Space.s2))
            VStack(spacing: 0) {
                hidden.frame(height: top)
                LinearGradient(colors: [hidden, .black], startPoint: .top, endPoint: .bottom).frame(height: fade)
                Color.black.frame(height: max(0, bottom - top - fade - foot))
                LinearGradient(colors: [.black, hidden], startPoint: .top, endPoint: .bottom).frame(height: foot)
                hidden
            }
            .mask {
                HStack(spacing: 0) {
                    hidden.frame(width: left)
                    Color.black
                    hidden.frame(width: right)
                }
            }
        }
    }

    /// Un velo bajo el título y la chapa, para que se lean sobre cualquier póster; sigue de largo bajo los círculos.
    private var veil: some View {
        let up = DS.ParaTiB.coverBleedUp, total = up + DS.ParaTiB.coverHeight + DS.ParaTiB.coverBleedDown
        // En la Mac el muro es enorme: a toda luz gritaba tanto como lo que se toca (crítica de Explorar, 10 dic 2026).
        let middle = ThisDevice.isMac ? DS.bg.opacity(DS.ParaTiB.coverMacDim) : .clear
        return LinearGradient(stops: [
            .init(color: DS.bg.opacity(DS.ParaTiB.coverTitleVeil), location: 0),   // el título grande se lee encima
            .init(color: DS.bg.opacity(DS.ParaTiB.coverTitleVeil), location: (up - DS.ParaTiB.coverTitleZone) / total),
            .init(color: middle, location: up / total),
            .init(color: middle, location: (up + DS.ParaTiB.coverHeight * DS.ParaTiB.coverClearAt) / total),
            .init(color: DS.bg.opacity(DS.ParaTiB.coverBaseVeil), location: (up + DS.ParaTiB.coverHeight) / total),
            .init(color: DS.bg.opacity(DS.ParaTiB.coverBaseVeil), location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// MO1: lo abierta que está la portada. Endereza el muro (le quita su inclinación) y lo crece desde el centro de lo que se ve;
/// al velo lo aclara. Suma lo que se jala la orilla de arriba (`RefreshPull.doorProgress`, siguiendo al dedo) a lo que abrió
/// un toque o el aviso; soltada pasada la puerta, se queda abierta mientras la orilla regresa (`entering`).
private struct CoverOpening: ViewModifier {
    let opening: CGFloat
    let door: Bool
    var unveil = false
    @Environment(RefreshPull.self) private var pull: RefreshPull?

    func body(content: Content) -> some View {
        let dragged = door ? ((pull?.entering ?? false) ? 1 : (pull?.doorProgress ?? 0)) : 0
        let p = max(opening, dragged)
        // El centro de lo que se ve de la portada (no el del arte, que sube mucho detrás de la barra): ahí gira y crece.
        let up = DS.ParaTiB.coverBleedUp, total = up + DS.ParaTiB.coverHeight + DS.ParaTiB.coverBleedDown
        let center = UnitPoint(x: 0.5, y: (up + DS.ParaTiB.coverHeight / 2) / total)
        if unveil {
            let left = 1 - DS.ParaTiB.doorUnveil * p   // lo que queda del velo
            content.opacity(left)
        } else {
            content
                .rotationEffect(.degrees(door ? 0 : -DS.ParaTiB.coverTilt * p), anchor: center)
                .scaleEffect(1 + DS.ParaTiB.doorGrow * p, anchor: center)
        }
    }
}

/// MO1 · PU4-A (Fernando, 10 dic 2026): la puerta del mosaico es un círculo de vidrio con la cuadrícula
/// (`DS.Symbol.mosaic`), el mismo que abre el mosaico en Inicio; ya no una cápsula con texto.
/// BM-1 (Fer, 15 dic 2026: «hay un botón y ese botón no lo veo»): el vidrio claro sobre pósters que se mueven se confundía
/// con el muro. Ahora es un botón de verdad, aparte de la portada: vidrio oscuro (`DS.scrimStrong`), la cuadrícula rellena y
/// su sombra, y VoiceOver lo nombra («Abrir el mosaico»).
struct MosaicDoorBadge: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: DS.Symbol.mosaic).symbolVariant(.fill)
                .font(DS.TextRecipe.cardTitle.font).foregroundStyle(DS.text)
                .frame(width: DS.Size.touchTarget + DS.Space.s4, height: DS.Size.touchTarget + DS.Space.s4)
                .glassEffect(.regular.tint(DS.scrimStrong).interactive(), in: Circle())
                .shadow(DS.Elevation.low)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Abrir el mosaico"))
        .accessibilityHint(Text("Pasea por tus \(count)"))
        .accessibilityIdentifier("paraTi-mosaic-button")
    }
}

/// Al tocar la portada se hunde tantito, en cuanto la tocas (`DS.Motion.press`).
private struct MosaicDoorPress: ButtonStyle {   // ds-exception: el hundido de la portada-puerta del mosaico (MO1)
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? DS.ParaTiB.doorPressed : 1)
            .animation(DS.Motion.press, value: configuration.isPressed)
    }
}

/// Una columna del muro que baja sola con Core Animation: SwiftUI la pinta una vez y el servidor de render la desliza sin
/// despertar a la app. La tira mide dos vueltas (`contentHeight`) y baja una (`loop`) a `speed` puntos por segundo, sin que se
/// note el reinicio; `phase` (0 a 1) la desfasa, `running` en falso la pausa y `enabled` en falso la deja quieta. Solo se
/// vuelve a armar si cambian sus pósters (`key`): antes se rearmaba con cada cambio y entrar a Explorar se trababa.
private struct CoreDrift: UIViewRepresentable {
    let key: [String]
    let content: AnyView
    let contentHeight: CGFloat
    let loop: CGFloat
    let speed: Double
    let phase: Double
    /// Sube en vez de bajar («Marea lenta»: una columna baja y la de al lado sube).
    var rising = false
    let enabled: Bool
    let running: Bool

    func makeUIView(context: Context) -> DriftView {
        let view = DriftView(content, contentHeight: contentHeight, loop: loop, duration: Double(loop) / max(speed, 1), phase: phase, rising: rising)
        view.key = key
        MosaicHandoff.live.append(WeakDrift(view))
        MosaicHandoff.live.removeAll { $0.view == nil }
        return view
    }

    func updateUIView(_ view: DriftView, context: Context) {
        if view.key != key { view.key = key; view.host.rootView = content }
        view.set(enabled: enabled, running: running)
    }
}

/// MT4-A: dónde quedó cada columna del muro derecho, para que el mosaico arranque con esos mismos pósters en ese lugar.
struct MosaicHandoff {
    /// `fall`: a qué velocidad iba bajando la columna (puntos por segundo; negativo si subía), para que el mosaico siga
    /// con ese mismo movimiento al entrar (Fernando, 26 nov 2026: «que no se pause y luego vuelva a avanzar»).
    struct Column { let minX: CGFloat; let width: CGFloat; let firstTop: CGFloat; let posters: [String]; var fall: CGFloat = 0 }
    let columns: [Column]
    let pitch: CGFloat
    @MainActor static var live: [WeakDrift] = []
    /// Dónde empieza el mosaico en la pantalla (lo dice el mosaico al aparecer; antes, lo de un iPhone con isla).
    @MainActor static var mosaicTop: CGFloat = 0   // en el iPhone el mosaico va a pantalla completa
    @MainActor private static var pending: MosaicHandoff?

    /// Mide cada columna en pantalla (con lo que lleva bajado su deriva) justo antes de cambiar al mosaico.
    @MainActor static func capture() {
        var out: [Column] = []
        var pitch: CGFloat = 0
        for weak in live {
            guard let view = weak.view, view.window != nil, !view.key.isEmpty else { continue }
            let rect = view.convert(view.bounds, to: nil)
            // Dónde quedó de verdad la tira (su marco ya con lo que bajó): no solo su traslado. Quieta (-demo-no-idle, «Reducir
            // movimiento»), el traslado guardado no es lo que se ve y el mosaico arrancaba cuatro filas más abajo, con otros
            // pósters (Fer, 11 dic 2026: «que no se note»).
            let layer = view.host.view.layer
            let drift = (layer.presentation() ?? layer).frame.minY
            out.append(Column(minX: rect.minX, width: rect.width, firstTop: rect.minY + drift, posters: view.key, fall: view.fall))
            pitch = rect.width / DS.Poster.aspect + DS.Space.s2
        }
        // Al tocar la chapa (el muro dentro de un botón) cada columna reporta el ancho de toda su tira, no el suyo: el ancho
        // sale de la distancia entre columnas, que sí es la buena (si no, el mosaico no la empataba y salía otro).
        let xs = out.map(\.minX).sorted()
        if xs.count > 1, let step = zip(xs, xs.dropFirst()).map({ $1 - $0 }).min(), step > DS.Space.s2 {
            let width = step - DS.Space.s2
            out = out.map { Column(minX: $0.minX, width: width, firstTop: $0.firstTop, posters: $0.posters, fall: $0.fall) }
            pitch = width / DS.Poster.aspect + DS.Space.s2
        }
        pending = out.isEmpty ? nil : MosaicHandoff(columns: out, pitch: pitch)
    }

    /// Lo toma el mosaico al aparecer (una sola vez).
    @MainActor static func take() -> MosaicHandoff? { defer { pending = nil }; return pending }
}

final class WeakDrift { weak var view: DriftView?; init(_ v: DriftView) { view = v } }
