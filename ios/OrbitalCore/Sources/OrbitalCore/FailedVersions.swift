import Foundation

/// Las versiones que fallaron en un episodio o película (el aviso de 30 s de Real-Debrid, un enlace muerto), por su huella
/// `Source.key`, recordadas un rato aunque cierres el reproductor: al volver con «Seguir viendo» no se escoge sola otra vez la
/// que ya falló (Fernando, 1 dic 2026, Los Simpson T13 E8: el paquete de 35 temporadas era el aviso, pasó a «Los Simpsons
/// latino» y al regresar volvió a intentar el paquete). Pasado `lifetime`, se vuelve a probar: Real-Debrid ya pudo bajarla.
public final class FailedVersions: @unchecked Sendable {
    static let key = "failed-versions"
    /// Cuánto se recuerda una falla, y cuántos videos a la vez (los más viejos se olvidan primero).
    public static let lifetime: TimeInterval = 12 * 3600
    static let limit = 300
    private let kv: KeyValueStore
    private let lock = NSLock()
    /// videoID → huella de la versión → cuándo falló (segundos desde 1970).
    private var failed: [String: [String: Double]]

    public init(_ kv: KeyValueStore) {
        self.kv = kv
        failed = kv.data(Self.key).flatMap { try? JSONDecoder().decode([String: [String: Double]].self, from: $0) } ?? [:]
    }

    /// Esta versión falló en este video.
    public func remember(videoID: String, key: String, now: Date = Date()) {
        guard !videoID.isEmpty, !key.isEmpty else { return }
        let stamp = now.timeIntervalSince1970
        lock.withLock {
            // Fuera lo vencido; si aún son muchos, los videos que fallaron hace más tiempo.
            failed = failed.compactMapValues { keys in
                let fresh = keys.filter { stamp - $0.value < Self.lifetime }
                return fresh.isEmpty ? nil : fresh
            }
            if failed[videoID] == nil, failed.count >= Self.limit,
               let oldest = failed.min(by: { ($0.value.values.max() ?? 0) < ($1.value.values.max() ?? 0) })?.key { failed[oldest] = nil }
            failed[videoID, default: [:]][key] = stamp
            kv.set(Self.key, data: try? JSONEncoder().encode(failed))
        }
    }

    /// Las versiones que fallaron en este video hace menos de `lifetime`.
    public func keys(videoID: String, now: Date = Date()) -> Set<String> {
        let stamp = now.timeIntervalSince1970
        return lock.withLock { Set((failed[videoID] ?? [:]).filter { stamp - $0.value < Self.lifetime }.keys) }
    }
}
