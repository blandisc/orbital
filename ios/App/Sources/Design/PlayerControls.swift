import SwiftUI
import OrbitalCore
import OrbitalModels

// Piezas del reproductor: los botones con nombre, «Audio y subtítulos» (`SubtitleDock`) y sus partes.

/// Los controles del reproductor: botones redondos, el aviso del candado, «Siguiente», fichas del panel, el toast, play/pausa, la barra de avance y los renglones de menú.

/// Un botón redondo de la barra de arriba del reproductor: todos del mismo diámetro (el del toque mínimo).
struct PlayerCircleButton: View {
    let symbol: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) { PlayerCircleGlyph(symbol: symbol) }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(label))
    }
}

/// El círculo de vidrio con su glifo (los botones de la barra de arriba).
struct PlayerCircleGlyph: View {
    let symbol: String
    /// El color del glifo: el de siempre o, prendido, turquesa (las teclas de la pausa de los juegos).
    var tint: Color = DS.text
    var sheetGlass = false; var glyphSize: CGFloat?   // CL-C: el vidrio del color de lo que juegas; glyphSize: el ícono con tope (letra muy grande)
    var body: some View {
        let image = Image(systemName: symbol)
        let glyph = Group { if let glyphSize { image.resizable().scaledToFit().fontWeight(DS.Weight.strong).frame(width: glyphSize, height: glyphSize) } else { image.font(DS.TextRecipe.secondary.font.weight(DS.Weight.strong)) } }
            .foregroundStyle(tint).frame(width: DS.PlayerPanel.circle, height: DS.PlayerPanel.circle)
        Group { if sheetGlass { glyph.playerSheetGlass(in: Circle()) } else { glyph.glassEffect(.regular.interactive(), in: Circle()) } }.contentShape(Circle())
    }
}

/// Bloqueado: una cápsula chica arriba. Al bloquear solo dice «Pantalla bloqueada»; tras un toque, trae «Desbloquear».
/// Encogida (`collapsed`) queda el círculo del candado; `risen` la sube y la desvanece (con «Reducir movimiento», solo se desvanece).
struct PlayerLockNotice: View {
    var showsUnlock: Bool
    var collapsed: Bool
    var risen: Bool
    /// Acabas de desbloquear: el candado se abre con un salto y la cápsula dice «Desbloqueada» antes de irse.
    var unlocked = false
    let unlock: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Pulido cuadro por cuadro (9 dic 2026): al encogerse, primero se va el texto (un desvanecido corto) y después la
    /// cápsula se cierra en el círculo del candado; antes se encogía con el texto adentro y se veía «Pantalla bloquea…».
    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Image(systemName: unlocked ? "lock.open.fill" : "lock.fill").font(DS.TextRecipe.footnote.font.weight(DS.Weight.bold))
                .foregroundStyle(unlocked ? DS.live : DS.text)
                .contentTransition(DS.Motion.lockSymbol(reduceMotion))
                .symbolEffect(.bounce.up, options: .nonRepeating, value: unlocked)
                .frame(width: DS.PlayerPanel.lockNoticeGlyph)
            if !collapsed {
                Group {
                    if unlocked {
                        Text("Desbloqueada").font(DS.TextRecipe.footnote.font.weight(DS.Weight.strong))
                    } else {
                        Text("Pantalla bloqueada").font(DS.TextRecipe.footnote.font.weight(DS.Weight.strong))
                    }
                }
                .fixedSize()
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(x: -DS.Space.s1)).animation(DS.Motion.noticeTextOut))
                if showsUnlock && !unlocked {
                    Button(action: unlock) {
                        Text("Desbloquear").font(DS.TextRecipe.footnote.font.weight(DS.Weight.strong))
                    }
                    .dsPrimaryButton(size: .small)
                    .accessibilityIdentifier("player-unlock")
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: DS.PlayerPanel.lockScale, anchor: .leading)))
                }
            }
        }
        .foregroundStyle(DS.text)
        .padding(.horizontal, DS.Space.s2)
        .padding(.vertical, DS.Space.s2)
        .frame(width: collapsed ? DS.PlayerPanel.lockNoticeIcon : nil, height: collapsed ? DS.PlayerPanel.lockNoticeIcon : nil)
        .glassEffect(.regular, in: Capsule())
        // La cápsula se cierra un instante después de que el texto se fue.
        .animation(DS.Motion.noticeClose(reduceMotion, closing: collapsed), value: collapsed)
        .animation(DS.Motion.noticeGrow(reduceMotion), value: showsUnlock)
        .animation(DS.Motion.noticeUnlocked(reduceMotion), value: unlocked)
        .scaleEffect(unlocked && !reduceMotion ? DS.PlayerPanel.lockUnlockPop : 1)
        .offset(y: risen && !reduceMotion ? -DS.PlayerPanel.lockNoticeRise : 0)
        .opacity(risen ? 0 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player-lock-notice")
        .allowsHitTesting(showsUnlock && !collapsed && !risen && !unlocked)
    }
}

/// «Siguiente episodio»: la imagen del episodio (si la hay), cuál es, «Ver ahora» con la cuenta atrás en un anillo y «Ahora no».
/// Si Real-Debrid lo está bajando (R8), no cuenta hacia atrás: «Real-Debrid lo está bajando · 63 %» con «Avisarme» y
/// «Ver créditos» (como la TV).
struct UpNextCard: View {
    let card: UpNext
    /// Cuántos segundos dura la cuenta completa (para el anillo).
    let total: Double
    let watchNow: () -> Void
    let cancel: () -> Void
    /// «Avisarme» (R8): el aviso cuando esté.
    var notify: (() -> Void)? = nil
    /// En horizontal es una cinta pegada al borde derecho, sin esquinas de ese lado y que llega hasta el marco, como en la TV
    /// (Fernando, 26 nov 2026); en vertical, la tarjeta bajo el video.
    var edge = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View { bodyContent.pointerHover(.lift) }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: DS.Radius.xl, bottomLeadingRadius: DS.Radius.xl,
                               bottomTrailingRadius: edge ? 0 : DS.Radius.xl, topTrailingRadius: edge ? 0 : DS.Radius.xl)
    }
    @ViewBuilder private var bodyContent: some View {
        // Arriba la imagen y cuál es; abajo los dos botones lado a lado, del mismo ancho y a todo lo ancho (antes iban uno
        // bajo el otro junto a la imagen y dejaban un hueco debajo de ella).
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            HStack(alignment: .center, spacing: DS.Space.s2) {
                if let thumb = card.thumbnail.flatMap(URL.init(string:)) {
                    RemoteImage(url: thumb, maxPoints: DS.PlayerPanel.upNextThumb) { phase in
                        if case .success(let image) = phase { image.resizable().scaledToFill() } else { DS.fill }
                    }
                    .frame(width: DS.PlayerPanel.upNextThumb, height: DS.PlayerPanel.upNextThumb / DS.Poster.stillAspect)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous))
                    .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text("Siguiente episodio").recipe(.caption)
                    Text(verbatim: [card.label, card.title].filter { !$0.isEmpty }.joined(separator: " · "))
                        .recipe(.secondary, color: DS.text).fontWeight(DS.Weight.strong).lineLimit(2)
                    if let percent = card.downloading {
                        Label { Text("Bajando en la nube · \(Text(verbatim: "\(percent)\u{00A0}%"))") } icon: { Image(systemName: DS.Symbol.cloud) }
                            .recipe(.caption, color: DS.textMuted)
                            .accessibilityIdentifier("upnext-downloading")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Lado a lado si caben; con la letra muy grande, uno bajo el otro (antes se cortaban: «Ver…», «Ahora…»).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Space.s2) { upNextButtons }
                VStack(spacing: DS.Space.s2) { upNextButtons }
            }
        }
        .padding(DS.Space.s4).frame(maxWidth: DS.Size.cardMax, alignment: .leading)
        // La cinta sigue hasta el marco del teléfono (detrás de la isla o de la esquina, sin nada encima).
        .background { Color.clear.glassEffect(.regular, in: shape).ignoresSafeArea(.container, edges: edge ? .trailing : []) }
        // Sobre el video, con la letra más grande ya no cabía y empujaba la barra de la ✕ fuera de alcance: crece hasta aquí
        // (VoiceOver la lee completa).
        .dsChromeType()
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var upNextButtons: some View {
        if card.downloading != nil {
            // No hay qué poner todavía: avisar cuando esté, o quedarse viendo los créditos.
            Button(action: notify ?? cancel) {
                Label("Avisarme", systemImage: "bell").lineLimit(1).fixedSize().font(DS.TextRecipe.secondary.font.weight(DS.Weight.strong)).frame(maxWidth: .infinity)
            }
            .dsPrimaryButton()
            Button(action: cancel) {
                Text("Ver créditos").lineLimit(1).fixedSize().font(DS.TextRecipe.secondary.font.weight(DS.Weight.strong)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        } else {
            watchButtons
        }
    }

    @ViewBuilder private var watchButtons: some View {
        Button(action: watchNow) {
            HStack(spacing: DS.Space.s2) {
                if card.secondsLeft > 0 { countdown }
                Text("Ver").lineLimit(1).fixedSize()   // sin cortar: si no cabe, van uno bajo el otro
            }
            .font(DS.TextRecipe.secondary.font.weight(DS.Weight.strong))
            .frame(maxWidth: .infinity)
        }
        .dsPrimaryButton()
        .accessibilityValue(card.secondsLeft > 0 ? Text("Empieza en \(card.secondsLeft) s") : Text(verbatim: ""))
        Button(action: cancel) {
            Text("Ahora no").lineLimit(1).fixedSize().font(DS.TextRecipe.secondary.font.weight(DS.Weight.strong)).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
    }

    /// El anillo que se llena hasta que empieza solo, con los segundos dentro.
    private var countdown: some View {
        let progress = total > 0 ? 1 - Double(card.secondsLeft) / total : 1
        return ZStack {
            Circle().stroke(DS.onPrimary.opacity(DesignTokens.Opacity.scrim), lineWidth: DS.PlayerPanel.ringWidth)
            Circle().trim(from: 0, to: progress).stroke(DS.onPrimary, style: StrokeStyle(lineWidth: DS.PlayerPanel.ringWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(DS.Motion.base(reduceMotion), value: card.secondsLeft)   // respeta «Reducir movimiento»
            Text(verbatim: "\(card.secondsLeft)").recipe(.badge, color: DS.onPrimary).monospacedDigit()
        }
        .frame(width: DS.PlayerPanel.ring, height: DS.PlayerPanel.ring)
        .accessibilityHidden(true)
    }
}

/// El ícono de un renglón del panel: el símbolo del sistema en su color, sin fondo (como los renglones de Ajustes).
struct PanelIcon: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol).font(DS.TextRecipe.cardTitle.font).foregroundStyle(color)
            .frame(width: DS.PlayerPanel.icon).accessibilityHidden(true)
    }
}

/// Una opción en cápsula (subtítulos, velocidad, tamaño): la elegida en papel con ✓.
struct PanelChip: View {
    let title: Text
    let selected: Bool
    var font: Font = DS.TextRecipe.footnote.font
    /// Un glifo que acompaña al texto (los ánimos de «Decide por mí»); con él, elegirlo no agrega la palomita.
    var symbol: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Space.s1) {
                if let symbol {
                    Image(systemName: symbol).font(font.weight(DS.Weight.strong)).symbolVariant(selected ? .fill : .none)
                } else if selected { Image(systemName: "checkmark").font(DS.TextRecipe.caption.font.weight(DS.Weight.bold)) }
                title.font(font).fontWeight(selected ? DS.Weight.strong : DS.Weight.plain).lineLimit(1)
            }
            .foregroundStyle(selected ? DS.bg : DS.text)   // elegida: en el color del texto, con letra del fondo (blanca en oscuro), como toda selección
            .padding(.horizontal, DS.Space.s2).padding(.vertical, DS.Space.s2)
            // Toma el alto que le da su renglón (`FlowChips`): una cápsula con bandera o ícono ya no mide distinto que sus vecinas.
            .frame(maxHeight: .infinity)
            .background(selected ? DS.text : DS.fill, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Un rótulo de grupo dentro del panel («Tu idioma», «Otros», «Tamaño»).
struct PanelGroupTitle: View {
    let title: LocalizedStringKey
    var body: some View { DSGroupLabel(title: Text(title)).padding(.top, DS.Space.s2) }
}

/// Chips que se acomodan en renglones (los subtítulos de un idioma, las velocidades).
struct FlowChips: Layout {
    var spacing: CGFloat = DS.Space.s2
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            x += size.width + spacing; line = max(line, size.height); widest = max(widest, x - spacing)
        }
        // Todo el ancho que le dan (si se lo dan): así un renglón lleno puede estirarse hasta la orilla (ver `placeSubviews`).
        return CGSize(width: width.isFinite ? width : widest, height: y + line)
    }
    /// Cada renglón da a sus piezas el mismo alto (el de la más alta); la que no crece queda centrada.
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var lines: [[(LayoutSubview, CGSize)]] = [[]]
        var x: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, bounds.minX + x + size.width > bounds.maxX { lines.append([]); x = 0 }
            lines[lines.count - 1].append((view, size)); x += size.width + spacing
        }
        var y = bounds.minY
        for (n, line) in lines.enumerated() {
            let height = line.map(\.1.height).max() ?? 0
            // Un renglón lleno (o el único) se estira a todo lo ancho, repartiendo lo que sobra entre sus piezas: sin hueco a la
            // derecha (antes «Apagados · Español · Inglés · Buscar…» ocupaban tres cuartos y el panel iba de orilla a orilla).
            // El último de varios no se estira: una cápsula sola a todo lo ancho parecería un botón.
            let used = line.map(\.1.width).reduce(0, +) + spacing * CGFloat(max(0, line.count - 1))
            let extra = (lines.count == 1 || n < lines.count - 1) && !line.isEmpty ? max(0, bounds.width - used) / CGFloat(line.count) : 0
            var lineX = bounds.minX
            // Todas las del renglón con su mismo alto (el del más alto): antes una cápsula con bandera medía más que sus vecinas
            // y los bordes de arriba y abajo no coincidían (regla 16, 11 nov 2026).
            for (view, size) in line {
                let width = size.width + extra
                view.place(at: CGPoint(x: lineX, y: y + height / 2), anchor: .leading, proposal: ProposedViewSize(width: width, height: height))
                lineX += width + spacing
            }
            y += height + spacing
        }
    }
}

extension View {
    /// Receta: un aviso de abajo (`Toast`, la pastilla de calificar) en su lugar, a `DS.Toast.gap` de lo que tenga debajo.
    /// `lift`: lo que hay entre la barra de pestañas y el aviso («Viendo en la TV», el pie del mosaico).
    /// Con las barras al costado (el Duo cerrado) no hay barra abajo: el aviso va a `gap` de la orilla segura, sin el hueco
    /// de la barra que ya no está (Fernando, 27 nov 2026: «ya no dejar ese espacio vacío que tienes abajo»).
    @ViewBuilder func dsNoticePlacement(lift: CGFloat = 0) -> some View {
        if WindowMetrics.sideBars {
            padding(.bottom, DS.Toast.gap + lift)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        } else {
            padding(.bottom, DS.Toast.clearance + lift)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(.container, edges: .bottom)
        }
    }
}

/// El aviso de la app (una sola familia): arriba, en vidrio, con su glifo de color, el texto y, si la tiene, una acción
/// («Deshacer», «Ver»). Se va solo; tocarlo lo cierra.
struct Toast: View {
    let tone: DSNotice.Tone
    let title: Text
    var detail: Text?
    var actionTitle: LocalizedStringKey?
    var actionSymbol: String?
    var action: (() -> Void)?
    /// Una segunda salida, solo ícono (gestor ola 3: «Vista hoy · Otra fecha · ↩︎»).
    struct Second { let title: String; let symbol: String; let run: () -> Void }
    var second: Second?
    /// Otro ícono y color que el del tono (el de pasar a la TV: la tele en el color de Orbital).
    var symbol: String?
    var color: Color?
    /// La caja de lo que avisa en lugar del ícono (CD-B: «Pikmin ya está en tu iPhone»).
    var art: URL?
    /// nil: se queda hasta que lo toques o lo deslices (el que te necesita); si no, lo que dure según traiga salida o no.
    var seconds: UInt64?
    let dismiss: () -> Void
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var vSize
    // Letra muy grande: renglones en rectángulo (la cápsula recortaba las puntas del texto); acostado, menos (15 dic 2026).
    private var shape: AnyShape { DS.Toast.shape(bigType: typeSize.isAccessibilitySize) }
    private var titleLines: Int { typeSize.isAccessibilitySize ? (vSize == .compact ? DS.Toast.bigTypeLinesLying : DS.Toast.bigTypeLines) : 2 }
    @State private var inUse = false   // el dedo o el puntero encima: su tiempo no corre (`noticeInUse`)
    /// AV1 (Fernando, 8 nov; como la TV): primero el ícono, luego la cápsula crece desde él con un rebote y al final el texto.
    @State private var iconIn = false
    @State private var grown = false
    @State private var textIn = false
    /// Cuánto se queda según el tono y si trae salida: solo informa, 4 s; con salida, 8 s; si te necesita, hasta que lo toques.
    static func duration(_ tone: DSNotice.Tone, hasAction: Bool) -> UInt64? {
        if hasAction, tone == .warn || tone == .error { return nil }
        return hasAction ? DS.Timing.toastAction : DS.Timing.banner
    }
    static func symbol(_ tone: DSNotice.Tone) -> String {
        switch tone { case .info: "info.circle"; case .success: "checkmark.circle"; case .warn: "exclamationmark.triangle"; case .error: "exclamationmark.circle" }
    }
    static func color(_ tone: DSNotice.Tone) -> Color {
        switch tone { case .info: DS.textMuted; case .success: DS.success; case .warn: DS.warning; case .error: DS.danger }
    }
    /// Lo que hay que hacer (Conectar, Reintentar) va en la cápsula clara; lo opcional (Otra, Ver, Deshacer), en la gris.
    private var prominent: Bool { tone == .warn || tone == .error }
    /// Algo tuyo que acaba de llegar, con su caja (JD-A): su salida va en el color de Orbital.
    private var celebrates: Bool { tone == .success && art != nil }

    var body: some View {
        // Una píldora (como los avisos de iOS): el ícono en su tono, lo que pasó y su dato, y a la derecha la salida en su cápsula
        // (sin «›»: la flecha es para ir a otra pantalla).
        HStack(spacing: DS.Space.s2) {
            Group {
                if typeSize.isAccessibilitySize { EmptyView() } else if let art {   // letra muy grande: sin ícono ni dato, como DSToastPill
                    RemoteImage(url: art, maxPoints: DS.Toast.art) { phase in
                        if case .success(let image) = phase { image.resizable().scaledToFit() } else { DS.fillStrong }
                    }
                    .frame(width: DS.Toast.art, height: DS.Toast.art)
                    .clipShape(.rect(cornerRadius: DS.Radius.xs, style: .continuous))
                } else {
                    Image(systemName: symbol ?? Self.symbol(tone)).font(DS.TextRecipe.body.font.weight(DS.Weight.strong)).foregroundStyle(color ?? Self.color(tone))
                }
            }
            .scaleEffect(iconIn ? 1 : DS.Toast.iconStart)
            VStack(alignment: .leading, spacing: 0) {
                // El título y el dato, en dos renglones si hace falta: en un iPhone angosto, o junto al panel abierto, se cortaba
                // justo lo que importa («Subtítulos ajustados a tu…», 7 dic 2026).
                title.recipe(.footnote, color: DS.text).fontWeight(DS.Weight.strong).lineLimit(titleLines).minimumScaleFactor(DS.Size.statScale).fixedSize(horizontal: false, vertical: true)
                if let detail, !typeSize.isAccessibilitySize { detail.recipe(.caption).lineLimit(2).minimumScaleFactor(DS.Size.statScale).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(textIn ? 1 : 0).offset(x: textIn ? 0 : DS.Toast.textSlide)
            if let actionTitle, let action {
                let button = Button { action(); dismiss() } label: {
                    HStack(spacing: DS.Space.s1) {
                        if let actionSymbol { Image(systemName: actionSymbol).font(DS.TextRecipe.caption.font.weight(DS.Weight.bold)) }
                        Text(actionTitle).fontWeight(DS.Weight.strong)
                    }
                    .font(DS.TextRecipe.footnote.font)
                }
                Group {
                    // El principal sólido o el secundario de siempre (antes una cápsula pintada a mano, D9).
                    // JD-A (Fernando, 3 dic 2026): lo que ya es tuyo (un juego que terminó de bajar, con su caja) lleva la salida
                    // en el color de Orbital: «Jugar» es la voz de la app, no un «Ver» más.
                    if celebrates { button.dsPrimaryButton() }
                    else if prominent { button.dsPrimaryButton(shape: .capsule) } else { button.dsSecondaryButton() }
                }
                .fixedSize()
                .opacity(textIn ? 1 : 0)
            }
            if let second {
                Button { second.run(); dismiss() } label: {
                    Image(systemName: second.symbol).font(DS.TextRecipe.footnote.font.weight(DS.Weight.strong))
                        .frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(DS.text)
                .accessibilityLabel(Text(verbatim: second.title))
                .accessibilityIdentifier("toast-second")
                .opacity(textIn ? 1 : 0)
            }
        }
        // Más aire por dentro (antes el texto y «Cambiar» casi tocaban el borde).
        .padding(.leading, DS.Space.s4).padding(.trailing, action == nil ? DS.Space.s4 : DS.Space.s2).padding(.vertical, DS.Space.s2)
        .glassEffect(.regular, in: shape)
        .overlay { if prominent { shape.stroke(Self.color(tone).opacity(DS.Toast.toneStroke), lineWidth: DS.Toast.strokeWidth * 2).clipShape(shape) } }   // el borde por dentro
        // La cápsula sale del ícono: se descubre de izquierda a derecha y, al llegar, rebota un poco.
        .mask(alignment: .leading) {
            GeometryReader { geo in shape.frame(width: grown ? geo.size.width : min(geo.size.width, geo.size.height)) }
        }
        .scaleEffect(grown ? 1 : DS.Toast.growStart, anchor: .leading)
        .contentShape(shape)
        .onTapGesture(perform: dismiss)
        .task {
            if reduceMotion { iconIn = true; grown = true; textIn = true; return }
            withAnimation(DS.Motion.toastPop) { iconIn = true }
            _ = await Task.nap(for: DS.Toast.growAfter)
            withAnimation(DS.Motion.toastGrow) { grown = true }
            _ = await Task.nap(for: DS.Toast.textAfter)
            withAnimation(DS.Motion.enter(reduceMotion)) { textIn = true }
        }
        // Deslizarlo hacia arriba o hacia abajo lo quita (el que te necesita no se va solo).
        .gesture(DragGesture(minimumDistance: DS.Toast.swipe).onEnded { if abs($0.translation.height) >= DS.Toast.swipe { dismiss() } })
        .noticeWidth()   // angosto en el iPad y la Mac; en el Duo abierto, en la mitad derecha
        // Con VoiceOver se anuncia y no se va solo (si no, la salida desaparecía antes de poder llegar a ella); si se apaga, vuelve
        // a correr su tiempo. Con el dedo o el puntero encima, tampoco corre.
        .noticeInUse { inUse = $0 }
        .task(id: "\(voiceOver)|\(inUse)") {
            if voiceOver { UIAccessibility.post(notification: .layoutChanged, argument: nil); return }
            guard !inUse, let seconds else { return }
            _ = await Task.nap(nanoseconds: seconds); if !Task.isCancelled { dismiss() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Cerrar"), dismiss)
    }
}

/// Reproducir o pausar: el botón grande del centro, el único con círculo (de vidrio), entre ±10.
struct PlayPauseButton: View {
    let playing: Bool
    /// Cargando (abrir, buscar versión, volver a la app, llenar el búfer): la animación de carga vive dentro del botón, en su lugar.
    var loading = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                // La luna recorre la orilla del botón (antes un anillo más chico adentro: se veía como un disco gris raro).
                if loading { DSLoader(size: DS.PlayerPanel.playButton - DS.Loader.buttonInset * 2, showsTrack: false) }
                else {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: DS.PlayerPanel.playGlyph, weight: .bold))   // ds-exception: el glifo del botón grande se mide con el botón, no con Dynamic Type
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(DS.text)
                }
            }
            .frame(width: DS.PlayerPanel.playButton, height: DS.PlayerPanel.playButton)
            .glassEffect(.regular.interactive(), in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(loading ? Text("Cargando") : playing ? Text("Pausa") : Text("Seguir viendo"))
    }
}

/// La barra de avance (la misma en vertical y en horizontal), a todo lo ancho: delgada con un punto chico mientras miras, gruesa
/// mientras la arrastras, con una burbuja encima que dice a qué minuto vas y cuánto saltas. Dos rayitas tenues marcan dónde
/// termina la intro y dónde empiezan los créditos (desde ahí el episodio cuenta como visto); al arrastrar, los tramos se aclaran.
/// Los sustos (Where's The Jump) son puntos sobre la misma línea, como los capítulos de YouTube: rojo fuerte, ámbar leve, gris
/// los que ya pasaron. Al arrastrar cerca de uno, la burbuja dice cuál es (sin vibrar: estás viendo una película).
struct PlayerScrubBar: View {
    let value: Double
    let duration: Double
    /// Los tramos marcados (intro, resumen, créditos), en segundos.
    var marks: [ClosedRange<Double>] = []
    /// Las rayitas fijas: el fin de la intro y el inicio de los créditos (segundos).
    var ticks: [Double] = []
    /// Los sustos de la película (vacío: no hay mapa o los quitaste en Ajustes).
    var scares: [JumpScare] = []
    /// Cómo se dice un minuto («11:16»).
    var clock: (Double) -> String = { _ in "" }
    /// Buscando arrastrando sobre el video (no sobre la barra): desde dónde. La barra se ve igual que al arrastrarla, con la misma
    /// burbuja en el mismo lugar.
    var previewFrom: Double? = nil
    /// La imagen de un minuto, de lo ya bajado (nil: no hay o ese tramo no está).
    var still: ((Double) async -> CGImage?)? = nil
    let change: (Double) -> Void
    let editing: (Bool) -> Void
    @State private var dragging = false
    @State private var startValue: Double = 0
    @State private var stillImage: CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let x = { (t: Double) in CGFloat(min(max(t / max(duration, 1), 0), 1)) * width }
            let active = dragging || previewFrom != nil
            let track = active ? DS.PlayerPanel.scrubTrackActive : DS.PlayerPanel.scrubTrack
            ZStack(alignment: .leading) {
                Capsule().fill(DS.track).frame(height: track)
                ForEach(active ? marks : [], id: \.self) { mark in
                    Rectangle().fill(DS.textFaint)
                        .frame(width: max(0, x(mark.upperBound) - x(mark.lowerBound)), height: track)
                        .offset(x: x(mark.lowerBound))
                }
                Capsule().fill(DS.brandMoon).frame(width: max(track, x(value)), height: track)
                ForEach(ticks, id: \.self) { tick in
                    Rectangle().fill(DS.textMuted)
                        .frame(width: DS.PlayerPanel.scrubTickWidth, height: track + DS.PlayerPanel.scrubTickReach * 2)
                        .offset(x: x(tick) - DS.PlayerPanel.scrubTickWidth / 2)
                }
                // Los sustos, sobre la línea: crecen con ella al arrastrar; los leves, más chicos.
                ForEach(scares, id: \.time) { scare in
                    let dot = (active ? DS.PlayerPanel.scareDotActive : DS.PlayerPanel.scareDot) * (scare.major ? 1 : DS.PlayerPanel.scareDotMinor)
                    Circle().fill(scare.time <= value ? DS.textFaint : (scare.major ? DS.danger : DS.warning))
                        .frame(width: dot, height: dot).offset(x: x(scare.time) - dot / 2)
                }
                // El punto: dónde vas. Chico mientras miras, más grande mientras lo arrastras.
                let knob = active ? DS.PlayerPanel.scrubKnobActive : DS.PlayerPanel.scrubKnob
                Circle().fill(DS.text).frame(width: knob, height: knob).offset(x: x(value) - knob / 2)
                    .shadow(DS.Elevation.low)
                // Arrastrando: la burbuja arriba de la barra, centrada sobre el dedo (sin salirse de la barra ni tapar los tiempos).
                if active {
                    let delta = value - (previewFrom ?? startValue)
                    DSSeekBubble(time: clock(value), delta: delta, clock: clock, scare: nearest, still: stillImage)
                        .fixedSize()
                        .position(x: min(max(x(value), DS.Gesture.seekBubbleSideMargin), width - DS.Gesture.seekBubbleSideMargin),
                                  y: DS.PlayerPanel.scrubHit / 2 - DS.PlayerPanel.scrubBubbleLift)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .animation(DS.Motion.base(reduceMotion), value: active)
            .frame(width: width, height: DS.PlayerPanel.scrubHit)
            // Ocupa 32 pt (no se mueve nada), pero se toca en 44: la zona sobresale lo mismo arriba y abajo.
            .contentShape(Rectangle().size(width: width, height: DS.Size.touchTarget)
                .offset(y: (DS.PlayerPanel.scrubHit - DS.Size.touchTarget) / 2))
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    if !dragging { startValue = value; dragging = true; editing(true) }
                    change(Double(min(max(g.location.x / max(width, 1), 0), 1)) * duration)
                }
                .onEnded { _ in dragging = false; editing(false) })
        }
        .frame(height: DS.PlayerPanel.scrubHit)
        .dsFeedback(.selection, trigger: dragging)
        // Arrastrando: la imagen de ese minuto, una cada `seekStillStep` s de película. Si ese tramo no está bajado, sin imagen
        // (nunca la de otro minuto); al soltar se borra.
        .task(id: dragging || previewFrom != nil ? Int(value / DS.Gesture.seekStillStep) : -1) {
            guard dragging || previewFrom != nil, let still else { stillImage = nil; return }
            // El motor a veces contesta «todavía no» la primera vez (está leyendo ese tramo): unos intentos más con el dedo puesto.
            for attempt in 0..<DS.Gesture.seekStillTries {
                if attempt > 0 { _ = await Task.nap(for: DS.Gesture.seekStillRetry) }
                guard !Task.isCancelled else { return }
                let image = await still(value)
                guard !Task.isCancelled else { return }
                if image != nil || attempt == 0 { withAnimation(DS.Motion.base(reduceMotion)) { stillImage = image } }
                if image != nil { return }
            }
        }
    }

    /// El susto bajo el punto mientras arrastras: la burbuja lo nombra.
    private var nearest: JumpScare? {
        guard dragging || previewFrom != nil, duration > 0 else { return nil }
        let reach = DS.PlayerPanel.scareReach * duration
        return scares.filter { abs($0.time - value) <= reach }.min { abs($0.time - value) < abs($1.time - value) }
    }
}

/// Un renglón del menú «⋯» del reproductor: el ícono, el nombre y, a la derecha, un dato (el zoom puesto).
struct PlayerMenuRow: View {
    let title: LocalizedStringKey
    let symbol: String
    var detail: Text?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DSRowShape(metrics: .menu) {
                Image(systemName: symbol).font(DS.TextRecipe.secondary.font.weight(DS.Weight.strong)).frame(width: DS.Size.touchTarget / 2)
            } content: {
                Text(title).recipe(.secondary, color: DS.text).lineLimit(1)
            } trailing: { if let detail { detail.recipe(.footnote).lineLimit(1) } }
            .foregroundStyle(DS.text)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
