import CoreGraphics
import XCTest
@testable import OrbitalModels

/// El control de la TV y los avisos que se van solos, probados con valores (15 dic 2026: antes las pruebas solo revisaban que
/// el texto de la vista siguiera igual). Reglas en `docs/ios-interfaz.md` § «Un panel alto no deja el fondo vacío» y § «Un
/// aviso que se va solo te deja tocarlo».
final class RemoteRulesTests: XCTestCase {
    /// El panel del iPad termina a 16 pt del borde, como a los lados, con o sin barrita de inicio.
    func testThePanelEndsAtTheSideMarginFromTheEdge() {
        for home: CGFloat in [0, 20, 34] {
            let padding = RemoteRules.panelBottomPadding(margin: 16, homeInset: home)
            XCTAssertEqual(padding + home, 16, "con \(home) pt de barrita, el control queda a 16 pt del borde")
        }
    }

    /// La hoja completa: cabe si mide menos que el tope; mientras no se mide, cuenta lo estimado; la corta nunca es «completa».
    func testTheFullSheetFitsOnlyBelowTheLimit() {
        XCTAssertTrue(RemoteRules.fullFits(large: true, measured: 500, estimate: 900, limit: 700), "medida cuenta lo medido")
        XCTAssertFalse(RemoteRules.fullFits(large: true, measured: 800, estimate: 300, limit: 700), "más alta que el tope, se desliza")
        XCTAssertFalse(RemoteRules.fullFits(large: true, measured: 700, estimate: 300, limit: 700), "justo el tope ya no cabe")
        XCTAssertTrue(RemoteRules.fullFits(large: true, measured: nil, estimate: 600, limit: 700), "sin medir, lo estimado")
        XCTAssertFalse(RemoteRules.fullFits(large: false, measured: 100, estimate: 100, limit: 700), "la corta no es la completa")
    }

    /// La completa que se desliza (letra grande) deja su pie al final; la que cabe y la corta, no.
    func testOnlyTheScrollingSheetKeepsAFoot() {
        XCTAssertEqual(RemoteRules.scrollFoot(large: true, fullFits: false, foot: 24), 24)
        XCTAssertEqual(RemoteRules.scrollFoot(large: true, fullFits: true, foot: 24), 0)
        XCTAssertEqual(RemoteRules.scrollFoot(large: false, fullFits: false, foot: 24), 0)
    }

    /// En la hoja el pad conserva su alto; en el panel crece con lo que sobra.
    func testThePadGrowsOnlyInThePanel() {
        XCTAssertEqual(RemoteRules.padMaxHeight(growing: false, fitted: 260), 260)
        XCTAssertEqual(RemoteRules.padMaxHeight(growing: true, fitted: 260), .infinity)
    }

    /// Un «Buscar» repetido al instante (doble toque) no sale; uno después de un segundo, sí.
    func testARepeatedSearchDoesNotGoOut() {
        let last = Date(timeIntervalSince1970: 1000)
        XCTAssertFalse(RemoteRules.sendsSearch(last: last, now: last.addingTimeInterval(0.3)))
        XCTAssertFalse(RemoteRules.sendsSearch(last: last, now: last.addingTimeInterval(1)))
        XCTAssertTrue(RemoteRules.sendsSearch(last: last, now: last.addingTimeInterval(1.5)))
        XCTAssertTrue(RemoteRules.sendsSearch(last: .distantPast, now: last), "el primero siempre sale")
    }

    /// Con el teclado arriba el control no cambia de forma si la TV está en un menú o en reposo; con video, canales o un juego
    /// manda la TV. Sin teclado, siempre lo que dice la TV.
    func testTheKeyboardKeepsTheControlWhileTheTVIsInAMenu() {
        typealias Mode = TVNowModel.Mode
        let all: [Mode] = [.video, .live, .menu, .typing, .game, .idle]
        for mode in all { XCTAssertEqual(mode.shown(editing: false), mode) }
        XCTAssertEqual(Mode.menu.shown(editing: true), .typing)
        XCTAssertEqual(Mode.idle.shown(editing: true), .typing)
        for mode: Mode in [.video, .live, .game, .typing] { XCTAssertEqual(mode.shown(editing: true), mode) }
    }

    /// El tiempo de un aviso corre solo si se ve y nadie lo usa: el dedo o el puntero encima, la fila abierta, calificando,
    /// tapado por otro aviso o con VoiceOver, se detiene.
    func testANoticeClockStopsWhileYouReachIt() {
        XCTAssertTrue(NoticeClock.runs(shown: true, open: false, busy: false, inUse: false, covered: false, voiceOver: false))
        XCTAssertFalse(NoticeClock.runs(shown: false, open: false, busy: false, inUse: false, covered: false, voiceOver: false), "sin aviso no hay tiempo")
        XCTAssertFalse(NoticeClock.runs(shown: true, open: true, busy: false, inUse: false, covered: false, voiceOver: false), "la fila abierta")
        XCTAssertFalse(NoticeClock.runs(shown: true, open: false, busy: true, inUse: false, covered: false, voiceOver: false), "calificando")
        XCTAssertFalse(NoticeClock.runs(shown: true, open: false, busy: false, inUse: true, covered: false, voiceOver: false), "el dedo o el puntero encima")
        XCTAssertFalse(NoticeClock.runs(shown: true, open: false, busy: false, inUse: false, covered: true, voiceOver: false), "tapado por otro aviso")
        XCTAssertFalse(NoticeClock.runs(shown: true, open: false, busy: false, inUse: false, covered: false, voiceOver: true), "con VoiceOver")
    }
}
