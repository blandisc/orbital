import Foundation

/// El anillo del ×2 (Fernando, 4 dic 2026): mover el dedo lo llena y, lleno, lo fija; en un toque que empezó con el ×2 ya
/// fijo, moverlo lo vacía y, vacío, lo suelta. El mismo toque que lo fijó nunca lo vacía: seguir bajando después del candado
/// lo reiniciaba (3181).
public enum FastForwardRing {
    public enum Step: Equatable { case fill(Double), lock, drain(Double), unlock }

    /// - Parameters:
    ///   - drains: el toque empezó con el ×2 ya fijo (mantener para quitarlo).
    ///   - moved: cuánto se movió el dedo desde donde empezó a contar.
    ///   - distance: lo que hay que mover para llenar o vaciar.
    ///   - full: desde qué tanto se ve lleno (`DS.PlayerPanel.speedLiquidFullAt`). Lo que se ve lleno queda fijo: el candado
    ///     cae ahí, no después (revisión del 14 dic 2026: al 90 % ya se veía lleno y, al soltar, volvía a 1×). Al quitarlo, se
    ///     vacía desde ese mismo punto, así el primer tramo del dedo ya se nota.
    ///   - deadZone: al quitarlo, lo que el dedo puede temblar sin contar (`DS.Gesture.axisThreshold`): un temblor de medio
    ///     punto lo llenaba de nuevo y ya no se abría solo (revisión del 14 dic 2026). El margen se resta: pasarlo por poco
    ///     apenas lo vacía, no brinca a lo que ya llevaba el dedo (13 pt lo dejaban en 80 % y cancelaban el tiempo).
    public static func step(locked: Bool, drains: Bool, moved: Double, distance: Double, full: Double = 1, deadZone: Double = 0) -> Step? {
        if locked {
            let zone = min(max(0, deadZone), distance * 0.5)
            let share = min(1, max(0, abs(moved) - zone) / (distance - zone))
            guard drains, share > 0 else { return nil }
            return share >= 1 ? .unlock : .drain(full * (1 - share))
        }
        let share = min(1, abs(moved) / distance)
        return share >= full ? .lock : .fill(share)
    }

    /// Lo que se ve lleno mientras lo quitas: se vacía solo con el tiempo (`unlockAfter`) y el dedo lo vacía más rápido.
    /// Nunca sube: lo que ya se vació por tiempo no vuelve por el dedo. Devuelve el nivel y si el dedo ya va adelante
    /// (entonces el dedo manda y el tiempo deja de contar). Con «Reducir movimiento» el aviso ya se ve vacío desde el
    /// principio (sin animación): el dedo no lo vuelve a llenar ni cancela el tiempo (revisión de 502c9b37c).
    public static func draining(finger: Double, full: Double, elapsed: Double, unlockAfter: Double, reduceMotion: Bool = false) -> (level: Double, fingerLeads: Bool) {
        let timed = reduceMotion ? 0 : full * max(0, 1 - elapsed / max(unlockAfter, .ulpOfOne))
        return (min(finger, timed), finger < timed)
    }

    /// El aviso del ×2 que nace mientras lo quitas va lleno su primer cuadro y se vacía desde ahí.
    public static func visible(startsFull: Bool, reach: Double) -> Double { startsFull ? 1 : min(1, max(0, reach)) }

    /// Lo que se ve del líquido con el dedo en `level`: lleno justo donde cae el candado (`full`, `speedLiquidFullAt`), nunca
    /// más que lleno ni menos que vacío (15 dic 2026: antes la cuenta vivía en la vista y solo se cuidaba su texto).
    public static func reach(level: Double, full: Double) -> Double { min(1, max(0, level) / max(full, .ulpOfOne)) }

    /// El ancho del líquido en una cápsula de `width` × `height`: vacío no se dibuja; desde el primer poquito es un círculo
    /// (el alto) y crece con lo que se ve hasta el ancho entero.
    public static func liquidWidth(width: Double, height: Double, reach: Double) -> Double {
        let reach = min(1, max(0, reach))
        return reach > 0 ? height + (width - height) * reach : 0
    }

    /// La línea de luz de la orilla del líquido: aparece pasado `from` y se apaga al verse lleno (sin trazo sobre la orilla).
    public static func edgeLight(reach: Double, strength: Double, from: Double) -> Double {
        let reach = min(1, max(0, reach))
        return reach > from ? strength * (1 - reach) : 0
    }
}
