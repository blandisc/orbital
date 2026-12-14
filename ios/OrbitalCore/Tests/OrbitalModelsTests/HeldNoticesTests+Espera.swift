import XCTest
@testable import OrbitalModels

/// La cola de avisos del reproductor espera a que el de ahora se cierre, con tope, y lo urgente no espera (revisión 5).
final class HeldNoticeWaitTests: XCTestCase {
    func testWaitsWhileTheNoticeIsShowingUpToALimit() {
        let limit = HeldNoticeWait.limit(duration: 5)
        XCTAssertEqual(limit, 15)
        XCTAssertTrue(HeldNoticeWait.keepsWaiting(showing: true, waited: 6, limit: limit, showingUrgent: false, urgentBehind: false), "con el dedo encima, más que su tiempo")
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: true, waited: 15, limit: limit, showingUrgent: false, urgentBehind: false), "con VoiceOver, no para siempre")
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: false, waited: 1, limit: limit, showingUrgent: false, urgentBehind: false), "ya se cerró: el siguiente")
    }

    func testSomethingUrgentStopsTheWait() {
        var queue = HeldNotices<String>()
        queue.hold("subtítulos")
        XCTAssertFalse(queue.hasUrgent)
        XCTAssertTrue(HeldNoticeWait.keepsWaiting(showing: true, waited: 1, limit: 15, showingUrgent: false, urgentBehind: queue.hasUrgent))
        queue.holdUrgent("Ninguna versión funcionó")
        XCTAssertTrue(queue.hasUrgent)
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: true, waited: 1, limit: 15, showingUrgent: false, urgentBehind: queue.hasUrgent), "lo urgente no espera")
        queue.holdUrgent("Probando otra versión")
        XCTAssertEqual(queue.next(), "Ninguna versión funcionó", "lo urgente va primero, en el orden en que llegó")
        XCTAssertEqual(queue.next(), "Probando otra versión")
        XCTAssertFalse(queue.hasUrgent)
        XCTAssertEqual(queue.next(), "subtítulos")
    }

    /// El que te necesita («Ninguna versión funcionó · Reintentar», duración nil) no tiene tope: no lo quita uno que solo informa.
    func testOneThatNeedsYouHasNoLimit() {
        XCTAssertNil(HeldNoticeWait.limit(duration: nil))
        XCTAssertTrue(HeldNoticeWait.keepsWaiting(showing: true, waited: 600, limit: nil, showingUrgent: true, urgentBehind: false), "sin tope")
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: false, waited: 2, limit: nil, showingUrgent: true, urgentBehind: false), "lo tocaste: el siguiente")
    }

    /// (A) Lo urgente no corta a otro urgente: el primero de dos no dura 0 s (VoiceOver alcanza a leerlo).
    func testUrgentDoesNotCutUrgent() {
        var queue = HeldNotices<String>()
        queue.holdUrgent("Probando otra versión")
        XCTAssertTrue(HeldNoticeWait.keepsWaiting(showing: true, waited: 0, limit: 12, showingUrgent: true, urgentBehind: queue.hasUrgent))
        XCTAssertFalse(HeldNoticeWait.comesBack(stillShowing: true, showingUrgent: true, urgentBehind: queue.hasUrgent, hasAction: true))
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: true, waited: 0, limit: 12, showingUrgent: false, urgentBehind: queue.hasUrgent), "a uno normal sí")
    }

    /// (B) Un aviso con «Deshacer» que lo urgente cortó vuelve a la fila, detrás de lo urgente y antes de lo demás; sin botón, no.
    func testACutNoticeWithAButtonComesBack() {
        var queue = HeldNotices<String>()
        queue.hold("subtítulos")
        queue.holdUrgent("Ninguna versión funcionó")
        XCTAssertTrue(HeldNoticeWait.comesBack(stillShowing: true, showingUrgent: false, urgentBehind: queue.hasUrgent, hasAction: true))
        XCTAssertFalse(HeldNoticeWait.comesBack(stillShowing: true, showingUrgent: false, urgentBehind: queue.hasUrgent, hasAction: false))
        XCTAssertFalse(HeldNoticeWait.comesBack(stillShowing: false, showingUrgent: false, urgentBehind: queue.hasUrgent, hasAction: true), "ya se cerró")
        queue.holdBack("Cambiado a latino · Deshacer")
        XCTAssertEqual(queue.next(), "Ninguna versión funcionó")
        XCTAssertEqual(queue.next(), "Cambiado a latino · Deshacer")
        XCTAssertEqual(queue.next(), "subtítulos")
    }
}
