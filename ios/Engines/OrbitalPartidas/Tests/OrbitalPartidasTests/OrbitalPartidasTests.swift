import Foundation
import XCTest
@testable import OrbitalPartidas

final class OrbitalPartidasTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("partidas-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    func put(_ rel: String, _ text: String) throws {
        let url = root.appendingPathComponent(rel)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    func text(_ rel: String) -> String? { (try? Data(contentsOf: root.appendingPathComponent(rel))).map { String(decoding: $0, as: UTF8.self) } }

    /// Una app llama `start` cada vez que cambian sus juegos (Delta, 1 dic 2026): la de antes deja de juntar, o mandaría o
    /// preguntaría dos veces por la misma partida.
    @MainActor func testStartingAgainStopsTheOneBefore() {
        let raiz = FileManager.default.temporaryDirectory
        let primera = OrbitalPartidas.start([Partida(id: "a", root: raiz, folders: [])])
        let segunda = OrbitalPartidas.start([Partida(id: "b", root: raiz, folders: [])])
        XCTAssertTrue(primera.detenida)
        XCTAssertFalse(segunda.detenida)
        XCTAssertTrue(OrbitalPartidas.shared === segunda)
        segunda.detener()
    }

    func testZipRoundTrip() throws {
        let files = ["a/b.dat": Data([0, 1, 2]), "c.gci": Data("pikmin".utf8)]
        XCTAssertEqual(try StoredZip.read(StoredZip.make(files)), files)
    }

    func testZipRefusesPathsOutside() {
        for bad in ["../x", "/etc/x", "C:/x", "a/../../b"] {
            XCTAssertThrowsError(try StoredZip.read(StoredZip.make([bad: Data([1])])), bad)
        }
    }

    /// La misma huella que la TV (orbital/saves.py): sha256 de cada archivo, por nombre, y los primeros 32.
    func testHashMatchesTheTV() {
        XCTAssertEqual(PartidaHash.of([:]), "")
        // Calculada con SaveStore._hash en Python: si alguno cambia su manera, esta falla.
        XCTAssertEqual(PartidaHash.of(["save.dat": Data("tv".utf8), "0/hs_save_data": Data("switch".utf8)]),
                       "bda856b5317c720ce82800771f174e36")
        XCTAssertNotEqual(PartidaHash.of(["a": Data("1".utf8)]), PartidaHash.of(["b": Data("1".utf8)]))
    }

    func testDecide() {
        XCTAssertEqual(PartidaPaso.decidir(aqui: "x", tv: "x", acordada: nil), .nada)
        XCTAssertEqual(PartidaPaso.decidir(aqui: "x", tv: "", acordada: nil), .mandar)
        XCTAssertEqual(PartidaPaso.decidir(aqui: "", tv: "t", acordada: nil), .traer)
        XCTAssertEqual(PartidaPaso.decidir(aqui: "nueva", tv: "a", acordada: "a"), .mandar)
        XCTAssertEqual(PartidaPaso.decidir(aqui: "a", tv: "nueva", acordada: "a"), .traer)
        XCTAssertEqual(PartidaPaso.decidir(aqui: "b", tv: "c", acordada: "a"), .preguntar)
        XCTAssertEqual(PartidaPaso.decidir(aqui: "b", tv: "c", acordada: nil), .preguntar)  // nunca se juntaron
    }

    /// nxnative: la TV (Ryujinx) la tiene en «0/», aquí en «save/» y una copia en «save.work/».
    func testFoldersAndCopies() throws {
        let p = Partida(id: "mps", root: root, folders: [.init(tv: "0", here: "save")], copies: ["save.work": "save"])
        try put("save/hs_save_data", "vieja")
        try put("save/otro", "se quita")
        try put("log.txt", "no es partida")
        XCTAssertEqual(Set(try p.read().keys), ["0/hs_save_data", "0/otro"])
        try p.write(["0/hs_save_data": Data("de la TV".utf8)])
        XCTAssertEqual(text("save/hs_save_data"), "de la TV")
        XCTAssertEqual(text("save.work/hs_save_data"), "de la TV")
        XCTAssertNil(text("save/otro"))
        XCTAssertEqual(text("log.txt"), "no es partida")
        XCTAssertEqual(try p.read(), ["0/hs_save_data": Data("de la TV".utf8)])
    }

    /// iCube: solo los archivos de Pikmin de la tarjeta; los de otros juegos no se tocan.
    func testMatchLeavesOtherGamesAlone() throws {
        let p = Partida(id: "pikmin", root: root, folders: [.init(tv: "", here: "GC/USA/Card A")],
                        match: { $0.hasPrefix("01-GPIE-") })
        try put("GC/USA/Card A/01-GPIE-Pikmin.gci", "aqui")
        try put("GC/USA/Card A/01-GZLE-Zelda.gci", "zelda")
        try p.write(["01-GPIE-Pikmin.gci": Data("tv".utf8)])
        XCTAssertEqual(text("GC/USA/Card A/01-GPIE-Pikmin.gci"), "tv")
        XCTAssertEqual(text("GC/USA/Card A/01-GZLE-Zelda.gci"), "zelda")
    }

    /// DukeX: el disco de Xbox es un solo archivo.
    func testSingleFile() throws {
        let p = Partida(id: "xbox", root: root, folders: [.init(tv: "xbox_hdd.qcow2", here: "BIOS/xbox_hdd.qcow2")])
        XCTAssertEqual(try p.read(), [:])
        try p.write(["xbox_hdd.qcow2": Data("disco".utf8)])
        XCTAssertEqual(text("BIOS/xbox_hdd.qcow2"), "disco")
        XCTAssertEqual(try p.read(), ["xbox_hdd.qcow2": Data("disco".utf8)])
    }

    func testRefusesFilesOutsideItsFolders() throws {
        let p = Partida(id: "mps", root: root, folders: [.init(tv: "0", here: "save")])
        XCTAssertThrowsError(try p.write(["config.ini": Data([1])]))
    }
}
