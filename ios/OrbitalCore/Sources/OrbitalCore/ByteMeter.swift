import Foundation

/// SL-1: los bytes que llegan de la red conforme llegan, no solo al terminar cada pedido. Un pedido de `ParallelStream` es de
/// hasta 4 MB: contado al terminar, una ventana de 10 s daba 0 o más de 3 Mbps aunque la red fuera a 1 Mbps. Cada pedido lleva
/// su sonda (`probe()`), que guarda su tarea de URLSession; el total suma lo ya terminado y lo que va llegando a cada tarea viva.
public final class ByteMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var done = 0
    private var live: [ObjectIdentifier: Probe] = [:]

    public init() {}

    /// Todo lo que llegó, también lo de los pedidos a medias.
    public var total: Int {
        lock.withLock { done + live.values.reduce(0) { $0 + $1.received } }
    }

    /// La sonda de un pedido nuevo: se pasa como `delegate` a `URLSession.data(for:delegate:)` y se cierra con `finish`.
    public func probe() -> Probe {
        let probe = Probe()
        lock.withLock { live[ObjectIdentifier(probe)] = probe }
        return probe
    }

    /// El pedido terminó (bien o mal): lo que alcanzó a llegar queda contado.
    public func finish(_ probe: Probe) {
        lock.withLock {
            guard live.removeValue(forKey: ObjectIdentifier(probe)) != nil else { return }
            done += probe.received
            probe.release()   // la tarea guarda a su sonda (su delegado): sin esto quedaban las dos en un ciclo
        }
    }

    /// Lo que se contó a mano (las pruebas, o un pedido que no pasa por URLSession).
    public func add(_ bytes: Int) { lock.withLock { done += max(0, bytes) } }

    public final class Probe: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionTask?
        /// Lo que lleva recibido su tarea (0 antes de que exista).
        public var received: Int { Int(max(0, lock.withLock { task }?.countOfBytesReceived ?? 0)) }
        public func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) { lock.withLock { self.task = task } }
        func release() { lock.withLock { task = nil } }
        var holdsTask: Bool { lock.withLock { task != nil } }
    }
}
