import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Buscar sin esperas de más (Fer, 13 dic 2026: «mejorar el tiempo de carga de los pósters en búsqueda muchísimo»): lo ya
/// buscado sale al instante aunque cierres la app, la fama de un título no se vuelve a preguntar, y la que llega tarde no
/// mueve lo que ya ves.
@MainActor
final class SearchSpeedTests: XCTestCase {
    func rig() throws -> ServicesRig {
        let rig = try ServicesRig()
        func metas(_ prefix: String, _ n: Int) -> JSON {
            .array((0..<n).map { .object(["id": .string("tt\(prefix)\($0)"), "name": .string("Star \($0)"), "poster": .string("https://images.metahub.space/poster/medium/tt\(prefix)\($0)/img")]) })
        }
        for (prefix, kind, n) in [("1", "movie", 5), ("2", "series", 3)] {
            for i in 0..<n {
                rig.http.json["https://v3-cinemeta.strem.io/meta/\(kind)/tt\(prefix)\(i).json"] = ["meta": ["id": .string("tt\(prefix)\(i)"), "name": "Star", "imdbRating": "7.0", "popularities": ["moviedb": .double(Double(10 + i)), "stremio": .double(0.5)]]]
            }
        }
        for q in ["star", "stars"] {
            rig.http.json["https://v3-cinemeta.strem.io/catalog/movie/top/search=\(q).json"] = ["metas": metas("1", 5)]
            rig.http.json["https://v3-cinemeta.strem.io/catalog/series/top/search=\(q).json"] = ["metas": metas("2", 3)]
        }
        return rig
    }

    func testLoBuscadoSaleAlInstanteAlVolverAAbrir() async throws {
        SearchModel.persistDelay = 1_000_000
        defer { SearchModel.persistDelay = 2_000_000_000 }
        let rig = try rig()
        let first = SearchModel(rig.services)
        await first.search("star")
        XCTAssertFalse(first.results.isEmpty)
        try await Task.sleep(nanoseconds: 50_000_000)   // se escribe
        let asked = rig.http.calls.count
        let again = SearchModel(rig.services)   // otra vez la app
        await again.search("star")
        XCTAssertEqual(again.results, first.results)
        XCTAssertEqual(rig.http.calls.count, asked, "sin red: estaba guardado")
    }

    func testLaFamaDeUnTituloNoSeVuelveAPreguntar() async throws {
        let rig = try rig()
        let model = SearchModel(rig.services)
        await model.search("star")
        let metas = rig.http.calls.filter { $0.contains("/meta/") }.count
        await model.search("stars")   // los mismos títulos
        XCTAssertEqual(rig.http.calls.filter { $0.contains("/meta/") }.count, metas, "la fama ya se sabía")
    }

    func testLaFamaQueLlegaTardeNoMueveLoDeArriba() {
        func r(_ id: String) -> SearchModel.Result { .init(kind: "movie", metaID: id, title: id, originalTitle: id, poster: nil, year: "") }
        let now = ["a", "b", "c", "d", "e", "f"].map(r)
        let later = SearchModel.reordered(now, by: ["f", "a", "e", "b", "c", "d"], keepingFirst: 4)
        XCTAssertEqual(later.map(\.metaID), ["a", "b", "c", "d", "f", "e"], "los primeros cuatro, quietos; abajo, el orden nuevo")
    }

    /// Una ficha que tarda (una serie de 130 KB) ya no detiene la búsqueda: el tope de la fama es de verdad (antes el grupo
    /// esperaba a la última aunque se cancelara).
    func testUnaFichaLentaNoDetieneLaBusqueda() async throws {
        let rig = try rig()
        rig.http.delays["https://v3-cinemeta.strem.io/meta/series/tt20.json"] = 3000
        let model = SearchModel(rig.services)
        let start = Date()
        await model.search("star")
        XCTAssertFalse(model.results.isEmpty)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.5, "salió sin esperar la ficha lenta")
    }
}
