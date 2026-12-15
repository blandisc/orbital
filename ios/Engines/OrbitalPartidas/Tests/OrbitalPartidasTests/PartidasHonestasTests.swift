import Foundation
import XCTest
@testable import OrbitalPartidas

/// PH-A, «Partidas honestas» (TV 204cbc24, 14 dic 2026): con los ejemplos reales de la TV (`tests/fixtures/contract/saves_*`).
/// El iPhone manda cuándo se jugó (`played_at`), toma el 409 `reason` «blank» como «está en blanco» (no como conflicto),
/// lee `origin`, `blank` y las huérfanas, y con una TV de antes (sin esos campos) sigue igual.
@MainActor
final class PartidasHonestasTests: XCTestCase {
    private static let contratos: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { url.deleteLastPathComponent() }   // …/ios/Engines/OrbitalPartidas/Tests/OrbitalPartidasTests/x.swift
        return url.appendingPathComponent("tests/fixtures/contract")
    }()

    /// El ejemplo de la TV: su estado y su respuesta (el cuerpo tal cual).
    private func ejemplo(_ nombre: String) throws -> (status: Int, cuerpo: Data, query: [String: Any]) {
        let data = try Data(contentsOf: Self.contratos.appendingPathComponent("\(nombre).json"))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let request = json["request"] as? [String: Any]
        return (try XCTUnwrap(json["status"] as? Int), try JSONSerialization.data(withJSONObject: try XCTUnwrap(json["response"])),
                request?["query"] as? [String: Any] ?? [:])
    }

    private var pedidos = Pedidos()

    private func tv(_ nombre: String) throws -> PartidasTV {
        let (status, cuerpo, _) = try ejemplo(nombre)
        let pedidos = pedidos
        TVFalsa.responder = { req in pedidos.anotar(req.url!); return (status, [:], cuerpo) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        return PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
    }

    override func tearDown() async throws { TVFalsa.responder = { _ in (404, [:], Data()) } }

    private var conDatos: [String: Data] { var d = Data(repeating: 0, count: 32 * 1024); d[7] = 0x4B; return ["Kirby.sav": d] }

    func testInfoSaysWhereItCameFromAndTheOrphans() async throws {
        let info = try await tv("saves_info").info("gba-kirby")
        XCTAssertEqual(info.origin, "tv")
        XCTAssertEqual(info.blank, false)
        XCTAssertEqual(info.orphans, [TVPartida.Huerfana(name: "Kirby & the Amazing Mirror.sav", size: 32, updated: 1_700_000_000)])
        let conHistoria = try await tv("saves_info_history").info("gba-kirby")
        XCTAssertEqual(conHistoria.origin, "iphone")
        XCTAssertEqual(conHistoria.history?.first?.origin, "tv")
        XCTAssertEqual(conHistoria.history?.first?.updated, 1_700_000_000)
    }

    /// Una TV de antes (sin PH-A) contesta solo `hash` y `updated`: se lee igual, sin huérfanas.
    /// Ronda 5: la TV aparta la de ahora al recibir otra; si luego vuelve a recibirla, la misma queda como «de ahora» y entre
    /// las anteriores. Partidas (y «-demo-game-restore») usa `anteriores`, sin la de ahora.
    func testTheEarlierSavesLeaveOutTheCurrentOne() throws {
        let tv = try JSONDecoder().decode(TVPartida.self, from: Data(#"{"hash":"ahora","updated":1,"history":[{"name":"b.zip","hash":"ahora","saved":3},{"name":"a.zip","hash":"antes","saved":2}]}"#.utf8))
        XCTAssertEqual(tv.anteriores.map(\.hash), ["antes"])
        XCTAssertEqual(tv.anteriores.first?.hash, "antes", "la primera anterior no es la de ahora")
    }

    func testAnOlderTVStillReads() throws {
        let vieja = try JSONDecoder().decode(TVPartida.self, from: Data(#"{"hash":"abc","updated":1,"history":[{"name":"a.zip","hash":"h","saved":2}]}"#.utf8))
        XCTAssertEqual(vieja.hash, "abc")
        XCTAssertNil(vieja.origin)
        XCTAssertNil(vieja.orphans)
        XCTAssertNil(vieja.history?.first?.origin)
    }

    /// Al subir va la hora en que se jugó (la fecha de sus archivos), no la de la subida.
    func testUploadSendsWhenItWasPlayed() async throws {
        let (_, _, query) = try ejemplo("saves_upload")
        XCTAssertNotNil(query["played_at"], "la TV espera `played_at`")
        let jugada = Date(timeIntervalSince1970: 1_700_100_000)
        let hash = try await tv("saves_upload").subir("gba-kirby", conDatos, base: "461f", jugada: jugada)
        XCTAssertEqual(hash, "8f4b451cb9a289840a474f1bcb035a5c")
        let pedido = try XCTUnwrap(pedidos.urls.last)
        let items = URLComponents(url: pedido, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(items.first { $0.name == "played_at" }?.value, "1700100000")
        XCTAssertNil(items.first { $0.name == "allow_blank" }, "nunca se permite una en blanco sin elegirlo")
    }

    /// La TV rechaza una en blanco (409 `reason` «blank», aun con `force`): es «está en blanco», no «cambiaron las dos».
    func testABlankRefusalIsNotAConflict() async throws {
        do { _ = try await tv("saves_upload_blank").subir("gba-kirby", conDatos, base: nil, force: true); XCTFail() }
        catch { XCTAssertEqual(error as? TVFalla, .enBlanco) }
        do { _ = try await tv("saves_upload_conflict").subir("gba-kirby", conDatos, base: "huella-vieja"); XCTFail() }
        catch { XCTAssertEqual(error as? TVFalla, .conflicto("8f4b451cb9a289840a474f1bcb035a5c")) }
    }

    /// «Empezar de cero» a propósito es la única forma de mandar una en blanco: va con `allow_blank`.
    func testOnlyStartingOverOnPurposeSendsABlankOne() async throws {
        let enBlanco = ["Kirby.sav": Data(repeating: 0xFF, count: 32 * 1024)]
        let tv = try tv("saves_upload")
        do { _ = try await tv.subir("gba-kirby", enBlanco, base: nil, force: true); XCTFail() }
        catch { XCTAssertEqual(error as? TVFalla, .enBlanco) }
        XCTAssertTrue(pedidos.urls.isEmpty, "ni siquiera sale")
        _ = try await tv.subir("gba-kirby", enBlanco, base: nil, force: true, permitirEnBlanco: true)
        XCTAssertEqual(URLComponents(url: try XCTUnwrap(pedidos.urls.last), resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "allow_blank" }?.value, "true")
    }
}

/// Las direcciones que pidió el iPhone (el responder corre en otro hilo).
final class Pedidos: @unchecked Sendable {
    private let lock = NSLock()
    private var _urls: [URL] = []
    var urls: [URL] { lock.withLock { _urls } }
    func anotar(_ url: URL) { lock.withLock { _urls.append(url) } }
}
