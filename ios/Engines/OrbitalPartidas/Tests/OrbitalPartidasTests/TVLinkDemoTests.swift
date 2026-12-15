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
        TVLink.memoria = [:]
        DispatchQueue.concurrentPerform(iterations: 20_000) { i in
            TVLink.guardar(cuenta: "c\(i % 64)", Data([UInt8(i % 256)]))
            _ = TVLink.leer(cuenta: "c\((i + 7) % 64)")
            if i % 100 == 0 { _ = TVLink.memoria.count }
        }
        XCTAssertEqual(TVLink.memoria.count, 64)
        TVLink.memoria = [:]
    }

    /// Ronda 4: tampoco el estado de las partidas ni el de las bajadas (el llavero), ni `Elecciones/` (la carpeta compartida).
    func testTheDemoLeavesNothingShared() throws {
        TVLink.soloEnMemoria = true
        TVLink.memoria = [:]
        PartidaEstado(aqui: "a", acordada: "b", nota: "c", fecha: 1).save("demo.partida")
        XCTAssertEqual(TVLink.memoria["estado.demo.partida"].flatMap { try? JSONDecoder().decode(PartidaEstado.self, from: $0) }?.nota, "c")
        XCTAssertEqual(PartidaEstado.leer("demo.partida")?.nota, "c")
        BajadaEstado(version: "1", bajado: 0, total: 1, nota: "bajando", fecha: 1).save("demo.juego")
        XCTAssertNotNil(TVLink.memoria["bajada.demo.juego"])
        let compartida = URL(fileURLWithPath: "/compartida/Juegos", isDirectory: true)
        let lugar = try XCTUnwrap(Eleccion.lugar("demo.partida", raiz: compartida))
        XCTAssertTrue(lugar.path.hasPrefix(TVLink.carpetaDeLaDemo.deletingLastPathComponent().path), lugar.path)
        TVLink.memoria = [:]
    }
}
