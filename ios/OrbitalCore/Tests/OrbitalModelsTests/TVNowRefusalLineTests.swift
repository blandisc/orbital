import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// La línea de una tecla que la TV no tomó (`RefusalWords.line`), en cada caso de `Refusal`, con tecla y sin ella: primero
/// nuestras palabras para un destino conocido, lo que dijo la TV solo si no lo es, y nunca «no llegó · La TV no tomó la tecla».
final class TVNowRefusalLineTests: XCTestCase {
    private let other = "Otra app está al frente en la TV: Inicio trae Orbital"
    private let game = "El juego está al frente: solo Inicio llega"
    private let offline = "La pantalla de la TV no está lista"
    private let plain = "La TV no tomó la tecla"

    func testWithoutAKey() {
        XCTAssertEqual(RefusalWords.line(.other, key: nil), other)
        XCTAssertEqual(RefusalWords.line(.game, key: nil), game)
        XCTAssertEqual(RefusalWords.line(.offline, key: nil), offline)
        XCTAssertEqual(RefusalWords.line(.said("Algo nuevo"), key: nil), "Algo nuevo")
        XCTAssertEqual(RefusalWords.line(.unknown, key: nil), plain)
    }

    func testWithAKey() {
        XCTAssertEqual(RefusalWords.line(.other, key: .down), "Abajo no llegó · \(other)")
        XCTAssertEqual(RefusalWords.line(.game, key: .select), "Elegir no llegó · \(game)")
        XCTAssertEqual(RefusalWords.line(.offline, key: .up), "Arriba no llegó · \(offline)")
        XCTAssertEqual(RefusalWords.line(.said("Algo nuevo"), key: .back), "Atrás no llegó · Algo nuevo")
        XCTAssertEqual(RefusalWords.line(.unknown, key: .down), "Abajo no llegó", "sin otra razón, solo cuál")
    }

    /// Una tecla sin nombre en pantalla (`refresh`) cuenta como sin tecla.
    func testAKeyWithoutAName() {
        XCTAssertEqual(RefusalWords.line(.unknown, key: .refresh), plain)
        XCTAssertEqual(RefusalWords.line(.game, key: .refresh), game)
    }

    /// La tecla se llama como en el control (ronda 2, 14 dic 2026): con la leyenda de la TV, la de su sentido o la de las dos
    /// (`page`); sin leyenda, «5 títulos a la izquierda» (CF-A); y viendo una serie, donde saltar es cambiar de episodio,
    /// «Episodio anterior» aunque la TV no mande leyenda (antes decía «5 títulos a la izquierda no llegó»). Una película en el
    /// reproductor (panel del iPad o la Mac) sigue con «5 títulos», como su tecla.
    func testAJumpKeyIsNamedLikeTheRemoteNamesIt() {
        XCTAssertEqual(RefusalWords.legendName(.pageleft, in: ["page": "Cambiar de fila"]), "Cambiar de fila", "la de las dos, en Inicio")
        XCTAssertEqual(RefusalWords.legendName(.pageright, in: ["pageright": "Episodio siguiente", "page": "Otra"]), "Episodio siguiente", "primero la de su sentido")
        XCTAssertNil(RefusalWords.legendName(.pageleft, in: [:]), "sin leyenda no hay nombre de la TV")
        XCTAssertNil(RefusalWords.legendName(.down, in: ["page": "Grupo"]), "`page` solo nombra las de saltar")
        XCTAssertEqual(RefusalWords.line(.unknown, key: .pageleft), "5 títulos a la izquierda no llegó", "sin leyenda: CF-A")
        XCTAssertEqual(RefusalWords.line(.unknown, key: .pageleft, legend: ["page": "Otra consola"]), "Otra consola no llegó")
        XCTAssertEqual(RefusalWords.line(.unknown, key: .pageleft, legend: ["pageleft": "Episodio anterior"], episodes: true), "Episodio anterior no llegó")
        XCTAssertEqual(RefusalWords.line(.unknown, key: .pageleft, episodes: true), "Episodio anterior no llegó", "una serie, sin leyenda")
        XCTAssertEqual(RefusalWords.line(.unknown, key: .pageleft, episodes: false), "5 títulos a la izquierda no llegó", "una película en el reproductor, sin leyenda")
        XCTAssertEqual(RefusalWords.line(.game, key: .down, episodes: true), "Abajo no llegó · \(game)", "las demás teclas no cambian")
    }
}
