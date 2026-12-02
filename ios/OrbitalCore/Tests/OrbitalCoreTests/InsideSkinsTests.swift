import Foundation
import Testing
@testable import OrbitalCore

/// DL-5: pieles `.deltaskin` importadas, por consola.
struct InsideSkinsTests {
    @Test func gbAndGbcShareSkins() {
        #expect(InsideSkins.skinConsole("gb") == "gbc")
        #expect(InsideSkins.skinConsole("GBC") == "gbc")
        #expect(InsideSkins.skinConsole("ds") == "nds")
        #expect(InsideSkins.choiceKey(console: "gb") == InsideSkins.choiceKey(console: "gbc"))
        #expect(InsideSkins.fits(skinConsoleOfFile: "gbc", console: "gb"))
        #expect(!InsideSkins.fits(skinConsoleOfFile: "gba", console: "nds"))
        let base = URL(fileURLWithPath: "/a")
        #expect(InsideSkins.folder(base: base, console: "gb").path == "/a/Pieles/gbc")
    }

    @Test func fileNameFromIdentifier() {
        #expect(InsideSkins.fileName(identifier: "com.autor.piel-gba") == "com.autor.piel-gba.deltaskin")
        #expect(!InsideSkins.fileName(identifier: "../../etc").contains("/"))
        #expect(InsideSkins.fileName(identifier: "") == "piel.deltaskin")
    }

    @Test func listsOnlySkins() {
        let d = URL(fileURLWithPath: "/p")
        let files = ["b.deltaskin", "._b.deltaskin", "notas.txt", "A.DELTASKIN"].map { d.appendingPathComponent($0) }
        #expect(InsideSkins.skins(in: files).map(\.lastPathComponent) == ["A.DELTASKIN", "b.deltaskin"])
    }
}
