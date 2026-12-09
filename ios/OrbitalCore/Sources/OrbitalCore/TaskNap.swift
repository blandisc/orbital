import Foundation

/// Esperar sin tragarse un error a ciegas (trinquete AR6, 9 dic 2026): `Task.sleep` solo falla si la tarea se canceló, y
/// casi siempre lo que sigue ya revisa `Task.isCancelled` o le da igual. `nap` dice eso con nombre y regresa si se durmió
/// completo (`false`: la cancelaron a medias).
public extension Task where Success == Never, Failure == Never {
    @discardableResult
    static func nap(for duration: Duration) async -> Bool {
        do { try await Task<Never, Never>.sleep(for: duration); return true } catch { return false }
    }

    @discardableResult
    static func nap(nanoseconds: UInt64) async -> Bool {
        do { try await Task<Never, Never>.sleep(nanoseconds: nanoseconds); return true } catch { return false }
    }
}
