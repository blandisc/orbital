import XCTest
@testable import OrbitalModels

/// El subtítulo nunca se encima con los controles ni con el nombre del título (docs/ios-interfaz.md § Subtítulos y controles).
final class SubtitleClearanceTests: XCTestCase {
    /// Horizontal en un 17 Pro: la barra de arriba termina en 76 y el nombre y la barra de tiempo empiezan en 300.
    let bars = SubtitleClearance(top: 76, bottom: 300)

    func testATopSubtitleDropsBelowTheTitleBar() {
        // Pegado arriba con su margen de siempre (20 desde el borde del video en 0) quedaba bajo el nombre del título.
        XCTAssertEqual(bars.topMargin(20, edge: 0, gap: 8), 84)
        XCTAssertEqual(SubtitleClearance.none.topMargin(20, edge: 0, gap: 8), 20)   // sin controles, donde siempre
    }

    func testABottomSubtitleRisesAboveTheScrubber() {
        XCTAssertEqual(bars.bottomMargin(20, edge: 402, gap: 8), 110)
        XCTAssertEqual(bars.bottomMargin(200, edge: 402, gap: 8), 200)   // ya iba más arriba: no baja
    }

    func testTheUpNextCardCountsAsBottom() {
        XCTAssertEqual(bars.below(250).bottom, 250)
        XCTAssertEqual(bars.below(nil).bottom, 300)
        XCTAssertEqual(bars.below(350).bottom, 300)
    }

    func testAnImageSubtitleStaysBetweenBothBars() {
        XCTAssertEqual(bars.place(y: 10, height: 40, gap: 8), 84)     // PGS arriba: baja
        XCTAssertEqual(bars.place(y: 280, height: 40, gap: 8), 252)   // abajo: sube
        XCTAssertEqual(bars.place(y: 150, height: 40, gap: 8), 150)   // en medio: no se mueve
        XCTAssertEqual(bars.place(y: 10, height: 400, gap: 8), 84)    // no cabe: gana no tapar el título
    }

    func testLocalCoordinates() {
        XCTAssertEqual(bars.local(origin: 50), SubtitleClearance(top: 26, bottom: 250))
    }
}
