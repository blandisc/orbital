import Foundation
import OrbitalCore

/// Lo que la TV anuncia desde e451a373 (14 dic 2026), usado solo si lo anuncia (ver `OrbitalRemote+Control`):
/// - **Teclas en lote** (`remote_batch`): una petición a la vez; lo que llega mientras va una se junta en la siguiente, con su
///   `seq`. Si la respuesta se pierde, se repite con el mismo `seq` y la TV no la aplica dos veces. El «recibido» dice a dónde
///   fue: si la TV no la tomó («other», «game», «offline»), la línea lo dice (`refusedTarget`).
/// - **Espera larga** (`remote_wait`, con el control abierto): /now con `since` y `wait`; la TV contesta en cuanto algo cambia,
///   y si no cambia nada, al vencer (así también dice «sigo aquí» antes de `staleAfter`).
/// - **`rev` y `at`** (`remote_rev`): una respuesta con un `rev` más viejo que el último no deshace lo nuevo; `at` (el reloj de
///   la TV) distingue una TV que se reinició (su `rev` vuelve a cero) de una respuesta atrasada.
/// - **Red de casa** (`remote_lan`): al abrir el control se pide el pase por Funnel; si `/hola` contesta esta TV, las teclas y
///   /now van por la wifi. Cualquier falla de ese camino repite la petición por Funnel y deja de usarlo. Escribir, nunca por ahí.
extension TVNowModel {
    /// Con el control abierto y la TV que la anuncia: la espera larga en lugar de preguntar cada 1,5 s.
    var waits: Bool { remoteOpen && services.orbital.announces("remote_wait") }
    /// Cuánto se deja esperar a la TV: menos que `staleAfter`, para que «sin noticias» solo salga si de verdad no contesta.
    var longWait: TimeInterval { min(OrbitalRemote.waitMax, staleAfter * Self.longWaitShare) }
    static let longWaitShare = 0.6
    static let waitGapNanoseconds: UInt64 = 100_000_000

    /// /now por la red de casa si la hay (y si falla, por Funnel y sin ella), o por Funnel.
    func fetchSnapshot(since: Int?, wait: TimeInterval) async throws -> OrbitalRemote.Snapshot {
        let remote = services.orbital
        if let home, remote.announces("remote_lan") {
            do { return try await remote.snapshot(since: since, wait: wait, home: home) }
            catch is OrbitalRemote.HomeFailure { self.home = nil }
        }
        return try await remote.snapshot(since: since, wait: wait)
    }

    /// `rev` nunca va para atrás, salvo que la TV se haya reiniciado (su `at` es más nuevo que el último).
    func acceptRev(_ rev: Int?, at: Double?) -> Bool {
        guard let rev else { return true }
        if let last = lastRev, rev < last, (at ?? 0) <= (lastAt ?? 0) { return false }
        lastRev = rev; lastAt = at ?? lastAt
        return true
    }

    /// El camino de casa: se pide al abrir el control si no hay o al pase le queda poco.
    func refreshHomeRoute() {
        guard services.orbital.announces("remote_lan"), home.map({ $0.expiresSoon() }) ?? true, homeTask == nil else { return }
        homeTask = Task { [weak self] in
            guard let self else { return }
            let route = await self.services.orbital.homeRoute()
            self.home = route
            self.homeTask = nil
        }
    }

    /// Manda lo que espera en lotes, uno a la vez. Devuelve si todo llegó.
    func sendBatches() async -> Bool {
        var sent = true
        while !pendingKeys.isEmpty {
            let fresh = pendingKeys.filter { Date().timeIntervalSince($0.at) < Self.keyFreshness }
            if fresh.count < pendingKeys.count { sent = false }
            let batch = Array(fresh.prefix(OrbitalRemote.batchLimit))
            pendingKeys = Array(fresh.dropFirst(batch.count))
            guard !batch.isEmpty else { continue }
            seq += 1
            let mine = seq
            var tries = 0
            beginCommand(); defer { endCommand() }
            while true {
                do {
                    let receipt = try await sendBatch(batch.map(\.action), seq: mine)
                    remoteOutdated = false
                    noteReceipt(receipt)
                    if receipt.ok { armEcho() } else { sent = false }
                    break
                }
                catch OrbitalRemote.Failure.outdated { remoteOutdated = true; pendingKeys.removeAll(); return false }
                catch let failure as OrbitalRemote.Failure where failure.lostPairing { tokenProblem = true; pendingKeys.removeAll(); return false }
                catch OrbitalRemote.Failure.refused(let line) where line == OrbitalRemote.waitLine {
                    // «Más despacio»: lo que esperaba se tira (y la línea lo marca), no se reintenta encima.
                    droppedKeys += pendingKeys.count + batch.count; pendingKeys.removeAll(); return false
                }
                catch {
                    tries += 1
                    // El mismo `seq`: si la primera sí llegó y solo se perdió la respuesta, la TV no la aplica otra vez.
                    if tries <= Self.keyRetries, !(error is CancellationError), await Task.nap(nanoseconds: Self.keyRetryNanoseconds) { continue }
                    pendingKeys.removeAll(); missed(error); return false
                }
            }
        }
        return sent
    }

    private func sendBatch(_ actions: [OrbitalRemote.InputAction], seq: Int) async throws -> OrbitalRemote.InputReceipt {
        let remote = services.orbital
        if let home, remote.announces("remote_lan") {
            do { return try await remote.input(actions, seq: seq, session: session, home: home) }
            catch is OrbitalRemote.HomeFailure { self.home = nil }   // la TV comparte el `seq` de los dos caminos
        }
        return try await remote.input(actions, seq: seq, session: session)
    }

    /// Lo que dice el «recibido»: si la TV no tomó la tecla, a dónde fue (un momento en la línea, o hasta la siguiente que sí).
    func noteReceipt(_ receipt: OrbitalRemote.InputReceipt) {
        refusalTask?.cancel()
        guard !receipt.ok else { refusedTarget = nil; return }
        refusedTarget = receipt.target ?? "other"
        refusalTask = Task { [weak self] in
            guard await Task.nap(for: .seconds(Self.refusalStays)), !Task.isCancelled else { return }
            self?.refusedTarget = nil
        }
    }
    static let refusalStays: Double = 6
}
