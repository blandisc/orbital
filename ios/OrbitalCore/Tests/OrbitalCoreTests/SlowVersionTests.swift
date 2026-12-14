import XCTest
@testable import OrbitalCore

/// SL-1 (Fernando, 14 dic 2026, la regla de la TV en el iPhone): tres esperas del búfer en dos minutos bajando a menos de
/// 2 Mbps es una versión lenta; la otra es del mismo idioma (latino no es castellano), arranca al instante y no es la misma.
final class SlowVersionTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_760_000_000)

    func testTheThresholdsAreTheTVOnes() {
        XCTAssertEqual(SlowVersion.waits, 3, "tres esperas, como `SLOW_WAITS` en la TV")
        XCTAssertEqual(SlowVersion.window, 120, "en dos minutos, como `SLOW_WINDOW`")
        XCTAssertEqual(SlowVersion.mbps, 2, "a menos de 2 Mbps, como `SLOW_MBPS`")
    }

    func testThreeWaitsInTwoMinutesBelowTwoMbpsIsSlow() {
        let waits = [t0, t0.addingTimeInterval(40), t0.addingTimeInterval(110)]
        let now = t0.addingTimeInterval(110)
        XCTAssertTrue(SlowVersion.tooSlow(waits: waits, now: now, mbps: 1.9))
        XCTAssertFalse(SlowVersion.tooSlow(waits: waits, now: now, mbps: 2.0), "a 2 Mbps o más es tu internet llenando, no la versión")
        XCTAssertFalse(SlowVersion.tooSlow(waits: waits, now: now, mbps: nil), "sin saber la velocidad, no se cambia")
        XCTAssertFalse(SlowVersion.tooSlow(waits: Array(waits.prefix(2)), now: now, mbps: 0.4), "dos esperas no bastan")
    }

    func testWaitsOlderThanTwoMinutesDoNotCount() {
        let waits = [t0, t0.addingTimeInterval(60), t0.addingTimeInterval(121)]
        XCTAssertFalse(SlowVersion.tooSlow(waits: waits, now: t0.addingTimeInterval(121), mbps: 0.5), "la primera ya salió de la ventana")
        XCTAssertEqual(SlowVersion.recent(waits, now: t0.addingTimeInterval(121)).count, 2)
    }

    func testSpeedComesFromTheBytesOfTheLastSeconds() {
        let samples: [(at: Date, bytes: Int)] = [(t0, 0), (t0.addingTimeInterval(20), 1_000_000), (t0.addingTimeInterval(24), 1_500_000)]
        let mbps = SlowVersion.mbps(samples, now: t0.addingTimeInterval(24))
        XCTAssertEqual(try XCTUnwrap(mbps), 1.0, accuracy: 0.001, "500 KB en 4 s = 1 Mbps (lo de hace 24 s ya no cuenta)")
        XCTAssertNil(SlowVersion.mbps([(t0, 0)], now: t0), "una sola muestra no dice la velocidad")
        XCTAssertNil(SlowVersion.mbps([(t0, 900), (t0.addingTimeInterval(3), 10)], now: t0.addingTimeInterval(3)), "otro archivo: el contador volvió a empezar")
        XCTAssertNil(SlowVersion.mbps([(t0, 500), (t0.addingTimeInterval(5), 500)], now: t0.addingTimeInterval(5)), "sin bytes nuevos no hay dato, no «0 Mbps»")
    }

    private func source(_ i: Int, _ name: String, url: String, audio: [AudioLanguage], cached: Bool = true) -> Source {
        var s = Source(index: i, addon: "T", stream: ["title": .string(name), "url": .string(url)], transportURL: "")
        s.release = name; s.audio = audio; s.debrid = true; s.cached = cached
        return s
    }

    func testTheOtherVersionIsTheSameLanguage() {
        let current = source(0, "Show.LATINO.720p", url: "https://rd.example/a.mkv", audio: [AudioLanguage("es-419", .name)])
        let castilian = source(1, "Show.CASTELLANO.1080p", url: "https://rd.example/b.mkv", audio: [AudioLanguage("es-ES", .name)])
        let english = source(2, "Show.1080p", url: "https://rd.example/c.mkv", audio: [AudioLanguage("en", .original)])
        let maybe = source(3, "Show.MULTI.1080p", url: "https://rd.example/d.mkv", audio: [AudioLanguage("es-419", .maybe)])
        let latino = source(4, "Show.LATINO.1080p", url: "https://rd.example/e.mkv", audio: [AudioLanguage("es-419", .name)])
        let all = [current, castilian, english, maybe, latino]
        let pick = SlowVersion.alternative(all, current: current, language: "es-419", skip: [], checked: { _ in nil })
        XCTAssertEqual(pick?.index, latino.index, "latino con latino; nunca castellano, inglés ni un «tal vez»")
        XCTAssertNil(SlowVersion.alternative([current, castilian, english], current: current, language: "es-419", skip: [], checked: { _ in nil }),
                     "sin otra en tu idioma no se cambia")
        XCTAssertEqual(SlowVersion.alternative(all, current: english, language: "en", skip: [], checked: { _ in nil })?.index, nil,
                       "en inglés no hay otra")
    }

    func testCheckedTracksWinOverTheName() {
        let current = source(0, "Show.LATINO.720p", url: "https://rd.example/a.mkv", audio: [AudioLanguage("es-419", .name)])
        let liar = source(1, "Show.LATINO.1080p", url: "https://rd.example/b.mkv", audio: [AudioLanguage("es-419", .name)])
        let pick = SlowVersion.alternative([current, liar], current: current, language: "es-419", skip: [],
                                           checked: { $0 == liar.key ? [AudioLanguage("en", .checked)] : nil })
        XCTAssertNil(pick, "al abrirla traía inglés: no es tu idioma aunque el nombre diga latino")
    }

    /// Ronda 2: en una lista renovada la misma versión lenta llega con otro número, otro enlace y sin nombre de archivo.
    func testTheSameVersionWithAnotherNumberIsNotTheOther() {
        let current = source(0, "Show.1080p", url: "https://rd.example/old-link.mkv", audio: [AudioLanguage("en", .name)])
        let again = source(7, "Show.1080p", url: "https://rd.example/new-link.mkv", audio: [AudioLanguage("en", .name)])
        XCTAssertEqual(again.key, current.key, "precondición: es la misma versión")
        XCTAssertNil(SlowVersion.alternative([again], current: current, language: "en", skip: [], checked: { _ in nil }))
    }

    func testNotTheSameFileNotFailedAndOnlyInstant() {
        let current = source(0, "Show.1080p", url: "https://rd.example/a.mkv", audio: [AudioLanguage("en", .name)])
        let sameLink = source(1, "Show.1080p.other", url: "https://rd.example/a.mkv", audio: [AudioLanguage("en", .name)])
        let failed = source(2, "Show.720p", url: "https://rd.example/f.mkv", audio: [AudioLanguage("en", .name)])
        let toDownload = source(3, "Show.2160p", url: "https://rd.example/d.mkv", audio: [AudioLanguage("en", .name)], cached: false)
        let good = source(4, "Show.WEB.1080p", url: "https://rd.example/g.mkv", audio: [AudioLanguage("en", .name)])
        let pick = SlowVersion.alternative([current, sameLink, failed, toDownload, good], current: current, language: "en", skip: [failed.index],
                                           checked: { _ in nil })
        XCTAssertEqual(pick?.index, good.index, "ni el mismo enlace, ni una que falló, ni una que Real-Debrid tendría que bajar")
    }
}
