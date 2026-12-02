import Foundation
import SQLite3
import Testing
@testable import OrbitalCore

/// DL-4: trucos dentro (formatos de Delta, guardado junto al ROM, catálogo del DS por SHA-1).
struct InsideCheatsTests {
    @Test func formatsLikeDeltaCores() {
        #expect(InsideCheats.formats(console: "gba").map(\.name) == ["Action Replay", "GameShark", "Code Breaker"])
        #expect(InsideCheats.formats(console: "gbc").map(\.name) == ["Game Genie", "GameShark"])
        #expect(InsideCheats.formats(console: "gb") == InsideCheats.formats(console: "gbc"))
        #expect(InsideCheats.formats(console: "nds").map(\.name) == ["Action Replay"])
        #expect(InsideCheats.formats(console: "xbox").isEmpty)
    }

    @Test func normalizesWhatYouPaste() {
        let cb = InsideCheats.formats(console: "gba")[2]
        #expect(InsideCheats.normalize(" 33000000 0042 ", format: cb) == "33000000 0042")
        #expect(InsideCheats.normalize("330000000042\n83000002 1234", format: cb) == "33000000 0042\n83000002 1234")
        #expect(InsideCheats.normalize("33000000 004", format: cb) == nil)       // falta un carácter
        #expect(InsideCheats.normalize("3300000G 0042", format: cb) == nil)      // no es hexadecimal
        #expect(InsideCheats.normalize("", format: cb) == nil)
        let gg = InsideCheats.formats(console: "gbc")[0]
        #expect(InsideCheats.normalize("00a-17b-c49", format: gg) == "00A-17B-C49")
    }

    @Test func savesNextToTheRom() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(InsideCheats.load(folder: dir).isEmpty)
        let cheats = [InsideCheats.Cheat(name: "Vidas", code: "33000000 0042", format: "Code Breaker"),
                      InsideCheats.Cheat(name: "Dinero", code: "00A-17B-C49", format: "Game Genie", on: false)]
        try InsideCheats.save(cheats, folder: dir)
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("trucos.json").path))
        #expect(InsideCheats.load(folder: dir) == cheats)
    }

    @Test func findsDSCheatsBySha1() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let rom = dir.appendingPathComponent("a.nds")
        try Data("orbital".utf8).write(to: rom)
        let sha = try #require(InsideCheats.sha1(of: rom))
        #expect(sha == "02a143647e3efe482e3e149bfa987f1098cde9a2")
        let db = dir.appendingPathComponent("trucos-ds.sqlite")
        var h: OpaquePointer?
        #expect(sqlite3_open(db.path, &h) == SQLITE_OK)
        let sql = """
            CREATE TABLE juegos(sha1 TEXT PRIMARY KEY, romID INTEGER, titulo TEXT);
            CREATE TABLE trucos(romID INTEGER, nombre TEXT, codigo TEXT, activar TEXT, descripcion TEXT, categoria TEXT);
            INSERT INTO juegos VALUES('\(sha)', 7, 'Prueba'), ('otro', 8, 'Otro');
            INSERT INTO trucos VALUES(7, 'Vidas', '02000000 00000063', 'Press Select', '', 'Infinite'),
              (7, 'Mal', '0200', '', '', 'Infinite'), (8, 'Ajeno', '02000000 00000001', '', '', 'X'),
              (7, 'Dos', '0200000000000001 0200000400000002', ' ', '', 'Alter');
            """
        #expect(sqlite3_exec(h, sql, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(h)
        let found = InsideCheats.catalog(sha1: sha.uppercased(), db: db)
        #expect(found.map(\.name) == ["Dos", "Vidas"])   // por categoría; el código roto se salta
        #expect(found[0].code == "02000000 00000001\n02000004 00000002")
        #expect(found[0].hint == nil)
        #expect(found[1].hint == "Press Select")
        #expect(InsideCheats.catalog(sha1: "nada", db: db).isEmpty)
        #expect(InsideCheats.catalog(sha1: sha, db: dir.appendingPathComponent("no-existe.sqlite")).isEmpty)
    }
}
