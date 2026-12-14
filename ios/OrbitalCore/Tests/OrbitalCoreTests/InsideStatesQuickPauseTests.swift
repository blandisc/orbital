import Foundation
import Testing
@testable import OrbitalCore

/// La pausa rápida: el juego sigue en el instante en que lo dejaste, salvo que la partida haya cambiado (la TV trajo otra).
struct InsideStatesQuickPauseTests {
    @Test func resumesOnlyWithTheSameSave() {
        let t = Date(timeIntervalSince1970: 1_000_000)
        #expect(InsideStates.resumes(saveDate: t, resumeDate: t))
        #expect(InsideStates.resumes(saveDate: t.addingTimeInterval(0.4), resumeDate: t))
        #expect(!InsideStates.resumes(saveDate: t.addingTimeInterval(60), resumeDate: t))   // la TV trajo una más nueva
        #expect(InsideStates.resumes(saveDate: nil, resumeDate: t))                         // nunca guardó
    }

    /// La base en silencio de un juego nuevo reescribe los mismos bytes con otra fecha: con la huella, la pausa rápida
    /// sobrevive; si la TV trajo otra partida, no. Los instantes de antes (sin huella) siguen por la fecha (séptima
    /// revisión del 14 dic 2026).
    @Test func resumesByFingerprintWhenTheBaseRewritesTheSameBytes() {
        let t = Date(timeIntervalSince1970: 1_000_000)
        var save = Data(repeating: 0xFF, count: 8 * 1024)
        save[3] = 0x01
        let huella = PartidaDelMotor.huella(save)
        #expect(InsideStates.resumes(saveDate: t.addingTimeInterval(12), resumeDate: t, save: save, fingerprint: huella),
                "la base reescribió lo mismo: la pausa rápida sigue")
        var deLaTV = save
        deLaTV[100] = 0x42
        #expect(!InsideStates.resumes(saveDate: t, resumeDate: t, save: deLaTV, fingerprint: huella), "la TV trajo otra")
        #expect(InsideStates.resumes(saveDate: nil, resumeDate: t, save: nil, fingerprint: huella), "sin partida, sí")
        #expect(InsideStates.resumes(saveDate: t, resumeDate: t, save: save, fingerprint: nil), "un instante de antes, por la fecha")
        #expect(!InsideStates.resumes(saveDate: t.addingTimeInterval(60), resumeDate: t, save: save, fingerprint: nil))
    }

    @Test func resumeIsNotAMoment() {
        let d = URL(fileURLWithPath: "/r/estados")
        let files = [d.appendingPathComponent("\(InsideStates.resume).state"), d.appendingPathComponent("1700000000000.state")]
        #expect(InsideStates.slots(in: files).count == 1)
    }
}
