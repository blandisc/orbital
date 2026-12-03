import SwiftUI
import AVFoundation
import OrbitalCore
import OrbitalModels

/// Gestos del reproductor: bloquear, toques, doble toque, pellizco, arrastres (brillo, volumen, buscar, mover el video) y ×2. (Parte de `PlayerScreen`, separada por responsabilidad.)
extension PlayerScreen {
    // MARK: bloquear

    /// Doble toque: tercio izquierdo −10 s, centro pausa o sigue, tercio derecho +10 s. (Aparte del gesto: la CI lo revisa solo.)
    private func doubleTap(at location: CGPoint, width: CGFloat, _ model: PlayerModel) {
        let third = width * DS.Gesture.edgeShare
        // Si ya venías sumando de ese lado, el doble toque cuenta como dos toques (+20 s).
        if location.x < third { skip(model, forward: false, taps: 2) }
        else if location.x > width - third { skip(model, forward: true, taps: 2) }
        else { userTogglePlay(model); flash(model.snapshot.state == .playing ? "pause.fill" : "play.fill") }
    }

    /// Un toque: sigue sumando en la orilla, cierra los subtítulos rápidos o muestra/esconde los controles.
    private func singleTap(at location: CGPoint, width: CGFloat, _ model: PlayerModel) {
        // Tras un doble toque en una orilla, cada toque sencillo del mismo lado suma otros 10 s (como YouTube).
        if let forward = continuesSkip(at: location, width: width) { skip(model, forward: forward); return }
        // Con los subtítulos rápidos abiertos, tocar el video los cierra (y nada más).
        if dockState.subtitleDock { withAnimation(DS.Motion.base(reduceMotion)) { dockState.subtitleDock = false }; return }
        // Un toque con dos dedos también puede contar como toque: ese no mueve los controles.
        if Date().timeIntervalSince(twoFingerTapAt) < DS.Gesture.twoFingerTapGuard { return }
        singleTapAt = Date()
        // Un toque justo mientras se desvanecen los vuelve a mostrar (no los alterna: «toqué y no salió nada»).
        if !controlsVisible || Date().timeIntervalSince(controlsHiddenAt) < DS.Timing.controlsFadeGrace { controlsVisible = true } else { controlsVisible = false }
        if controlsVisible { scheduleHide() }
    }

    /// Dos dedos: pausa o sigue, y deshace lo que el mismo toque alcanzó a hacer como pellizco o como toque de un dedo.
    private func twoFingerTap(_ model: PlayerModel) {
        // Al soltar un pellizco de verdad, iOS a veces lo cuenta también como toque con dos dedos: el pellizco ya decidió
        // (duró y abrió o cerró los dedos de más, `VideoPinch`), así que el toque no cuenta. Antes se deshacía el zoom y la
        // imagen brincaba de regreso (Fernando, 1 dic 2026: «se vuelve a hacer chica y se vuelve a hacer grande»).
        if let pinch = framing.zoomBeforePinch, Date().timeIntervalSince(pinch.at) < DS.Gesture.pinchTapGuard {
            framing.zoomBeforePinch = nil
            PlayerModel.note("toque con dos dedos ignorado: era el final de un pellizco")
            return
        }
        twoFingerTapAt = Date()
        // Si el mismo toque ya alcanzó a contar como uno de un dedo, se deshace lo que hizo con los controles.
        if Date().timeIntervalSince(singleTapAt) < DS.Gesture.twoFingerTapGuard { controlsVisible.toggle(); singleTapAt = .distantPast }
        userTogglePlay(model)
        flash(model.snapshot.state == .playing ? "pause.fill" : "play.fill")
    }

    // MARK: gestos
    func gestureLayer(_ model: PlayerModel) -> some View {
        GeometryReader { geo in
            // Un solo doble toque en toda la pantalla (también en lo negro de arriba y abajo) y lo que hace depende de dónde:
            // tercio izquierdo −10 s, centro pausa o sigue, tercio derecho +10 s. Antes cada zona tenía su gesto y a veces el
            // toque caía en otra capa.
            Color.clear
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { location in doubleTap(at: location, width: geo.size.width, model) }
            .onTapGesture { location in singleTap(at: location, width: geo.size.width, model) }
            // Tocar con dos dedos, en cualquier parte: pausa o sigue (como en Infuse y en la app TV de Apple).
            .gesture(TwoFingerTap { twoFingerTap(model) })
            .gesture(VideoPinch(changed: { magnification in
                guard landscape else { return }   // parado no hay zoom
                if framing.pinchStartedAt == nil { framing.pinchStartedAt = Date() }
                // El video sigue a los dedos mientras pellizcas (antes no se movía hasta soltar y se sentía trabado), sin pasar
                // de lo que mide lleno ni de lo que mide completo.
                framing.pinchScale = pinchScale(for: magnification)
                // La guía en vivo: qué pasa si sueltas ahora (3 nov 2026: «una pequeña interfaz para que entienda qué está haciendo»).
                let preview = VideoZoom.pinched(magnification: magnification)
                if !framing.pinching || framing.pinchPreview != preview {
                    withAnimation(DS.Motion.base(reduceMotion)) { framing.pinching = true; framing.pinchPreview = preview }
                }
            }, ended: { magnification in
                guard landscape else { return }
                withAnimation(DS.Motion.base(reduceMotion)) { framing.pinching = false; framing.pinchPreview = nil }
                // Abrir los dedos llena la pantalla; cerrarlos vuelve al cuadro completo (como la app TV de Apple).
                let lasted = framing.pinchStartedAt.map { Date().timeIntervalSince($0) } ?? 0
                framing.pinchStartedAt = nil
                #if DEBUG
                framing.lastPinch = magnification   // para las pruebas de interfaz (sale en el renglón «Zoom» del «⋯»)
                #endif
                // No cuentan: un pellizco justo al girar (el agarre), uno instantáneo o uno junto a un toque con dos dedos (pausar):
                // iOS los reporta como si abrieras los dedos y la imagen quedaba agrandada en vertical sin querer.
                guard Date().timeIntervalSince(framing.rotatedAt) > DS.Gesture.pinchAfterRotationGuard,
                      lasted >= DS.Gesture.pinchMinDuration,
                      let target = VideoZoom.pinched(magnification: magnification), target != zoom else { return settlePinch(to: nil) }
                // Si el toque con dos dedos llegó antes que el final del pellizco, el pellizco gana: se regresa la pausa.
                if Date().timeIntervalSince(twoFingerTapAt) < DS.Gesture.pinchTapGuard {
                    twoFingerTapAt = .distantPast; userTogglePlay(model)
                }
                framing.zoomBeforePinch = (zoom, Date())
                // Primero el video termina de crecer (o de encogerse) hasta donde va; luego el motor cambia de modo, ya sin brinco.
                settlePinch(to: target) {
                    setZoom(target, cause: String(format: "pellizco %.2f× en %.2f s", magnification, lasted))
                }
            }))
            .dsFeedback(.impact, trigger: zoom)
            .simultaneousGesture(dragGesture(model, size: geo.size))
            .onChange(of: dragging) { _, now in
                // Un arrastre cancelado (sin `onEnded`): se limpia todo sin buscar ni mover nada. Un momento después, para que
                // un arrastre normal termine primero con `onEnded` (que sí busca) y aquí ya no haya nada que limpiar.
                guard !now else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: DS.Gesture.cancelSettle)
                    guard !dragging, drag.dragAxis != .undecided || drag.seekPreview != nil || portraitDrag != nil else { return }
                    portraitDrag = nil; movingVideo = false
                    drag.dragAxis = .undecided; drag.verticalKind = nil; drag.seekPositionAtDragStart = nil; drag.seekPreview = nil
                    scheduleIndicatorHide()
                    if controlsVisible { scheduleHide() }
                }
            }
            // Dónde empieza el dedo, sin quitarle nada a los demás gestos.
            // Y cuándo lo levantas de verdad: el `onPressingChanged` de la pulsación larga avisa «ya no» en cuanto la reconoce
            // (no al soltar), y el ×2 se prendía y se apagaba casi a la vez.
            .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { value in
                if drag.touchStartX == nil { drag.touchStartX = value.startLocation.x; drag.touchStartY = value.startLocation.y }
                if drag.fastForwardHolding { fastForwardDrag(translationY: value.translation.height, screenHeight: geo.size.height, model: model) }
            }.onEnded { _ in drag.touchStartX = nil; drag.touchStartY = nil; releaseFastForward(model) })
            // ×2: casi al instante. Hacia abajo se fija (vibra); hacia arriba se quita al momento.
            // Simultánea: como gesto normal competía con los dobles toques de las orillas y casi nunca ganaba.
            // En cualquier lugar de la pantalla, no solo la mitad derecha (Fernando, 3 nov 2026: «que se pueda picar desde el
            // lado izquierdo, derecho, desde cualquier lugar»).
            .simultaneousGesture(LongPressGesture(minimumDuration: DS.Timing.fastForwardStart, maximumDistance: DS.Gesture.axisThreshold)   // soltar-no-toca: no es botón
                .onEnded { _ in holdFastForward(model) })
            .dsFeedback(.impact, trigger: drag.isFastForwarding)
            .dsFeedback(.impact(weight: .light), trigger: skipHaptic)
            .dsFeedback(.impact(weight: .heavy), trigger: skipEdgeHaptic)
            .dsFeedback(.success, trigger: drag.fastForwardLocked)
            // La Mac (puntero): mover el ratón sobre el video muestra los controles, como en cualquier reproductor de la Mac
            // (antes había que hacer clic). Esconder el puntero (`pointerVisibility`) no existe en una app de iPad.
            .onContinuousHover { phase in if case .active = phase { pointerMoved() } }
        }
        .accessibilityHidden(true)
    }

    /// La Mac: el puntero se movió sobre el video. Muestra los controles y vuelve a contar para esconderlos.
    private func pointerMoved() {
        guard ThisDevice.isMac, !padlock.locked, !dockState.subtitleDock else { return }
        if !controlsVisible { withAnimation(DS.Motion.base(reduceMotion)) { controlsVisible = true } }
        scheduleHide()
    }

    /// Brillo (mitad izquierda), volumen (mitad derecha) o buscar (cualquier zona), según el eje que gane los
    /// primeros puntos del arrastre. Mientras tanto no se toca si se muestran o se esconden los controles (ni a
    /// medias ni de golpe): el reloj que los esconde solo se reanuda al soltar.
    func dragGesture(_ model: PlayerModel, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: DS.Gesture.axisThreshold)
            // Vuelve a false sola si iOS cancela el arrastre (otro gesto, una llamada, el centro de control): ahí `onEnded`
            // no llega y la burbuja de buscar se quedaba pegada en pantalla. Ver `.onChange(of: dragging)`.
            .updating($dragging) { _, state, _ in state = true }
            .onChanged { value in
                // Con el ×2 puesto, deslizar fija o quita: ni brillo, ni volumen, ni mover el video (aunque el dedo
                // haya empezado en la agarradera). Si el video ya se había movido, se deshace.
                if drag.fastForwardOwnsTouch { cancelVideoMove(); return }
                let dx = Double(value.translation.width), dy = Double(value.translation.height)
                if drag.dragAxis == .undecided {
                    hideTask?.cancel()
                    drag.dragAxis = PlayerGestures.dominantAxis(dx: dx, dy: dy)
                    switch drag.dragAxis {
                    // En vertical: arrastrar sobre el video es brillo (izquierda) o volumen (derecha), como en horizontal y en
                    // Infuse; desde la agarradera de abajo o lo negro de fuera, mueve el video (antes todo arrastre lo movía y
                    // se perdían el brillo y el volumen).
                    // Con un panel abierto (Episodios, Audio y subtítulos) el video no se mueve: el panel cuelga de él y se movía
                    // al arrastrar entre las pastillas de temporada.
                    case .vertical where !dockState.subtitleDock && (!landscape && ipod == nil
                                          && !videoRect(in: size).insetBy(dx: 0, dy: -DS.PlayerPanel.handleReach).contains(value.startLocation)
                                          || startsOnHandle(value.startLocation, size: size)):
                        movingVideo = true
                        portraitAtDragStart = Self.resolvedCenter(openingCenter, in: size, aspect: portraitAspect)   // en vertical, arrastrar arriba o abajo mueve el video
                        controlsVisible = true                 // se mueve a la altura de los controles (sin ellos va al centro)
                    case .vertical:
                        // En la Mac no hay brillo ni volumen con el dedo: arrastrar con el mouse los activaba sin querer.
                        guard ThisDevice.hasTouchScreenControls else { break }
                        let kind = PlayerGestures.verticalGesture(startX: Double(value.startLocation.x), screenWidth: Double(size.width))
                        drag.verticalKind = kind
                        if kind == .brightness { drag.brightnessAtDragStart = ScreenBrightness.value }
                        else { drag.volumeAtDragStart = Double(AVAudioSession.sharedInstance().outputVolume); systemVolume.reset() }
                    // Buscar arrastrando sobre el video ya no existe (29 oct: se buscaba sin querer al tocar cualquier lado, en los dos
                    // sentidos): adelante y atrás solo desde la barra de avance (o ±10). Únicamente el iPod, que no tiene barra, lo conserva.
                    case .horizontal where ipod != nil:
                        drag.seekPositionAtDragStart = model.snapshot.position
                    case .horizontal, .undecided: break
                    }
                }
                switch drag.dragAxis {
                case .vertical where movingVideo:
                    // Libre, entre lo más arriba y lo más abajo que puede ir.
                    let limits = Self.portraitLimits(in: size, aspect: portraitAspect)
                    portraitDrag = min(max(portraitAtDragStart + dy / Double(size.height), limits.lowerBound), limits.upperBound)
                case .vertical:
                    guard let kind = drag.verticalKind else { return }
                    let start = kind == .brightness ? drag.brightnessAtDragStart : drag.volumeAtDragStart
                    // El recorrido completo es el alto del video (antes, toda la pantalla: en vertical subía «un pedacito»).
                    let travel = PlayerGestures.verticalTravel(videoHeight: Double(videoRect(in: size).height), screenHeight: Double(size.height),
                                                               share: DS.Gesture.verticalTravelShare, minimum: DS.Gesture.verticalTravelMin)
                    let value2 = PlayerGestures.verticalValue(start: start, dragHeight: dy, travel: travel)
                    if kind == .brightness { ScreenBrightness.value = value2 } else { systemVolume.set(Float(value2)) }
                    drag.indicator = (kind, kind == .brightness ? "sun.max.fill" : "speaker.wave.2.fill", value2)
                    if !drag.indicatorVisible { drag.indicatorHideTask?.cancel(); withAnimation(DS.Motion.base(reduceMotion)) { drag.indicatorVisible = true } }
                case .horizontal:
                    guard let start = drag.seekPositionAtDragStart else { return }   // solo el iPod (ver arriba)
                    drag.seekPreview = PlayerGestures.seekTarget(startPosition: start, duration: model.snapshot.duration, dragWidth: dx, screenWidth: Double(size.width))
                    if let target = drag.seekPreview { model.scrub(to: target) }
                case .undecided: break
                }
            }
            .onEnded { _ in
                // El ×2 se quedó con el toque: no se confirma el movimiento del video.
                if drag.fastForwardOwnsTouch { cancelVideoMove(); drag.dragAxis = .undecided; drag.verticalKind = nil; drag.seekPositionAtDragStart = nil; drag.seekPreview = nil; return }
                // Se queda donde lo sueltas (sin imanes).
                if let moved = portraitDrag { withAnimation(DS.Motion.base(reduceMotion)) { portraitCenter = moved; portraitDrag = nil; movingVideo = false } }
                movingVideo = false
                if drag.dragAxis == .horizontal, let target = drag.seekPreview { pendingSeek = target; Task { await model.seek(to: target) } }
                drag.dragAxis = .undecided; drag.verticalKind = nil; drag.seekPositionAtDragStart = nil; drag.seekPreview = nil
                scheduleIndicatorHide()
                if controlsVisible { scheduleHide() }
            }
    }

    @ViewBuilder var gestureOverlays: some View {
        if drag.indicatorVisible, let indicator = drag.indicator {
            // Antes iba centrado en toda la pantalla: en vertical caía debajo del video, encima de la barra de avance, y en
            // horizontal casi la tocaba. Ahora: en vertical, a media altura del video y de su tamaño; en horizontal, entre la
            // barra de arriba y la de avance.
            GeometryReader { geo in
                let place = indicatorPlacement(in: geo.size)
                HStack {
                    if indicator.kind == .brightness { DSGestureIndicator(symbol: indicator.symbol, value: indicator.value, barHeight: place.bar); Spacer() }
                    else { Spacer(); DSGestureIndicator(symbol: indicator.symbol, value: indicator.value, barHeight: place.bar) }
                }
                .padding(.horizontal, landscape ? DS.Gesture.indicatorInsetLandscape : DS.Gesture.indicatorInsetPortrait)
                .frame(width: geo.size.width)
                .position(x: geo.size.width / 2, y: place.y)
            }
            .transition(.opacity)
            .allowsHitTesting(false)
        }
        // Buscar arrastrando sobre el video: la burbuja es la misma de la barra (los controles se ven mientras arrastras). Solo el
        // iPod, que no tiene esa barra, usa la suya.
        if ipod != nil, drag.dragAxis == .horizontal, let target = drag.seekPreview, let start = drag.seekPositionAtDragStart {
            seekBubble(target: target, start: start)
        }
        // Los avisos de texto de arriba comparten un solo lugar y salen de uno en uno (`PlayerTopNotice`): antes cada uno se
        // pintaba por su lado y al pellizcar «Suelta para llenar la pantalla» chocaba con el de subtítulos o el de la versión
        // (Fernando, 23 nov 2026). Cada uno conserva su forma; solo se decide cuál se ve.
        switch topNotice {
        case .notice(let notice)?:
            noticeSlot(
                Toast(tone: notice.tone, title: Text(verbatim: notice.title), detail: notice.detail.map { Text(verbatim: $0) },
                      actionTitle: notice.switchTitle.map { LocalizedStringKey($0) } ?? (notice.showsDownloads ? "Ver" : notice.opensNotificationSettings ? "Ajustes"
                        : notice.opensVersion ? "Versión" : nil),
                      action: notice.switchTo.map { index in { Task { await holder.model.switchSource(to: index) } } }
                        ?? (notice.showsDownloads ? { Task { await close(); env.openTab = AppEnvironment.downloadsTab } }
                            : notice.opensNotificationSettings ? { DebridRequestNotifier.openSystemSettings() }
                            : notice.opensVersion ? { openDock(version: true) } : nil),
                      seconds: Toast.duration(notice.tone, hasAction: notice.hasAction) ?? DS.Timing.toastAction,
                      dismiss: { withAnimation(DS.Motion.base(reduceMotion)) { if notices.notice?.id == notice.id { notices.notice = nil } } })
                    .id(notice.id),
                // En horizontal, bajo la barra de arriba con aire (antes quedaba pegado a ella).
                top: DS.Space.s16 + DS.Space.s4)
            .transition(.move(edge: landscape || ipod != nil ? .top : .bottom).combined(with: .opacity))
        case .pinch?:
            // Mientras pellizcas: qué pasa si sueltas ahora, o hacia dónde mover los dedos.
            if let target = framing.pinchPreview, target != zoom {
                topPill(target == .fill ? "Suelta para llenar la pantalla" : "Suelta para verla completa")
            } else {
                topPill(zoom == .fit ? "Abre los dedos para llenar la pantalla" : "Cierra los dedos para verla completa")
            }
        case .zoom(let shown)?:
            // Los avisos de texto, todos en el mismo lugar (arriba, como el de subtítulos); antes el del zoom en vertical salía al
            // centro del video. Al centro del video solo van los glifos de los gestos.
            topPill(LocalizedStringKey(shown.title), detail: Text(LocalizedStringKey(shown.explanation)))
        case .subtitle(let text)?:
            topPill(LocalizedStringKey(text))
        case .framed?:
            topPill("Orbital ajustó la imagen", detail: Text("Este video traía franjas negras a los lados"))
        case nil:
            EmptyView()
        }
        if let flashSymbol = notices.flashSymbol, !controlsVisible {
            // Al centro del video (donde va el botón grande), no de la pantalla: en vertical quedaba debajo de la imagen.
            GeometryReader { geo in
                let rect = videoRect(in: geo.size)
                Image(systemName: flashSymbol).font(DS.TextRecipe.display.font).foregroundStyle(DS.text)
                    .frame(width: DS.Size.touchTarget * 2, height: DS.Size.touchTarget * 2)
                    .glassEffect(.regular, in: Circle())
                    .position(x: rect.midX, y: rect.midY)
            }
            .transition(.scale.combined(with: .opacity)).allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    /// La burbuja de buscar, justo encima de la barra de avance, en la x del tiempo destino (sin salirse de los bordes).
    func seekBubble(target: Double, start: Double) -> some View {
        let delta = target - start
        let duration = max(holder.model.snapshot.duration, 1)
        return GeometryReader { geo in
            let fraction = CGFloat(max(0, min(1, target / duration)))
            let rawX = DS.Space.gutter + (geo.size.width - DS.Space.gutter * 2) * fraction
            let x = min(max(rawX, DS.Gesture.seekBubbleSideMargin), geo.size.width - DS.Gesture.seekBubbleSideMargin)
            let y = geo.size.height - DS.Gesture.seekBubbleBottomInset   // solo el iPod: sobre su rueda
            DSSeekBubble(time: clock(target), delta: delta, clock: clock)
                .position(x: x, y: y)
        }
        .transition(.opacity).allowsHitTesting(false)
    }

    /// El volumen cambió fuera del arrastre (los botones del iPhone, unos audífonos): el mismo indicador que al deslizar, porque
    /// encima del video iOS no enseña el suyo. Mientras arrastras ya se ve (y es ese mismo cambio).
    func showHardwareVolume(_ level: Float) {
        guard drag.verticalKind != .volume, ThisDevice.hasTouchScreenControls else { return }
        drag.indicator = (.volume, "speaker.wave.2.fill", Double(level))
        if !drag.indicatorVisible { drag.indicatorHideTask?.cancel(); withAnimation(DS.Motion.base(reduceMotion)) { drag.indicatorVisible = true } }
        scheduleIndicatorHide()
    }

    func scheduleIndicatorHide() {
        drag.indicatorHideTask?.cancel()
        drag.indicatorHideTask = Task {
            try? await Task.sleep(nanoseconds: DS.Timing.gestureIndicatorHold)
            guard !Task.isCancelled else { return }
            withAnimation(DS.Motion.base(reduceMotion)) { drag.indicatorVisible = false }
        }
    }

    /// El aviso «2×» se ve mientras mantienes el dedo; fijo, `DS.Timing.fastForwardNoticeFor` al soltar y luego solo con los
    /// controles (PO-A, 3 dic 2026). Bloqueada la pantalla, no.
    var speedPillVisible: Bool {
        drag.isFastForwarding && (drag.fastForwardHolding || drag.fastForwardLinger || controlsVisible) && !padlock.locked
    }

    /// PO-A: arriba, sobre la imagen, en el mismo lugar de pie, acostado y en el Duo. De pie, al borde de arriba del video
    /// (antes iba al pie de la pantalla, lejos de la imagen); acostado, a la altura de la hilera de ✕ (en el hueco entre los
    /// botones). En el Duo abierto y acostado, al centro de la mitad derecha: nunca sobre el pliegue.
    var speedPill: some View {
        GeometryReader { geo in
            Button { if !drag.fastForwardHolding { endFastForward(holder.model, force: true) } } label: {
                DSSpeedPill(locked: drag.fastForwardLocked, progress: fastForwardProgress, holding: drag.fastForwardHolding,
                            unlocks: drag.fastForwardLockedAtStart)
            }
            .buttonStyle(.plain)
            .frame(minHeight: DS.Size.touchTarget)
            .position(speedPillCenter(in: geo))
        }
    }

    /// El centro del aviso, en coordenadas locales. De pie, al borde de arriba del video; acostado, en la hilera de ✕ (en el
    /// hueco al centro). En el Duo abierto y acostado, al centro de la mitad derecha y bajo esa hilera: ahí arriba están los
    /// botones (en la primera prueba los tapaba).
    func speedPillCenter(in geo: GeometryProxy) -> CGPoint {
        let row = DS.Gesture.fastForwardPillTopInset + DS.Size.touchTarget / 2
        if let halves = WindowMetrics.halves, halves.first.maxX < halves.second.minX {
            return CGPoint(x: halves.second.midX - geo.frame(in: .global).minX, y: row + DS.Size.touchTarget + DS.Space.s6)
        }
        guard !landscape else { return CGPoint(x: geo.size.width / 2, y: row) }
        return CGPoint(x: geo.size.width / 2, y: videoRect(in: geo.size).minY + DS.Space.s2 + DS.Size.touchTarget / 2)
    }

    /// Al fijarlo o al soltar ya fijo: el aviso se queda un par de segundos y se va solo.
    func lingerSpeedPill() {
        drag.fastForwardLingerTask?.cancel()
        drag.fastForwardLinger = true
        drag.fastForwardLingerTask = Task {
            try? await Task.sleep(for: DS.Timing.fastForwardNoticeFor)
            guard !Task.isCancelled else { return }
            withAnimation(DS.Motion.base(reduceMotion)) { drag.fastForwardLinger = false }
        }
    }

    /// El arrastre del video en vertical no se queda con el toque del ×2.
    func cancelVideoMove() {
        portraitDrag = nil
        movingVideo = false
        if drag.dragAxis == .vertical { drag.dragAxis = .undecided; drag.verticalKind = nil }
    }

    /// ×2 como TikTok: mantener el dedo lo pone mientras dure. Hacia abajo se fija; hacia arriba vuelve a la velocidad previa.
    func holdFastForward(_ model: PlayerModel) {
        if movingVideo { cancelVideoMove() }
        // Mientras carga (al abrir, al saltar o cargando de nuevo) no hay ×2 (Fernando, 6 nov): no hay qué adelantar.
        guard drag.dragAxis == .undecided, model.phase == .playing, model.snapshot.state == .playing || model.snapshot.state == .paused else { return }
        drag.fastForwardOwnsTouch = true
        drag.fastForwardHolding = true
        drag.fastForwardLockedAtStart = drag.fastForwardLocked
        drag.fastForwardToggledThisHold = false
        drag.fastForwardLingerTask?.cancel()
        fastForwardProgress = 0
        hideTask?.cancel()
        // En vertical la pantalla queda limpia mientras el dedo sigue puesto.
        if !landscape {
            withAnimation(DS.Motion.base(reduceMotion)) { controlsVisible = false }
        }
        guard !drag.isFastForwarding else { return }   // ya iba fijo: mantener solo deja deslizar para quitarlo
        rateBeforeFastForward = model.rate
        withAnimation(DS.Motion.base(reduceMotion)) { drag.isFastForwarding = true }
        AccessibilityNotification.Announcement("Velocidad 2×").post()
        Task { await model.setRate(PlaybackRules.fastForwardRate) }
    }

    /// Hacia abajo llena el anillo y, al completar la distancia, fija el ×2 (vibra). Hacia arriba lo quita al momento.
    /// La distancia hacia abajo se acorta si el dedo empezó cerca del borde, pero no baja de `fastForwardLockDragMin`.
    func fastForwardDrag(translationY: CGFloat, screenHeight: CGFloat, model: PlayerModel) {
        guard drag.fastForwardHolding else { return }
        let down = max(0, translationY)
        let up = max(0, -translationY)
        // Ya iba fijo: el anillo se vacía al subir (el mismo lenguaje que fijar, al revés).
        if drag.fastForwardLockedAtStart { fastForwardProgress = Double(min(1, up / DS.Gesture.fastForwardLockDrag)) }
        if up >= DS.Gesture.fastForwardLockDrag {
            drag.fastForwardHolding = false
            fastForwardProgress = 0
            endFastForward(model, force: true)
            return
        }
        guard !drag.fastForwardLockedAtStart else { return }   // ya iba fijo: bajar no cambia nada
        let room = max(0, screenHeight - (drag.touchStartY ?? 0))
        let distance = CGFloat(PlayerGestures.fastForwardLockDistance(
            roomBelow: Double(room), preferred: Double(DS.Gesture.fastForwardLockDrag), minimum: Double(DS.Gesture.fastForwardLockDragMin)))
        guard distance > 0 else { return }
        fastForwardProgress = Double(min(1, down / distance))
        guard down >= distance, !drag.fastForwardToggledThisHold else { return }
        drag.fastForwardToggledThisHold = true
        withAnimation(DS.Motion.base(reduceMotion)) { drag.fastForwardLocked = true }
        AccessibilityNotification.Announcement("Velocidad 2×, fija").post()
    }

    /// Al soltar: si quedó fijo sigue en ×2 (y la píldora se va con los controles); si no, vuelve a la velocidad de antes.
    func releaseFastForward(_ model: PlayerModel) {
        let wasHolding = drag.fastForwardHolding
        drag.fastForwardHolding = false
        drag.fastForwardOwnsTouch = false
        fastForwardProgress = 0
        if wasHolding, !drag.fastForwardLocked { endFastForward(model, force: true) }
        // Fijo: el aviso se queda un par de segundos y se va; los controles no vuelven solos (de pie quedaron escondidos).
        if wasHolding, drag.fastForwardLocked { lingerSpeedPill() }
        if controlsVisible { scheduleHide() }
    }

    func endFastForward(_ model: PlayerModel, force: Bool = false) {
        guard drag.isFastForwarding, force || !drag.fastForwardLocked else { return }
        drag.fastForwardLingerTask?.cancel()
        withAnimation(DS.Motion.base(reduceMotion)) {
            drag.isFastForwarding = false; drag.fastForwardLocked = false; drag.fastForwardLinger = false
        }
        AccessibilityNotification.Announcement("Velocidad normal").post()
        fastForwardProgress = 0
        Task { await model.setRate(rateBeforeFastForward) }
    }

    #if DEBUG
    /// Para `-demo-gesture`: pone el indicador a medio camino sin tocar la pantalla, para capturarlo en el simulador.
    /// `fastforward-locked` deja el ×2 fijo, con la píldora y los controles a la vista.
    func simulateGesture(_ kind: String, model: PlayerModel) {
        switch kind {
        case "brightness": drag.verticalKind = .brightness; drag.indicator = (.brightness, "sun.max.fill", 0.65); drag.indicatorVisible = true
        case "volume": drag.verticalKind = .volume; drag.indicator = (.volume, "speaker.wave.2.fill", 0.4); drag.indicatorVisible = true
        case "seek": drag.dragAxis = .horizontal; drag.seekPositionAtDragStart = model.snapshot.position; drag.seekPreview = model.snapshot.position + 80
        case "fastforward": holdFastForward(model)
        case "controls": hideTask?.cancel(); controlsVisible = true
        case "skip": skip(model, forward: true); skip(model, forward: true); skip(model, forward: true); skipChainTask?.cancel()
        case "fastforward-padlock.locked":
            hideTask?.cancel()
            rateBeforeFastForward = model.rate
            drag.fastForwardLocked = true
            drag.fastForwardHolding = false
            drag.fastForwardOwnsTouch = false
            drag.fastForwardLockedAtStart = true
            fastForwardProgress = 0
            withAnimation(DS.Motion.base(reduceMotion)) { drag.isFastForwarding = true; controlsVisible = true }
            Task { await model.setRate(PlaybackRules.fastForwardRate) }
        case "fastforward-linger":
            // Recién fijado y soltado, sin controles: el aviso solo, como queda los dos segundos (PO-A).
            hideTask?.cancel()
            rateBeforeFastForward = model.rate
            drag.fastForwardLocked = true
            drag.fastForwardLockedAtStart = true
            withAnimation(DS.Motion.base(reduceMotion)) { drag.isFastForwarding = true; controlsVisible = false }
            lingerSpeedPill()
            Task { await model.setRate(PlaybackRules.fastForwardRate) }
        default: break
        }
    }
    #endif

    func pulse() { controlsVisible = true; scheduleHide() }

    /// Cuánto crece el video con el pellizco en curso: de su tamaño completo a lo que mide lleno (horizontal). También se
    /// corre hacia el centro de la pantalla, porque «Completa» va centrada en lo que dejan libre la isla y el indicador de inicio
    /// y «Llenar», en la pantalla entera: así, al soltar, la imagen ya está justo donde el motor la deja.
    func pinchScale(for magnification: Double) -> CGFloat {
        let full = fillScale
        let scale = zoom == .fit ? min(max(magnification, 1), full) : min(max(magnification, 1 / full), 1)
        framing.pinchShift = pinchShift(at: scale)
        return scale
    }

    /// Lo que crece la imagen al pasar de «Completa» a «Llenar»: el cuadro del archivo, del tamaño en que se ve completo (en lo
    /// libre, o en la forma de la imagen de verdad si trae rayas pintadas) al que tiene llenando la pantalla.
    var fillScale: CGFloat {
        let aspect = holder.engine.videoAspect ?? knownAspect ?? Double(DS.Poster.stillAspect)
        guard layoutSize.width > 0, layoutSize.height > 0, aspect > 0, !dockState.subtitleDock else {
            let screen = layoutSize.height > 0 ? Double(layoutSize.width / layoutSize.height) : aspect
            return CGFloat(max(screen / aspect, aspect / screen))
        }
        let fit = fitRect.size, screen = Double(layoutSize.width / layoutSize.height)
        // Con rayas pintadas el motor llena la forma de la imagen de verdad: el cuadro del archivo mide su alto por su proporción.
        let shownWidth = pictureAspect != nil ? Double(fit.height) * aspect : min(Double(fit.width), Double(fit.height) * aspect)
        let filledWidth = screen > aspect ? Double(layoutSize.width) : Double(layoutSize.height) * aspect
        return CGFloat(max(filledWidth / max(shownWidth, 1), 1))
    }

    /// Dónde va «Completa» acostado (el mismo cálculo de `videoRect`).
    private var fitRect: CGRect {
        let inset = Self.windowSafeArea
        let free = CGRect(x: inset.left, y: inset.top, width: max(0, layoutSize.width - inset.left - inset.right),
                          height: max(0, layoutSize.height - inset.top - inset.bottom))
        guard let picture = pictureAspect, picture > 0, free.height > 0 else { return free }
        let width = min(free.width, free.height * picture), height = width / picture
        return CGRect(x: free.midX - width / 2, y: free.midY - height / 2, width: width, height: height)
    }

    /// Lo que se corre el video a media pellizcada: nada en su modo, todo el tramo entre los dos centros al llegar al otro.
    private func pinchShift(at scale: CGFloat) -> CGSize {
        guard !dockState.subtitleDock, layoutSize.width > 0 else { return .zero }
        let fit = fitRect, full = fillScale
        guard full > 1 else { return .zero }
        let dx = layoutSize.width / 2 - fit.midX, dy = layoutSize.height / 2 - fit.midY
        let t = zoom == .fit ? (scale - 1) / (full - 1) : -(1 - scale) / (1 - 1 / full)
        return CGSize(width: dx * t, height: dy * t)
    }

    /// Al soltar: el video llega animado al tamaño y al lugar del modo que queda (o regresa, si no cambió) y entonces `then`
    /// cambia el modo, en el mismo cuadro en que se quitan la escala y el corrimiento (la capa ya no se anima: `VideoZoom`).
    func settlePinch(to target: VideoZoom?, then: @escaping () -> Void = {}) {
        let end: CGFloat = switch (zoom, target) {
        case (.fit, .fill?): fillScale
        case (.fill, .fit?): 1 / fillScale
        default: 1
        }
        withAnimation(DS.Motion.base(reduceMotion)) { framing.pinchScale = end; framing.pinchShift = pinchShift(at: end) } completion: {
            var still = Transaction(); still.disablesAnimations = true
            withTransaction(still) {
                then()
                framing.pinchScale = nil
                framing.pinchShift = .zero
            }
        }
    }

    /// Cambia el zoom (botón o pellizco), lo recuerda para la próxima vez y avisa un momento cuál quedó. Solo en horizontal.
    func setZoom(_ target: VideoZoom, cause: String = "menú") {
        guard landscape else { return }
        PlayerModel.note("zoom \(landscape ? "horizontal" : "vertical") → \(target.rawValue) (\(cause))")
        let queueToast = topNoticesAreWaiting
        if queueToast { notices.heldNotices.hold(.zoom(target), key: QueuedNoticeKey.zoom) }
        withAnimation(DS.Motion.base(reduceMotion)) {
            framing.landscapeZoom = target
            if !queueToast { framing.zoomToast = target }
        }
        env.services.settings.update { $0.videoZoom = target.rawValue }
        guard !queueToast else { return }
        framing.zoomToastTask?.cancel()
        framing.zoomToastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: DS.Timing.gestureIndicatorHold)
            guard !Task.isCancelled else { return }
            withAnimation(DS.Motion.base(reduceMotion)) { if framing.zoomToast == target { framing.zoomToast = nil } }
        }
    }

    /// Doble toque en una orilla: ±10 s. Mientras la onda sigue a la vista (`DS.Gesture.skipChain`), cada toque más del mismo lado
    /// (sencillo o doble) suma otros 10 s, siempre 10: así se sabe dónde vas a caer (antes cada toque saltaba más, 10 → 20 → 40…).
    /// Vibra leve en cada suma y firme si llegas al principio o al final.
    func skip(_ model: PlayerModel, forward: Bool, taps: Int = 1) {
        let now = Date()
        let chained = skipChain.map { $0.forward == forward && now.timeIntervalSince($0.at) < DS.Gesture.skipChain } ?? false
        let before = chained ? skipChain?.seconds ?? 0 : 0
        let step = PlaybackRules.skipSeconds * Double(chained ? taps : 1)
        withAnimation(DS.Motion.base(reduceMotion)) { skipChain = (forward, before + Int(step), now) }
        let target = model.snapshot.position + (forward ? step : -step)
        if target <= 0 || (model.snapshot.duration > 0 && target >= model.snapshot.duration) { skipEdgeHaptic += 1 } else { skipHaptic += 1 }
        Task { await model.skip(forward ? step : -step) }
        skipChainTask?.cancel()
        skipChainTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(DS.Gesture.skipChain))
            guard !Task.isCancelled else { return }
            withAnimation(DS.Motion.base(reduceMotion)) { skipChain = nil }
        }
    }

    /// ¿Este toque sencillo sigue sumando? Sí si la onda de un salto sigue a la vista y tocaste el mismo lado.
    func continuesSkip(at location: CGPoint, width: CGFloat) -> Bool? {
        guard let chain = skipChain, Date().timeIntervalSince(chain.at) < DS.Gesture.skipChain else { return nil }
        let third = width * DS.Gesture.edgeShare
        if chain.forward && location.x > width - third { return true }
        if !chain.forward && location.x < third { return false }
        return nil
    }

    /// Un ícono grande que aparece y se va (el doble toque se nota sin abrir los controles).
    func flash(_ symbol: String) {
        notices.flashTask?.cancel()
        withAnimation(DS.Motion.base(reduceMotion)) { notices.flashSymbol = symbol }
        notices.flashTask = Task {
            try? await Task.sleep(nanoseconds: DS.Timing.gestureIndicatorHold)
            guard !Task.isCancelled else { return }
            withAnimation(DS.Motion.base(reduceMotion)) { notices.flashSymbol = nil }
        }
    }

    /// Dónde va el indicador de brillo o volumen (su centro a lo alto) y de qué largo es su barra, para que nunca toque la barra
    /// de avance.
    func indicatorPlacement(in size: CGSize) -> (y: CGFloat, bar: CGFloat) {
        func bar(_ room: CGFloat) -> CGFloat { min(DS.Gesture.indicatorBarHeight, max(DS.Gesture.indicatorBarMin, room - DS.Gesture.indicatorChrome)) }
        if landscape {
            let top = DS.Space.s8, bottom = DS.Gesture.aboveScrubInset
            let room = max(0, size.height - top - bottom)
            return (top + room / 2, bar(room))
        }
        if ipod != nil { return (size.height / 2, DS.Gesture.indicatorBarHeight) }
        let rect = videoRect(in: size)
        return (rect.midY, bar(rect.height - DS.Space.s4))
    }

    /// La agarradera: una franja a lo ancho justo debajo del video (fácil de agarrar aunque la rayita sea chica).
    func startsOnHandle(_ point: CGPoint, size: CGSize) -> Bool {
        guard !landscape, ipod == nil else { return false }
        let rect = videoRect(in: size)
        return point.y >= rect.maxY - DS.PlayerPanel.handleGrab && point.y <= rect.maxY + DS.PlayerPanel.handleBelow
    }

    func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: DS.Timing.controlsHide)
            // Con la barra de avance bajo el dedo, los controles no se esconden (se iría el slider a media búsqueda).
            if !Task.isCancelled, !voiceOver, !moreOpen, scrubbing == nil, holder.model.snapshot.state == .playing {
                controlsVisible = false; controlsHiddenAt = Date()
            }
        }
    }
}
