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

/// Espera algo a lo más `nanoseconds` y sigue (lo que se esperaba termina por su lado). A diferencia de un grupo de tareas,
/// no se queda esperando a lo que no responde a la cancelación (una bajada de carteles, por ejemplo).
@MainActor
public func waitAtMost(nanoseconds: UInt64, _ work: @escaping @MainActor () async -> Void) async {
    final class Once { var continuation: CheckedContinuation<Void, Never>?; func fire() { continuation?.resume(); continuation = nil } }
    let once = Once()
    await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
        once.continuation = c
        Task { @MainActor in await work(); once.fire() }
        Task { @MainActor in _ = await Task.nap(nanoseconds: nanoseconds); once.fire() }
    }
}
