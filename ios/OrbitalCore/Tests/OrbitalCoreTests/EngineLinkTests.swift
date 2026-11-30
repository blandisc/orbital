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
            .deletingLastPathComponent().appendingPathComponent("Engines/OrbitalPartidas/Sources/OrbitalPartidas/OrbitalPartidas.swift")
        let source = try String(contentsOf: engines, encoding: .utf8)
        XCTAssertTrue(source.contains("accessGroup = \"\(EngineLink.accessGroup)\""))
        XCTAssertTrue(source.contains("service = \"\(EngineLink.service)\", account = \"\(EngineLink.account)\""))
        let project = here.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("App/project.yml")
        XCTAssertTrue(try String(contentsOf: project, encoding: .utf8).contains("$(AppIdentifierPrefix)mx.iracheta.orbital.partidas"))
    }
}
