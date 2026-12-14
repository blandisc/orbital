import Foundation
#if canImport(Network)
import Network
#endif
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

    /// La espera larga solo con algo con qué esperar: por la red de casa, después de una primera respuesta sin esperar.
    var canWait: Bool { home == nil || homeProven }
    /// Una respuesta que tardó al menos esto sí esperó a que algo cambiara (la siguiente sale casi de una vez).
    static let realWait: TimeInterval = 1

    /// /now por la red de casa si la hay (y si falla, por Funnel y sin ella), o por Funnel.
    func fetchSnapshot(since: Int?, wait: TimeInterval) async throws -> OrbitalRemote.Snapshot {
        let remote = services.orbital
        if let home, remote.announces("remote_lan") {
            do {
                let snapshot = try await remote.snapshot(since: homeProven ? since : nil, wait: homeProven ? wait : 0, home: home)
                if self.home == home { homeProven = true }   // un éxito tardío del camino viejo no prueba el nuevo
                return snapshot
            } catch let failure as OrbitalRemote.HomeFailure { dropHome(failed: failure.route ?? home) }
        }
        return try await remote.snapshot(since: since, wait: wait)
    }

    /// Si la respuesta vale. Se ordena siempre por (`at`, `rev`): `at` es la hora del último cambio en la TV, así que una
    /// respuesta más vieja nunca se come una nueva, llegue en orden o no. Si dos respuestas en orden seguidas salen «más
    /// viejas», la TV de verdad volvió atrás (su reloj se atrasó, se reinició, es otra): la segunda manda. Solo cuentan las
    /// preguntadas después de que llegó la última tomada (`takenAt`): una que ya iba en camino no dice nada de cómo está la TV.
    func takes(_ snapshot: OrbitalRemote.Snapshot, inOrder: Bool, asked: Date, since: Int?) -> Bool {
        guard let rev = snapshot.rev else { return inOrder }
        if let lastRev, Self.older(at: snapshot.at, rev: rev, than: lastAt, lastRev) {
            guard inOrder, asked >= takenAt ?? .distantPast else { return false }
            backwards += 1
            guard backwards >= Self.backwardsToTrust else { return false }
        }
        backwards = 0
        lastRev = rev; lastAt = snapshot.at ?? lastAt; takenAt = Date()
        return true
    }
    /// Una respuesta de /now: primero si vale (`takes`) y solo entonces cuenta su turno (`accept`). Una rechazada no adelanta
    /// el turno, así que no deja fuera de orden a las que se preguntaron antes.
    func admit(_ snapshot: OrbitalRemote.Snapshot, ticket: Int, asked: Date, since: Int?) -> Bool {
        guard takes(snapshot, inOrder: inOrder(ticket), asked: asked, since: since) else { return false }
        _ = accept(ticket)
        return true
    }
    /// Cuántas respuestas en orden seguidas «más viejas» hacen falta para creerle a la TV que volvió atrás.
    static let backwardsToTrust = 2

    /// (`at`, `rev`) antes que (`lastAt`, `lastRev`). Sin `at` en alguno de los dos, solo cuenta `rev`.
    static func older(at: Double?, rev: Int, than lastAt: Double?, _ lastRev: Int) -> Bool {
        if let at, let lastAt, at != lastAt { return at < lastAt }
        return rev < lastRev
    }

    /// Otra conexión (otra TV, otra llave): lo que se sabía de la anterior no sirve.
    func forgetTV() {
        lastRev = nil; lastAt = nil; backwards = 0; takenAt = nil
        dropHome()
    }

    /// La red de casa se vuelve a probar: al activar (volver a la app, abrir el control) y al cambiar de red.
    func recheckHome() {
        dropHome()
        if remoteOpen { watchNetwork(); refreshHomeRoute() }
    }

    /// Se deja la red de casa y la comprobación en curso (otra TV, otra red, al activar).
    private func dropHome() {
        homeTask?.cancel(); homeTask = nil
        home = nil; homeProven = false
    }

    /// Falló una petición por la red de casa: se deja ese camino, si sigue siendo el de ahora. Una falla que llega tarde (de
    /// un camino ya reemplazado) no borra el nuevo ni cancela su comprobación.
    func dropHome(failed route: OrbitalRemote.HomeRoute?) {
        guard let route, home == route else { return }
        home = nil; homeProven = false
    }

    /// El camino de casa: se pide si no hay o al pase le queda poco. Solo se usa tras contestar `/hola` esta misma TV.
    func refreshHomeRoute() {
        guard services.orbital.announces("remote_lan"), home.map({ $0.expiresSoon() }) ?? true, homeTask == nil else { return }
        homeTask = Task { [weak self] in
            guard let self else { return }
            let route = await self.services.orbital.homeRoute()
            guard !Task.isCancelled else { return }
            self.home = route
            self.homeProven = false
            self.homeTask = nil
        }
    }

    /// Cambió la red del iPhone (otra wifi, datos): la red de casa se vuelve a comprobar.
    func networkChanged() { recheckHome() }

    /// Vigila la red mientras el control está abierto (una vez). La primera noticia es la red de ahora, no un cambio. Se apaga
    /// al cerrar el control y al irse la app (`stopWatchingNetwork`).
    func watchNetwork() {
        guard pathWatch == nil else { return }
        let watch = NetworkWatch()
        watch.onKey = { [weak self, weak watch] key in
            guard let self, let watch else { return }
            defer { watch.seen = key }
            if let seen = watch.seen, seen != key { self.networkChanged() }
        }
        watch.start()
        pathWatch = watch
    }

    func stopWatchingNetwork() {
        (pathWatch as? NetworkWatch)?.cancel()
        pathWatch = nil
    }

    /// Manda lo que espera en lotes, uno a la vez. Todo o nada: si cualquier tecla de la fila ya es vieja, se tira la fila
    /// entera (llegaría partida o tarde y haría otra cosa). Devuelve si todo llegó.
    func sendBatches() async -> Bool {
        while !pendingKeys.isEmpty {
            guard freshQueue() else { return false }
            let batch = Array(pendingKeys.prefix(OrbitalRemote.batchLimit))
            pendingKeys.removeFirst(batch.count)
            seq += 1
            let mine = seq, oldest = batch[0].at
            var tries = 0
            beginCommand(); defer { endCommand() }
            while true {
                do {
                    let receipt = try await sendBatch(batch.map(\.action), seq: mine, oldest: oldest)
                    remoteOutdated = false
                    noteReceipt(receipt, actions: batch.map(\.action))
                    if receipt.ok { armEcho() } else { return false }
                    break
                }
                catch OrbitalRemote.Failure.outdated { remoteOutdated = true; pendingKeys.removeAll(); return false }
                catch let failure as OrbitalRemote.Failure where failure.lostPairing { tokenProblem = true; pendingKeys.removeAll(); return false }
                catch OrbitalRemote.Failure.refused(let line) where line == OrbitalRemote.waitLine {
                    // «Más despacio»: lo que esperaba se tira (y la línea lo marca), no se reintenta encima.
                    droppedKeys += pendingKeys.count + batch.count; pendingKeys.removeAll(); return false
                }
                catch is Stale { droppedKeys += pendingKeys.count + batch.count; pendingKeys.removeAll(); return false }
                catch {
                    tries += 1
                    // El mismo `seq`: si la primera sí llegó y solo se perdió la respuesta, la TV no la aplica otra vez. Pero solo si
                    // la más vieja aún está a tiempo.
                    if tries <= Self.keyRetries, !(error is CancellationError), Date().timeIntervalSince(oldest) < Self.keyFreshness,
                       await Task.nap(nanoseconds: Self.keyRetryNanoseconds) { continue }
                    if !(error is CancellationError) { droppedKeys += pendingKeys.count + batch.count }
                    pendingKeys.removeAll(); missed(error); return false
                }
            }
        }
        return true
    }

    /// La fila sigue a tiempo; si no, se tira entera y lo cuenta.
    private func freshQueue() -> Bool {
        guard let oldest = pendingKeys.first?.at, Date().timeIntervalSince(oldest) >= Self.keyFreshness else { return true }
        droppedKeys += pendingKeys.count
        pendingKeys.removeAll()
        return false
    }

    /// Una tecla que se volvió vieja esperando la red de casa: no se repite por Funnel.
    private struct Stale: Error {}

    private func sendBatch(_ actions: [OrbitalRemote.InputAction], seq: Int, oldest: Date) async throws -> OrbitalRemote.InputReceipt {
        let remote = services.orbital
        if let home, remote.announces("remote_lan") {
            do { return try await remote.input(actions, seq: seq, session: session, home: home) }
            catch let failure as OrbitalRemote.HomeFailure {
                dropHome(failed: failure.route ?? home)   // la TV comparte el `seq` de los dos caminos: se repite por Funnel con el mismo
                guard Date().timeIntervalSince(oldest) < Self.keyFreshness else { throw Stale() }
            }
        }
        return try await remote.input(actions, seq: seq, session: session)
    }

    /// Lo que dice el «recibido»: si la TV no tomó la tecla, a dónde fue (un momento en la línea, o hasta la siguiente que sí).
    func noteReceipt(_ receipt: OrbitalRemote.InputReceipt, actions: [OrbitalRemote.InputAction] = []) {
        refusalTask?.cancel()
        guard !receipt.ok else { refusedTarget = nil; refusedKey = nil; refusedDetail = nil; return }
        refusedKey = receipt.missedKey(actions)
        refusedDetail = receipt.detail
        refusedTarget = receipt.target ?? "other"
        refusalTask = Task { [weak self] in
            guard await Task.nap(for: .seconds(Self.refusalStays)), !Task.isCancelled else { return }
            self?.refusedTarget = nil; self?.refusedKey = nil; self?.refusedDetail = nil
        }
    }
    static let refusalStays: Double = 6

    /// Por qué no llegó, para la línea: a dónde fue si la TV lo dice con un `target` conocido (la app lo dice con sus palabras,
    /// traducidas); solo si no, lo que dijo la TV (`detail`, en español).
    public enum Refusal: Equatable, Sendable { case other, game, offline, said(String), unknown }
    public var refusal: Refusal? {
        guard let refusedTarget else { return nil }
        switch refusedTarget {
        case "other": return .other
        case "game": return .game
        case "offline": return .offline
        default: return refusedDetail.map(Refusal.said) ?? .unknown
        }
    }
}

/// La red del iPhone y la última que se vio (para saber si cambió). `onKey` recibe la clave de cada noticia del sistema
/// (`key`): estado, si va por wifi o por cable, y sus puertas de enlace; el nombre de las interfaces no (cambia solo).
@MainActor final class NetworkWatch {
    var onKey: ((String) -> Void)?
    var seen: String?
    #if canImport(Network)
    private var monitor: NWPathMonitor?
    #endif

    func start() {
        #if canImport(Network)
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let key = Self.key(path)
            Task { @MainActor in self?.onKey?(key) }
        }
        monitor.start(queue: .main)
        self.monitor = monitor
        #endif
    }

    func cancel() {
        #if canImport(Network)
        monitor?.cancel(); monitor = nil
        #endif
        onKey = nil
    }

    nonisolated static func key(status: String, wifi: Bool, wired: Bool, gateways: [String]) -> String {
        "\(status)·\(wifi ? "wifi" : "")\(wired ? "cable" : "")·" + gateways.sorted().joined(separator: ",")
    }

    #if canImport(Network)
    nonisolated static func key(_ path: NWPath) -> String {
        key(status: "\(path.status)", wifi: path.usesInterfaceType(.wifi), wired: path.usesInterfaceType(.wiredEthernet),
            gateways: path.gateways.map { "\($0)" })
    }
    #endif
}
