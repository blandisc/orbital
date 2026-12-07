import CoreGraphics
import XCTest
@testable import OrbitalModels

/// PO-B (6 dic 2026): el aviso del ×2 va en el mismo lugar respecto al video en todas las pantallas y posturas, nunca sobre un
/// botón de la hilera de arriba ni fuera de lo que se ve del video. Regla en `docs/ios-interfaz.md` § «Un aviso arriba a la vez».
final class SpeedPillPlacementTests: XCTestCase {
    let pill = CGSize(width: 150, height: 44), inset: CGFloat = 24, below: CGFloat = 8

    func place(_ video: CGRect, _ visible: CGRect, _ buttons: [CGRect] = []) -> CGRect {
        SpeedPillPlacement.frame(video: video, visible: visible, pill: pill, buttons: buttons, inset: inset, belowRow: below)
    }

    /// iPhone de pie (el video bajo la hilera de ✕), acostado (en el hueco de la hilera), Duo cerrado, Duo abierto de pie y
    /// acostado, iPad: siempre centrado sobre el video y a la misma distancia de su borde de arriba.
    func testSameDistanceFromTheVideoTopEverywhere() {
        let cases: [(String, CGRect, CGRect, [CGRect])] = [
            ("17 Pro de pie", CGRect(x: 0, y: 60, width: 402, height: 226), CGRect(x: 0, y: 0, width: 402, height: 814),
             [CGRect(x: 20, y: 8, width: 44, height: 44), CGRect(x: 190, y: 8, width: 192, height: 44)]),
            ("17 Pro acostado", CGRect(x: 0, y: 0, width: 874, height: 402), CGRect(x: 62, y: 0, width: 750, height: 381),
             [CGRect(x: 86, y: 24, width: 44, height: 44), CGRect(x: 600, y: 24, width: 188, height: 44)]),
            ("Duo abierto de pie", CGRect(x: 0, y: 60, width: 760, height: 428), CGRect(x: 0, y: 0, width: 760, height: 900), []),
            ("iPad acostado con zoom", CGRect(x: -100, y: -60, width: 1576, height: 954), CGRect(x: 0, y: 24, width: 1376, height: 990), []),
        ]
        for (name, video, visible, buttons) in cases {
            let frame = place(video, visible, buttons)
            let shown = video.intersection(visible)
            XCTAssertEqual(frame.midX, shown.midX, accuracy: 0.5, "\(name): centrado sobre lo que se ve del video")
            XCTAssertEqual(frame.minY - shown.minY, inset, accuracy: 0.5, "\(name): a la misma distancia del borde de arriba del video")
            XCTAssertTrue(shown.contains(frame), "\(name): dentro de lo que se ve del video")
            XCTAssertFalse(buttons.contains { $0.intersects(frame) }, "\(name): sin tocar un botón")
        }
    }

    /// Duo abierto y acostado: los botones de la hilera de arriba llegan al centro; el aviso baja justo debajo de ellos.
    func testDropsBelowTheRowWhenAButtonIsInTheWay() {
        let buttons = [CGRect(x: 24, y: 24, width: 44, height: 44), CGRect(x: 640, y: 24, width: 400, height: 44)]
        let frame = place(CGRect(x: 0, y: 0, width: 1500, height: 900), CGRect(x: 0, y: 0, width: 1500, height: 900), buttons)
        XCTAssertFalse(buttons.contains { $0.intersects(frame) })
        XCTAssertEqual(frame.minY, 24 + 44 + below, accuracy: 0.5)
        XCTAssertEqual(frame.midX, 750, accuracy: 0.5)
    }
}
