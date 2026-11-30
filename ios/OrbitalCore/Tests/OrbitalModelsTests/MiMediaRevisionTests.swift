import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Revisión de Mi media del 29 nov 2026 (todo con red falsa, nunca el OneDrive de nadie): elegir la carpeta con Mi media
/// abierta enseña «Revisando…» y luego lo encontrado; «Bajar temporada» no queda lista hasta que todo llegó; «Corregir ficha»
/// sin red no dice «Sin resultados» y una respuesta vieja no pisa a la nueva.
@MainActor
final class MiMediaRevisionTests: XCTestCase {
    let rigs = MiMediaModelTests()

    func testElegirLaCarpetaConMiMediaAbiertaEnsenaRevisandoYLoEncontrado() async throws {
        let rig = try ServicesRig()
        rigs.connect(rig, folder: nil)
        rigs.stockFolder(rig)
        rig.http.delays[rigs.children("Pelis")] = 400
        let model = MiMediaModel(rig.services)
        await model.load()   // «Elige la carpeta de tus películas»
        XCTAssertTrue(model.needsFolder)
        // Ajustes › OneDrive › «Usar esta carpeta»: la revisión arranca y regresas a Mi media mientras sigue.
        let picking = Task { await OneDriveModel(rig.services).choose("Pelis") }
        try await Task.sleep(nanoseconds: 100_000_000)
        rig.clock.advance(60)   // regresaste pronto: antes no se volvía a revisar nada
        let loading = Task { await model.load() }
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(model.scanning, "mientras tanto, «Revisando tu carpeta…» (no «Nada reconocido todavía»)")
        await loading.value
        await picking.value
        XCTAssertFalse(model.scanning)
        XCTAssertEqual(model.all.count, 3, "lo encontrado sale sin salir y volver a entrar")
        XCTAssertNil(model.error)
        XCTAssertEqual(rig.http.calls.filter { $0 == rigs.children("Pelis") }.count, 1, "se espera la misma revisión, no se pide otra")
    }

    func testBajarTemporadaNoQuedaListaHastaQueTodoLlega() async throws {
        let rig = try ServicesRig()
        rigs.connect(rig)
        rigs.stockFolder(rig)
        for id in ["a2", "a3"] {
            rig.http.json["\(OneDrive.graph)/me/drive/items/\(id)?$select=id,@microsoft.graph.downloadUrl"] = ["@microsoft.graph.downloadUrl": .string("https://public.onedrive.example/\(id)")]
        }
        let model = MiMediaModel(rig.services)
        await model.rescan()
        let series = try XCTUnwrap(model.all.first { $0.kind == "series" })
        let season = ["tt11280740:1:3", "tt11280740:1:4"]
        XCTAssertNil(model.phoneProgress(season), "nada pedido: «Bajar temporada»")
        _ = await model.download(series, videoID: season[0])
        XCTAssertNil(model.phoneProgress(season), "falta uno por pedir: el botón sigue para bajarlo")
        _ = await model.download(series, videoID: season[1])
        let state = try XCTUnwrap(model.phoneProgress(season), "los dos van en camino")
        XCTAssertLessThan(state, 1, "en cuanto se encola no dice «En el iPhone»: el anillo, como la película")
        XCTAssertNil(model.phoneProgress([]))
    }

    func testCorregirFichaSinRedNoDiceSinResultadosYLaViejaNoPisaALaNueva() async throws {
        let rig = try ServicesRig()
        let search = "https://v3-cinemeta.strem.io/catalog"
        for (q, metas) in [("Arr", [JSON]()), ("Arrival", [["id": "tt2543164", "type": "movie", "name": "Arrival", "releaseInfo": "2016"]])] {
            rig.http.json["\(search)/movie/top/search=\(q).json"] = ["metas": .array(metas)]
            rig.http.json["\(search)/series/top/search=\(q).json"] = ["metas": []]
        }
        let model = MiMediaModel(rig.services)
        let found = await model.search("Arrival", kind: "movie")
        guard case .found(let results)? = found else { return XCTFail("con red: lo encontrado") }
        XCTAssertEqual(results.map(\.metaID), ["tt2543164"])
        rig.http.offline = true
        let offline = await model.search("Contact", kind: "movie")   // otra (lo ya buscado sale de memoria aun sin red)
        XCTAssertEqual(offline, .failed, "sin red no es «Sin resultados: prueba con el título en inglés»")
        rig.http.offline = false
        // Escribiste «Arr», luego «Arrival»: la de «Arr» llega tarde (vacía) y no pisa lo de «Arrival».
        rig.http.delays["\(search)/movie/top/search=Arr.json"] = 300
        let old = Task { await model.search("Arr", kind: "movie") }
        try await Task.sleep(nanoseconds: 50_000_000)
        let newer = await model.search("Arrival", kind: "movie")
        let late = await old.value
        XCTAssertNil(late, "la respuesta vieja se descarta")
        guard case .found(let now)? = newer else { return XCTFail("la nueva contesta") }
        XCTAssertEqual(now.map(\.metaID), ["tt2543164"])
    }

    /// Sin internet y con la biblioteca vieja (más de 6 h), regresar de una ficha no vuelve a pedir la carpeta cada vez:
    /// antes cada regreso pedía, fallaba y «Revisando…» parpadeaba (revisión del 30 nov 2026).
    func testSinRedLaBibliotecaViejaNoSeRevisaEnCadaRegreso() async throws {
        let rig = try ServicesRig()
        rigs.connect(rig)
        rigs.stockFolder(rig)
        let model = MiMediaModel(rig.services)
        await model.load()
        XCTAssertFalse(model.all.isEmpty)
        rig.clock.advance(7 * 3600)   // vieja
        rig.http.statuses[rigs.children("Pelis")] = 503   // OneDrive no contesta (la falsa red cuenta la llamada)
        let before = rig.http.calls.filter { $0 == rigs.children("Pelis") }.count
        await model.load()   // la primera vez sí lo intenta
        rig.clock.advance(30); await model.load()
        rig.clock.advance(30); await model.load()
        XCTAssertEqual(rig.http.calls.filter { $0 == rigs.children("Pelis") }.count - before, 1, "un intento, no uno por regreso")
        XCTAssertFalse(model.all.isEmpty, "lo de antes sigue a la vista")
        rig.clock.advance(MiMediaModel.reloadEvery + 1); await model.load()
        XCTAssertEqual(rig.http.calls.filter { $0 == rigs.children("Pelis") }.count - before, 2, "pasado el rato, lo vuelve a intentar")
    }
}
