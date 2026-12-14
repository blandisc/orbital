import XCTest
@testable import OrbitalCore

/// PH-A, «Partidas honestas» (TV 204cbc24, 14 dic 2026). Quien las lee es OrbitalPartidas (`PartidasHonestasTests`, con
/// estos mismos ejemplos); aquí se cuida que la TV siga mandando lo que el iPhone usa y que lo anuncie (`saves_honest`).
extension ContractFixturesTests {
    func testHonestSavesKeepWhatTheIPhoneReads() throws {
        for name in ["saves_info", "saves_info_history"] {
            let info = try XCTUnwrap(try Fixtures.json("contract/\(name).json")["response"])
            XCTAssertNotNil(info["hash"]?.string, name)
            XCTAssertNotNil(info["updated"]?.doubleValue, name)
            XCTAssertNotNil(info["origin"]?.string, name)
            XCTAssertNotNil(info["blank"]?.bool, name)
            XCTAssertNotNil(info["orphans"]?.array?.first?["name"]?.string, "\(name): las huérfanas traen su nombre")
        }
        let upload = try Fixtures.json("contract/saves_upload.json")
        XCTAssertNotNil(upload["request"]?["query"]?["played_at"], "el iPhone manda cuándo se jugó")
        XCTAssertNotNil(upload["response"]?["hash"]?.string)
        XCTAssertEqual(try Fixtures.json("contract/saves_restore.json")["response"]?["origin"]?.string, "restore")
        for (name, reason) in [("saves_upload_blank", "blank"), ("saves_upload_conflict", "conflict")] {
            let refused = try Fixtures.json("contract/\(name).json")
            XCTAssertEqual(refused["status"]?.intValue, 409)
            XCTAssertEqual(refused["response"]?["detail"]?["reason"]?.string, reason)
            XCTAssertNotNil(refused["response"]?["detail"]?["hash"]?.string)
        }
        let ping = try Fixtures.json("contract/ping.json")
        XCTAssertTrue(ping["response"]?["capabilities"]?.array?.contains { $0.string == "saves_honest" } == true)
    }
}
