import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Revisión del 29 nov 2026: «Buscaste hace poco» guarda la búsqueda que tuvo respuesta (no una letra suelta del campo) y
/// desconectar Trakt apaga los avisos de estrenos (salen de las series que sigues en Trakt).
@MainActor
final class SearchRecentAndAlertsTests: XCTestCase {
    func testSeRecuerdaLaBusquedaQueTuvoRespuestaNoLaLetraDelCampo() async throws {
        let rig = try ServicesRig()
        let catalog = "https://v3-cinemeta.strem.io/catalog"
        rig.http.json["\(catalog)/movie/top/search=Dune.json"] = ["metas": [["id": "tt1160419", "type": "movie", "name": "Dune", "releaseInfo": "2021"]]]
        rig.http.json["\(catalog)/series/top/search=Dune.json"] = ["metas": []]
        let model = SearchModel(rig.services)
        await model.search("Dune")
        XCTAssertEqual(model.status(for: "Dune"), .found)
        // Borraste hasta «D» y te fuiste de los resultados: antes quedaba «D» en «Buscaste hace poco».
        model.rememberAnswered(stillTyped: "D")
        XCTAssertEqual(model.recent, [], "borrando hasta una letra ya no buscas eso")
        // Escribiste una letra más y abriste un resultado antes de que contestara: se recuerda lo que sí contestó.
        model.rememberAnswered(stillTyped: "Dunex")
        XCTAssertEqual(model.recent, ["Dune"])
        model.remember("Amélie"); model.remember("amelie")
        XCTAssertEqual(model.recent, ["amelie", "Dune"], "con y sin acento es la misma búsqueda")
    }

    func testDesconectarTraktApagaLosAvisosDeEstrenos() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        let model = SettingsModel(rig.services)
        model.update { $0.releaseAlerts = true }
        await model.unlinkTrakt()
        XCTAssertFalse(rig.services.appSettings.releaseAlerts, "sin Trakt no llega ningún aviso: Ajustes no dice «Avisos: Estrenos»")
        XCTAssertFalse(model.settings.releaseAlerts)
    }
}
