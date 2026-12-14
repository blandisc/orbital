import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// C7 con cero (BA-G, revisión del 14 dic 2026): la salida es la del filtro de ahora (cero tras cero se vuelve a buscar y la
/// vieja nunca se toca), gana la que da más (con empate, la primera en el orden de la TV), su número dice si está topado o es
/// un máximo, y cambiar el filtro suelta las cuentas que iban.
@MainActor
final class AdvancedFilterRescueTests: XCTestCase {
    override func setUp() { AdvancedFilterModel.previewDelay = .milliseconds(1) }
    override func tearDown() { AdvancedFilterModel.previewDelay = .milliseconds(500) }

    /// Un TMDB de mentira que cuenta según lo pedido: «9.9» da cero; Terror y Comedia a la vez, cero; Terror o Comedia, 300;
    /// solo Terror, 200; solo Comedia, 300; sin géneros, 900. `big`: lo de «Cualquiera» pasa de 20 000.
    func rig(big: Bool = false) throws -> ServicesRig {
        let rig = try ServicesRig(tmdbKey: "K")
        rig.http.bodyFor = { url in
            guard url.contains("/discover/movie"), let q = url.removingPercentEncoding else { return nil }
            let total: Int
            if q.contains("vote_average.gte=9.9") { total = 0 }
            else if q.contains("with_genres=27,35") { total = 0 }
            else if q.contains("with_genres=27|35") { total = big ? 25_000 : 300 }
            else if q.contains("with_genres=27") { total = 200 }
            else if q.contains("with_genres=35") { total = 300 }
            else { total = 900 }
            return ["results": [], "total_results": .int(total)]
        }
        return rig
    }

    /// Los 80: un rango viejo se pide de una vez (uno reciente se parte en dos búsquedas y la cuenta del rig se sumaría doble).
    func scary() -> AdvancedFilter { var f = AdvancedFilter(); f.format = .movie; f.genres = ["terror", "comedia"]; f.years = 1980...1989; f.hideWatched = false; return f }

    func settle(_ model: AdvancedFilterModel) async {
        await model.previewTask?.value
        while let task = model.rescueTask { await task.value; if model.rescueTask == task { break } }
    }

    func testCeroTrasCeroBuscaOtraSalidaYLaViejaNoSeToca() async throws {
        let rig = try rig()
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = AdvancedFilter(); f.format = .movie; f.genres = ["terror"]; f.years = 1980...1989; f.hideWatched = false; f.minRating = 9.9
        model.filter = f
        await settle(model)
        XCTAssertEqual(model.preview?.count.total, 0)
        XCTAssertEqual(model.rescue?.way, .drop("rating"), "lo único que da algo: quitar la calificación")
        XCTAssertEqual(model.rescue?.total, 200)
        model.filter.years = 1990...1999   // otro cero
        XCTAssertNil(model.rescue, "mientras cuenta, la salida de antes no se enseña (tocarla quitaba «Los 90»)")
        await settle(model)
        XCTAssertEqual(model.preview?.count.total, 0)
        let rescue = try XCTUnwrap(model.rescue, "el segundo cero también busca su salida")
        XCTAssertEqual(rescue.filter.years, 1990...1999, "la salida conserva lo último que elegiste")
    }

    func testGanaLaQueDaMasYConEmpateLaPrimera() async throws {
        let rig = try rig()
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter = scary()   // Terror y Comedia a la vez: cero
        await settle(model)
        // Cualquiera 300, sin Comedia 200, sin Terror 300, sin la época 0: empatan «Cualquiera» y «Quitar Terror»; va primero «Cualquiera».
        XCTAssertEqual(model.rescue?.way, .anyGenre)
        XCTAssertEqual(model.rescue?.total, 300)
        XCTAssertEqual(model.rescue?.upTo, false)
    }

    func testElNumeroDiceSiEstaTopadoOEsUnMaximo() async throws {
        let rig = try rig(big: true)
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = scary(); f.minLetterboxd = 3.5
        model.filter = f
        await settle(model)
        let rescue = try XCTUnwrap(model.rescue)
        XCTAssertEqual(rescue.way, .anyGenre)
        XCTAssertTrue(rescue.count.capped, "más de 20,000, no 25,000")
        XCTAssertTrue(rescue.upTo, "con Letterboxd después se quitan las que no llegan: «hasta»")
    }

    func testCambiarElFiltroSueltaLasCuentasDeLaSalida() async throws {
        AdvancedFilterModel.previewDelay = .milliseconds(200)
        let rig = try rig()
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = scary(); f.minRating = 9.9
        model.filter = f
        await model.previewTask?.value
        XCTAssertEqual(model.preview?.count.total, 0)
        XCTAssertNotNil(model.rescueTask, "el cero lanza la salida (tras su espera)")
        let asked = rig.http.calls.count
        model.filter.minRating = nil   // antes de que pase la espera
        XCTAssertNil(model.rescueTask, "la salida vieja se cancela")
        XCTAssertNil(model.rescue)
        await model.previewTask?.value
        let rescueCalls = rig.http.calls.dropFirst(asked).filter { ($0.removingPercentEncoding ?? "").contains("with_genres=27|35") }
        XCTAssertTrue(rescueCalls.isEmpty, "no se contó «Cualquiera» del filtro viejo")
    }
}
