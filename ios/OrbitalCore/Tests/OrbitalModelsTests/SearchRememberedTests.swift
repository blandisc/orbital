import XCTest
import os
@testable import OrbitalCore
@testable import OrbitalModels

/// Una búsqueda ya guardada se pinta sin esperar a la red (Fer, 13 dic 2026: los pósters de una búsqueda en «no más de 10 %
/// del tiempo» de antes). Ni Cinemeta, ni Trakt, ni TMDB: los resultados y el fondo del «Mejor resultado» salen de lo guardado
/// en el mismo cambio del texto, antes de pintar.
@MainActor
final class SearchRememberedTests: XCTestCase {
    private func rig() throws -> ServicesRig {
        let rig = try ServicesRig(tmdbKey: "K")
        rig.http.json["https://v3-cinemeta.strem.io/catalog/movie/top/search=star.json"] = ["metas": [
            ["id": "tt11", "name": "Star", "poster": "https://images.metahub.space/poster/medium/tt11/img"],
            ["id": "tt12", "name": "Stars", "poster": "https://images.metahub.space/poster/medium/tt12/img"],
        ]]
        rig.http.json["https://v3-cinemeta.strem.io/catalog/series/top/search=star.json"] = ["metas": [
            ["id": "tt21", "name": "Star Show", "poster": "https://images.metahub.space/poster/medium/tt21/img"],
        ]]
        rig.http.prefix["https://api.themoviedb.org/3/find/"] = ["movie_results": [["backdrop_path": "/b.jpg"]], "tv_results": []]
        return rig
    }

    /// Busca una vez (con la red), espera a que se decida el fondo de arriba y a que se escriba lo guardado.
    private func searchOnce(_ rig: ServicesRig) async throws -> SearchModel {
        let model = SearchModel(rig.services)
        await model.search("star")
        let top = try XCTUnwrap(model.results.first)
        for _ in 0..<200 where model.art[top.metaID] == nil { try await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertEqual(model.art[top.metaID], "\(Tmdb.images)/w1280/b.jpg")
        try await Task.sleep(nanoseconds: 50_000_000)   // se escribe (la espera, acortada)
        return model
    }

    override func setUp() { SearchMemory.persistDelay = 1_000_000 }
    override func tearDown() { SearchMemory.persistDelay = 2_000_000_000 }

    /// Con la red colgada, lo guardado sale igual y en el mismo instante (sin `await`): resultados y fondo.
    func testLoGuardadoSePintaSinEsperarALaRed() async throws {
        let rig = try rig()
        let first = try await searchOnce(rig)
        // Otra vez la app, y ahora la red no contesta: si algo la espera, la prueba lo ve.
        rig.http.prefixDelays["https://"] = 5000
        let asked = rig.http.calls.count
        let again = SearchModel(rig.services)
        XCTAssertTrue(again.showRemembered("star"), "estaba guardada")
        XCTAssertEqual(again.results, first.results, "salió en el mismo cambio del texto, sin esperar")
        XCTAssertEqual(again.status(for: "star"), .found)
        let top = try XCTUnwrap(again.results.first)
        XCTAssertEqual(again.art[top.metaID], "\(Tmdb.images)/w1280/b.jpg", "el fondo de arriba, sin preguntarle a TMDB")
        let start = Date()
        await again.search("star")   // lo que corre después del cambio (la tarea de la pantalla) tampoco espera
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.2)
        XCTAssertEqual(rig.http.calls.count, asked, "ni Cinemeta ni TMDB: todo estaba guardado")
    }

    /// Lo no guardado no se inventa: `showRemembered` dice que no y no toca lo que se ve.
    func testLoNoGuardadoSigueBuscando() async throws {
        let rig = try rig()
        let model = SearchModel(rig.services)
        XCTAssertFalse(model.showRemembered("star"))
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertEqual(model.status(for: "star"), .waiting)
    }

    /// «TMDB no tiene fondo» también se recuerda: la portada usa el de metahub ya, sin volver a preguntar.
    func testSinFondoEnTmdbTambienSeRecuerda() async throws {
        let rig = try rig()
        rig.http.prefix["https://api.themoviedb.org/3/find/"] = ["movie_results": [], "tv_results": []]
        let model = SearchModel(rig.services)
        await model.search("star")
        let top = try XCTUnwrap(model.results.first)
        for _ in 0..<200 where model.art[top.metaID] == nil { try await Task.sleep(nanoseconds: 5_000_000) }
        try await Task.sleep(nanoseconds: 50_000_000)
        let finds = rig.http.calls.filter { $0.contains("/find/") }.count
        let again = SearchModel(rig.services)
        XCTAssertTrue(again.showRemembered("star"))
        XCTAssertEqual(again.art[top.metaID], "", "el de metahub, decidido ya")
        XCTAssertEqual(rig.http.calls.filter { $0.contains("/find/") }.count, finds)
    }

    /// Lo guardado sin fondo decidido: la pantalla lo pinta (`showRemembered`) y enseguida corre `search` con el mismo texto,
    /// que cancela el fondo en camino. El fondo se vuelve a pedir y la portada no se queda vacía (revisión de 254254214).
    func testLoGuardadoSinFondoNoSeQuedaEsperando() async throws {
        let rig = try rig()
        let tmdbDown = Flag(true)
        rig.http.statusFor = { url in url.contains("/find/") && tmdbDown.value ? 500 : nil }   // TMDB falla en la primera búsqueda
        let first = SearchModel(rig.services)
        await first.search("star")
        let top = try XCTUnwrap(first.results.first)
        try await Task.sleep(nanoseconds: 100_000_000)   // falló (sin fondo guardado) y se escribe lo buscado
        XCTAssertNil(first.art[top.metaID], "sin fondo: TMDB falló")
        tmdbDown.value = false
        rig.http.prefixDelays["https://api.themoviedb.org/3/find/"] = 200   // la segunda vez contesta, con calma
        let again = SearchModel(rig.services)
        XCTAssertTrue(again.showRemembered("star"))   // el cambio del texto
        await again.search("star")                    // y la tarea de la pantalla, enseguida
        for _ in 0..<200 where again.art[top.metaID] == nil { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertNotNil(again.art[top.metaID], "la portada no se queda esperando su fondo para siempre")
    }
}

private final class Flag: Sendable {
    private let lock: OSAllocatedUnfairLock<Bool>
    init(_ value: Bool) { lock = OSAllocatedUnfairLock(initialState: value) }
    var value: Bool { get { lock.withLock { $0 } } set { lock.withLock { $0 = newValue } } }
}
