import XCTest
@testable import OrbitalModels

/// Cuándo una imagen se recorta para llenar su marco y cuándo va completa sobre su copia difuminada.
final class ArtFitTests: XCTestCase {
    private let poster = CGSize(width: 500, height: 750), backdrop = CGSize(width: 1920, height: 1080)

    func testAPosterInsideAWideBoxIsShownWhole() {
        XCTAssertEqual(ArtFit.choose(image: poster, box: CGSize(width: 220, height: 124)), .whole, "«Seguir viendo» sin fondo")
    }

    func testAPosterFillsTheTallHeroOfTheTitlePage() {
        // La portada de la ficha (0.9): el póster sin texto la llena, perdiendo un poco de arriba y de abajo.
        XCTAssertEqual(ArtFit.choose(image: poster, box: CGSize(width: 402, height: 447)), .fill)
        XCTAssertEqual(ArtFit.choose(image: poster, box: CGSize(width: 402, height: 300)), .whole, "una portada más ancha (iPad, letra chica)")
    }

    func testTheSubjectMovesTowardTheCenterWithoutLeavingGaps() {
        // Un sujeto algo a la izquierda (x 0.35) de un fondo 16:9 en la portada del iPhone.
        let box = CGSize(width: 402, height: 447)
        let drawn = ArtFit.filled(image: backdrop, box: box)
        XCTAssertEqual(drawn.height, 447, accuracy: 0.01)
        let moved = ArtFit.offset(image: backdrop, box: box, focus: CGPoint(x: 0.35, y: 0.5))
        XCTAssertEqual(moved.width, (0.5 - 0.35) * drawn.width, accuracy: 0.01, "el sujeto queda al centro")
        XCTAssertEqual(moved.height, 0, "no sobra alto: no se mueve")
        // El astronauta de Interstellar (x 0.2): la imagen llega a su borde antes de centrarlo, y ahí se queda.
        let edge = ArtFit.offset(image: backdrop, box: box, focus: CGPoint(x: 0.2, y: 0.5))
        XCTAssertEqual(edge.width, (drawn.width - box.width) / 2, accuracy: 0.01, "hasta el borde, nunca un hueco")
    }

    func testOnlyBigCropsLookForTheSubject() {
        XCTAssertTrue(ArtFit.needsFocus(image: backdrop, box: CGSize(width: 402, height: 447)))
        XCTAssertFalse(ArtFit.needsFocus(image: backdrop, box: CGSize(width: 220, height: 124)), "16:9 en 16:9")
    }

    func testMatchingShapesFillTheBox() {
        XCTAssertEqual(ArtFit.choose(image: poster, box: CGSize(width: 112, height: 168)), .fill, "un póster en su tarjeta")
        XCTAssertEqual(ArtFit.choose(image: backdrop, box: CGSize(width: 220, height: 124)), .fill, "un fondo en una tarjeta 16:9")
    }

    func testAWideImageInATallBoxStillFills() {
        // Lo ancho en un marco alto (la ficha, «En tendencia») se sigue recortando: eso lo resuelve el punto de interés, no esto.
        XCTAssertEqual(ArtFit.choose(image: backdrop, box: CGSize(width: 270, height: 430)), .fill)
    }

    func testUnknownSizesFill() {
        XCTAssertEqual(ArtFit.choose(image: .zero, box: CGSize(width: 100, height: 100)), .fill)
        XCTAssertEqual(ArtFit.choose(image: poster, box: .zero), .fill)
    }

    /// El panel de la ficha en la Mac: un fondo 16:9 en su marco casi cuadrado va completo arriba, no recortado hacia una orilla.
    /// La portada de Inicio en marco ancho pone al sujeto un poco arriba del centro, sin dejar huecos (Fer, 11 dic 2026: un
    /// sujeto bajo perdía los pies cuando todo se recortaba desde arriba).
    func testHeroPutsTheSubjectWhereTheTextLeavesRoom() {
        let image = CGSize(width: 1600, height: 900), box = CGSize(width: 951, height: 400)   // dibujada: 951 × 535, sobran 135
        let target = CGPoint(x: 0.5, y: 0.4)
        let top = ArtFit.offset(image: image, box: box, focus: CGPoint(x: 0.5, y: 0.1), target: target).height
        XCTAssertEqual(top, 67.5, accuracy: 0.5, "sujeto arriba: la orilla de arriba, sin hueco")
        let low = ArtFit.offset(image: image, box: box, focus: CGPoint(x: 0.5, y: 0.8), target: target).height
        XCTAssertEqual(low, -67.5, accuracy: 0.5, "sujeto abajo: sube todo lo que se puede (ya no se cortan los pies)")
        let mid = ArtFit.offset(image: image, box: box, focus: CGPoint(x: 0.5, y: 0.5), target: target).height
        XCTAssertEqual(mid, -40, accuracy: 0.5, "al centro: queda en el 40 % del marco")
        XCTAssertEqual(ArtFit.offset(image: image, box: box, focus: CGPoint(x: 0.3, y: 0.3)).height,
                       ArtFit.offset(image: image, box: box, focus: CGPoint(x: 0.3, y: 0.3), target: CGPoint(x: 0.5, y: 0.5)).height,
                       "sin target, igual que antes (al centro)")
    }

    func testWideArtStaysWholeInTallPanel() {
        let panel = CGSize(width: 478, height: 550)
        XCTAssertEqual(ArtFit.choose(image: backdrop, box: panel, keepsWide: true), .wholeTop)
        XCTAssertEqual(ArtFit.choose(image: backdrop, box: panel), .fill, "el iPhone sigue llenando su portada")
        XCTAssertEqual(ArtFit.choose(image: poster, box: panel, keepsWide: true), .fillTop, "un póster alto llena desde arriba")
        XCTAssertEqual(ArtFit.choose(image: poster, box: panel), .fill, "fuera del panel, hacia el sujeto como siempre")
        // El marco real de la ficha es casi cuadrado (480 × 470): el póster no se va completo a la derecha, llena centrado.
        XCTAssertEqual(ArtFit.choose(image: poster, box: CGSize(width: 480, height: 470), keepsWide: true), .fillTop,
                       "en el panel un póster nunca se pega a una orilla")
    }
}
