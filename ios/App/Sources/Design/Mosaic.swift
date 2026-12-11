import SwiftUI
import OrbitalCore
import OrbitalModels

// El mosaico de «Para ti» (equivalente a `orbital/web/js/components/foryou-mosaic.js` en la TV, con la misma
// geometría de `OrbitalModels.MosaicGeometry`, probada en `MosaicLayoutTests`): columnas calculadas en puntos
// (ninguna pieza partida por el borde), la enfocada crece con resorte y enseña etiqueta + logo + un dato,
// cascada al desplazar, ambiente a los 30 s y «cobra vida» a los 2,2 s quieto sobre una pieza. Con «Reducir
// movimiento»: sin ambiente, sin acercamiento y sin resorte (el cambio de foco es inmediato).

/// Qué pieza está enfocada: su columna y su fila dentro de ella.
struct MosaicFocus: Equatable, Hashable { var col: Int; var row: Int }

enum MosaicMode: Equatable { case focus, ambient }

/// El mosaico de «Para ti»: pieza del catálogo (`Design/Mosaic.swift`), equivalente a `foryou-mosaic` en la TV.
/// Tocar una pieza la enfoca; volver a tocar la abre; arrastrar sube y baja (con inercia). «No me interesa» va en «Más», bajo el mosaico.
struct Mosaic: View {
    let items: [Suggestion]
    var watchlistKeys: Set<String> = []
    var demoFocus: String?
    let onDismiss: (Suggestion) -> Void
    /// La pieza enfocada (nil en el ambiente): la pantalla tiñe su fondo con su arte (`Backdrop`).
    var onFocusChange: ((Suggestion?) -> Void)?
    /// Un segundo toque en la enfocada: abre su ficha (lo hace la pantalla).
    var onOpen: ((Suggestion) -> Void)?
    /// Todavía cargando: la ruedita. Ya terminó y no hay nada: lo dice y deja reintentar (antes giraba para siempre).
    var loading = true
    var retry: (() -> Void)?

    @State private var runtime = MosaicRuntime()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var lastDragTranslation: Double = 0
    @State private var dragging = false
    /// La inercia en curso (al soltar): se detiene en cuanto el dedo vuelve a tocar.
    /// La inercia al soltar, cuadro a cuadro al ritmo de la pantalla (hasta 120 Hz).
    @State private var inertia = FrameTicker()
    @State private var activity = 0
    /// Lo que ya colocó `runtime`: si lo nuevo es solo un subconjunto (una «no me interesa» que el
    /// propio `runtime.dismiss` ya quitó), no se vuelve a armar todo —eso perdería el foco y el lugar.
    @State private var configuredIDs: Set<String> = []
    /// MT4-A: lo que el muro quedó corrido de lado al entrar; el mosaico arranca ahí y se acomoda suave a su lugar.
    @State private var entryShift: CGFloat = 0
    /// Al entrar desde el muro, cada columna sigue a la velocidad y hacia donde iba la del muro (sin pausa); nil: las de siempre.
    @State private var entrySpeeds: [Double]?

    var body: some View {
        #if DEBUG
        let _ = MosaicBench.tick("Mosaic")
        #endif
        let _ = runtime.structure   // se vuelve a evaluar cuando cambia la estructura (no en cada fotograma del arrastre)
        GeometryReader { geo in
            let columnCount = Self.columnCount(width: geo.size.width, horizontalSizeClass: horizontalSizeClass)
            ZStack(alignment: .topLeading) {
                ForEach(Array(0..<min(runtime.columns.count, runtime.scrolls.count)), id: \.self) { c in
                    MosaicColumnView(scroll: runtime.scrolls[c], layer: layer(c))
                }
            }
            .offset(x: entryShift)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
            .mask(LinearGradient(stops: Self.maskStops, startPoint: .top, endPoint: .bottom))
            .contentShape(Rectangle())
            // A la par de los toques de las piezas (no detrás de ellos): en un iPhone de verdad casi todo arrastre empieza
            // sobre una pieza, y con `.gesture` el botón se quedaba con él y el mosaico no bajaba.
            .simultaneousGesture(
                DragGesture(minimumDistance: DS.Gesture.axisThreshold)
                    .onChanged { value in
                        // Una sola vez al empezar (no en cada cuadro: eso reevaluaba todo el mosaico a 120 Hz).
                        if !dragging { dragging = true; inertia.stop(); touch() }
                        let delta = value.translation.height - lastDragTranslation
                        lastDragTranslation = value.translation.height
                        runtime.scrollBy(-delta)
                    }
                    .onEnded { value in
                        dragging = false
                        lastDragTranslation = 0
                        touch()
                        fling(velocity: -Double(value.velocity.height))
                    }
            )
            .onAppear {
                // Al volver de una ficha o de otra pestaña, el mosaico sigue donde estaba (mismo lugar, misma pieza enfocada).
                if configuredIDs.isEmpty || Set(items.map(\.imdb)) != configuredIDs { configure(items: items, columnCount: columnCount) }
                else { runtime.updateColumnCount(columnCount) }
                runtime.updateSize(width: Double(geo.size.width), height: Double(geo.size.height))
                MosaicHandoff.mosaicTop = geo.frame(in: .global).minY
                if let handoff = MosaicHandoff.take() {
                    // MT4-A: sin animar (si no, el acomodo de siempre se alcanzaba a ver y se desvanecía encima del sembrado).
                    var quiet = Transaction(); quiet.disablesAnimations = true
                    withTransaction(quiet) { seed(from: handoff, top: geo.frame(in: .global).minY, left: geo.frame(in: .global).minX, height: geo.size.height) }
                    if entryShift != 0 { DispatchQueue.main.async { withAnimation(DS.Motion.spring(reduceMotion)) { entryShift = 0 } } }
                    // El muro venía moviéndose: el mosaico entra ya andando, sin esperar a estar quieto.
                    if entrySpeeds != nil, !reduceMotion, ThisDevice.ambientMotion { withTransaction(quiet) { runtime.goAmbient() } }
                }
                if let demoFocus { runtime.focusTile(imdb: demoFocus) }
            }
            .onChange(of: geo.size) { _, size in
                runtime.updateColumnCount(Self.columnCount(width: size.width, horizontalSizeClass: horizontalSizeClass))
                runtime.updateSize(width: Double(size.width), height: Double(size.height))
            }
            .onChange(of: items) { _, newItems in
                let newIDs = Set(newItems.map(\.imdb))
                guard !newIDs.isSubset(of: configuredIDs) else { return }   // una «no me interesa»: `runtime.dismiss` ya la quitó
                // Llegaron más de las mismas (se completó con los estantes): se suman sin volver al principio.
                if !configuredIDs.isEmpty, configuredIDs.isSubset(of: newIDs) {
                    configuredIDs = newIDs
                    runtime.extend(items: newItems)
                    return
                }
                let wasEmpty = configuredIDs.isEmpty
                configure(items: newItems, columnCount: columnCount)
                // La primera vez que llega la lista de verdad (al abrir estaba vacía): aplica el foco del modo demostración.
                if wasEmpty, let demoFocus { runtime.focusTile(imdb: demoFocus) }
            }
        }
        .overlay {
            if runtime.isEmpty {
                if loading { DSLoadingState() }
                else {
                    DSEmptyState(symbol: DS.Symbol.mosaic, title: Text("No pude armar tu mosaico"), message: Text("Revisa tu conexión e intenta de nuevo.")) {
                        if let retry { Button("Reintentar", action: retry) }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("mosaic")   // para las pruebas de interfaz
        #if DEBUG
        .task { await MosaicBench.runIfRequested(runtime) { c, r in withAnimation(DS.Motion.spring(reduceMotion)) { runtime.focusTile(col: c, row: r) } } }
        #endif
        .onChange(of: runtime.current?.imdb, initial: true) { _, _ in onFocusChange?(runtime.current) }
        .task(id: idleToken) {
            // Con una pieza elegida no se vuelve a mover solo: su pie (Ver, «Más» con Guardar…) se queda hasta que hagas
            // otra cosa (Fernando, 25 nov 2026: el menú se escondía si no le picabas de inmediato).
            guard runtime.mode == .focus, runtime.focus == nil, !reduceMotion else { return }
            #if DEBUG
            if Demo.noIdle { return }
            #endif
            guard (await Task.nap(nanoseconds: DS.Timing.mosaicIdle)) != nil else { return }
            // Mientras sigue la inercia o el dedo está encima, no es «quieto».
            if !Task.isCancelled, !inertia.isRunning, !dragging { withAnimation(DS.Motion.enter(reduceMotion)) { runtime.goAmbient() } }
        }
        .task(id: aliveToken) {
            guard runtime.mode == .focus, !reduceMotion, let id = runtime.focus else { return }
            guard (await Task.nap(nanoseconds: DS.Timing.mosaicAlive)) != nil else { return }
            if !Task.isCancelled, runtime.mode == .focus, runtime.focus == id { runtime.aliveTileID = runtime.current.map { "\($0.imdb)" } }
        }
        .task(id: runtime.mode) {
            // El ambiente es lo único que se mueve solo: en foco no hay temporizador (ni se invalida nada cada segundo).
            // En la Mac el muro se queda quieto: bajar solo costaba ~25 % de CPU con Explorar en reposo (22 nov 2026).
            guard runtime.mode == .ambient, !reduceMotion, ThisDevice.ambientMotion else { return }
            // Cada paso anima el segundo que sigue: el primero de una vez (antes esperaba un segundo quieto al arrancar).
            withAnimation(.linear(duration: DS.Mosaic.driftTick)) { runtime.driftTick(DS.Mosaic.driftTick, speeds: driftSpeeds) }
            var last = Date()
            while !Task.isCancelled {
                guard (await Task.nap(nanoseconds: DS.Timing.mosaicDrift)) != nil else { break }
                let now = Date(); let dt = now.timeIntervalSince(last); last = now
                withAnimation(.linear(duration: DS.Mosaic.driftTick)) { runtime.driftTick(dt, speeds: driftSpeeds) }
            }
        }
    }

    /// Lo que pinta una columna: solo las piezas a la vista (más un colchón), con lo mínimo para compararla.
    private func layer(_ c: Int) -> MosaicColumnLayer {
        let column = runtime.columns[c]
        var range = runtime.rendered.indices.contains(c) ? runtime.rendered[c] : 0..<0
        range = min(range.lowerBound, column.tiles.count)..<min(range.upperBound, column.tiles.count)
        return MosaicColumnLayer(
            column: c, frame: column.frame, first: range.lowerBound, tiles: Array(column.tiles[range]),
            focusRow: runtime.focus?.col == c ? runtime.focus?.row : nil, focusMode: runtime.mode == .focus && runtime.focus != nil,   // sin nada elegido, nada se oscurece
            aliveID: runtime.aliveTileID, watchlist: watchlistKeys, reduceMotion: reduceMotion,
            onFocus: { col, row in touch(); withAnimation(DS.Motion.spring(reduceMotion)) { runtime.focusTile(col: col, row: row) } },
            onOpen: { onOpen?($0) },
            onDismiss: { dismiss($0) })
    }

    /// Inercia como una lista de iOS: la velocidad del dedo se va apagando cuadro por cuadro (llegan piezas por el camino,
    /// sin huecos) y un toque nuevo la detiene. Con «Reducir movimiento», se queda donde soltaste.
    private func fling(velocity start: Double) {
        inertia.stop()
        guard !reduceMotion, abs(start) > DesignTokens.Mosaic.flingStopSpeed else { runtime.endScroll(); return }
        var velocity = start
        inertia.start { dt in
            runtime.scrollBy(velocity * dt)
            velocity *= pow(DesignTokens.Mosaic.flingDecayPerSecond, dt)
            guard abs(velocity) > DesignTokens.Mosaic.flingStopSpeed else { runtime.endScroll(); touch(); return false }
            return true
        }
    }

    private func touch() { activity += 1; withAnimation(DS.Motion.base(reduceMotion)) { _ = runtime.wake() } }

    private func configure(items: [Suggestion], columnCount: Int) {
        entrySpeeds = nil   // la velocidad del muro es solo para la entrada; una lista nueva va con la deriva de siempre
        configuredIDs = Set(items.map(\.imdb))
        runtime.configure(items: items, columnCount: columnCount, gap: Double(DS.Space.s2), ring: Double(DS.Space.s2), growRatio: Double(DS.Mosaic.growRatio), focusedRowRatio: Double(DS.Mosaic.focusedRowRatio))
    }

    /// MT4-A: cada columna del mosaico toma la del muro que quedó en su mismo lugar, con sus pósters a la misma altura: el
    /// muro derecho ya era el mosaico y no se ve el cambio. Si alguna no empata (otro ancho, un póster que no es del mosaico),
    /// se queda como siempre.
    private func seed(from handoff: MosaicHandoff, top: CGFloat, left: CGFloat, height: CGFloat) {
        let byPoster = Dictionary(items.map { ($0.poster, $0) }, uniquingKeysWith: { a, _ in a })
        let frames = runtime.columnFrames
        var plan: [(items: [Suggestion], offset: Double)] = []
        var shifts: [CGFloat] = []
        var speeds: [Double] = []
        // MT4-A (Fernando, 25 nov 2026: «hace el switch violento con el mosaico real»): antes, si una sola columna no
        // empataba se dejaba todo el acomodo de siempre; ahora cada columna toma la del muro más cercana y la que no tenga,
        // se llena como siempre.
        for f in frames {
            let x = left + CGFloat(f.x)
            // La deriva del mosaico sube con `offset` positivo; la del muro baja con `fall` positivo.
            speeds.append(-Double(handoff.columns.min(by: { abs($0.minX - x) < abs($1.minX - x) })?.fall ?? 0))
            guard let wall = handoff.columns.min(by: { abs($0.minX - x) < abs($1.minX - x) }),
                  abs(wall.minX - x) < handoff.pitch / 2, abs(wall.width - CGFloat(f.width)) < 2, !wall.posters.isEmpty else {
                plan.append(([], 0)); continue
            }
            shifts.append(wall.minX - x)
            // El paso entre filas con el ancho exacto de la columna y el alto entero de sus piezas (el muro usa el mismo): el que
            // se mide en pantalla viene redondeado a píxeles (106,33 en vez de 106,5) y cada fila se corría; arriba brincaba 1 pt.
            let pitch = MosaicFace.height(width: CGFloat(f.width)) + DS.Space.s2
            // La primera fila que todavía se ve (su orilla de abajo debajo del borde de arriba del mosaico).
            let k0 = max(0, Int(((top - wall.firstTop) / pitch).rounded(.down)))
            let rows = Int((height / pitch).rounded(.up)) + 1
            var seeds: [Suggestion] = []
            for k in k0..<(k0 + rows) {
                guard let s = byPoster[wall.posters[k % wall.posters.count]], !seeds.contains(where: { $0.imdb == s.imdb }) else { break }
                seeds.append(s)
            }
            guard !seeds.isEmpty else { plan.append(([], 0)); continue }
            plan.append((seeds, Double(top - (wall.firstTop + CGFloat(k0) * pitch))))
        }
        guard plan.contains(where: { !$0.items.isEmpty }) else { return }
        runtime.seed(plan)
        // Una columna del muro quieta no deja quieta a la del mosaico: toma la deriva de siempre.
        let usual = Self.usualSpeeds(count: speeds.count)
        entrySpeeds = speeds.contains(where: { $0 != 0 }) ? speeds.enumerated().map { $1 == 0 ? usual[$0] : $1 } : nil
        entryShift = shifts.isEmpty ? 0 : shifts.reduce(0, +) / CGFloat(shifts.count)
    }

    private func dismiss(_ item: Suggestion) {
        configuredIDs.remove(item.imdb)
        onDismiss(item)
        runtime.dismiss(item.imdb)
    }

    private var idleToken: String { "\(runtime.mode)-\(runtime.focus?.col ?? -1)-\(runtime.focus?.row ?? -1)-\(activity)" }
    private var aliveToken: String { "\(runtime.mode)-\(runtime.focus?.col ?? -1)-\(runtime.focus?.row ?? -1)" }
    /// «Marea lenta» (Fernando, 1 nov 2026): todas casi a la misma velocidad, despacio, y una sube mientras la de al lado baja.
    private var driftSpeeds: [Double] {
        if let entrySpeeds, entrySpeeds.count == runtime.columns.count { return entrySpeeds }
        return Self.usualSpeeds(count: runtime.columns.count)
    }

    static func usualSpeeds(count: Int) -> [Double] {
        let pattern: [Double] = DesignTokens.Mosaic.driftPattern
        let alternates: Bool = DesignTokens.Mosaic.driftAlternates
        return (0..<max(1, count)).map { (c: Int) -> Double in
            let speed: Double = pattern[c % pattern.count]
            let sign: Double = alternates && c % 2 == 1 ? -1 : 1
            return speed * sign
        }
    }

    static func columnCount(width: CGFloat, horizontalSizeClass: UserInterfaceSizeClass?) -> Int {
        // Ventana ancha (iPad, Mac): tantas columnas como quepan de `wideColumn`; con cinco fijas, acostado cada póster medía
        // más de 200 pt y solo se veían dos renglones (un iPhone estirado).
        if horizontalSizeClass == .regular { return max(DS.Mosaic.columnsLandscape, Int(width / DS.Mosaic.wideColumn)) }
        let landscape = width > DS.Poster.heroHeight * 2
        if landscape { return DS.Mosaic.columnsLandscape }
        return width < DS.Mosaic.compactWidth ? DS.Mosaic.columnsCompact : DS.Mosaic.columnsPortrait
    }

    /// Arriba y abajo se desvanece (como la máscara de `foryou-mosaic` en la TV).
    private static var maskStops: [Gradient.Stop] {
        [.init(color: .clear, location: 0), .init(color: .black, location: DesignTokens.Opacity.hairline * 0.7),
         .init(color: .black, location: 1 - DesignTokens.Opacity.hairline), .init(color: .clear, location: 1)]
    }
}

/// Una columna: solo mueve su `offset` cuando cambia el desplazamiento (`MosaicColumnScroll`); sus piezas
/// (`MosaicColumnLayer`) no se reevalúan mientras no cambien.
private struct MosaicColumnView: View {
    let scroll: MosaicColumnScroll
    let layer: MosaicColumnLayer

    var body: some View {
        layer.equatable().offset(y: -CGFloat(scroll.offset))
    }
}

/// Las piezas pintadas de una columna, en coordenadas de la columna (arriba = 0). Es `Equatable`: si no cambió nada
/// de lo que ve (piezas, marco, foco), SwiftUI no vuelve a evaluarla aunque el mosaico sí.
private struct MosaicColumnLayer: View, Equatable {
    let column: Int
    let frame: MosaicColumnFrame
    /// Fila de la primera pieza de `tiles` dentro de su columna.
    let first: Int
    let tiles: [MosaicTile]
    let focusRow: Int?
    let focusMode: Bool
    let aliveID: String?
    let watchlist: Set<String>
    let reduceMotion: Bool
    let onFocus: (Int, Int) -> Void
    let onOpen: (Suggestion) -> Void
    let onDismiss: (Suggestion) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.column == b.column && a.frame == b.frame && a.first == b.first && a.focusRow == b.focusRow && a.focusMode == b.focusMode
            && a.aliveID == b.aliveID && a.reduceMotion == b.reduceMotion && a.tiles == b.tiles && a.watchlist == b.watchlist
    }

    var body: some View {
        #if DEBUG
        let _ = MosaicBench.tick("Layer")
        #endif
        ZStack(alignment: .topLeading) {
            ForEach(Array(tiles.enumerated()), id: \.element.id) { i, tile in
                let row = first + i
                let focused = focusMode && focusRow == row
                MosaicTileCell(
                    tile: tile, focused: focused, dimmed: focusMode && !focused,
                    alive: !reduceMotion && aliveID == tile.id,
                    inWatchlist: watchlist.contains(tile.item.imdb),
                    onFocus: { onFocus(column, row) },
                    onOpen: { onOpen(tile.item) }
                )
                .frame(width: CGFloat(frame.width), height: CGFloat(tile.height))
                .offset(x: CGFloat(frame.x), y: CGFloat(tile.top))
            }
        }
    }
}

/// Una pieza del mosaico: su arte (portada o ancho), el ícono de su esquina, y si está enfocada, su
/// etiqueta, el logo del título (o su nombre si no carga) y un dato de una línea.
private struct MosaicTileCell: View {
    @Environment(\.titleName) var titleName
    @Environment(\.locale) private var locale
    private var language: String { locale.language.languageCode?.identifier ?? "es" }
    let tile: MosaicTile
    let focused: Bool
    let dimmed: Bool
    let alive: Bool
    let inWatchlist: Bool
    let onFocus: () -> Void
    let onOpen: () -> Void

    var body: some View {
        #if DEBUG
        let _ = MosaicBench.tick("Tile")
        #endif
        // Un toque de verdad, no un botón: la pieza se mueve con el dedo al arrastrar, así que al soltar el dedo sigue
        // «encima» y un botón lo contaba como toque (abría la ficha o saltaba a otra pieza: el mosaico «se quedaba pegado»).
        // Un `TapGesture` se cancela en cuanto el dedo se mueve.
        content
            .contentShape(Rectangle())
            .onTapGesture { if focused { onOpen() } else { onFocus() } }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if focused { onOpen() } else { onFocus() } }
            .accessibilityHint(focused ? Text("Abre la ficha") : Text("Elegir"))
            .accessibilityLabel(Text(verbatim: titleName(tile.item.title, id: tile.item.imdb, kind: tile.item.kind)))
        .accessibilityIdentifier("mosaic-tile")
        .dsChromeType()   // las piezas son arte: con letra de accesibilidad el texto de la pieza no crece más
    }

    private var content: some View {
        Group {
            if DS.Mosaic.uniform { poster } else { framed }
        }
        // Como la TV: la enfocada crece un poco y las demás se apagan (más tenues y menos saturadas).
        .opacity(dimmed ? DesignTokens.Mosaic.dimmedOpacity : 1)
        .saturation(dimmed ? DesignTokens.Mosaic.dimmedSaturation : 1)
        .scaleEffect(DS.Mosaic.uniform && focused ? DesignTokens.Mosaic.focusScale : 1)
        .scaleEffect(alive ? 1 + DesignTokens.Opacity.hairline : 1)
        .animation(alive ? .linear(duration: DesignTokens.Mosaic.aliveZoomSeconds) : .default, value: alive)   // se acerca despacio, no de golpe
    }

    /// iPhone: todas las piezas son su póster, del mismo tamaño; la enfocada solo lleva su anillo (su información va bajo
    /// el mosaico, en `MosaicCaption`).
    private var poster: some View {
        MosaicFace(url: tile.item.poster, title: titleName(tile.item.title, id: tile.item.imdb, kind: tile.item.kind), focused: focused)
    }

    /// La TV (y el iPad si se vuelve a pedir): la enfocada crece y lleva su etiqueta, logo y dato encima.
    private var framed: some View {
        ZStack(alignment: .bottomLeading) {
            // Elegir no cambia de imagen: bajarla y decodificarla en ese momento trababa el mosaico.
            PosterView(url: tile.shape == .wide ? tile.item.wide : tile.item.poster, title: titleName(tile.item.title, id: tile.item.imdb, kind: tile.item.kind), aspect: nil, maxPoints: DS.Image.mosaic)
            if focused { ArtVeil() }
            // Como en la TV: el ícono de serie / película solo en la pieza enfocada (en todas tapaba los logos de las portadas)
            // y sin puesto (el puesto es de su lista, en Listas).
            if focused { VStack { HStack { kindIcon; Spacer() }; Spacer() }.padding(DS.Space.s2) }
            if focused {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    // «En Mi lista» con su ícono, como en un póster (D10: íconos, no cápsulas de texto).
                    if inWatchlist { DSIconBadge(symbol: DS.Symbol.saved, label: "En Mi lista") }
                    else if let platform = tile.item.platformName { PlatformBadge(name: platform) } else { DSBadge(text: badgeKey(tile.item.reason)) }
                    TitleLogo(url: titleName.logo(tile.item.logo, for: tile.item.title, id: tile.item.imdb, kind: tile.item.kind), title: titleName(tile.item.title, id: tile.item.imdb, kind: tile.item.kind))
                    let facts = factStrings(tile.item, language: language)
                    ViewThatFits(in: .horizontal) {   // si no cabe, se quitan partes del medio antes de cortar
                        ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in Text(verbatim: fact).lineLimit(1).fixedSize(horizontal: true, vertical: false) }
                    }
                    .id(facts)   // con otras opciones, uno nuevo (DesignRulesTests+Sheets: la Mac tronaba al cambiar cuántas hay)
                    .font(DS.TextRecipe.footnote.font).foregroundStyle(DS.textMuted)
                }
                .padding(DS.Space.s6)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
        .overlay { if focused { RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).stroke(DS.hairline) } }
        .onArt()   // la pieza es arte: su texto, como en la sala oscura, en los dos modos
    }

    private var kindIcon: some View {
        Image(systemName: KindGlyph.symbol(tile.item.kind)).font(DS.TextRecipe.badge.font)
            .foregroundStyle(focused ? DS.onPrimary : DS.text)
            .padding(DS.Space.s1)
            // Sin enfoque, solo el glifo con una sombra suave (con 20 piezas a la vista una caja en cada una domina).
            .background { if focused { Circle().fill(DS.primary) } }
            .shadow(DS.Elevation.low.color(focused ? .clear : DS.scrim))
    }
}

/// La cara de una pieza del mosaico: el póster con sus esquinas y su orilla. El muro de Explorar, al abrirse la puerta, pinta sus
/// pósters con esta misma pieza: así, al cambiar al mosaico, nada cambia (esquinas, orilla, recorte, el hueco sin arte; Fer,
/// 11 dic 2026: «quiero que el cambio no se note nada»).
struct MosaicFace: View {
    let url: String?
    let title: String
    var focused = false

    /// El alto de una pieza de este ancho: entero, como lo acomoda el mosaico (`MosaicGeometry.tileHeight`).
    static func height(width: CGFloat) -> CGFloat { (width / DS.Poster.aspect).rounded() }

    var body: some View {
        PosterView(url: url, title: title, aspect: nil, bleed: true, maxPoints: DS.Image.mosaic)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                    .strokeBorder(focused ? DS.text : DS.hairline, lineWidth: focused ? DS.Size.focusRing : DS.Size.hairline)
            }
    }
}
