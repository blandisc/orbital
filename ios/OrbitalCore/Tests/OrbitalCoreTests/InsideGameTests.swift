import Foundation
import Testing
@testable import OrbitalCore

struct InsideGameTests {
    private let all: Set<String> = ["gb", "gbc", "gba", "nds"]

    @Test func onlyUltraOnIPhoneWithTheEngine() {
        #expect(InsideGame.plays(engine: "delta", console: "gba", edition: .ultra, catalyst: false, motorConsoles: all))
        #expect(!InsideGame.plays(engine: "delta", console: "gba", edition: .plus, catalyst: false, motorConsoles: all))
        #expect(!InsideGame.plays(engine: "delta", console: "gba", edition: .orbital, catalyst: false, motorConsoles: all))
        #expect(!InsideGame.plays(engine: "delta", console: "gba", edition: .ultra, catalyst: true, motorConsoles: all))
        // Sin motor (la CI, una compilación sin ios/Vendor): la app Delta, como antes.
        #expect(!InsideGame.plays(engine: "delta", console: "gba", edition: .ultra, catalyst: false, motorConsoles: []))
        // Las consolas con modo rápido siguen en su app (GX-A).
        #expect(!InsideGame.plays(engine: "dukex", console: "xbox", edition: .ultra, catalyst: false, motorConsoles: all))
    }

    @Test func findsTheRomAndItsSave() {
        let dir = URL(fileURLWithPath: "/j/emerald")
        let files = ["._x.gba", "notas.txt", "Pokemon Esmeralda.gba", "Pokemon Esmeralda.sav"].map { dir.appendingPathComponent($0) }
        let rom = InsideGame.rom(in: files, console: "gba")
        #expect(rom?.lastPathComponent == "Pokemon Esmeralda.gba")
        #expect(InsideGame.save(for: rom!, console: "gba").lastPathComponent == "Pokemon Esmeralda.sav")
        #expect(InsideGame.save(for: dir.appendingPathComponent("a.nds"), console: "nds").lastPathComponent == "a.dsv")
        #expect(InsideGame.rom(in: files, console: "nds") == nil)
    }

    @Test func speedCapsLikeDelta() {
        #expect(InsideGame.maxSpeed(console: "gbc") == 4)
        #expect(InsideGame.maxSpeed(console: "gba") == 3)
        #expect(InsideGame.maxSpeed(console: "nds") == 3)
    }

    @Test func saveOutcomeReadsTheNote() {
        #expect(InsideGame.saveOutcome(note: "mandada a la TV") == "synced")
        #expect(InsideGame.saveOutcome(note: "al día") == "synced")
        #expect(InsideGame.saveOutcome(note: "sin TV: se intenta la próxima vez") == "pending")
        #expect(InsideGame.saveOutcome(note: nil) == "pending")
        #expect(InsideGame.saveOutcome(note: "la TV todavía no guarda esta partida") == "notShared")
        #expect(InsideGame.saveOutcome(note: "cambió en la TV mientras jugabas: se pregunta al abrir") == "choose")
        #expect(InsideGame.saveOutcome(note: "pendiente para la próxima vez que abras") == "notYet")
    }
}
