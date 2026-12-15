import Foundation
import XCTest
@testable import OrbitalPartidas

/// Ronda 3 (14 dic 2026): la demostración de Orbital nunca lee ni escribe el llavero que comparten las apps de consola. Su
/// TV vive en memoria; sin TV de mentira no tiene ninguna, aunque haya una de verdad guardada.
final class TVLinkDemoTests: XCTestCase {
    override func tearDown() { TVLink.soloEnMemoria = false; TVLink.enMemoria = nil }

    func testTheDemoTVLivesOnlyInMemory() {
        TVLink.soloEnMemoria = true
        TVLink.enMemoria = nil
        XCTAssertNil(TVLink.load(), "sin la bandera, la demo no tiene TV")
        TVLink.save(TVLink(base: "http://127.0.0.1:8791", key: "demo"))
        XCTAssertEqual(TVLink.load()?.base, "http://127.0.0.1:8791")
        XCTAssertEqual(TVLink.enMemoria?.key, "demo", "quedó en memoria, no en el llavero")
        TVLink.save(nil)
        XCTAssertNil(TVLink.enMemoria)
    }

    /// Ronda 5: la memoria de la demo se toca desde varios hilos a la vez (bajadas, Orbital, el hilo principal).
    func testTheDemoMemoryTakesManyThreadsAtOnce() {
        TVLink.soloEnMemoria = true
        TVLink.vaciarMemoria()
        DispatchQueue.concurrentPerform(iterations: 20_000) { i in
            TVLink.guardar(cuenta: "c\(i % 64)", Data([UInt8(i % 256)]))
            _ = TVLink.leer(cuenta: "c\((i + 7) % 64)")
            if i % 100 == 0 { _ = TVLink.memoria.count }
        }
        XCTAssertEqual(TVLink.memoria.count, 64)
        TVLink.vaciarMemoria()
    }

    /// Ronda 6: `soloEnMemoria` y `enMemoria` también llevan el candado (la TV de mentira se lee desde las bajadas y la
    /// lectura de Orbital mientras la demo la pone). Sin candado, cambiar y leer un `TVLink` a la vez se cae.
    func testTheDemoTVTakesManyThreadsAtOnce() {
        TVLink.soloEnMemoria = true
        DispatchQueue.concurrentPerform(iterations: 20_000) { i in
            if i % 2 == 0 { TVLink.enMemoria = TVLink(base: "https://tv-\(i).falsa/" + String(repeating: "x", count: i % 40), key: "k\(i)") }
            else { _ = TVLink.load()?.base.count }
            if i % 3 == 0 { TVLink.soloEnMemoria = true }
        }
        XCTAssertTrue(TVLink.soloEnMemoria)
        XCTAssertNotNil(TVLink.enMemoria)
    }

    /// Ronda 4: tampoco el estado de las partidas ni el de las bajadas (el llavero), ni `Elecciones/` (la carpeta compartida).
    func testTheDemoLeavesNothingShared() throws {
        TVLink.soloEnMemoria = true
        TVLink.vaciarMemoria()
        PartidaEstado(aqui: "a", acordada: "b", nota: "c", fecha: 1).save("demo.partida")
        XCTAssertEqual(TVLink.memoria["estado.demo.partida"].flatMap { try? JSONDecoder().decode(PartidaEstado.self, from: $0) }?.nota, "c")
        XCTAssertEqual(PartidaEstado.leer("demo.partida")?.nota, "c")
        BajadaEstado(version: "1", bajado: 0, total: 1, nota: "bajando", fecha: 1).save("demo.juego")
        XCTAssertNotNil(TVLink.memoria["bajada.demo.juego"])
        // Ronda 5: la carpeta compartida, en un solo lugar: en la demo es la suya, y todo lo que cuelga de ahí (ajustes,
        // buzón, juegos y partidas, elecciones) cae adentro.
        let juegos = try XCTUnwrap(CarpetaCompartida.juegos)
        XCTAssertEqual(juegos, TVLink.carpetaDeLaDemo)
        XCTAssertTrue(FileManager.default.fileExists(atPath: juegos.path))
        XCTAssertEqual(CarpetaCompartida.de(motor: "delta"), juegos.appendingPathComponent("delta", isDirectory: true))
        let lugar = try XCTUnwrap(Eleccion.lugar("demo.partida", raiz: juegos))
        XCTAssertTrue(lugar.path.hasPrefix(juegos.deletingLastPathComponent().path), lugar.path)
        XCTAssertEqual(AjustesDeJuego.lugar(raiz: CarpetaCompartida.juegos)?.path.hasPrefix(juegos.path), true)
        TVLink.vaciarMemoria()
    }
}
