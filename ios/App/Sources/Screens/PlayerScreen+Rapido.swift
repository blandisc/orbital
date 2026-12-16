import SwiftUI
import OrbitalCore
import OrbitalModels

/// El ×2 del reproductor, como el de X (Fernando, 3 dic 2026): mantener lo pone mientras dure el dedo; moverlo arriba o abajo
/// llena el círculo y, lleno, lo fija; ya fijo, mantener un par de segundos lo quita (`holdFastForward`).
/// (Parte de `PlayerScreen`, separada por responsabilidad de los demás gestos, en `PlayerScreen+Gestos`.)
/// La hilera de arriba de los controles (✕ y los botones), medida en la pantalla, y el tamaño de pantalla en que se midió.
struct PlayerTopButtons: Equatable {
    var close: CGRect = .null
    var buttons: CGRect = .null
    /// En qué postura se midió (nil: sin medir). Una medida de la otra postura no cuenta; la del tamaño de la pantalla no
    /// servía porque al abrir todavía no se sabía (15 dic 2026).
    var landscape: Bool?
}

extension PlayerScreen {
    /// El aviso «2×» se ve mientras mantienes el dedo; fijo, `DS.Timing.fastForwardNoticeFor` al soltar y luego solo con los
    /// controles (PO-A, 3 dic 2026). Bloqueada la pantalla, no.
    /// Mientras el video vuelve a cargar (otra versión, se cortó la red), no: el «2× 🔒» quedaba solo sobre lo negro y la
    /// ruedita (crítica del 11 dic). El ×2 sigue puesto y el aviso vuelve con los controles cuando ya se ve.
    var speedPillVisible: Bool {
        drag.isFastForwarding && (drag.fastForwardHolding || drag.fastForwardLinger || controlsVisible) && !padlock.locked
            && PlayerPresentation.loadKind(holder.model) != .now
    }

    /// PO-B (6 dic 2026): la misma regla en todas las pantallas y posturas (`SpeedPillPlacement`): centrado sobre la parte
    /// visible del video, a `DS.Gesture.speedPillInset` de su borde de arriba; si ahí tocaría un botón de la hilera de arriba,
    /// justo debajo de ella. Acostado en el iPhone cae en el hueco de la hilera de ✕; en el Duo abierto, bajo sus botones.
    var speedPill: some View {
        GeometryReader { geo in
            let frame = speedPillFrame(in: geo), below = frame.minY >= videoRect(in: geo.size).maxY
            // X2-D: si los controles salen o se van con el aviso a la vista, cambia de lugar (bajo el video ↔ adentro). No viaja
            // por encima de la imagen: se desvanece en uno y aparece en el otro ya como estaba (fijo, `DSSpeedPill` no repite el
            // «1×→2×» ni deja caer el candado), con un fundido también con «Reducir movimiento».
            ZStack { speedPillButton.position(x: frame.midX, y: frame.midY).id(below).transition(.opacity) }
                .animation(DS.Gesture.speedPillSwap, value: below)
                // Al poner el dedo se queda donde está hasta soltar (`SpeedPillPlacement.under`, `held`).
                .onChange(of: drag.fastForwardHolding, initial: true) { _, holding in drag.fastForwardPillBelow = holding ? below : nil }
        }
        // Las mismas coordenadas que el video (que acostado ignora el área segura).
        .ignoresSafeArea(edges: landscape ? .all : [])
    }

    var speedPillButton: some View {
        // Tocar el aviso lo quita siempre: si tu dedo está en el aviso, ya no está manteniendo el video (antes, cuando iOS
        // cancelaba el toque en vez de soltarlo, el ×2 creía que seguías manteniendo y el aviso no respondía).
        Button { withAnimation(DS.Motion.fast(reduceMotion)) { drag.fastForwardHolding = false }; endFastForward(holder.model, force: true) } label: {
            DSSpeedPill(locked: drag.fastForwardLocked, progress: fastForwardProgress, holding: drag.fastForwardHolding,
                        unlocking: drag.fastForwardHolding && drag.fastForwardDrains)
        }
        .buttonStyle(.plain)
        .frame(minHeight: DS.Size.touchTarget)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { speedPillSize = $0 }
    }

    /// Sale de arriba, con un resorte corto (escala y desvanecido desde el borde de arriba, como el de X) y se va rápido y sin
    /// rebote. Con «Reducir movimiento», solo se desvanece.
    var speedPillTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: DS.PlayerPanel.speedAppearScale, anchor: .top).combined(with: .offset(y: -DS.PlayerPanel.speedAppearDrop)).combined(with: .opacity),
            removal: .scale(scale: 0.94, anchor: .top).combined(with: .opacity))
    }

    /// Giro de pantalla con el dedo puesto: iOS puede cancelar el toque sin avisar y el ×2 se quedaba pegado. Se suelta como si
    /// hubieras levantado el dedo (fijo, sigue fijo).
    func fastForwardRotated() {
        if drag.fastForwardHolding { releaseFastForward(holder.model) }
    }

    /// Dónde va el aviso, en coordenadas locales (`SpeedPillPlacement`, PO-B).
    /// X2-D: de pie, dónde empieza lo que va bajo el video: el nombre si se ven los controles; sin ellos, «Saltar intro» o
    /// «Siguiente episodio» si salen solos ahí (a `s4` del video, del mismo lado), y si no nada (el final de la pantalla).
    /// Acostado (y en el iPod), nil: ahí el aviso no cambia de lugar.
    func speedPillUnder(visible: CGRect) -> CGFloat? {
        let model = holder.model
        return SpeedPillPlacement.under(portrait: !landscape && ipod == nil, panelOpen: dockState.subtitleDock && !dockPinned,
                                        controls: controlsOn(model), floatsBelow: skipIntroFloats(model) || upNextFloats(model),
                                        held: drag.fastForwardHolding ? drag.fastForwardPillBelow : nil, visibleMaxY: visible.maxY)
    }

    /// Los controles a la vista (con la ruedita de carga también).
    func controlsOn(_ model: PlayerModel) -> Bool {
        (controlsVisible || model.phase == .preparing) && !padlock.locked && !failed(model) && (!dockState.subtitleDock || dockPinned) && ipod == nil
    }

    /// El panel de «Audio y subtítulos» o «Episodios» a la vista.
    func dockOpen(_ model: PlayerModel) -> Bool { dockState.subtitleDock && !padlock.locked && !(dockPinned && failed(model)) }

    /// «Saltar intro» sola, sin los controles (de pie, bajo el video): la condición completa con la que se dibuja
    /// (`PlayerScreen`) y con la que el aviso del ×2 le deja el lugar (`speedPillUnder`), así no se desfasan.
    func skipIntroFloats(_ model: PlayerModel) -> Bool {
        !dockOpen(model) && !controlsOn(model) && !padlock.locked && ipod == nil && !failed(model) && model.skipFloats && model.skipIntroTo != nil
    }

    /// «Siguiente episodio» a la vista fuera de los controles: la misma condición para la tarjeta (`PlayerScreen`) y el ×2.
    func upNextFloats(_ model: PlayerModel) -> Bool {
        model.upNext != nil && !padlock.locked && !dockState.subtitleDock && !model.phase.isFailed && model.phase != .preparing
            && !model.stillWatchingPrompt
    }

    func speedPillFrame(in geo: GeometryProxy) -> CGRect {
        let size = geo.size, origin = geo.frame(in: .global).origin
        // Lo visible: acostado, la pantalla sin la isla ni el indicador de inicio; de pie, este lector ya respeta el área segura.
        let safe = landscape ? Self.windowSafeArea : UIEdgeInsets()
        let visible = CGRect(x: safe.left, y: safe.top, width: max(0, size.width - safe.left - safe.right), height: max(0, size.height - safe.top - safe.bottom))
        // La hilera cuenta si se midió en esta misma orientación (tras girar, la medida vieja ya no sirve y se vuelve a medir).
        // Antes pedía el mismo tamaño exacto, pero la medida se queda con el tamaño de cuando se midió (al abrir, `.zero`; en
        // el Duo cerrado, otro): no contaba y el aviso se le encimaba a los botones (15 dic 2026).
        let sameTurn = topRow.landscape == landscape
        let buttons = sameTurn ? [topRow.close, topRow.buttons].map { $0.offsetBy(dx: -origin.x, dy: -origin.y) } : []
        let pill = speedPillSize == .zero ? CGSize(width: DS.Size.touchTarget * 3, height: DS.Size.touchTarget) : speedPillSize
        let frame = SpeedPillPlacement.frame(video: videoRect(in: size), visible: visible, pill: pill, buttons: buttons,
                                             inset: speedPillInset(size), belowRow: DS.Gesture.speedPillBelowRow,
                                             under: speedPillUnder(visible: visible), gap: DS.Gesture.speedPillBelowVideo)
        speedLog(String(format: "pill=%.0f,%.0f %.0fx%.0f visible=%.0f,%.0f %.0fx%.0f %@", frame.minX, frame.minY, frame.width, frame.height,
                        visible.minX, visible.minY, visible.width, visible.height, geometryNote))
        return frame
    }

    /// En el Duo cerrado (de pie y chaparra) el aviso va más pegado al borde de arriba del video (Fer, 9 dic 2026: «un poquito
    /// más arriba»): ahí el video es bajito y a la distancia de siempre tapaba el centro de la imagen.
    func speedPillInset(_ size: CGSize) -> CGFloat {
        let squat = !landscape && size.height > 0 && size.width / size.height > DS.Gesture.squatScreen
        return squat ? DS.Gesture.speedPillInsetSquat : DS.Gesture.speedPillInset
    }

    /// Solo en pruebas: con `ORBITAL_SPEED_LOG=<archivo>` apunta cuándo empieza, se suelta y termina el ×2, para medir cuánto dura
    /// con un dedo de verdad sin consultar la pantalla a la vez que se toca.
    func speedLog(_ what: @autoclosure () -> String) {
        #if DEBUG
        guard let path = ProcessInfo.processInfo.environment["ORBITAL_SPEED_LOG"], let data = "\(Date().timeIntervalSince1970) \(what())\n".data(using: .utf8) else { return }
        if let handle = FileHandle(forWritingAtPath: path) { handle.seekToEndOfFile(); handle.write(data); try? handle.close() }
        else { try? data.write(to: URL(fileURLWithPath: path)) }
        #endif
    }

    /// Al fijarlo o al soltar ya fijo: el aviso se queda un par de segundos y se va solo.
    func lingerSpeedPill() {
        drag.fastForwardLingerTask?.cancel()
        drag.fastForwardLinger = true
        drag.fastForwardLingerTask = Task {
            do { try await Task.sleep(for: DS.Timing.fastForwardNoticeFor) } catch { return }   // cancelada: otro ×2 la reemplazó
            withAnimation(DS.Motion.fast(reduceMotion)) { drag.fastForwardLinger = false }
        }
    }

    /// El arrastre del video en vertical no se queda con el toque del ×2.
    func cancelVideoMove() {
        portraitDrag = nil
        movingVideo = false
        if drag.dragAxis == .vertical { drag.dragAxis = .undecided; drag.verticalKind = nil }
    }

    /// ×2 como X (Fernando, 3 dic 2026): mantener el dedo lo pone solo mientras lo mantienes. Para fijarlo, mueves el dedo hacia
    /// arriba o hacia abajo: la distancia desde donde lo apoyaste llena el círculo y, lleno, se fija con una vibración leve.
    /// Ya fijo, mantener el dedo un par de segundos lo quita (el círculo se vacía mientras tanto).
    func holdFastForward(_ model: PlayerModel) {
        if movingVideo { cancelVideoMove() }
        // Mientras carga (al abrir, al saltar o cargando de nuevo) no hay ×2 (Fernando, 6 nov): no hay qué adelantar.
        // Ni pellizcando ni buscando con el dedo: dos dedos quietos o un arrastre a medias no son un ×2.
        guard !framing.pinching, !seekingByHand, !padlock.locked else { return }
        guard drag.dragAxis == .undecided, model.phase == .playing, model.snapshot.state == .playing || model.snapshot.state == .paused else { return }
        drag.fastForwardOwnsTouch = true
        drag.fastForwardHolding = true
        speedLog("start")
        drag.fastForwardLingerTask?.cancel()
        drag.fastForwardLockTask?.cancel()
        // El anillo parte de 0 justo donde está el dedo al empezar el ×2: `FastForwardHold` cuenta desde ahí.
        drag.fastForwardMoveStart = nil; drag.fastForwardLastMove = .zero; drag.fastForwardPillBelow = nil
        fastForwardProgress = 0
        hideTask?.cancel()
        // En vertical la pantalla queda limpia mientras el dedo sigue puesto.
        if !landscape {
            withAnimation(DS.Motion.base(reduceMotion)) { controlsVisible = false }
        }
        drag.fastForwardDrains = drag.isFastForwarding && drag.fastForwardLocked
        if drag.isFastForwarding { return emptyLockRing(model) }   // ya iba fijo: mantener lo quita
        rateBeforeFastForward = model.rate
        withAnimation(DS.Motion.speedAppear(reduceMotion)) { drag.isFastForwarding = true }
        AccessibilityNotification.Announcement("Velocidad 2×").post()
        Task { await model.setRate(PlaybackRules.fastForwardRate) }
    }

    /// Ya fijo y manteniendo (Fernando, 4 dic 2026): sin mover el dedo, en `fastForwardUnlockAfter` se abre el candado con un
    /// clic (vibra) y sigues en ×2 mientras mantienes; al soltar vuelve a la velocidad de antes.
    func emptyLockRing(_ model: PlayerModel) {
        // El aviso se vacía solo desde lleno (`DSSpeedPill`, con `unlockRing`): aquí solo se dice que ya no queda nada. No
        // depende de en qué orden dibuje SwiftUI (revisión del 14 dic 2026: con el dedo real nacía vacío).
        fastForwardProgress = 0
        drag.fastForwardDrainStart = .now   // el dedo y el tiempo lo vacían a la vez: `.drain` compara con esta hora
        drag.fastForwardLockTask = Task {
            do { try await Task.sleep(for: .seconds(DS.Timing.fastForwardUnlockAfter)) } catch { return }   // soltaste antes
            guard drag.fastForwardHolding, drag.fastForwardLocked else { return }
            // Primero se quita el candado y luego deja de vaciarse: al revés, un instante el aviso volvía a estar lleno (11 dic).
            withAnimation(DS.Motion.base(reduceMotion)) { drag.fastForwardLocked = false }
            drag.fastForwardDrains = false
            drag.fastForwardMoveStart = drag.fastForwardLastMove   // para volver a fijarlo hay que mover desde aquí
            AccessibilityNotification.Announcement("Velocidad 2×, sin fijar").post()
        }
    }

    /// Arriba o abajo (las pruebas y la demo).
    func fastForwardDrag(translationY: CGFloat) { fastForwardDrag(translation: CGSize(width: 0, height: translationY)) }

    /// Manteniendo (sin fijar): mover el dedo desde donde apoyaste llena el círculo; lleno, se fija. Cuenta lo mismo hacia
    /// cualquier lado (Fer, 15 dic 2026: «hacia los lados tienes que hacer muchísimo más»): antes solo contaba lo vertical.
    func fastForwardDrag(translation: CGSize) {
        drag.fastForwardLastMove = translation
        guard drag.fastForwardHolding, drag.isFastForwarding else { return }
        let start = drag.fastForwardMoveStart ?? .zero   // desde donde apoyaste el dedo (o desde donde se abrió el candado)
        switch FastForwardRing.step(locked: drag.fastForwardLocked, drains: drag.fastForwardDrains,
                                    moved: Double(hypot(translation.width - start.width, translation.height - start.height)), distance: Double(DS.Gesture.fastForwardLockDrag),
                                    full: DS.PlayerPanel.speedLiquidFullAt, deadZone: Double(DS.Gesture.axisThreshold)) {
        case .fill(let share): fastForwardProgress = share
        case .lock:
            fastForwardProgress = 1
            withAnimation(DS.Motion.base(reduceMotion)) { drag.fastForwardLocked = true }
            AccessibilityNotification.Announcement("Velocidad 2×, fija").post()
        case .drain(let share):
            // Se ve lo más vacío entre el tiempo y el dedo (revisión de 40610ebf4: 13 pt a los 0.3 s brincaban a 80 % y
            // cancelaban el candado). Mientras el dedo va atrás, el aviso ya enseña el tiempo (se vacía solo con `unlockRing`):
            // no se toca, así no se corta su animación. Cuando el dedo lo pasa, manda el dedo y el tiempo deja de contar.
            if let start = drag.fastForwardDrainStart {
                let since = ContinuousClock.now - start
                let elapsed = Double(since.components.seconds) + Double(since.components.attoseconds) / 1e18
                let drain = FastForwardRing.draining(finger: share, full: DS.PlayerPanel.speedLiquidFullAt, elapsed: elapsed,
                                                     unlockAfter: DS.Timing.fastForwardUnlockAfter, reduceMotion: reduceMotion)
                guard drain.fingerLeads else { break }
                drag.fastForwardDrainStart = nil
                drag.fastForwardLockTask?.cancel()
            }
            withAnimation(nil) { fastForwardProgress = share }
        case .unlock:
            // El dedo lo soltó antes que el tiempo: la tarea del tiempo ya no va (si no, quitaba un candado nuevo a los 0.4 s).
            drag.fastForwardLockTask?.cancel(); drag.fastForwardDrainStart = nil
            fastForwardProgress = 0
            withAnimation(DS.Motion.base(reduceMotion)) { drag.fastForwardLocked = false }
            drag.fastForwardDrains = false   // después del candado (si no, un instante se ve lleno)
            drag.fastForwardMoveStart = translation   // para volver a fijarlo hay que mover desde aquí
            AccessibilityNotification.Announcement("Velocidad 2×, sin fijar").post()
        case nil: break
        }
    }

    /// Al soltar: si quedó fijo sigue en ×2 (y la píldora se va con los controles); si no, vuelve a la velocidad de antes.
    func releaseFastForward(_ model: PlayerModel) {
        let wasHolding = drag.fastForwardHolding
        speedLog("release holding=\(wasHolding) locked=\(drag.fastForwardLocked)")
        // Con animación: soltar es lo que quita el aviso (sin controles ni «se queda»), y sin ella se iba de un cuadro a otro
        // sin desvanecerse (crítica del 11 dic).
        withAnimation(DS.Motion.fast(reduceMotion)) { drag.fastForwardHolding = false }
        drag.fastForwardDrains = false
        drag.fastForwardOwnsTouch = false
        drag.fastForwardLockTask?.cancel()
        // Soltar antes del candado: el anillo se rebobina rápido mientras el aviso se va.
        if drag.fastForwardLocked { withAnimation(nil) { fastForwardProgress = 1 } } else { withAnimation(DS.Motion.fast(reduceMotion)) { fastForwardProgress = 0 } }
        if wasHolding, !drag.fastForwardLocked { endFastForward(model, force: true) }
        // Fijo: el aviso se queda un par de segundos y se va; los controles no vuelven solos (de pie quedaron escondidos).
        if wasHolding, drag.fastForwardLocked { lingerSpeedPill() }
        if controlsVisible { scheduleHide() }
    }

    func endFastForward(_ model: PlayerModel, force: Bool = false) {
        guard drag.isFastForwarding, force || !drag.fastForwardLocked else { return }
        speedLog("end")
        drag.fastForwardLingerTask?.cancel()
        withAnimation(DS.Motion.fast(reduceMotion)) {   // el aviso se va rápido (Fer, 5 dic 2026)
            drag.isFastForwarding = false; drag.fastForwardLocked = false; drag.fastForwardLinger = false
        }
        AccessibilityNotification.Announcement("Velocidad normal").post()
        fastForwardProgress = 0
        Task { await model.setRate(rateBeforeFastForward) }
    }
}
