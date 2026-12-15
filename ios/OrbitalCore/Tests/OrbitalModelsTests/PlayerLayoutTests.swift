import CoreGraphics
import XCTest
@testable import OrbitalModels

/// Dónde va el video del reproductor en iPhone SE, mini y Pro Max (el área segura de cada uno, en vertical y en horizontal).
final class PlayerLayoutTests: XCTestCase {
    /// Las mismas medidas que la app (`PlayerLayout.app`, de los tokens).
    let layout = PlayerLayout(topClearance: 60, controlsReserve: 260, minAspect: 4.0 / 3.0, wideAspect: 16.0 / 9.0, defaultCenter: 0.3,
                              panelWidth: 420, panelShare: 0.55)
    let phones: [(name: String, portrait: CGSize, landscapeWidth: CGFloat)] = [
        ("SE", CGSize(width: 375, height: 647), 667), ("mini", CGSize(width: 375, height: 762), 812), ("Pro Max", CGSize(width: 440, height: 860), 956)]

    func testTheVideoAlwaysLeavesRoomForTheControlsAndNeverGoesAboveTheTop() {
        for phone in phones {
            for aspect in [4.0 / 3.0, 16.0 / 9.0, 2.39] {
                for center in [-1.0, 0, 0.3, 0.6, 1] {
                    let rect = layout.portraitRect(in: phone.portrait, center: center, aspect: aspect)
                    XCTAssertGreaterThanOrEqual(rect.minY, 0, "\(phone.name) \(aspect) \(center)")
                    // Al abrir deja el lugar de los controles; arrastrado, baja hasta la orilla (10 dic 2026), nunca fuera.
                    XCTAssertLessThanOrEqual(rect.maxY, center < 0 ? phone.portrait.height - layout.controlsReserve + 0.5 : phone.portrait.height + 0.5, "\(phone.name) \(aspect) \(center)")
                    XCTAssertEqual(rect.width, phone.portrait.width)
                }
            }
        }
    }

    func testA43VideoGrowsTallerAndAWideOneStaysInTheBand() {
        for phone in phones {
            let simpsons = layout.portraitRect(in: phone.portrait, center: -1, aspect: 4.0 / 3.0)
            let movie = layout.portraitRect(in: phone.portrait, center: -1, aspect: 2.39)
            XCTAssertEqual(simpsons.height, phone.portrait.width * 3 / 4, accuracy: 0.5, "\(phone.name): 4:3 de orilla a orilla")
            XCTAssertEqual(movie.height, phone.portrait.width * 9 / 16, accuracy: 0.5, "\(phone.name): cine en la banda 16:9")
        }
    }

    /// El Duo cerrado de pie (466 × 562 sin la isla): bajo ✕ un 4:3 no crecía nada (quedaba del alto de un 16:9, con dos
    /// columnas negras de 58 pt; Fernando, 1 dic 2026, Los Simpson T8 E3). Ahora usa también la franja de ✕ y nunca tapa
    /// los controles; un 16:9 abre donde siempre.
    func testOnAShortScreenA43VideoAlsoUsesTheCloseStrip() {
        let duo = CGSize(width: 466, height: 562)
        let simpsons = layout.portraitRect(in: duo, center: -1, aspect: 4.0 / 3.0)
        XCTAssertGreaterThan(simpsons.height, duo.width * 9 / 16 + 30, "el 4:3 crece más que la banda 16:9")
        XCTAssertEqual(simpsons.maxY, duo.height - layout.controlsReserve, accuracy: 0.5, "pegado arriba de los controles")
        XCTAssertEqual(simpsons.minY, 0, accuracy: 0.5, "sube a la franja de ✕")
        let limits = layout.portraitLimits(in: duo, aspect: 4.0 / 3.0)
        XCTAssertTrue(limits.contains(layout.resolvedCenter(-1, in: duo, aspect: 4.0 / 3.0)), "arrastrar parte de donde está")
        XCTAssertEqual(layout.portraitRect(in: duo, center: -1, aspect: 16.0 / 9.0).minY, layout.topClearance, "un 16:9, bajo ✕")
    }

    func testItOpensBelowTheCloseButtonAndCanBeRaisedToTheTop() {
        for phone in phones {
            XCTAssertEqual(layout.portraitRect(in: phone.portrait, center: -1, aspect: 16.0 / 9.0).minY, layout.topClearance, "\(phone.name)")
            let limits = layout.portraitLimits(in: phone.portrait, aspect: 16.0 / 9.0)
            XCTAssertEqual(layout.portraitRect(in: phone.portrait, center: limits.lowerBound, aspect: 16.0 / 9.0).minY, 0, accuracy: 0.5,
                           "\(phone.name): se puede subir hasta arriba")
            let resolved = layout.resolvedCenter(-1, in: phone.portrait, aspect: 16.0 / 9.0)
            XCTAssertTrue(limits.contains(resolved), "\(phone.name): arrastrar parte de donde está")
        }
    }

    func testAWeirdAspectFromTheEngineNeverFillsTheScreen() {
        for phone in phones {
            for aspect in [Double.nan, .infinity, 0, -1] {
                let rect = layout.portraitRect(in: phone.portrait, center: -1, aspect: aspect)
                XCTAssertEqual(rect.height, phone.portrait.width * 9 / 16, accuracy: 0.5, "\(phone.name) \(aspect): como 16:9")
                XCTAssertLessThanOrEqual(rect.maxY, phone.portrait.height - layout.controlsReserve + 0.5)
            }
        }
    }

    func testTheSidePanelLeavesVideoOnSmallPhones() {
        XCTAssertEqual(layout.sidePanelWidth(in: 956), 420, "en el Pro Max, su ancho de siempre")
        for phone in phones {
            let video = phone.landscapeWidth - layout.sidePanelWidth(in: phone.landscapeWidth)
            XCTAssertGreaterThan(video, phone.landscapeWidth * 0.44, "\(phone.name): queda casi la mitad para el video")
        }
    }

    // MARK: «Audio y subtítulos» (S1, 11 nov 2026)

    /// Vertical: el video queda justo arriba del panel (sin hueco negro) mientras cabe; si no, sube hasta arriba y nunca sale.
    func testWithThePanelOpenTheVideoSitsRightAboveIt() {
        let gap: CGFloat = 16
        for phone in phones {
            for panel in [CGFloat(180), 320, 480, 900] {
                let rect = layout.portraitRect(abovePanel: panel, gap: gap, in: phone.portrait, aspect: 16.0 / 9.0)
                XCTAssertGreaterThanOrEqual(rect.minY, 0, "\(phone.name) \(panel): nunca arriba de la orilla")
                XCTAssertLessThanOrEqual(rect.maxY, phone.portrait.height + 0.5, "\(phone.name) \(panel): nunca abajo de la orilla")
                if phone.portrait.height - panel - gap - rect.height >= 0 {
                    XCTAssertEqual(phone.portrait.height - panel - rect.maxY, gap, accuracy: 0.5, "\(phone.name) \(panel): sin hueco entre el video y el panel")
                } else {
                    XCTAssertEqual(rect.minY, 0, accuracy: 0.5, "\(phone.name) \(panel): el panel no cabe, el video sube hasta arriba")
                }
            }
        }
    }

    /// Horizontal: el panel dentro del área segura, de arriba abajo, y el video entero a su izquierda (sin que lo tape).
    func testInLandscapeThePanelNeverCoversTheVideoNorLeavesTheScreen() {
        let notch = PlayerLayout.Insets(top: 0, left: 62, bottom: 21, right: 62)
        let plain = PlayerLayout.Insets()
        for phone in phones {
            let size = CGSize(width: phone.landscapeWidth, height: phone.portrait.width)
            for insets in [notch, plain] {
                let dock = layout.sideDock(in: size, insets: insets, margin: 16, aspect: 16.0 / 9.0)
                XCTAssertLessThanOrEqual(dock.panel.maxX, size.width - max(insets.right, 16) + 0.5, "\(phone.name): el panel dentro del área segura")
                XCTAssertGreaterThanOrEqual(dock.panel.minY, max(insets.top, 16) - 0.5, "\(phone.name): arriba, con su aire")
                XCTAssertLessThanOrEqual(dock.panel.maxY, size.height - max(insets.bottom, 16) + 0.5, "\(phone.name): abajo no se corta")
                XCTAssertLessThanOrEqual(dock.video.maxX, dock.panel.minX - 16 + 0.5, "\(phone.name): el panel no tapa el video")
                XCTAssertGreaterThanOrEqual(dock.video.minX, max(insets.left, 16) - 0.5, "\(phone.name): el video no se pega a la orilla")
                XCTAssertEqual(dock.panel.width, layout.sidePanelWidth(in: size.width), "\(phone.name): el mismo ancho que mide el video")
                XCTAssertEqual(dock.video.width / dock.video.height, 16.0 / 9.0, accuracy: 0.01, "\(phone.name): en su proporción")
            }
        }
    }

    /// El Duo cerrado y de lado (562 × 466) cuenta como acostado: si no, el video no llena la pantalla ni se pellizca.
    func testAPhoneWindowWiderThanTallIsLandscape() {
        XCTAssertTrue(PlayerLayout.isLandscape(verticalCompact: false, horizontalRegular: false, phone: true, window: CGSize(width: 562, height: 466)))
        XCTAssertFalse(PlayerLayout.isLandscape(verticalCompact: false, horizontalRegular: false, phone: true, window: CGSize(width: 466, height: 562)))
        XCTAssertTrue(PlayerLayout.isLandscape(verticalCompact: true, horizontalRegular: false, phone: true, window: CGSize(width: 874, height: 402)))
        // iPad: igual que antes (ancho regular y ventana ancha).
        XCTAssertTrue(PlayerLayout.isLandscape(verticalCompact: false, horizontalRegular: true, phone: false, window: CGSize(width: 1180, height: 820)))
        XCTAssertFalse(PlayerLayout.isLandscape(verticalCompact: false, horizontalRegular: true, phone: false, window: CGSize(width: 820, height: 1180)))
    }

    /// SI-D1 + SI-D3 (revisión de f4d32c4c7): compacta en el Duo cerrado y el SE; completa en el 17 Pro, con un video 16:9 o
    /// 4:3 (la cuenta no mira el video), y compacta en el 17 Pro si la letra crece tanto que la tarjeta completa ya no cabe.
    func testTheSubtitleCardGoesCompactOnlyWhereTheFullOneDoesNotFit() {
        let app = PlayerLayout(topClearance: 60, controlsReserve: 260, minAspect: 4.0 / 3.0, wideAspect: 16.0 / 9.0, defaultCenter: 0.3,
                               panelWidth: 360, panelShare: 0.42)
        let duoClosed = CGSize(width: 466, height: 620), pro = CGSize(width: 402, height: 778), se = CGSize(width: 375, height: 647)
        XCTAssertTrue(app.compactSubtitleDock(in: duoClosed, margins: 32, fullHeight: 460))
        XCTAssertTrue(app.compactSubtitleDock(in: se, margins: 32, fullHeight: 460))
        XCTAssertFalse(app.compactSubtitleDock(in: pro, margins: 32, fullHeight: 460))
        // Antes la cuenta usaba el video puesto: con un 4:3 quedaban ~445 pt y el 17 Pro salía compacto.
        XCTAssertLessThan(pro.height - app.portraitHeight(in: pro, aspect: 4.0 / 3.0) - 32, 460, "el caso de la revisión")
        XCTAssertEqual(app.subtitleDockRoom(in: pro, margins: 32), pro.height - pro.width * 9 / 16 - 32, accuracy: 0.5)
        XCTAssertTrue(app.compactSubtitleDock(in: pro, margins: 32, fullHeight: 460 * 1.35), "letra xxxLarge: ya no cabe completa")
    }
}
