import SwiftUI
import OrbitalCore
import OrbitalModels

/// El ×2 del reproductor, como el de X (Fernando, 3 dic 2026): mantener lo pone mientras dure el dedo; moverlo arriba o abajo
/// llena el círculo y, lleno, lo fija; ya fijo, mantener un par de segundos lo quita (`holdFastForward`).
/// (Parte de `PlayerScreen`, separada por responsabilidad de los demás gestos, en `PlayerScreen+Gestos`.)
extension PlayerScreen {
    /// El aviso «2×» se ve mientras mantienes el dedo; fijo, `DS.Timing.fastForwardNoticeFor` al soltar y luego solo con los
    /// controles (PO-A, 3 dic 2026). Bloqueada la pantalla, no.
    var speedPillVisible: Bool {
        drag.isFastForwarding && (drag.fastForwardHolding || drag.fastForwardLinger || controlsVisible) && !padlock.locked
    }

    /// PO-A: arriba, sobre la imagen, en el mismo lugar de pie, acostado y en el Duo. De pie, al borde de arriba del video
    /// (antes iba al pie de la pantalla, lejos de la imagen); acostado, a la altura de la hilera de ✕ (en el hueco entre los
    /// botones). En el Duo abierto y acostado, al centro (Fernando, 4 dic 2026).
    var speedPill: some View {
        GeometryReader { geo in
            // Tocar el aviso lo quita siempre: si tu dedo está en el aviso, ya no está manteniendo el video (antes, cuando iOS
            // cancelaba el toque en vez de soltarlo, el ×2 creía que seguías manteniendo y el aviso no respondía).
            Button { drag.fastForwardHolding = false; endFastForward(holder.model, force: true) } label: {
                DSSpeedPill(locked: drag.fastForwardLocked, progress: fastForwardProgress, holding: drag.fastForwardHolding)
            }
            .buttonStyle(.plain)
            .frame(minHeight: DS.Size.touchTarget)
            .position(speedPillCenter(in: geo))
        }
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

    /// El centro del aviso, en coordenadas locales. De pie, al borde de arriba del video; acostado, en la hilera de ✕ (en el
    /// hueco al centro). En el Duo abierto y acostado, al centro y bajo esa hilera: ahí arriba están los
    /// botones (en la primera prueba los tapaba).
    func speedPillCenter(in geo: GeometryProxy) -> CGPoint {
        let row = DS.Gesture.fastForwardPillTopInset + DS.Size.touchTarget / 2
        // Duo abierto y acostado: al centro, como en el iPhone (Fernando, 4 dic 2026), bajo la hilera de botones.
        if let halves = WindowMetrics.halves, halves.first.maxX < halves.second.minX {
            return CGPoint(x: geo.size.width / 2, y: row + DS.Size.touchTarget + DS.Space.s6)
        }
        guard !landscape else { return CGPoint(x: geo.size.width / 2, y: row) }
        return CGPoint(x: geo.size.width / 2, y: videoRect(in: geo.size).minY + DS.Size.touchTarget / 2 - DS.Space.s2)   // un poco más arriba (4 dic)
    }

    /// Solo en pruebas: con `ORBITAL_SPEED_LOG=<archivo>` apunta cuándo empieza, se suelta y termina el ×2, para medir cuánto dura
    /// con un dedo de verdad sin consultar la pantalla a la vez que se toca.
    func speedLog(_ what: String) {
        #if DEBUG
        guard let path = ProcessInfo.processInfo.environment["ORBITAL_SPEED_LOG"], let data = "\(Date().timeIntervalSince1970) \(what)\n".data(using: .utf8) else { return }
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
        drag.fastForwardMoveStart = nil; drag.fastForwardLastMove = 0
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
        fastForwardProgress = 1
        withAnimation(DS.Motion.unlockRing(reduceMotion)) { fastForwardProgress = 0 }
        drag.fastForwardLockTask = Task {
            do { try await Task.sleep(for: .seconds(DS.Timing.fastForwardUnlockAfter)) } catch { return }   // soltaste antes
            guard drag.fastForwardHolding, drag.fastForwardLocked else { return }
            drag.fastForwardDrains = false
            withAnimation(DS.Motion.base(reduceMotion)) { drag.fastForwardLocked = false }
            drag.fastForwardMoveStart = drag.fastForwardLastMove   // para volver a fijarlo hay que mover desde aquí
            AccessibilityNotification.Announcement("Velocidad 2×, sin fijar").post()
        }
    }

    /// Manteniendo (sin fijar): moverte hacia arriba o hacia abajo desde donde apoyaste llena el círculo; lleno, se fija.
    func fastForwardDrag(translationY: CGFloat) {
        drag.fastForwardLastMove = translationY
        guard drag.fastForwardHolding, drag.isFastForwarding else { return }
        let start = drag.fastForwardMoveStart ?? 0   // desde donde apoyaste el dedo (o desde donde se abrió el candado)
        switch FastForwardRing.step(locked: drag.fastForwardLocked, drains: drag.fastForwardDrains,
                                    moved: Double(translationY - start), distance: Double(DS.Gesture.fastForwardLockDrag)) {
        case .fill(let share): fastForwardProgress = share
        case .lock:
            fastForwardProgress = 1
            withAnimation(DS.Motion.base(reduceMotion)) { drag.fastForwardLocked = true }
            AccessibilityNotification.Announcement("Velocidad 2×, fija").post()
        case .drain(let share):
            drag.fastForwardLockTask?.cancel()
            withAnimation(nil) { fastForwardProgress = share }
        case .unlock:
            fastForwardProgress = 0
            drag.fastForwardDrains = false
            withAnimation(DS.Motion.base(reduceMotion)) { drag.fastForwardLocked = false }
            drag.fastForwardMoveStart = translationY   // para volver a fijarlo hay que mover desde aquí
            AccessibilityNotification.Announcement("Velocidad 2×, sin fijar").post()
        case nil: break
        }
    }

    /// Al soltar: si quedó fijo sigue en ×2 (y la píldora se va con los controles); si no, vuelve a la velocidad de antes.
    func releaseFastForward(_ model: PlayerModel) {
        let wasHolding = drag.fastForwardHolding
        speedLog("release holding=\(wasHolding) locked=\(drag.fastForwardLocked)")
        drag.fastForwardHolding = false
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
