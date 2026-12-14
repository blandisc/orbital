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
}
