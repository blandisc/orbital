import XCTest
@testable import OrbitalCore


/// 30 nov 2026: con el reloj del iPhone adelantado un día (y luego corregido), lo de la TV u otro aparato no entraba a «Seguir
/// viendo» hasta alcanzar esa fecha.
final class ClockAheadMergeTests: XCTestCase {
    func testAStampFromTheFutureDoesNotBlockWhatCameLater() {
        let now = Date().timeIntervalSince1970
        var e = LibraryEntry(metaID: "tt1", kind: "movie", name: "X")
        e.videoID = "tt1"; e.position = 600; e.duration = 7200; e.updatedAt = now + 86_400
        let p = TraktPlayback(id: 1, progress: 50, pausedAt: Date(timeIntervalSince1970: now + 3600), target: TraktTarget(imdb: "tt1"))
        XCTAssertNotNil(LibraryMerge.playback(e, p))
    }
}

/// Lo guardado en disco con su fecha (Real-Debrid, Top 10, Letterboxd, Cinemeta, TMDB, pósters) se da por vencido si su fecha
/// quedó en el futuro: `(0..<ttl).contains(edad)`, no `edad < ttl` (con el reloj adelantado y luego corregido, nunca vencía).
final class FutureStampCacheTests: XCTestCase {
    func testDiskCachesTreatAFutureStampAsExpired() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 { root.deleteLastPathComponent() }
        let files = ["OrbitalAddons/Debrid.swift", "OrbitalCore/Charts.swift", "OrbitalCore/Letterboxd.swift", "OrbitalCore/Cinemeta.swift",
                     "OrbitalCore/Tmdb.swift", "OrbitalCore/PosterSource.swift"]
        let regex = try NSRegularExpression(pattern: #"timeIntervalSince\((?:[^()]|\([^()]*\))*\) < "#)
        var bad: [String] = []
        for file in files {
            let text = try String(contentsOf: root.appendingPathComponent("Sources/\(file)"), encoding: .utf8)
            for (i, line) in text.components(separatedBy: "\n").enumerated()
            where regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil { bad.append("\(file):\(i + 1)") }
        }
        XCTAssertEqual(bad, [], "usa (0..<ttl).contains(edad) para que una fecha en el futuro cuente como vencida")
    }
}

/// 30 nov 2026: cada película que se consultaba en Letterboxd dejaba una llave para siempre en UserDefaults (que se lee entero al
/// abrir la app). Ahora tienen tope.
final class LetterboxdSavedLimitTests: XCTestCase {
    func testFilmPagesAreRememberedWithALimit() async {
        let kv = InMemoryKeyValueStore()
        let letterboxd = Letterboxd(http: FakeHTTP(), kv: kv)
        for i in 0..<(Letterboxd.savedLimit + 20) { _ = await letterboxd.info(imdb: "tt\(1000 + i)") }
        let saved = (kv.keys(prefix: "lb-info.") ?? []).filter { $0 != "lb-info.index" }
        XCTAssertGreaterThan(saved.count, 0, "lo que Letterboxd dijo que no tiene sí se recuerda")
        XCTAssertLessThanOrEqual(saved.count, Letterboxd.savedLimit)
    }
}
