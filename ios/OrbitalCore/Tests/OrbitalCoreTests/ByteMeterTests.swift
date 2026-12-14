import XCTest
@testable import OrbitalCore

/// SL-1, revisión 4: lo bajado se cuenta conforme llega, no al terminar cada pedido (de hasta 4 MB). Con el intermediario
/// local como origen: el primer trozo llega y los demás se quedan esperando; el medidor ya debe contar el primero.
final class ByteMeterTests: XCTestCase {
    final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var open = false
        func release() { lock.withLock { open = true } }
        var isOpen: Bool { lock.withLock { open } }
    }

    /// Ronda 2: la sonda suelta su tarea al terminar (la tarea guarda a su delegado: era un ciclo que no se liberaba).
    func testAFinishedProbeLetsGoOfItsTask() {
        let meter = ByteMeter(), probe = meter.probe()
        let task = URLSession.shared.dataTask(with: URL(string: "https://o.example/v")!)
        probe.urlSession(URLSession.shared, didCreateTask: task)
        XCTAssertTrue(probe.holdsTask)
        meter.finish(probe)
        XCTAssertFalse(probe.holdsTask)
        task.cancel()
    }

    func testBytesCountWhileTheRequestIsStillArriving() async throws {
        let chunk = 256 << 10, size = 4 * chunk
        let bytes = Data((0..<size).map { UInt8(truncatingIfNeeded: $0) })
        let gate = Gate()
        let config = ParallelStream.Config(connections: 2, chunkBytes: chunk, aheadSeconds: 120, fallbackAheadBytes: size, behindBytes: size)
        let origin = ParallelStream(url: URL(string: "https://o.example/v")!, config: config,
                                    folder: FileManager.default.temporaryDirectory.appendingPathComponent("bm-\(UUID().uuidString)")) { _, range in
            if range.lowerBound > 0 { while !gate.isOpen { try? await Task.sleep(nanoseconds: 20_000_000) } }
            let end = min(range.upperBound, size - 1)
            return .init(data: bytes.subdata(in: range.lowerBound..<(end + 1)), total: size, finalURL: nil)
        }
        let proxy = LocalStreamProxy()
        let url = try XCTUnwrap(proxy.serve(origin, name: "v.mkv"))
        defer { gate.release(); proxy.release(url) }

        let meter = ByteMeter()
        let fetch = ParallelStream.urlSessionFetch(headers: [:], meter: meter)
        let request = Task { try await fetch(url, 0...(size - 1)) }
        var seen = 0
        for _ in 0..<250 where seen < chunk {
            try await Task.sleep(nanoseconds: 20_000_000)
            seen = meter.total
        }
        XCTAssertGreaterThanOrEqual(seen, chunk, "el primer trozo ya cuenta aunque el pedido siga abierto")
        gate.release()
        let piece = try await request.value
        XCTAssertEqual(piece.data.count, size)
        XCTAssertEqual(meter.total, size, "al terminar, todo contado una vez")
    }
}
