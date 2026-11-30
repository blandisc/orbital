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
