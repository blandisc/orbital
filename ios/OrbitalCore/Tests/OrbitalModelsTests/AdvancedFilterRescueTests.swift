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

    /// Cambiar el filtro a media cuenta la suelta: lo que esperaba lugar ya no se pide (sin `withTaskCancellationHandler`,
    /// la cuenta de la salida, que corre aparte, seguía hasta el final y pedía las 12 décadas).
    func testCambiarElFiltroAMediaCuentaYaNoPideMas() async throws {
        let rig = try rig()
        let released = Release()
        let marker = "with_genres=27|35"
        rig.http.holdFor = { url in
            guard (url.removingPercentEncoding ?? url).contains(marker) else { return }
            while !released.value { try? await Task.sleep(nanoseconds: 2_000_000) }
        }
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = scary(); f.years = 1900...2019; f.spread = true   // doce décadas: doce búsquedas por cuenta, ocho a la vez
        model.filter = f
        await model.previewTask?.value
        XCTAssertEqual(model.preview?.count.total, 0)
        let held = { rig.http.calls.filter { ($0.removingPercentEncoding ?? $0).contains(marker) }.count }
        for _ in 0..<1_000 where held() < FilterCursor.maxConcurrent { try await Task.sleep(nanoseconds: 2_000_000) }
        XCTAssertEqual(held(), FilterCursor.maxConcurrent, "«Cualquiera» se está contando: ocho en vuelo, cuatro esperan")
        model.filter.genres = []   // otro filtro, a media cuenta
        XCTAssertNil(model.rescueTask, "la salida vieja se cancela")
        XCTAssertNil(model.rescue)
        released.value = true
        try await Task.sleep(nanoseconds: 300_000_000)
        await model.previewTask?.value
        XCTAssertEqual(held(), FilterCursor.maxConcurrent, "las que esperaban lugar ya no se pidieron")
    }

    /// Con cero, cambiar solo el orden («Mejor calificadas») o el de los géneros no tira la salida ni vuelve a contar; tocarla
    /// conserva el orden nuevo.
    func testCambiarSoloElOrdenConservaLaSalida() async throws {
        let rig = try rig()
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter = scary()
        await settle(model)
        XCTAssertEqual(model.rescue?.way, .anyGenre)
        let asked = rig.http.calls.count
        model.filter.sort = .votes
        XCTAssertEqual(model.rescue?.way, .anyGenre, "la salida se queda")
        XCTAssertEqual(model.rescue?.filter.sort, .votes, "y tocarla no regresa al orden de antes")
        var g = model.filter; g.genres.remove("comedia"); g.genres.insert("comedia")   // Terror primero ahora
        model.filter = g
        await settle(model)
        XCTAssertEqual(model.rescue?.way, .anyGenre)
        XCTAssertEqual(model.rescue?.filter.genreOrder, ["terror", "comedia"])
        XCTAssertEqual(rig.http.calls.count, asked + 0, "ni la cuenta ni la salida se volvieron a pedir")
    }

    /// En la app, cambiar el orden es quitar un género y volver a ponerlo: en medio hay otro filtro con resultados. Al volver,
    /// la salida y la cuenta son las de antes: no se vuelve a pedir nada (antes el filtro de en medio tiraba la salida y se
    /// volvían a contar las cinco).
    func testQuitarUnGeneroYVolverloAPonerNoVuelveAContar() async throws {
        let rig = try rig()
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter = scary()
        await settle(model)
        XCTAssertEqual(model.rescue?.way, .anyGenre)
        model.filter.genres.remove("comedia")   // solo Terror: 200
        await settle(model)
        XCTAssertEqual(model.preview?.count.total, 200)
        XCTAssertNil(model.rescue, "con resultados no hay salida que enseñar")
        let asked = rig.http.calls.count
        model.filter.genres.insert("comedia")   // Terror y luego Comedia
        await settle(model)
        XCTAssertEqual(model.rescue?.way, .anyGenre)
        XCTAssertEqual(model.rescue?.filter.genreOrder, ["terror", "comedia"])
        XCTAssertEqual(rig.http.calls.count, asked, "ni la cuenta ni las salidas se volvieron a pedir")
    }

    /// Si TMDB falla un momento con una de las salidas, no se guarda nada: la siguiente vista previa en cero la vuelve a pedir
    /// y sale la buena (antes se quedaba la de las que sí contestaron, o ninguna, toda la sesión).
    func testSiTMDBFallaUnMomentoLaSalidaSeVuelveAPedir() async throws {
        let rig = try rig(big: true)
        let down = Release()
        rig.http.statusFor = { url in
            guard !down.value, url.removingPercentEncoding?.contains("with_genres=27|35") == true else { return nil }
            return 500
        }
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter = scary()
        await settle(model)
        XCTAssertEqual(model.preview?.count.total, 0)
        XCTAssertNil(model.rescue, "con una cuenta sin contestar no se enseña una salida a medias")
        down.value = true   // TMDB vuelve
        model.schedulePreview()
        await settle(model)
        XCTAssertEqual(model.rescue?.way, .anyGenre, "se volvió a pedir y gana «Cualquiera»")
        XCTAssertEqual(model.rescue?.total, 25_000)
    }

    /// Si TMDB falla con una sola salida, el reintento pide solo esa: las que sí contestaron se guardaron por filtro (antes se
    /// volvían a contar las cinco cada vez, y con 429 se repetía todo).
    func testElReintentoPideSoloLaSalidaQueFalto() async throws {
        let rig = try rig(big: true)
        let down = Release()
        let marker = "with_genres=27|35"
        rig.http.statusFor = { url in
            guard !down.value, url.removingPercentEncoding?.contains(marker) == true else { return nil }
            return 500
        }
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter = scary()
        await settle(model)
        XCTAssertNil(model.rescue)
        down.value = true
        let before = rig.http.calls.count
        model.schedulePreview()
        await settle(model)
        XCTAssertEqual(model.rescue?.way, .anyGenre)
        let again = rig.http.calls.dropFirst(before).map { $0.removingPercentEncoding ?? $0 }
        XCTAssertFalse(again.isEmpty)
        XCTAssertEqual(again.filter { !$0.contains(marker) }, [], "solo se volvió a pedir «Cualquiera»")
    }

    /// Las cinco cuentas de la salida comparten un solo tope: nunca más de `maxConcurrent` pedidos a TMDB a la vez (antes cada
    /// una llevaba el suyo y llegaban a 40 juntos; TMDB contestaba 429 y se tiraba toda la salida).
    func testLasCuentasDeLaSalidaCompartenUnSoloTope() async throws {
        let rig = try rig()
        let flight = Flight()
        rig.http.holdFor = { url in
            guard url.contains("/discover/") else { return }
            flight.enter(); try? await Task.sleep(nanoseconds: 15_000_000); flight.leave()
        }
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = scary(); f.years = 1900...2019; f.spread = true   // doce décadas por cuenta: 48 pedidos en las salidas
        model.filter = f
        await settle(model)
        XCTAssertEqual(model.rescue?.way, .anyGenre)
        XCTAssertGreaterThan(rig.http.calls.count, 3 * FilterCursor.maxConcurrent, "hubo de sobra para pasar el tope")
        XCTAssertLessThanOrEqual(flight.most, FilterCursor.maxConcurrent, "entre todas, ocho a la vez como mucho")
    }

    /// Si la salida falló en el cajón y tocas «Ver resultados», el estado vacío la vuelve a pedir (antes «Nada con esos
    /// filtros» se quedaba sin salida: solo una vista previa en cero la pedía, y ya no llegaba ninguna).
    func testVerResultadosVacioVuelveAPedirLaSalida() async throws {
        let rig = try rig(big: true)
        let down = Release()
        rig.http.statusFor = { url in
            guard !down.value, url.removingPercentEncoding?.contains("with_genres=27|35") == true else { return nil }
            return 500
        }
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter = scary()
        await settle(model)
        XCTAssertNil(model.rescue)
        down.value = true   // TMDB vuelve; tocas «Ver resultados»
        await model.search()
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertFalse(model.failed)
        await settle(model)
        XCTAssertEqual(model.rescue?.way, .anyGenre, "el estado vacío trae su salida")
        XCTAssertEqual(model.rescue?.total, 25_000)
    }
}

/// Cuántos pedidos van a la vez, y el máximo visto.
private final class Flight: @unchecked Sendable {
    private let lock = NSLock()
    private var now = 0, top = 0
    func enter() { lock.withLock { now += 1; top = max(top, now) } }
    func leave() { lock.withLock { now -= 1 } }
    var most: Int { lock.withLock { top } }
}

private final class Release: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    var value: Bool { get { lock.withLock { flag } } set { lock.withLock { flag = newValue } } }
}
