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

    /// Fer, 14 dic 2026 (Kirby): «no funciona muy bien cuando escoges de qué partida traer». Con la de la TV elegida, el
    /// juego espera a traerla; antes, tras la pregunta el telón ya se había ido y quedaban 0.3 s: abría con la del iPhone.
    @Test func choosingTheTVSaveWaitsForIt() {
        #expect(InsideGame.saveWait(curtainLeft: .milliseconds(-2000), choseTV: true) == InsideGame.chosenTVWait)
        #expect(InsideGame.chosenTVWait >= .seconds(5), "lo que tarda bajar una partida por Funnel")
        #expect(InsideGame.saveWait(curtainLeft: .milliseconds(-2000), choseTV: false) == .milliseconds(300),
                "sin elegir, abrir no espera (JR)")
        #expect(InsideGame.saveWait(curtainLeft: .milliseconds(900), choseTV: false) == .milliseconds(900))
    }

    /// GS-A (Fer, 14 dic 2026: «Vamos con tus sugerencias»): en GB y GBC no se avisa «Partida guardada» al momento.
    @Test func gameBoyOnlyTellsTheSaveOnExit() {
        #expect(!InsideGame.announcesSaveAtOnce(console: "gb"))
        #expect(!InsideGame.announcesSaveAtOnce(console: "gbc"))
        #expect(InsideGame.announcesSaveAtOnce(console: "gba"))
        #expect(InsideGame.announcesSaveAtOnce(console: "nds"))
        // La línea de la pausa: en GB/GBC, neutra aunque ya haya guardado (ni ✓ ni «guárdala desde el menú»).
        #expect(InsideGame.saveLine(console: "gb", savedAt: nil) == .onExit)
        #expect(InsideGame.saveLine(console: "gbc", savedAt: Date()) == .onExit)
        #expect(InsideGame.saveLine(console: "gba", savedAt: nil) == .pending)
        #expect(InsideGame.saveLine(console: "gba", savedAt: Date()) == .saved)
        #expect(InsideGame.saveLine(console: "nds", savedAt: Date()) == .saved)
        // PZM-A: hay partida (la trajo la TV) pero sin hora: ✓ sin hora, nunca «aún sin guardar».
        #expect(InsideGame.saveLine(console: "gba", savedAt: nil, hasSave: true) == .savedUntimed)
        #expect(InsideGame.saveLine(console: "gb", savedAt: nil, hasSave: true) == .onExit)
    }
}
