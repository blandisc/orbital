import SwiftUI
import OrbitalCore
import OrbitalModels

/// El ×2 del reproductor (VX-C · PO-A, 3 dic 2026): mantener, deslizar para fijar o quitar, y su aviso arriba sobre la imagen.
/// (Parte de `PlayerScreen`, separada por responsabilidad de los demás gestos, en `PlayerScreen+Gestos`.)
extension PlayerScreen {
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
            do { try await Task.sleep(for: DS.Timing.fastForwardNoticeFor) } catch { return }   // cancelada: otro ×2 la reemplazó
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
}
