import Foundation
import XCTest
@testable import OrbitalPartidas

/// Contra el servidor de verdad (orbital/api/saves.py): solo corre con ORBITAL_PARTIDAS_TV=http://127.0.0.1:8799 y una TV
/// de prueba con la partida «mps» en `0/hs_save_data` que dice «de la tv».
@MainActor
final class ConLaTVTests: XCTestCase {
    func testIdaYVueltaConLaTV() async throws {
        guard let base = ProcessInfo.processInfo.environment["ORBITAL_PARTIDAS_TV"] else { throw XCTSkip("sin TV de prueba") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("e2e-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let partida = Partida(id: "mps", root: root, folders: [.init(tv: "0", here: "save")], copies: ["save.work": "save"])
        let tv = PartidasTV(link: TVLink(base: base, key: "prueba"))
        let defaults = UserDefaults(suiteName: "e2e-\(UUID().uuidString)")!
        let sync = OrbitalPartidas([partida], defaults: defaults)
        sync.informa = false  // sin llavero de la app en las pruebas

        // 1. Aquí no hay nada: se trae la de la TV, con la misma huella que dice la TV.
        await sync.alAbrir(tv: tv)
        XCTAssertEqual(sync.ultimo["mps"], "traída de la TV")
        let leida = try partida.read()
        XCTAssertEqual(leida["0/hs_save_data"], Data("de la tv".utf8))
        let hashTV = try await tv.info("mps").hash
        XCTAssertEqual(PartidaHash.of(leida), hashTV)

        // 2. Juegas aquí y sales: se manda.
        try Data("avance del iphone".utf8).write(to: root.appendingPathComponent("save/hs_save_data"))
        await sync.alSalir(tv: tv)
        XCTAssertEqual(sync.ultimo["mps"], "mandada a la TV")
        let enTV = try await tv.bajar("mps")
        XCTAssertEqual(enTV["0/hs_save_data"], Data("avance del iphone".utf8))

        // 3. Cambian las dos: se pregunta; eliges la de aquí y la TV queda con la tuya.
        _ = try await tv.subir("mps", ["0/hs_save_data": Data("jugué en la tv".utf8)], base: nil, force: true)
        try Data("y también aquí".utf8).write(to: root.appendingPathComponent("save/hs_save_data"))
        var preguntado = false
        sync.preguntar = { _, _, _ in preguntado = true; return false }
        await sync.alAbrir(tv: tv)
        XCTAssertTrue(preguntado)
        let elegida = try await tv.bajar("mps")
        XCTAssertEqual(elegida["0/hs_save_data"], Data("y también aquí".utf8))

        // 4. Regresar la de la TV (la que no elegiste quedó guardada en la TV).
        _ = try await tv.subir("mps", ["0/hs_save_data": Data("de la tv".utf8)], base: nil, force: true)
        XCTAssertEqual(sync.ultimo["mps"], "elegiste la de aquí")
    }
}
