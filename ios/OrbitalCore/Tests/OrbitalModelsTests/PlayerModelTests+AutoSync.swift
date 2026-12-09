import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// SU-A: el subtítulo de internet se pone a tiempo solo, como ST2 en la TV (las reglas, en `SubtitleAutoSyncTests`).
extension PlayerModelTests {
    /// Voz de mentira (1 kHz de muestreo) y un .srt que sale `late` s tarde.
    private func scene(late: Double) -> (srt: String, chunks: [VoiceChunk]) {
        var speech: [(Double, Double)] = [], t = 5.0, seed: UInt64 = 7
        func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 11) / Double(1 << 53) }
        while t < 200 { let talk = 1 + 3 * next(); speech.append((t, t + talk)); t += talk + 0.6 + 4.4 * next() }
        var audio = [Float](repeating: 0.002, count: 200_000)
        for (s, e) in speech { for i in Int(s * 1000)..<min(audio.count, Int(e * 1000)) { audio[i] = i % 2 == 0 ? 0.2 : -0.2 } }
        func ts(_ x: Double) -> String { let ms = Int((x * 1000).rounded()); return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60000 % 60, ms / 1000 % 60, ms % 1000) }
        let srt = speech.enumerated().map { "\($0.offset + 1)\n\(ts($0.element.0 + late)) --> \(ts($0.element.1 + late))\nHola\n" }.joined(separator: "\n")
        // En pasos y con tipos a la vista: el compilador de Xcode 26.3 (el de GitHub) no alcanzaba a revisar esta línea
        // en tiempo razonable y la CI se quedaba colgada (8 dic 2026).
        func chunk(_ start: Int) -> VoiceChunk {
            let end: Int = start + 500
            let samples: [Float] = Array(audio[start..<end])
            return VoiceChunk(samples: samples, time: Double(start) / 1000, discontinuity: start == 0, sampleRate: 1000)
        }
        let chunks: [VoiceChunk] = stride(from: 0, to: 200_000, by: 500).map { chunk($0) }
        return (srt, chunks)
    }

    private func autoRig(late: Double) async throws -> (PlayerModel, FakeEngine) {
        let rig = try twoSources()
        let (srt, chunks) = scene(late: late)
        rig.engine.voice = chunks
        rig.model.subtitleText = { _ in srt }
        await rig.model.begin(rig.request())
        return (rig.model, rig.engine)
    }

    private func settle(_ model: PlayerModel) async { await model.autoSyncTask?.value }

    func testAnInternetSubtitleThatRunsLateIsFixedWithANotice() async throws {
        let (model, _) = try await autoRig(late: 3)
        model.startAutoSync(url: URL(string: "https://subs.example/a.srt")!, ticket: model.subtitleTicket)
        await settle(model)
        XCTAssertEqual(model.subtitleDelay, -3, accuracy: 0.3)
        guard case .subtitlesAdjusted(let shift)? = model.notice else { return XCTFail("sin aviso") }
        XCTAssertEqual(shift, model.subtitleDelay)
        XCTAssertTrue(model.autoAdjusted, "el panel dice «ajustado solo»")
        model.resetSubtitleDelay()
        XCTAssertEqual(model.subtitleDelay, 0)
        XCTAssertFalse(model.autoAdjusted, "«Volver a cero» quita el «ajustado solo»")
    }

    func testYourSyncWins() async throws {
        let (model, _) = try await autoRig(late: 3)
        model.nudgeSubtitles(by: 0.5)   // ya la moviste tú
        model.startAutoSync(url: URL(string: "https://subs.example/a.srt")!, ticket: model.subtitleTicket)
        model.nudgeSubtitles(by: 0.5)   // y la vuelves a mover mientras oye
        await settle(model)
        XCTAssertEqual(model.subtitleDelay, 1.0)
        XCTAssertEqual(model.autoSync, .idle)
        XCTAssertNil(model.notice)
    }

    func testWithoutTheAudioTapNothingHappens() async throws {
        let (model, engine) = try await autoRig(late: 3)
        engine.voice = nil   // AVPlayer
        model.startAutoSync(url: URL(string: "https://subs.example/a.srt")!, ticket: model.subtitleTicket)
        await settle(model)
        XCTAssertEqual(model.subtitleDelay, 0)
        XCTAssertEqual(model.autoSync, .idle)
    }
}
