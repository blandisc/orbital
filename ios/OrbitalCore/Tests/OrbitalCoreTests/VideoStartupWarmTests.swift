import XCTest
@testable import OrbitalCore

/// Arranque del video (6 dic): S4 (no esperar a Trakt más de un tope) y S2 (el principio de un 4K bajado desde la ficha).
final class VideoStartupWarmTests: XCTestCase {
    // MARK: S4
    func testResumeWaitHasAShortCapAndADownloadDoesNotWait() {
        XCTAssertLessThanOrEqual(PlaybackRules.resumeWaitLimit, 1, "a Trakt se le espera a lo más un segundo")
        XCTAssertEqual(PlaybackRules.resumeWaitLimitLocalFile, 0, "un archivo del iPhone abre con lo de aquí, sin esperar a Trakt")
    }

    func testDeadlineGivesTheValueWhenItArrivesInTime() async {
        let quick = Task<Int, Never> { 7 }
        let value = await ResumeWait.value(of: quick, within: 1)
        XCTAssertEqual(value, 7)
    }

    func testDeadlineGivesUpOnASlowTaskButTheTaskStillFinishes() async {
        let slow = Task<Int, Never> { try? await Task.sleep(nanoseconds: 300_000_000); return 9 }
        let started = Date()
        let value = await ResumeWait.value(of: slow, within: 0.05)
        XCTAssertNil(value)
        XCTAssertLessThan(Date().timeIntervalSince(started), 0.25, "no espera a la tarea lenta")
        let late = await slow.value
        XCTAssertEqual(late, 9, "la respuesta tardía sigue llegando (para saltar después)")
    }

    // MARK: S2
    final class Origin: @unchecked Sendable {
        let bytes = Data(repeating: 7, count: 40 << 20)
        let lock = NSLock()
        var ranges: [ClosedRange<Int>] = []
        var fetch: ParallelStream.Fetch {
            { [self] _, range in
                lock.withLock { ranges.append(range) }
                let end = min(range.upperBound, bytes.count - 1)
                return .init(data: bytes.subdata(in: range.lowerBound..<(end + 1)), total: bytes.count, finalURL: nil)
            }
        }
    }

    func testPrefetchBringsOnlyTheOpeningBytes() async {
        let origin = Origin()
        let config = ParallelStream.Config.wifi
        let stream = ParallelStream(url: URL(string: "https://rd.example/v.mkv")!, config: config,
                                    folder: FileManager.default.temporaryDirectory.appendingPathComponent("pw-\(UUID().uuidString)"), fetch: origin.fetch)
        await stream.prefetch(bytes: ParallelPrewarm.bytes)
        let done = await stream.doneChunks
        XCTAssertEqual(done, Set(0..<(ParallelPrewarm.bytes / config.chunkBytes)), "solo el principio, sin colchón")
        let asked = origin.lock.withLock { origin.ranges.map(\.upperBound).max() ?? 0 }
        XCTAssertLessThan(asked, ParallelPrewarm.bytes, "nada más allá de lo del arranque")
        await stream.close()
    }

    func testTheWatchButtonAdoptsTheWarmStreamOnceAndOnlyOnWifi() async {
        let origin = Origin()
        ParallelPrewarm.make = { url in
            ParallelStream(url: url, config: .wifi, folder: FileManager.default.temporaryDirectory.appendingPathComponent("pw-\(UUID().uuidString)"), fetch: origin.fetch)
        }
        defer { ParallelPrewarm.drop(); ParallelPrewarm.allowed = nil }
        let final = URL(string: "https://rd.example/final.mkv")!, addon = URL(string: "https://torrentio.example/resolve/x")!
        ParallelPrewarm.allowed = { false }
        XCTAssertFalse(ParallelPrewarm.start(final), "con datos móviles no se baja nada")
        ParallelPrewarm.allowed = { true }
        XCTAssertTrue(ParallelPrewarm.start(final, aliases: [addon]))
        XCTAssertNotNil(ParallelPrewarm.take(addon), "«Ver» con el enlace del complemento también lo encuentra")
        XCTAssertNil(ParallelPrewarm.take(final), "ya es del reproductor: no se entrega dos veces")
        let at = Date()
        ParallelPrewarm.start(final, now: at)
        XCTAssertNil(ParallelPrewarm.take(final, now: at.addingTimeInterval(ParallelPrewarm.lifetime + 1)), "caducado: no se adopta")
    }
}
