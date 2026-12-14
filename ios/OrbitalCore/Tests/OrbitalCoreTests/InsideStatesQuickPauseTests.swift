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

    /// Marcar y decidir con archivos de verdad (octava revisión del 14 dic 2026).
    @Test func stampAndKeepWithRealFiles() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("pausa-rapida-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let instant = dir.appendingPathComponent("continuar.state")
        let huella = dir.appendingPathComponent("continuar").appendingPathExtension(InsideStates.resumeFingerprint)
        let save = dir.appendingPathComponent("juego.dsv")
        var partida = Data(repeating: 0xFF, count: 8 * 1024)
        partida[3] = 0x01
        try partida.write(to: save)
        try Data("instante".utf8).write(to: instant)

        #expect(InsideStates.stampResume(instant, fingerprint: huella, save: save))
        #expect(fm.fileExists(atPath: huella.path))
        // La base reescribe los mismos bytes más tarde: sigue.
        try fm.setAttributes([.modificationDate: Date().addingTimeInterval(30)], ofItemAtPath: save.path)
        #expect(InsideStates.keepsResume(instant, fingerprint: huella, save: save))
        // La TV trajo otra: no sigue y se borran el instante y su huella.
        var deLaTV = partida
        deLaTV[100] = 0x42
        try deLaTV.write(to: save)
        #expect(!InsideStates.keepsResume(instant, fingerprint: huella, save: save))
        #expect(!fm.fileExists(atPath: instant.path) && !fm.fileExists(atPath: huella.path))

        // Marcar sin partida borra la huella vieja aunque no marque nada.
        try Data("instante".utf8).write(to: instant)
        try Data("vieja".utf8).write(to: huella)
        try fm.removeItem(at: save)
        #expect(!InsideStates.stampResume(instant, fingerprint: huella, save: save))
        #expect(!fm.fileExists(atPath: huella.path), "una huella vieja no se queda junto a un instante nuevo")
        #expect(InsideStates.keepsResume(instant, fingerprint: huella, save: save), "sin partida, sigue")

        // Una partida que existe pero no se lee decide por la fecha: el instante es 60 s más viejo, así que no sigue y se
        // borran el instante y su huella (con la huella sola, sin partida que comparar, habría seguido).
        try fm.createDirectory(at: save, withIntermediateDirectories: false)   // existe y no se puede leer como datos
        try Data("otra".utf8).write(to: huella)
        let fecha = try #require(try fm.attributesOfItem(atPath: save.path)[.modificationDate] as? Date)
        try fm.setAttributes([.modificationDate: fecha.addingTimeInterval(-60)], ofItemAtPath: instant.path)
        #expect(!InsideStates.keepsResume(instant, fingerprint: huella, save: save), "por la fecha, no por una huella que no se compara")
        #expect(!fm.fileExists(atPath: instant.path) && !fm.fileExists(atPath: huella.path))
    }

    @Test func resumeIsNotAMoment() {
        let d = URL(fileURLWithPath: "/r/estados")
        let files = [d.appendingPathComponent("\(InsideStates.resume).state"), d.appendingPathComponent("1700000000000.state")]
        #expect(InsideStates.slots(in: files).count == 1)
    }
}
