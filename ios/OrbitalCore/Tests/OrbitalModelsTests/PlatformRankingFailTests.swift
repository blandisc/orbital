import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// La página de una plataforma: si su ranking no llega, el esqueleto da paso a «Hoy no hay ranking» (antes se quedaba
/// cargando para siempre: la pantalla no se enteraba; 30 nov 2026).
@MainActor
final class PlatformRankingFailTests: XCTestCase {
    func testARankingThatFailsStopsLoadingAndTellsTheScreen() async throws {
        let rig = try ServicesRig()
        rig.http.offline = true
        let model = ParaTiModel(rig.services)
        let ranking = PlatformRanking(listID: "jw:prime", kind: "series", source: .justWatch)
        let hub = PlatformHub(brand: "prime", name: "Prime Video", logo: nil, rankings: [ranking])
        var changes = 0
        let sub = model.onChange { changes += 1 }
        await model.loadRankings(hub)
        XCTAssertFalse(model.isLoading(ranking: ranking))
        XCTAssertGreaterThanOrEqual(changes, 2, "avisa al empezar y al terminar sin nada")
        sub.cancel()
    }
}
