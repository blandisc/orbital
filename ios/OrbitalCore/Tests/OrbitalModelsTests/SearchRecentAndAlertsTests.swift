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

    /// Si el reloj gana a lo que falta (Trakt o un tipo de Cinemeta colgado), lo que ya se ve también sale en tu idioma (30 nov
    /// 2026: se quedaba «Spirited Away» hasta otra búsqueda).
    func testWhatIsShownIsTranslatedEvenIfTheClockWins() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        let catalog = "https://v3-cinemeta.strem.io/catalog"
        rig.http.json["\(catalog)/movie/top/search=chihiro.json"] = ["metas": [["id": "tt0245429", "type": "movie", "name": "Spirited Away", "releaseInfo": "2001"]]]
        let slow = "\(catalog)/series/top/search=chihiro.json"
        rig.http.json[slow] = ["metas": []]
        rig.http.delays[slow] = 8000
        rig.http.prefix["https://api.themoviedb.org/3/find/tt0245429?"] = ["movie_results": [["id": 129]]]
        rig.http.prefix["https://api.themoviedb.org/3/movie/129?"] = ["title": "El viaje de Chihiro", "overview": "Chihiro…"]
        let model = SearchModel(rig.services)
        model.timeout = SearchModel.hedgeDelay + 800_000_000   // pasado el rato de enseñar lo que hay
        await model.search("chihiro")
        XCTAssertEqual(model.results.map(\.title), ["El viaje de Chihiro"])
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
