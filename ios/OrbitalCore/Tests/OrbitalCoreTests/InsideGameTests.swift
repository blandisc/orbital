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
}
