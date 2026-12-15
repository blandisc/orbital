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
}
