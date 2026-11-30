import Foundation
import XCTest
@testable import OrbitalPartidas

final class JuegoBajadaTests: XCTestCase {
    func testOnlyPathsInsideTheGame() {
        XCTAssertTrue(JuegoBajada.segura("GOW3/PS3_GAME/EBOOT.BIN"))
        XCTAssertFalse(JuegoBajada.segura("../Orbital/algo"))
        XCTAssertFalse(JuegoBajada.segura("GOW3/../../x"))
        XCTAssertFalse(JuegoBajada.segura("/var/mobile/x"))
        XCTAssertFalse(JuegoBajada.segura(""))
    }

    func testWhatIsDoneCountsOnlyFinishedFiles() {
        var p = JuegoBajada.Pedido(juego: "gow3", tv: "emu:ps3:1", version: "v",
                                   archivos: [.init(path: "a", size: 10), .init(path: "b", size: 30)])
        XCTAssertEqual(p.total, 40)
        XCTAssertEqual(p.listos, 0)
        p.siguiente = 1
        XCTAssertEqual(p.listos, 10)
    }

    /// Contra la TV de verdad (orbital/server/public.py): solo con ORBITAL_JUEGOS_TV=<dirección>, ORBITAL_JUEGOS_KEY=<llave
    /// del aparato> y ORBITAL_JUEGOS_ID=<id en la TV> de un juego de PhoneGame.known; lo arma tests/serve_phone_game.py.
    func testDownloadsFromTheTVPauseAndContinue() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let base = env["ORBITAL_JUEGOS_TV"], let key = env["ORBITAL_JUEGOS_KEY"], let id = env["ORBITAL_JUEGOS_ID"]
        else { throw XCTSkip("sin TV de prueba") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("juegos-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let defaults = UserDefaults(suiteName: "juegos-\(UUID().uuidString)")!
        let bajada = JuegoBajada(carpeta: root, identificador: "", defaults: defaults)
        bajada.informa = false
        let notas = Notas()
        bajada.cambio = { estado, _ in notas.add(estado) }
        let link = TVLink(base: base, key: key)

        do { try await bajada.bajar(juego: "emerald", tv: id, link: TVLink(base: base, key: "otra")); XCTFail("sin llave no baja") }
        catch { XCTAssertEqual(error as? JuegoBajada.Falla, .red(401)) }

        try await bajada.bajar(juego: "emerald", tv: id, link: link)
        await bajada.pausar("emerald")
        XCTAssertTrue(bajada.pedido("emerald")?.pausado ?? false)
        await bajada.seguir("emerald", link: link)
        let deadline = Date().addingTimeInterval(60)
        while notas.last?.nota != "listo", Date() < deadline { try await Task.sleep(for: .milliseconds(100)) }
        let pedido = try XCTUnwrap(bajada.pedido("emerald"))
        XCTAssertEqual(notas.last?.nota, "listo")
        XCTAssertEqual(notas.last?.bajado, pedido.total)
        for archivo in pedido.archivos {
            let got = root.appendingPathComponent("emerald").appendingPathComponent(archivo.path)
            XCTAssertEqual((try FileManager.default.attributesOfItem(atPath: got.path)[.size] as? NSNumber)?.int64Value, archivo.size)
        }
        await bajada.quitar("emerald")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("emerald").path))
        XCTAssertNil(bajada.pedido("emerald"))
    }
}

final class Notas: @unchecked Sendable {
    private let lock = NSLock()
    private var todas: [BajadaEstado] = []
    func add(_ e: BajadaEstado) { lock.withLock { todas.append(e) } }
    var last: BajadaEstado? { lock.withLock { todas.last } }
}
