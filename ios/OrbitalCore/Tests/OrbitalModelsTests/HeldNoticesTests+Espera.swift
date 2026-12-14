import XCTest
@testable import OrbitalModels

/// La cola de avisos del reproductor espera a que el de ahora se cierre, con tope para todos, y lo urgente (advertencia o error)
/// no espera de más (revisiones 5 a 7). Avisos de advertencia reales: «No trae latino · Cambiar», «Avisos apagados · Ajustes»,
/// «No cabe en tu iPhone · Ver».
final class HeldNoticeWaitTests: XCTestCase {
    func testWaitsWhileTheNoticeIsShowingUpToALimit() {
        let normal = HeldNoticeWait.normal(duration: 5, fallback: 8)
        XCTAssertEqual(HeldNoticeWait.limit(normal: normal), 15)
        XCTAssertTrue(HeldNoticeWait.keepsWaiting(showing: true, waited: 6, normal: normal, showingUrgent: false, urgentBehind: false), "con el dedo encima, más que su tiempo")
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: true, waited: 15, normal: normal, showingUrgent: false, urgentBehind: false), "con VoiceOver, no para siempre")
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: false, waited: 1, normal: normal, showingUrgent: false, urgentBehind: false), "ya se cerró: el siguiente")
    }

    /// Una advertencia con botón no se va sola en el modelo (`Toast.duration` nil), pero la cápsula sí, con el tiempo de un aviso
    /// con salida: la fila usa ese mismo, con tope. Con VoiceOver (sigue «a la vista» para siempre) la fila no se traba.
    func testAWarningWithAButtonAlsoHasALimit() {
        let normal = HeldNoticeWait.normal(duration: nil, fallback: 8)
        XCTAssertEqual(normal, 8)
        XCTAssertTrue(HeldNoticeWait.keepsWaiting(showing: true, waited: 20, normal: normal, showingUrgent: true, urgentBehind: false))
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: true, waited: 24, normal: normal, showingUrgent: true, urgentBehind: false), "nada espera para siempre")
    }

    /// Con VoiceOver o el dedo encima de «No trae latino · Cambiar» y otra advertencia atrás: espera su tiempo normal y se corta.
    func testVoiceOverWithSomethingUrgentBehindEnds() {
        var queue = HeldNotices<String>()
        queue.holdUrgent("No cabe en tu iPhone · Ver")
        let normal = HeldNoticeWait.normal(duration: nil, fallback: 8)
        var waited = 0.0
        while HeldNoticeWait.keepsWaiting(showing: true, waited: waited, normal: normal, showingUrgent: true, urgentBehind: queue.hasUrgent) {
            waited += 0.1
            XCTAssertLessThan(waited, 100, "la fila se trabó")
            if waited >= 100 { break }
        }
        XCTAssertEqual(waited, normal, accuracy: 0.11, "se corta al pasar su tiempo normal, no antes (VoiceOver alcanza a leerlo)")
    }

    func testSomethingUrgentStopsTheWaitForANormalNotice() {
        var queue = HeldNotices<String>()
        queue.hold("subtítulos")
        XCTAssertFalse(queue.hasUrgent)
        XCTAssertTrue(HeldNoticeWait.keepsWaiting(showing: true, waited: 1, normal: 5, showingUrgent: false, urgentBehind: queue.hasUrgent))
        queue.holdUrgent("No trae latino · Cambiar")
        XCTAssertTrue(queue.hasUrgent)
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: true, waited: 1, normal: 5, showingUrgent: false, urgentBehind: queue.hasUrgent), "lo urgente no espera")
        queue.holdUrgent("Avisos apagados · Ajustes")
        XCTAssertEqual(queue.next(), "No trae latino · Cambiar", "lo urgente va primero, en el orden en que llegó")
        XCTAssertEqual(queue.next(), "Avisos apagados · Ajustes")
        XCTAssertFalse(queue.hasUrgent)
        XCTAssertEqual(queue.next(), "subtítulos")
    }

    /// (A) Lo urgente no corta a otro urgente antes de su tiempo normal: el primero de dos no dura 0 s.
    func testUrgentDoesNotCutUrgentRightAway() {
        var queue = HeldNotices<String>()
        queue.holdUrgent("Avisos apagados · Ajustes")
        XCTAssertTrue(HeldNoticeWait.keepsWaiting(showing: true, waited: 0, normal: 8, showingUrgent: true, urgentBehind: queue.hasUrgent))
        XCTAssertFalse(HeldNoticeWait.comesBack(stillShowing: true, waited: 0, normal: 8, showingUrgent: true, urgentBehind: queue.hasUrgent, hasAction: true))
        XCTAssertFalse(HeldNoticeWait.keepsWaiting(showing: true, waited: 0, normal: 5, showingUrgent: false, urgentBehind: queue.hasUrgent), "a uno normal sí")
    }

    /// (B) Un aviso con botón que lo urgente cortó vuelve a la fila, detrás de lo urgente y antes de lo demás; sin botón, ya
    /// cerrado o con su tope agotado, no.
    func testACutNoticeWithAButtonComesBack() {
        var queue = HeldNotices<String>()
        queue.hold("subtítulos")
        queue.holdUrgent("No cabe en tu iPhone · Ver")
        XCTAssertTrue(HeldNoticeWait.comesBack(stillShowing: true, waited: 2, normal: 8, showingUrgent: false, urgentBehind: queue.hasUrgent, hasAction: true))
        XCTAssertFalse(HeldNoticeWait.comesBack(stillShowing: true, waited: 2, normal: 8, showingUrgent: false, urgentBehind: queue.hasUrgent, hasAction: false))
        XCTAssertFalse(HeldNoticeWait.comesBack(stillShowing: false, waited: 2, normal: 8, showingUrgent: false, urgentBehind: queue.hasUrgent, hasAction: true), "ya se cerró")
        XCTAssertFalse(HeldNoticeWait.comesBack(stillShowing: true, waited: 24, normal: 8, showingUrgent: false, urgentBehind: queue.hasUrgent, hasAction: true), "agotó su tope")
        queue.holdBack("Ya está en Descargas · Ver")
        XCTAssertEqual(queue.next(), "No cabe en tu iPhone · Ver")
        XCTAssertEqual(queue.next(), "Ya está en Descargas · Ver")
        XCTAssertEqual(queue.next(), "subtítulos")
    }
}
