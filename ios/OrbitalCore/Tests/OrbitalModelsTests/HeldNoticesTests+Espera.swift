import XCTest
@testable import OrbitalModels

/// La cola de avisos del reproductor espera a que el de ahora se cierre, con tope, y lo urgente no espera (revisión 5).
final class HeldNoticeWaitTests: XCTestCase {
    func testWaitsWhileTheNoticeIsShowingUpToALimit() {
        let limit = HeldNoticeWait.limit(duration: 5)
        XCTAssertEqual(limit, 15)
        XCTAssertTrue(HeldNoticeWait.keepsWaiting(showing: true, waited: 6, limit: limit, urgentBehind: false), "con el dedo encima, más que su tiempo")
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: true, waited: 15, limit: limit, urgentBehind: false), "con VoiceOver, no para siempre")
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: false, waited: 1, limit: limit, urgentBehind: false), "ya se cerró: el siguiente")
    }

    func testSomethingUrgentStopsTheWait() {
        var queue = HeldNotices<String>()
        queue.hold("subtítulos")
        XCTAssertFalse(queue.hasUrgent)
        XCTAssertTrue(HeldNoticeWait.keepsWaiting(showing: true, waited: 1, limit: 15, urgentBehind: queue.hasUrgent))
        queue.holdUrgent("Ninguna versión funcionó")
        XCTAssertTrue(queue.hasUrgent)
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: true, waited: 1, limit: 15, urgentBehind: queue.hasUrgent), "lo urgente no espera")
        queue.holdUrgent("Probando otra versión")
        XCTAssertEqual(queue.next(), "Ninguna versión funcionó", "lo urgente va primero, en el orden en que llegó")
        XCTAssertEqual(queue.next(), "Probando otra versión")
        XCTAssertFalse(queue.hasUrgent)
        XCTAssertEqual(queue.next(), "subtítulos")
    }
}
