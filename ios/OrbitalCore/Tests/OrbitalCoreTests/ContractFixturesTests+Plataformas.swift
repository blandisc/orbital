import XCTest
@testable import OrbitalCore

/// FR-5 A · los dos ejemplos de la TV de Tus plataformas (`/api/foryou/platforms`), por lo mismo que usa la app.
extension ContractFixturesTests {
    func testPlatformsComeFromTheTV() async throws {
        let got = try await remote(try FixtureTV("foryou_platforms")).foryouPlatforms()
        XCTAssertEqual(got?.platforms, [])
        XCTAssertEqual(got?.choices.map(\.brand), ["netflix", "disney", "hbo", "prime", "appletv", "paramount", "crunchyroll"])
        XCTAssertEqual(got?.choices.first?.name, "Netflix")
        XCTAssertEqual(got?.choices.first?.logo?.hasPrefix("https://images.justwatch.com/"), true)
        XCTAssertEqual(got?.choices.filter(\.fresh).map(\.brand), ["netflix", "disney", "hbo", "paramount"])
        XCTAssertEqual(got?.fresh, ["netflix", "disney", "hbo", "paramount"])  // Paramount+ en «Nuevo en…» desde ff61e08b
        XCTAssertEqual(TVContract.capability(for: "api/foryou/platforms"), "platforms")
    }

    func testPlatformsAreSavedOnTheTV() async throws {
        let tv = try FixtureTV("foryou_platforms_put")
        let got = try await remote(tv).setForyouPlatforms(["hbo", "netflix"])
        let sent = try XCTUnwrap(JSON.parse(try XCTUnwrap(tv.sent.first?.body)))
        XCTAssertEqual(sent["platforms"]?.array?.compactMap(\.string), ["hbo", "netflix"])
        XCTAssertEqual(got?.platforms, ["netflix", "hbo"], "la TV las devuelve en su orden")
        XCTAssertEqual(got?.fresh, ["netflix", "hbo"])
    }
}
