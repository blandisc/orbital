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

    /// X2-D (15 dic 2026): de pie, con negro bajo el video, el aviso va ahí, fuera de la imagen, centrado y a `gap` del video;
    /// si no cabe (los controles a la vista, un video que llena la pantalla) va adentro como antes, y acostado no cambia.
    func testPortraitGoesBelowTheVideoWhenThereIsRoom() {
        let gap: CGFloat = 16
        func at(_ video: CGRect, _ visible: CGRect, under: CGFloat?, _ buttons: [CGRect] = []) -> CGRect {
            SpeedPillPlacement.frame(video: video, visible: visible, pill: pill, buttons: buttons, inset: inset, belowRow: below, under: under, gap: gap)
        }
        let row = [CGRect(x: 16, y: 8, width: 44, height: 44), CGRect(x: 186, y: 8, width: 200, height: 44)]
        // (nombre, video, visible, dónde empieza el nombre con los controles): medidos en el simulador (15 dic 2026), el SE calculado.
        let portrait: [(String, CGRect, CGRect, CGFloat)] = [
            ("17 Pro de pie", CGRect(x: 0, y: 60, width: 402, height: 226), CGRect(x: 0, y: 0, width: 402, height: 778), 305),
            ("SE de pie", CGRect(x: 0, y: 60, width: 375, height: 211), CGRect(x: 0, y: 0, width: 375, height: 647), 290),
            ("Duo cerrado de pie", CGRect(x: 0, y: 60, width: 466, height: 262), CGRect(x: 0, y: 0, width: 466, height: 562), 341),
        ]
        for (name, video, visible, title) in portrait {
            let out = at(video, visible, under: visible.maxY, row)
            XCTAssertEqual(out.midX, video.midX, accuracy: 0.5, "\(name): centrado bajo el video")
            XCTAssertEqual(out.minY, video.maxY + gap, accuracy: 0.5, "\(name): a su aire de la orilla de abajo del video")
            XCTAssertFalse(out.intersects(video), "\(name): sin tapar la imagen")
            XCTAssertTrue(visible.contains(out), "\(name): dentro de la pantalla")
            // Con los controles, el nombre va justo bajo el video: no cabe y va adentro como antes.
            let inside = at(video, visible, under: title, row)
            XCTAssertEqual(inside, place(video, visible, row), "\(name): con los controles, adentro como antes")
            XCTAssertTrue(video.contains(inside), "\(name): adentro del video")
        }
        // Un video que llena la pantalla de pie: no hay negro, va adentro.
        let full = CGRect(x: -300, y: 0, width: 1383, height: 778), screen = CGRect(x: 0, y: 0, width: 402, height: 778)
        XCTAssertEqual(at(full, screen, under: screen.maxY), place(full, screen))
        // El Duo abierto de pie es más ancho que alto: cuenta como acostado y no cambia (medido en el simulador).
        let duo = CGRect(x: 0, y: 82, width: 951, height: 519), open = CGRect(x: 0, y: 82, width: 951, height: 553)
        XCTAssertEqual(at(duo, open, under: nil), place(duo, open))
        // Acostado no cambia aunque una película ancha deje negro abajo.
        let wide = CGRect(x: 62, y: 30, width: 750, height: 313), side = CGRect(x: 62, y: 0, width: 750, height: 381)
        XCTAssertEqual(at(wide, side, under: nil), place(wide, side))
    }

    /// X2-D, revisión final (15 dic 2026): de pie el aviso va bajo el video solo cuando ahí no hay nada encima ni debajo. Con los
    /// controles, con el panel de «Audio y subtítulos» o «Episodios» abierto (lo tapaba) o con «Saltar intro» o «Siguiente
    /// episodio» solos ahí, adentro; con el dedo puesto se queda donde estaba; acostado (y el Duo abierto), nunca abajo.
    func testWhereThePillGoesInPortrait() {
        let gap: CGFloat = 16
        let video = CGRect(x: 0, y: 60, width: 402, height: 226), visible = CGRect(x: 0, y: 0, width: 402, height: 778)
        func outside(portrait: Bool = true, panel: Bool = false, controls: Bool = false, floats: Bool = false, held: Bool? = nil,
                   video: CGRect = video, visible: CGRect = visible) -> Bool {
            let under = SpeedPillPlacement.under(portrait: portrait, panelOpen: panel, controls: controls, floatsBelow: floats,
                                                 held: held, visibleMaxY: visible.maxY)
            let frame = SpeedPillPlacement.frame(video: video, visible: visible, pill: pill, buttons: [], inset: inset, belowRow: below,
                                                 under: under, gap: gap)
            return frame.minY >= video.maxY
        }
        XCTAssertTrue(outside(), "sin nada bajo el video: abajo, fuera de la imagen")
        XCTAssertFalse(outside(controls: true), "con los controles: adentro")
        XCTAssertFalse(outside(panel: true), "con el panel abierto: adentro (abajo lo tapaba)")
        XCTAssertFalse(outside(panel: true, held: true), "con el panel abierto, adentro aunque estuviera abajo")
        XCTAssertFalse(outside(floats: true), "con «Saltar intro» o «Siguiente episodio» solos bajo el video: adentro")
        XCTAssertTrue(outside(floats: true, held: true), "con el dedo puesto se queda abajo aunque salga «Saltar intro»")
        XCTAssertFalse(outside(held: false), "con el dedo puesto se queda adentro aunque se vaya «Saltar intro»")
        XCTAssertFalse(outside(portrait: false), "acostado (y el Duo abierto): adentro")
        // El límite exacto de «cabe»: el aviso y su aire arriba y abajo.
        let exact = CGRect(x: 0, y: 0, width: 402, height: video.maxY + gap + pill.height + gap)
        XCTAssertTrue(outside(visible: exact), "cabe justo")
        XCTAssertFalse(outside(visible: CGRect(x: 0, y: 0, width: 402, height: exact.height - 0.5)), "medio punto menos ya no cabe")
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
