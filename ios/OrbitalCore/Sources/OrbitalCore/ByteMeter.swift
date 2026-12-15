import Foundation
import os

/// SL-1: los bytes que llegan de la red conforme llegan, no solo al terminar cada pedido. Un pedido de `ParallelStream` es de
/// hasta 4 MB: contado al terminar, una ventana de 10 s daba 0 o más de 3 Mbps aunque la red fuera a 1 Mbps. Cada pedido lleva
/// su sonda (`probe()`), que guarda su tarea de URLSession; el total suma lo ya terminado y lo que va llegando a cada tarea viva.
public final class ByteMeter: Sendable {
    private struct State: Sendable {
        var done = 0
        var live: [ObjectIdentifier: Probe] = [:]
    }
    // Un candado con su estado adentro (`OSAllocatedUnfairLock`): un tipo Sendable de verdad, sin `@unchecked`.
    private let state = OSAllocatedUnfairLock(initialState: State())

    public init() {}

    /// Todo lo que llegó, también lo de los pedidos a medias.
    public var total: Int {
        state.withLock { $0.done + $0.live.values.reduce(0) { $0 + $1.received } }
    }

    /// La sonda de un pedido nuevo: se pasa como `delegate` a `URLSession.data(for:delegate:)` y se cierra con `finish`.
    public func probe() -> Probe {
        let probe = Probe()
        state.withLock { $0.live[ObjectIdentifier(probe)] = probe }
        return probe
    }

    /// El pedido terminó (bien o mal): lo que alcanzó a llegar queda contado.
    public func finish(_ probe: Probe) {
        state.withLock {
            guard $0.live.removeValue(forKey: ObjectIdentifier(probe)) != nil else { return }
            $0.done += probe.received
            probe.release()   // la tarea guarda a su sonda (su delegado): sin esto quedaban las dos en un ciclo
        }
    }

    /// Lo que se contó a mano (las pruebas, o un pedido que no pasa por URLSession).
    public func add(_ bytes: Int) { state.withLock { $0.done += max(0, bytes) } }

    public final class Probe: NSObject, URLSessionTaskDelegate, Sendable {
        private let task = OSAllocatedUnfairLock<URLSessionTask?>(initialState: nil)
        /// Lo que lleva recibido su tarea (0 antes de que exista).
        public var received: Int { Int(max(0, task.withLock { $0 }?.countOfBytesReceived ?? 0)) }
        public func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) { self.task.withLock { $0 = task } }
        func release() { task.withLock { $0 = nil } }
        var holdsTask: Bool { task.withLock { $0 != nil } }
    }
}
