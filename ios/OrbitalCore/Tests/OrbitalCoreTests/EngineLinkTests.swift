import Foundation
import XCTest
@testable import OrbitalCore

/// Lo que Orbital deja para las apps de cada consola: lo mismo que lee `TVLink` en ios/Engines/OrbitalPartidas.
final class EngineLinkTests: XCTestCase {
    func testPayloadHasBaseAndKey() throws {
        let data = try XCTUnwrap(EngineLink.payload(base: URL(string: "https://legion.tail1.ts.net"), key: "od1.a.b"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
        XCTAssertEqual(json, ["base": "https://legion.tail1.ts.net", "key": "od1.a.b"])
    }

    /// Lo que escribe cada app de consola (PartidaEstado) se lee igual aquí; lo que no es un estado se ignora.
    func testReadsTheStateEachEngineLeaves() throws {
        let json = Data(#"{"aqui":"a1","acordada":"a1","nota":"mandada a la TV","fecha":1764500000}"#.utf8)
        let states = EngineLink.decode([("estado.pikmin", json), ("tv", Data("{}".utf8)), ("estado.roto", Data("x".utf8))])
        XCTAssertEqual(states, ["pikmin": .init(aqui: "a1", acordada: "a1", nota: "mandada a la TV", fecha: 1_764_500_000)])
    }

    /// La memoria de la demo la pone el hilo principal y la lee una tarea aparte (`GameStates.readSnapshot`). Sin `@Sendable`
    /// en `enMemoria`, el cierre quedaba atado al hilo principal y leerlo desde la tarea cerraba la app (14 dic 2026, caso 3
    /// de Kirby al «Usar esta partida»). Esta prueba se cae sin la marca.
    @MainActor func testTheDemoMemoryIsReadOffTheMainThread() async {
        let memoria = ["estado.demo": Data(#"{"aqui":"a","acordada":"a","nota":"n","fecha":1}"#.utf8)]
        // Como la demo (`SaveImport.demoTV`): un `map` adentro. Ese cierre de adentro es el que revisaba el hilo y se caía.
        EngineLink.enMemoria = { memoria.map { ($0.key, $0.value) } }
        defer { EngineLink.enMemoria = nil }
        let leidos = await Task.detached { EngineLink.states().saves.keys.sorted() }.value
        XCTAssertEqual(leidos, ["demo"])
    }

    func testNothingWithoutTVOrKey() {
        XCTAssertNil(EngineLink.payload(base: nil, key: "od1.a.b"))
        XCTAssertNil(EngineLink.payload(base: URL(string: "https://x"), key: ""))
    }
}

/// Orbital escribe y cada consola lee: si el grupo o el nombre del llavero cambian de un lado y no del otro, las partidas
/// dejan de juntarse sin que nadie lo note.
final class EngineLinkMatchesTVLinkTests: XCTestCase {
    func testSameKeychainOnBothSides() throws {
        let here = URL(fileURLWithPath: #filePath)
        let engines = here.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Engines/OrbitalPartidas/Sources/OrbitalPartidas/TVLink.swift")   // ronda 7: TVLink en su archivo
        let source = try String(contentsOf: engines, encoding: .utf8)
        XCTAssertTrue(source.contains("accessGroup = \"\(EngineLink.accessGroup)\""))
        XCTAssertTrue(source.contains("service = \"\(EngineLink.service)\", account = \"\(EngineLink.account)\""))
        XCTAssertTrue(source.contains("\"\(EngineLink.stateAccountPrefix)\\(id)\""))
        let project = here.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("App/project.yml")
        XCTAssertTrue(try String(contentsOf: project, encoding: .utf8).contains("$(AppIdentifierPrefix)mx.iracheta.orbital.partidas"))
    }
}
