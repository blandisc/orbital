import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// RT-B: el tiempo que eliges en «Decide por mí» se queda el resto del día; al día siguiente vuelve el de la hora.
@MainActor
final class DecideTimeMemoryTests: XCTestCase {
    private let pool = [Suggestion(kind: "movie", imdb: "tt1", title: "a", year: 2015, runtime: 25, poster: "", wide: "", reason: .recommended)]

    func testElTiempoElegidoSeQuedaElDia() async throws {
        let rig = try ServicesRig()
        let first = DecideModel(rig.services, pool: pool)
        first.setTime(.short)
        first.stop()
        rig.clock.advance(3600)
        let again = DecideModel(rig.services, pool: pool)
        XCTAssertEqual(again.shownTime, .short, "mismo día: sigue en 30 min")
        XCTAssertTrue(again.timeChosen, "y cuenta como elegido (DT-A)")
        again.stop()
        rig.clock.advance(86_400)
        let tomorrow = DecideModel(rig.services, pool: pool)
        XCTAssertNil(tomorrow.shownTime, "al día siguiente vuelve el de la hora")
        XCTAssertFalse(tomorrow.timeChosen)
        tomorrow.stop()
    }

    func testCualquierDuracionTambienSeRecuerda() async throws {
        let rig = try ServicesRig()
        let first = DecideModel(rig.services, pool: pool)
        first.setTime(.long)
        first.setTime(nil)
        first.stop()
        let again = DecideModel(rig.services, pool: pool)
        XCTAssertNil(again.shownTime, "«Cualquier duración» elegida se queda")
        again.stop()
    }

    /// Al reabrir con «30 min» recordado, el póster de la tarjeta de afuera no va primero si no cabe.
    func testElPosterDeAfueraNoSeSaltaElTiempoRecordado() async throws {
        let rig = try ServicesRig()
        let long = Suggestion(kind: "movie", imdb: "tt9", title: "b", year: 2015, runtime: 120, poster: "", wide: "", reason: .recommended)
        let first = DecideModel(rig.services, pool: pool + [long])
        first.setTime(.short)
        first.stop()
        let again = DecideModel(rig.services, pool: pool + [long])
        again.lead = "tt9"
        await again.quick()
        XCTAssertEqual(again.picks.map(\.imdb), ["tt1"])
        again.stop()
    }
}
