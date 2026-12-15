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
    ///     punto lo llenaba de nuevo y ya no se abría solo (revisión del 14 dic 2026).
    public static func step(locked: Bool, drains: Bool, moved: Double, distance: Double, full: Double = 1, deadZone: Double = 0) -> Step? {
        let share = min(1, abs(moved) / distance)
        if locked {
            guard drains, share > 0, abs(moved) >= deadZone else { return nil }
            return share >= 1 ? .unlock : .drain(full * (1 - share))
        }
        return share >= full ? .lock : .fill(share)
    }
}
