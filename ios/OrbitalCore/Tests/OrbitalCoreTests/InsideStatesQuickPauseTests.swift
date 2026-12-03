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

    @Test func resumeIsNotAMoment() {
        let d = URL(fileURLWithPath: "/r/estados")
        let files = [d.appendingPathComponent("\(InsideStates.resume).state"), d.appendingPathComponent("1700000000000.state")]
        #expect(InsideStates.slots(in: files).count == 1)
    }
}
