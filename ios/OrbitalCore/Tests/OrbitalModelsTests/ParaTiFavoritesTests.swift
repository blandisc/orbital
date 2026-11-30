import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Favoritos vive en Para ti › Tuyo (ya no en Inicio): quitar uno lo saca de su lista al momento y «Deshacer» lo regresa a
/// su lugar, como hacía la fila de Inicio.
@MainActor
final class ParaTiFavoritesTests: XCTestCase {
    func suggestion(_ id: String) -> Suggestion { Suggestion(kind: "movie", imdb: id, title: id, poster: "", wide: "", reason: .inList(ForYou.favoritesName)) }

    func testQuitarDeFavoritosLoSacaYDeshacerLoRegresaASuLugar() throws {
        let rig = try ServicesRig()
        let model = ParaTiModel(rig.services)
        let (a, b, c) = (suggestion("tt1"), suggestion("tt2"), suggestion("tt3"))
        model.seedRailForTesting(listID: ForYou.favoritesList, splits: false, [a, b, c])
        let key = model.key(listID: ForYou.favoritesList, splits: false)

        FavoriteChange.post(b, add: false)
        XCTAssertEqual(model.railItems[key]?.map(\.imdb), ["tt1", "tt3"], "sale al momento")

        FavoriteChange.post(b, add: true)
        XCTAssertEqual(model.railItems[key]?.map(\.imdb), ["tt1", "tt2", "tt3"], "«Deshacer» la regresa a su lugar")

        let d = suggestion("tt4")
        FavoriteChange.post(d, add: true)
        XCTAssertEqual(model.railItems[key]?.first?.imdb, "tt4", "un corazón nuevo entra al principio")
    }

    /// Quitar algo de Mi lista desde la ficha (u otra pantalla) lo saca de su estante en Explorar al momento, y con él del widget
    /// del mosaico; volverlo a poner lo regresa (30 nov 2026: se quedaba por horas).
    func testMiListaCambiadaEnOtraPantallaSeVeAlMomento() async throws {
        let rig = try ServicesRig()
        let model = ParaTiModel(rig.services)
        let (a, b) = (suggestion("tt1"), suggestion("tt2"))
        model.seedRailForTesting(listID: "watchlist", splits: false, [a, b])
        let key = model.key(listID: "watchlist", splits: false)
        await rig.services.watch.setInLibrary(kind: "movie", metaID: "tt2", title: "tt2", poster: nil, add: false)
        for _ in 0..<20 where model.railItems[key]?.count != 1 { await Task.yield() }
        XCTAssertEqual(model.railItems[key]?.map(\.imdb), ["tt1"], "sale al momento")
        await rig.services.watch.setInLibrary(kind: "movie", metaID: "tt2", title: "tt2", poster: nil, add: true)
        for _ in 0..<20 where model.railItems[key]?.count != 2 { await Task.yield() }
        XCTAssertEqual(model.railItems[key]?.map(\.imdb), ["tt1", "tt2"], "regresa a su lugar")
    }

    /// Revisión del 28 nov: «No me interesa» con las sugerencias de la TV se recuerda en el iPhone (si la TV no contesta, antes
    /// regresaba) y sale también de «Nuevo en tus plataformas».
    func testNoMeInteresaSeRecuerdaAunqueVengaDeLaTVYSaleDeNuevo() async throws {
        let rig = try ServicesRig()
        let model = ParaTiModel(rig.services)
        let (a, b) = (suggestion("tt1"), suggestion("tt2"))
        model.seedForTesting(source: .console, newOnPlatforms: [a, b])
        model.seedRailForTesting(listID: "trend", splits: false, [a, b])
        await model.dismiss(a)
        XCTAssertEqual(model.newOnPlatforms.map(\.imdb), ["tt2"])
        XCTAssertEqual(model.railItems[model.key(listID: "trend", splits: false)]?.map(\.imdb), ["tt2"])
        let remembered = await rig.services.forYou.dismissedIDs()
        XCTAssertTrue(remembered.contains("tt1"), "queda en el iPhone aunque la TV no conteste")
    }
}

