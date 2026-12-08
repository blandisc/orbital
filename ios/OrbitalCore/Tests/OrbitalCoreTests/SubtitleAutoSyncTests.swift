import Foundation
import XCTest
@testable import OrbitalCore

/// SU-A: la sincronía automática de subtítulos del iPhone, con las mismas reglas que la TV (ST2).
final class SubtitleAutoSyncTests: XCTestCase {
    private typealias Span = SubtitleAutoSync.Span

    /// Los casos compartidos con la TV (`tests/fixtures/subsync/casos.json`, también en `tests/test_subsync.py`).
    func testSharedCasesMatchTheTV() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("tests/fixtures/subsync/casos.json"))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let cases = try XCTUnwrap(json["casos"] as? [[String: Any]])
        XCTAssertEqual(cases.count, 6)
        func spans(_ v: Any?) throws -> [Span] { try XCTUnwrap(v as? [[Double]]).map { Span($0[0], $0[1]) } }
        for c in cases {
            let name = c["nombre"] as? String ?? "?"
            let heard = try XCTUnwrap(c["oido"] as? [Double])
            let fixed = SubtitleAutoSync.decide(SubtitleAutoSync.bestOffset(speech: try spans(c["voz"]), heard: Span(heard[0], heard[1]), subs: try spans(c["frases"])))
            if let want = c["espera"] as? Double {
                let got = try XCTUnwrap(fixed, name)
                XCTAssertEqual(got, want, accuracy: 0.2, name)
            } else {
                XCTAssertNil(fixed, name)
            }
        }
    }

    func testReadsSrtAndVttTimes() {
        let text = "1\n00:00:01,500 --> 00:00:03,25\nHola\n\n2\n01:02:03.004 --> 01:02:04.000\nAdiós\n\n3\n00:00:05,000 --> 00:00:04,000\nmal\n"
        XCTAssertEqual(SubtitleAutoSync.cues(text), [Span(1.5, 3.25), Span(3723.004, 3724.0)])
    }

    /// El volumen: −32 dB es la raya; un silencio corto (menos de 0,35 s) sigue siendo voz.
    func testVolumeFindsVoiceLikeSilencedetect() {
        var ears = VoiceDetector(sampleRate: 1000)
        XCTAssertGreaterThan(VoiceDetector.dbfs(ArraySlice(Array(repeating: Float(0.05), count: 10))), -32)   // ≈ −26 dB
        XCTAssertLessThan(VoiceDetector.dbfs(ArraySlice(Array(repeating: Float(0.01), count: 10))), -32)      // −40 dB
        func tone(_ s: Double) -> [Float] { Array(repeating: 0.2, count: Int(s * 1000)) }
        func quiet(_ s: Double) -> [Float] { Array(repeating: 0.001, count: Int(s * 1000)) }
        ears.feed(tone(1.0) + quiet(0.2) + tone(1.0) + quiet(1.0) + tone(0.5) + quiet(1.0), at: 10)
        XCTAssertEqual(ears.speech.count, 2)
        XCTAssertEqual(ears.speech[0].start, 10, accuracy: 0.03)
        XCTAssertEqual(ears.speech[0].end, 12.2, accuracy: 0.03)
        XCTAssertEqual(ears.speech[1].start, 13.2, accuracy: 0.03)
        XCTAssertEqual(ears.speech[1].end, 13.7, accuracy: 0.03)
    }

    /// De punta a punta con audio de mentira: oye 150 s seguidos y encuentra que el subtítulo va 3 s tarde.
    func testListensAndFindsTheDelay() {
        let (speech, audio) = Self.film(seconds: 200)
        let srt = Self.srt(speech.map { Span($0.start + 3, $0.end + 3) })
        var listener = SubtitleSyncListener(subtitle: srt, sampleRate: 1000)
        XCTAssertTrue(listener.usable)
        var outcome: SubtitleSyncListener.Outcome?
        var t = 0.0
        while outcome == nil, t < 200 {
            let chunk = Array(audio[Int(t * 1000)..<Int((t + 0.5) * 1000)])
            outcome = listener.feed(chunk, at: t, discontinuity: t == 0, now: t)
            t += 0.5
        }
        guard case .fix(let shift) = outcome else { return XCTFail("\(String(describing: outcome))") }
        XCTAssertEqual(shift, -3, accuracy: 0.3)
        XCTAssertGreaterThanOrEqual(t, SubtitleAutoSync.listen)
    }

    /// Si adelantas o regresas, lo oído se tira y se vuelve a empezar; a los 15 minutos reales se rinde.
    func testSeekRestartsAndGivesUp() {
        let (speech, audio) = Self.film(seconds: 100)
        var listener = SubtitleSyncListener(subtitle: Self.srt(speech), sampleRate: 1000)
        XCTAssertNil(listener.feed(Array(audio[0..<5000]), at: 0, discontinuity: true, now: 0))
        XCTAssertGreaterThan(listener.progress, 0)
        XCTAssertNil(listener.feed(Array(audio[0..<100]), at: 60, discontinuity: false, now: 1))   // brincaste
        XCTAssertLessThan(listener.progress, 0.01)
        XCTAssertNil(listener.feed(Array(audio[0..<100]), at: 60.09, discontinuity: false, now: 2))   // un traslape mínimo no es regresar
        XCTAssertGreaterThan(listener.progress, 0)
        XCTAssertEqual(listener.feed(Array(audio[0..<100]), at: 60.19, discontinuity: false, now: 900), .unsure)
    }

    func testFewCuesAreLeftAlone() {
        XCTAssertFalse(SubtitleSyncListener(subtitle: Self.srt((0..<10).map { Span(Double($0) * 5, Double($0) * 5 + 2) })).usable)
    }

    // MARK: - De mentira

    private static func film(seconds: Double) -> ([Span], [Float]) {
        var rng = SystemRandomNumberGenerator.Seeded(7)
        var speech: [Span] = [], t = 5.0
        while t < seconds - 5 {
            let talk = 1 + 3 * rng.next01()
            speech.append(Span(t, t + talk))
            t += talk + 0.6 + 4.4 * rng.next01()
        }
        var audio = [Float](repeating: 0.002, count: Int(seconds * 1000))
        for s in speech { for i in Int(s.start * 1000)..<min(audio.count, Int(s.end * 1000)) { audio[i] = i % 2 == 0 ? 0.2 : -0.2 } }
        return (speech, audio)
    }

    private static func srt(_ cues: [Span]) -> String {
        func ts(_ x: Double) -> String {
            let ms = Int((max(0, x) * 1000).rounded())
            return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60000 % 60, ms / 1000 % 60, ms % 1000)
        }
        return cues.enumerated().map { "\($0.offset + 1)\n\(ts($0.element.start)) --> \(ts($0.element.end))\nHola\n" }.joined(separator: "\n")
    }
}

private extension SystemRandomNumberGenerator {
    /// Un generador fijo (LCG) para que la escena de mentira sea siempre la misma.
    struct Seeded { var state: UInt64; init(_ seed: UInt64) { state = seed }
        mutating func next01() -> Double { state = state &* 6364136223846793005 &+ 1442695040888963407; return Double(state >> 11) / Double(1 << 53) }
    }
}
