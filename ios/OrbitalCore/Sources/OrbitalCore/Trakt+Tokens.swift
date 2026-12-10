import Foundation
import os

/// La sesión que el llavero no quiso guardar (revisión de estabilidad, 9 dic 2026): se queda en memoria para que la
/// conexión siga, se vuelve a intentar guardar cada vez que se lee y deja rastro en la bitácora. Antes se perdía en silencio
/// y Trakt aparecía desconectado al abrir la app.
final class UnsavedTokens: Sendable {
    private let raw = OSAllocatedUnfairLock<String?>(initialState: nil)
    var value: String? { raw.withLock { $0 } }
    func set(_ value: String?) { raw.withLock { $0 = value } }
}

extension Trakt {
    /// Guarda la sesión en el llavero; si se niega, la deja en memoria (y lo dice en la bitácora).
    nonisolated func keep(_ raw: String) {
        if secrets.store(SecretKey.traktTokens, raw) { unsaved.set(nil); return }
        unsaved.set(raw)
        Log.storage.error("Trakt: el llavero no guardó la sesión; queda en memoria y se reintenta")
    }

    nonisolated func forgetTokens() {
        unsaved.set(nil)
        secrets.set(SecretKey.traktTokens, nil)
    }

    /// ¿La sesión sigue solo en memoria? (el llavero no la ha aceptado).
    public nonisolated var tokensOnlyInMemory: Bool { unsaved.value != nil }
}
