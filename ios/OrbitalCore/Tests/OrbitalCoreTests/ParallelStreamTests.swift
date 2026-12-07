import XCTest
@testable import OrbitalCore

/// ST6 + ST2 (Fernando, 5 nov): el video en pedazos con varias conexiones y con colchón, servido al reproductor por el
/// intermediario local. Con un origen falso que cuenta cuántas peticiones lleva a la vez.
final class ParallelStreamTests: XCTestCase {
    final class Origin: @unchecked Sendable {
        let bytes: Data
        let lock = NSLock()
        var open = 0, most = 0, ranges: [ClosedRange<Int>] = []
        var failNext = 0
        init(size: Int) { bytes = Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 8) }) }

        var fetch: ParallelStream.Fetch {
            { [self] _, range in
                let fail: Bool = lock.withLock { open += 1; most = max(most, open); ranges.append(range); if failNext > 0 { failNext -= 1; return true }; return false }
                try? await Task.sleep(nanoseconds: 20_000_000)
                lock.withLock { open -= 1 }
                if fail { throw ParallelStream.Failure.refused(503) }
                let end = min(range.upperBound, bytes.count - 1)
                return .init(data: bytes.subdata(in: range.lowerBound..<(end + 1)), total: bytes.count, finalURL: URL(string: "https://rd.example/final.mkv"))
            }
        }
    }

    func folder() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("ps-\(UUID().uuidString)") }
    let small = ParallelStream.Config(connections: 4, chunkBytes: 1 << 20, aheadSeconds: 120, fallbackAheadBytes: 8 << 20, behindBytes: 1 << 20)

    func testReadsTheSameBytesWithSeveralConnectionsAtOnce() async throws {
        let origin = Origin(size: 30 << 20), dir = folder()
        let stream = ParallelStream(url: URL(string: "https://torrentio.example/resolve/x")!, config: small, folder: dir, fetch: origin.fetch)
        let size = try await stream.size()
        XCTAssertEqual(size, 30 << 20)
        var got = Data(), at = 0
        while at < 12 << 20 { let piece = try await stream.read(offset: at, maxLength: 12 << 20 - at, reader: 1); got.append(piece); at += piece.count }
        XCTAssertEqual(got, origin.bytes.subdata(in: 0..<(12 << 20)), "byte por byte, lo mismo que el origen")
        XCTAssertGreaterThan(origin.most, 1, "varias conexiones a la vez")
        XCTAssertLessThanOrEqual(origin.most, 4, "nunca más de las pedidas")
        await stream.close()
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path), "al cerrar se borra lo bajado")
    }

    func testAJumpReadsThereAndOldPiecesAreDeleted() async throws {
        let origin = Origin(size: 40 << 20), dir = folder()
        let stream = ParallelStream(url: URL(string: "https://o.example/v")!, config: small, folder: dir, fetch: origin.fetch)
        _ = try await stream.read(offset: 0, maxLength: 1000, reader: 1)
        let far = 35 << 20 + 123
        let piece = try await stream.read(offset: far, maxLength: 1000, reader: 1)
        XCTAssertEqual(piece, origin.bytes.subdata(in: far..<(far + 1000)))
        try? await Task.sleep(nanoseconds: 200_000_000)
        let left = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        XCTAssertFalse(left.contains("0.part"), "lo de atrás, lejos de donde vas, se borra")
        await stream.close()
    }

    func testRealDebridSayingTooManyLowersTheConnectionsAndRetries() async throws {
        let origin = Origin(size: 8 << 20)
        origin.failNext = 1
        let stream = ParallelStream(url: URL(string: "https://o.example/v")!, config: small, folder: folder(), fetch: origin.fetch)
        let piece = try await stream.read(offset: 0, maxLength: 10, reader: 1)
        XCTAssertEqual(piece, origin.bytes.prefix(10))
        await stream.close()
    }

    func testTheBufferFollowsTheSecondsOnceTheDurationIsKnown() async throws {
        let origin = Origin(size: 100 << 20)
        let config = ParallelStream.Config(connections: 8, chunkBytes: 1 << 20, aheadSeconds: 10, fallbackAheadBytes: 50 << 20, behindBytes: 0)
        let stream = ParallelStream(url: URL(string: "https://o.example/v")!, config: config, folder: folder(), fetch: origin.fetch)
        _ = try await stream.size()
        let before = await stream.aheadBytes
        XCTAssertEqual(before, 50 << 20)
        await stream.setDuration(100)   // 1 MB por segundo: 10 s son 10 MB
        let after = await stream.aheadBytes
        XCTAssertEqual(after, 10 << 20)
        await stream.close()
    }

    func testRanges() {
        XCTAssertEqual(LocalStreamProxy.byteRange(nil, total: 100), 0...99)
        XCTAssertEqual(LocalStreamProxy.byteRange("bytes=10-", total: 100), 10...99)
        XCTAssertEqual(LocalStreamProxy.byteRange("bytes=10-19", total: 100), 10...19)
        XCTAssertEqual(LocalStreamProxy.byteRange("bytes=-10", total: 100), 90...99)
        XCTAssertEqual(LocalStreamProxy.byteRange("bytes=95-500", total: 100), 95...99)
        XCTAssertNil(LocalStreamProxy.byteRange("bytes=100-", total: 100))
        XCTAssertEqual(LocalStreamProxy.parse("GET /s/abc/v.mkv HTTP/1.1\r\nHost: x\r\nRange: bytes=5-9"),
                       .init(method: "GET", path: "/s/abc/v.mkv", range: "bytes=5-9"))
    }

    /// De punta a punta: el reproductor (aquí URLSession) pide al intermediario local, con saltos, y recibe lo del origen.
    func testTheLocalProxyServesRangesLikeTheOrigin() async throws {
        let origin = Origin(size: 10 << 20)
        let stream = ParallelStream(url: URL(string: "https://o.example/v")!, config: small, folder: folder(), fetch: origin.fetch)
        let proxy = LocalStreamProxy()
        let url = try XCTUnwrap(proxy.serve(stream, name: "Dune.mkv"))
        XCTAssertEqual(url.host, "127.0.0.1")
        var request = URLRequest(url: url)
        request.setValue("bytes=3000000-3999999", forHTTPHeaderField: "Range")
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.statusCode, 206)
        XCTAssertEqual(http.value(forHTTPHeaderField: "Content-Range"), "bytes 3000000-3999999/\(10 << 20)")
        XCTAssertEqual(data, origin.bytes.subdata(in: 3_000_000..<4_000_000))
        var head = URLRequest(url: url); head.httpMethod = "HEAD"
        let (_, headResponse) = try await URLSession.shared.data(for: head)
        XCTAssertEqual((headResponse as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Length"), "\(10 << 20)")
        let (whole, _) = try await URLSession.shared.data(from: url)
        XCTAssertEqual(whole, origin.bytes, "sin Range, el archivo entero")
        proxy.release(url)
    }

    /// Fernando, 3 dic 2026 (Los Anillos de Poder en 4K): tras suspender la app, iOS deja el servidor «abierto» pero sordo.
    /// Cada video nuevo, sin otro servido, arranca un servidor nuevo (y `restartListener` lo cierra a mano al volver).
    func testANewVideoGetsAFreshServerAndTheOldAddressStopsServing() async throws {
        let origin = Origin(size: 1 << 20)
        let proxy = LocalStreamProxy()
        let first = try XCTUnwrap(proxy.serve(ParallelStream(url: URL(string: "https://o.example/a")!, config: small, folder: folder(), fetch: origin.fetch)))
        proxy.release(first)
        proxy.restartListener()
        let second = try XCTUnwrap(proxy.serve(ParallelStream(url: URL(string: "https://o.example/b")!, config: small, folder: folder(), fetch: origin.fetch)))
        XCTAssertNotEqual(first.port, second.port, "un servidor nuevo")
        let (data, _) = try await URLSession.shared.data(from: second)
        XCTAssertEqual(data, origin.bytes)
        proxy.release(second)
    }

    /// Fer, 5 dic 2026 (compilación 3202, Downsizing en 4K): «me salgo, un minuto, regreso y me pide y carga de nuevo la
    /// película». iOS congela la app y el servidor local deja de contestar; antes la única salida era pedir el video entero
    /// otra vez. Ahora se levanta en el mismo puerto: la dirección que ya tiene el reproductor vuelve a servir, y lo ya
    /// bajado sale del aparato sin volver a la red.
    func testADeafServerComesBackOnTheSamePortAndTheSameAddressServesWhatWasAlreadyDownloaded() async throws {
        let origin = Origin(size: 6 << 20)
        let stream = ParallelStream(url: URL(string: "https://o.example/v")!, config: small, folder: folder(), fetch: origin.fetch)
        let proxy = LocalStreamProxy()
        let url = try XCTUnwrap(proxy.serve(stream, name: "Downsizing.mkv"))
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.setValue("bytes=1000000-1999999", forHTTPHeaderField: "Range")
        let (before, _) = try await URLSession.shared.data(for: request)
        XCTAssertEqual(before, origin.bytes.subdata(in: 1_000_000..<2_000_000))
        // El colchón termina de bajar (el archivo es chico) y ya no se le pide nada más a la red.
        var asked = -1
        for _ in 0..<50 { let now = origin.lock.withLock { origin.open == 0 ? origin.ranges.count : -2 }; if now == asked { break }; asked = now; try? await Task.sleep(nanoseconds: 150_000_000) }

        proxy.goDeafForTesting()
        var answers = true
        for _ in 0..<40 where answers { answers = await proxy.answers(url, within: 0.3); if answers { try? await Task.sleep(nanoseconds: 25_000_000) } }
        XCTAssertFalse(answers, "sordo: la dirección ya no contesta")

        let revived = await proxy.revive()
        XCTAssertTrue(revived, "se levanta otra vez en el mismo puerto")
        let back = await proxy.answers(url)
        XCTAssertTrue(back, "la misma dirección vuelve a contestar")
        let (after, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 206)
        XCTAssertEqual(after, before, "los mismos bytes, en la misma dirección")
        XCTAssertEqual(origin.lock.withLock { origin.ranges.count }, asked, "lo ya bajado sale del aparato: no se vuelve a pedir a la red")

        // Y aunque el de antes siguiera abierto (sordo de verdad, como lo deja iOS): se cierra y el mismo puerto sirve.
        let again = await proxy.revive()
        XCTAssertTrue(again)
        let (third, _) = try await URLSession.shared.data(for: request)
        XCTAssertEqual(third, before)
        XCTAssertEqual(proxy.serve(ParallelStream(url: URL(string: "https://o.example/w")!, config: small, folder: folder(), fetch: origin.fetch))?.port, url.port,
                       "con un video servido, el servidor no se cambia de puerto")
        proxy.release(url)
    }

    /// Lo que iba en camino al congelarse la app se queda colgado en una conexión que iOS ya cortó: al volver se suelta y se
    /// pide otra vez de inmediato (antes, quien lo esperaba se quedaba hasta 20 s sin nada).
    func testRearmAsksAgainForWhatWasHanging() async throws {
        let origin = Origin(size: 40 << 20)
        let hanging = Flag(), calls = Counter()
        let fetch: ParallelStream.Fetch = { url, range in
            calls.add()
            if hanging.isOn { try? await Task.sleep(nanoseconds: 60_000_000_000); throw ParallelStream.Failure.empty }
            return try await origin.fetch(url, range)
        }
        let stream = ParallelStream(url: URL(string: "https://o.example/v")!, config: small, folder: folder(), fetch: fetch)
        let first = try await stream.read(offset: 0, maxLength: 100, reader: 1)
        XCTAssertEqual(first, origin.bytes.subdata(in: 0..<100))
        await stream.finished(reader: 1)
        for _ in 0..<100 { if origin.lock.withLock({ origin.open }) == 0 { break }; try? await Task.sleep(nanoseconds: 20_000_000) }
        hanging.isOn = true
        let far = 35 << 20 + 7
        let waiting = Task { try await stream.read(offset: far, maxLength: 100, reader: 2) }
        try? await Task.sleep(nanoseconds: 150_000_000)   // ya está pedido y colgado
        hanging.isOn = false
        let before = calls.value
        await stream.rearm()
        let piece = try await waiting.value
        XCTAssertEqual(piece, origin.bytes.subdata(in: far..<(far + 100)), "quien esperaba recibe lo suyo")
        XCTAssertGreaterThan(calls.value, before, "se pidió otra vez")
        let again = try await stream.read(offset: far, maxLength: 100, reader: 3)
        XCTAssertEqual(again, piece, "y lo bajado sigue ahí")
        await stream.close()
    }

    final class Flag: @unchecked Sendable { private let lock = NSLock(); private var on = false
        var isOn: Bool { get { lock.withLock { on } } set { lock.withLock { on = newValue } } } }
    final class Counter: @unchecked Sendable { private let lock = NSLock(); private var n = 0
        func add() { lock.withLock { n += 1 } }
        var value: Int { lock.withLock { n } } }
}

/// Con un origen real por la red (solo con ORBITAL_LIVE_STREAM=<dirección>): un servidor que, como Real-Debrid, da los
/// pedazos que se le piden y tiene un tope por conexión. Por el intermediario, el reproductor lee lo mismo y más rápido.
/// (Los archivos de prueba públicos, OVH y Hetzner, castigan varias conexiones a la vez: no sirven para esto.)
final class ParallelStreamLiveTests: XCTestCase {
    func testLiveThroughputAgainstOneConnection() async throws {
        guard let text = ProcessInfo.processInfo.environment["ORBITAL_LIVE_STREAM"], let origin = URL(string: text) else { throw XCTSkip("sin origen") }
        let want = 48 << 20
        var direct = URLRequest(url: origin); direct.setValue("bytes=0-\(want - 1)", forHTTPHeaderField: "Range")
        var t = Date()
        let (one, _) = try await URLSession.shared.data(for: direct)
        let single = Double(one.count) / Date().timeIntervalSince(t)
        let stream = ParallelStream(url: origin, config: .wifi, folder: FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID())"),
                                    fetch: ParallelStream.urlSessionFetch(headers: [:]))
        let proxy = LocalStreamProxy()
        let url = try XCTUnwrap(proxy.serve(stream))
        var request = URLRequest(url: url); request.setValue("bytes=0-\(want - 1)", forHTTPHeaderField: "Range")
        t = Date()
        let (many, _) = try await URLSession.shared.data(for: request)
        let parallel = Double(many.count) / Date().timeIntervalSince(t)
        print(String(format: "EN VIVO: una conexión %.1f MB/s · intermediario %.1f MB/s", single / 1e6, parallel / 1e6))
        XCTAssertEqual(many, one)
        XCTAssertGreaterThan(parallel, single * 2)
        proxy.release(url)
    }
}

final class StreamWarmupTests: XCTestCase {
    func testOncePerLinkEveryTenMinutes() {
        let url = URL(string: "https://torrentio.example/resolve/realdebrid/K/\(UUID())/x.mkv")!, now = Date()
        XCTAssertTrue(StreamWarmup.warm(url, now: now))
        XCTAssertFalse(StreamWarmup.warm(url, now: now.addingTimeInterval(60)), "no se repite al volver a la ficha")
        XCTAssertTrue(StreamWarmup.warm(url, now: now.addingTimeInterval(601)))
        XCTAssertFalse(StreamWarmup.warm(URL(fileURLWithPath: "/tmp/x.mkv")), "tus descargas, no")
    }

    func testTheEngineWarmsWhenTheAppSetsItExceptFor4K() {
        let seen = Box()
        StreamWarmup.engineWarm = { url, _ in seen.add(url) }
        defer { StreamWarmup.engineWarm = nil }
        let a = URL(string: "https://torrentio.example/engine/a.mkv")!, b = URL(string: "https://torrentio.example/engine/b.mkv")!
        XCTAssertTrue(StreamWarmup.warm(a))
        XCTAssertTrue(StreamWarmup.warm(b, parallel: true))
        XCTAssertEqual(seen.urls, [a], "el 4K va por el intermediario: el motor no lo calienta")
    }

    final class Box: @unchecked Sendable {
        let lock = NSLock(); var urls: [URL] = []
        func add(_ url: URL) { lock.withLock { urls.append(url) } }
    }

    func testTheSpanishVariantTrackIsRememberedByLinkThenTitle() {
        let defaults = UserDefaults(suiteName: "variant-\(UUID())")!
        let memory = AudioVariantMemory(defaults: defaults)
        XCTAssertNil(memory.index(variant: "es-419", keys: ["https://x/1.mkv", "tt1"]))
        memory.remember(2, variant: "es-419", keys: ["https://x/1.mkv", "tt1"])
        XCTAssertEqual(memory.index(variant: "es-419", keys: ["https://x/2.mkv", "tt1"]), 2, "otro episodio: lo del título")
        memory.remember(3, variant: "es-419", keys: ["https://x/2.mkv"])
        XCTAssertEqual(memory.index(variant: "es-419", keys: ["https://x/2.mkv", "tt1"]), 3, "el enlace antes que el título")
        XCTAssertNil(memory.index(variant: "es-ES", keys: ["https://x/1.mkv", "tt1"]), "cada variante, la suya")
    }
}
