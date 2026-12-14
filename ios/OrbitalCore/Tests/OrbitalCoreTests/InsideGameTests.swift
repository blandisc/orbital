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

    /// DL-6: un juego de Game Boy de la TV vive en «Game Boy Advance»; dentro se abre con Gambatte, no con VBA-M.
    @Test func gameBoyInsideGameBoyAdvance() {
        let dir = URL(fileURLWithPath: "/j/zelda")
        let rom = InsideGame.rom(in: [dir.appendingPathComponent("Zelda DX.gbc")], console: "gba")
        #expect(rom?.lastPathComponent == "Zelda DX.gbc")
        #expect(InsideGame.console(of: rom!, fallback: "gba") == "gbc")
        #expect(InsideGame.console(of: dir.appendingPathComponent("a.GB"), fallback: "gba") == "gb")
        #expect(InsideGame.console(of: dir.appendingPathComponent("a.zip"), fallback: "GBA") == "gba")
        #expect(InsideGame.save(for: rom!, console: "gbc").lastPathComponent == "Zelda DX.sav")
    }

    @Test func speedCapsLikeDelta() {
        #expect(InsideGame.maxSpeed(console: "gbc") == 4)
        #expect(InsideGame.maxSpeed(console: "gba") == 3)
        #expect(InsideGame.maxSpeed(console: "nds") == 3)
    }

    /// VE-A: nunca «Guardado» sin el archivo de la partida.
    @Test func noSaveFileNeverSaysSaved() {
        #expect(InsideGame.saveOutcome(note: "mandada a la TV", saveOnDisk: false) == "nothingSaved")
        #expect(InsideGame.saveOutcome(note: nil, saveOnDisk: false) == "nothingSaved")
        #expect(InsideGame.saveOutcome(note: "al día", saveOnDisk: true) == "synced")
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

    /// La partida de la TV se llama `<ROM>.sav` también en el DS, aunque aquí sea `.dsv` (13 dic 2026): si no, la de la TV
    /// no se podía poner aquí y nunca eran «la misma».
    @Test func theTVSaveKeepsItsName() {
        let gba = URL(fileURLWithPath: "/j/delta/kirby/Kirby & The Amazing Mirror (USA).gba")
        #expect(InsideGame.tvSave(for: gba) == "Kirby & The Amazing Mirror (USA).sav")
        #expect(InsideGame.save(for: gba, console: "gba").lastPathComponent == InsideGame.tvSave(for: gba))
        let ds = URL(fileURLWithPath: "/j/delta/mario/Mario & Luigi - Bowser's Inside Story (USA).nds")
        #expect(InsideGame.save(for: ds, console: "nds").pathExtension == "dsv")
        #expect(InsideGame.tvSave(for: ds) == "Mario & Luigi - Bowser's Inside Story (USA).sav")
    }
}
