import XCTest
@testable import OrbitalModels

/// Los avisos de tus pedidos a Real-Debrid: cuál abre la hoja de su pedido y cuáles se van con él (revisión del 30 nov 2026:
/// «Volví a pedir» abría una hoja vacía y, cancelado el pedido, seguía sonando a las 8).
final class DebridNoticeIDTests: XCTestCase {
    func testOnlyReadyAndStalledOpenTheirRequest() {
        XCTAssertEqual(DebridNoticeID.requestHash(DebridNoticeID.ready("abc")), "abc")
        XCTAssertEqual(DebridNoticeID.requestHash(DebridNoticeID.stalled("abc")), "abc")
        XCTAssertNil(DebridNoticeID.requestHash(DebridNoticeID.retried("abc")), "«Volví a pedir» abre la ficha")
        XCTAssertNil(DebridNoticeID.requestHash(DebridNoticeID.appear("tt1")))
        XCTAssertNil(DebridNoticeID.requestHash("release.tt1"))
    }

    func testEveryNoticeOfARequestGoesWithIt() {
        XCTAssertEqual(Set(DebridNoticeID.all("abc")), [DebridNoticeID.ready("abc"), DebridNoticeID.stalled("abc"), DebridNoticeID.retried("abc")])
    }
}
