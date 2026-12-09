import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Fer, 8 dic 2026 (PT-A, como la TV): lo que no ha salido solo va en «Llega pronto», y la saga del Inicio se cansa.
@MainActor
final class NotOutYetAndSagaTests: XCTestCase {
    func testWhatIsNotOutYetCountsAsSeenForTheMotor() throws {
        let rig = try ServicesRig()
        rig.services.kv.setEncoded(ForYou.notOutYetKey, ["tt4154796"])   // Avengers: Endgame, de vuelta en cines
        XCTAssertEqual(rig.services.forYou.notOutYet(), ["tt4154796"])
    }

    func testTheSagaTiresAfterThreeDaysOnScreenAndComesBackAfterARest() {
        let day = 86_400.0
        let shown: [Double] = [96 * day, 99.5 * day, 4, 0, 98 * day]
        XCTAssertTrue(Motor.sagaTired(shown, now: 100 * day))           // 3 días y medio en pantalla sin abrirla
        XCTAssertFalse(Motor.sagaTired(shown, now: 107 * day))          // descansó una semana: regresa
        var opened = shown; opened[3] = 1
        XCTAssertFalse(Motor.sagaTired(opened, now: 100 * day))         // la abriste: se queda
        XCTAssertFalse(Motor.sagaTired([99 * day, 99.5 * day, 2, 0, 0], now: 100 * day))   // apenas lleva medio día
        XCTAssertFalse(Motor.sagaTired(nil, now: 100 * day))
    }
}
