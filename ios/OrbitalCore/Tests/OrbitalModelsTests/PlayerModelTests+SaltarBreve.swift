import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Fernando, 5 dic 2026: «que el botón de saltar intro solamente dure en pantalla unos segundos y después desaparezca. Que no
/// se quede durante todo el intro». Solo (sin controles) se queda `skipFloatSeconds` de video; con los controles sigue a mano.
extension PlayerModelTests {
    func testSkipIntroFloatsOnlyAFewSeconds() async throws {
        let rig = try twoSources()
        let model = PlayerModel(engine: rig.engine, finder: rig.finder, watch: rig.watch, titlePrefs: rig.titlePrefs, settings: rig.settings, clock: { rig.clock.now },
                                skipSegments: { _ in SkipSegments(intro: 60...120, recap: nil, credits: nil) })
        await model.begin(rig.request())
        await model.handle(rig.playing(10))
        try await Task.sleep(nanoseconds: 50_000_000)   // las marcas llegan aparte
        await model.handle(rig.playing(61))
        XCTAssertTrue(model.skipFloats, "al empezar la intro, el botón sale solo")
        await model.handle(rig.playing(65))
        XCTAssertTrue(model.skipFloats, "unos segundos después sigue")
        // Un tropiezo de carga a media cuenta no la vuelve a empezar.
        await model.handle(rig.playing(66, state: .buffering))
        await model.handle(rig.playing(67))
        await model.handle(rig.playing(61 + PlayerModel.skipFloatSeconds + 1))
        XCTAssertFalse(model.skipFloats, "pasados unos segundos se va, aunque la intro siga")
        XCTAssertEqual(model.skipIntroTo, 120, "con los controles a la vista se puede seguir saltando")
    }
}
