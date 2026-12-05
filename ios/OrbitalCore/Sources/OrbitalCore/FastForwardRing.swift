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
    public static func step(locked: Bool, drains: Bool, moved: Double, distance: Double) -> Step? {
        let share = min(1, abs(moved) / distance)
        if locked {
            guard drains, share > 0 else { return nil }
            return share >= 1 ? .unlock : .drain(1 - share)
        }
        return share >= 1 ? .lock : .fill(share)
    }
}
