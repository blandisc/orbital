import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// El cajón del filtro avanzado: «Ver resultados» busca en TMDB sin lo que ya viste, lo elegido y el número de resultados se
/// recuerdan al cerrar la app, «Limpiar» deja tus preferencias, sin red o sin clave de TMDB se dice (sin pedir nada), y los
/// premios salen de los ganadores que trae la app.
@MainActor
final class AdvancedFilterModelTests: XCTestCase {
    let tmdb = "https://api.themoviedb.org/3"

    /// Tres películas en TMDB (la 2 ya la viste) y sus fichas con IMDb.
    func stockTMDB(_ rig: ServicesRig) {
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1, "vote_average": .double(8.1)], ["id": 2], ["id": 3]], "total_results": 3]
        for id in 1...3 {
            rig.http.prefix["\(tmdb)/movie/\(id)?"] = ["id": .int(id), "title": .string("Película \(id)"), "imdb_id": .string("tt000000\(id)"), "release_date": "2020-05-01"]
        }
    }

    /// Con años de antes del año pasado: una sola búsqueda por tipo (lo reciente va aparte, con su propio piso).
    func plain() -> AdvancedFilter { var f = AdvancedFilter(); f.years = 2000...2010; return f }
    func movies() -> AdvancedFilter { var f = plain(); f.format = .movie; return f }

    func testVerResultadosBuscaSinLoQueYaViste() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        let model = AdvancedFilterModel(rig.services, watched: { ["tt0000002"] })
        model.filter = movies()
        XCTAssertTrue(model.available)
        XCTAssertNil(model.total, "sin buscar aún no hay número")
        await model.search()
        XCTAssertFalse(model.isLoading)
        XCTAssertFalse(model.failed)
        XCTAssertEqual(model.results.map(\.imdb), ["tt0000001", "tt0000003"], "lo que ya viste no sale")
        XCTAssertEqual(model.results.first?.tmdbRating, 8.1)
        XCTAssertEqual(model.total, 3, "el número que dice la puerta de Buscar")
        XCTAssertEqual(model.count, FilterCount(movies: 3, series: 0))
        let again = AdvancedFilterModel(rig.services, watched: { [] })
        XCTAssertEqual(again.count, model.count, "se recuerda al cerrar la app, con el desglose")
        let asked = rig.http.calls.count
        await model.search()
        XCTAssertEqual(rig.http.calls.count, asked, "el mismo filtro no vuelve a pedir")
    }

    /// Si lo de la primera página ya lo viste, pide las que siguen (antes paraba ahí y la cuadrícula quedaba casi vacía).
    func testSiYaVisteTodaLaPaginaPideLasQueSiguen() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1, "vote_average": .double(8.1)], ["id": 2], ["id": 3]], "total_results": 3, "total_pages": 3]
        let model = AdvancedFilterModel(rig.services, watched: { ["tt0000001", "tt0000002", "tt0000003"] })
        model.filter = movies()
        await model.search()
        let pages = rig.http.calls.filter { $0.hasPrefix("\(tmdb)/discover/movie") }.count
        XCTAssertGreaterThan(pages, 1, "siguió buscando títulos que no has visto")
        XCTAssertLessThanOrEqual(pages, 5, "pero con tope")
        XCTAssertFalse(model.isLoading)
    }

    /// «Sin lo que ya vi» con todo visto: TMDB sí tiene títulos, así que el vacío no pide la salida (sus cinco cuentas darían
    /// una salida que vuelve a quedar vacía; revisión 5 del 14 dic 2026).
    func testTodoVistoNoPideLaSalida() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        let model = AdvancedFilterModel(rig.services, watched: { ["tt0000001", "tt0000002", "tt0000003"] })
        var f = movies(); f.hideWatched = true; f.genres = ["terror"]
        model.filter = f
        await model.search()
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertFalse(model.failed)
        XCTAssertEqual(model.total, 3)
        XCTAssertNil(model.rescueTask, "ninguna cuenta de la salida")
    }

    /// Los resultados salen de a poco y en orden (cada uno en cuanto llega su ficha); el que no tiene IMDb se salta, y si
    /// quien recibe dice «basta» (cambió el filtro), no se entrega nada más.
    func testLosResultadosLleganEnOrdenYSePuedenCortar() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        rig.http.prefix["\(tmdb)/movie/2?"] = ["id": 2, "title": "Sin IMDb"]
        let rows = (1...3).map { TmdbRow(kind: "movie", id: $0) }
        var got: [String] = []
        let finished = await ForYou.streamSuggestions(rows, reason: .popular, tmdb: rig.services.tmdb) { batch in
            got += batch.map(\.imdb); return true
        }
        XCTAssertTrue(finished)
        XCTAssertEqual(got, ["tt0000001", "tt0000003"])
        var calls = 0
        let stopped = await ForYou.streamSuggestions(rows, reason: .popular, tmdb: rig.services.tmdb) { _ in calls += 1; return false }
        XCTAssertFalse(stopped)
        XCTAssertEqual(calls, 1, "al decir basta, ya no llega nada")
    }

    func testLoElegidoYElNumeroSeRecuerdanAlVolverAAbrir() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        let model = AdvancedFilterModel(rig.services)
        var f = movies(); f.minRating = 7; f.genres = ["comedia"]
        model.filter = f
        await model.search()
        let again = AdvancedFilterModel(rig.services)
        XCTAssertEqual(again.filter.format, .movie)
        XCTAssertEqual(again.filter.minRating, 7)
        XCTAssertEqual(again.filter.genres, ["comedia"])
        XCTAssertEqual(again.total, 3)
        // Otro filtro: el número viejo ya no aplica (tampoco al volver a abrir).
        again.filter.minRating = 8
        XCTAssertNil(again.total)
        XCTAssertNil(AdvancedFilterModel(rig.services).total)
    }

    func testLimpiarQuitaTodoMenosTusPreferencias() throws {
        let rig = try ServicesRig(tmdbKey: "K")
        let model = AdvancedFilterModel(rig.services)
        var f = movies()
        f.region = "ES"; f.hideWatched = false; f.sort = .rating
        f.genres = ["drama"]; f.minRating = 6; f.awards = ["oscar"]; f.years = 1990...1999
        model.filter = f
        model.clear()
        XCTAssertEqual(model.filter.format, .all)
        XCTAssertTrue(model.filter.genres.isEmpty)
        XCTAssertNil(model.filter.minRating)
        XCTAssertNil(model.filter.years)
        XCTAssertTrue(model.filter.awards.isEmpty)
        XCTAssertEqual(model.filter.region, "ES", "tu país se queda")
        XCTAssertFalse(model.filter.hideWatched, "y si ocultas lo visto")
        XCTAssertEqual(model.filter.sort, .rating, "y el orden")
        model.filter.sort = .letterboxd
        model.clear()
        XCTAssertEqual(model.filter.sort, .popular, "salvo el de Letterboxd, que escondía las series")
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertNil(model.total)
    }

    func testSinRedLaBusquedaFallaSinQuedarseCargando() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        rig.http.offline = true
        let model = AdvancedFilterModel(rig.services)
        model.filter = movies()
        await model.search()
        XCTAssertTrue(model.failed, "la pantalla dice que no se pudo")
        XCTAssertFalse(model.isLoading)
        XCTAssertTrue(model.results.isEmpty)
        // Vuelve la red: «Reintentar» (el mismo filtro) sí busca.
        rig.http.offline = false
        stockTMDB(rig)
        await model.search()
        XCTAssertFalse(model.failed)
        XCTAssertEqual(model.results.count, 3)
    }

    /// Sin red a media cuadrícula: lo que ya se ve se queda, la pantalla ofrece «Reintentar» al final y al volver la red sigue
    /// (antes la cuadrícula acababa sin decir nada; revisión del 27 nov 2026).
    func testUnaPaginaSiguienteQueNoLlegaSeDiceYSeReintenta() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1, "vote_average": .double(8.1)], ["id": 2], ["id": 3]], "total_results": 3, "total_pages": 50]
        let model = AdvancedFilterModel(rig.services)
        model.filter = movies()
        await model.search()
        XCTAssertEqual(model.results.count, 3)
        rig.http.offline = true
        await model.more()
        XCTAssertFalse(model.failed, "lo que ya ves no se tapa")
        XCTAssertTrue(model.moreFailed, "al final: «Reintentar»")
        XCTAssertEqual(model.results.count, 3)
        rig.http.offline = false
        await model.more()
        XCTAssertFalse(model.moreFailed)
    }

    func testSinClaveDeTMDBNoSePideNada() async throws {
        let rig = try ServicesRig()
        let model = AdvancedFilterModel(rig.services)
        XCTAssertFalse(model.available, "la pantalla lleva a Ajustes")
        await model.search()
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertFalse(model.failed)
        XCTAssertFalse(rig.http.calls.contains { $0.contains("themoviedb") })
    }

    func testLosPremiosSalenDeLosGanadoresSinPedirATMDB() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        let model = AdvancedFilterModel(rig.services)
        var f = movies(); f.awards = ["oscar"]; f.hideWatched = false
        model.filter = f
        await model.search()
        XCTAssertFalse(model.results.isEmpty)
        XCTAssertEqual(model.results.map(\.imdb), f.awardWinners().map(\.imdb))
        XCTAssertEqual(model.total, model.results.count)
        XCTAssertTrue(model.exhausted, "una sola página")
        XCTAssertFalse(rig.http.calls.contains { $0.contains("themoviedb") })
    }

    /// Los premios vienen con la app: sin clave de TMDB, «Óscar» también da sus ganadores (antes, cero resultados).
    func testLosPremiosSalenAunqueNoHayaClaveDeTMDB() async throws {
        let rig = try ServicesRig()
        let model = AdvancedFilterModel(rig.services)
        XCTAssertFalse(model.available)
        var f = movies(); f.awards = ["oscar"]; f.hideWatched = false
        model.filter = f
        await model.search()
        XCTAssertEqual(model.results.map(\.imdb), f.awardWinners().map(\.imdb))
        XCTAssertFalse(model.results.isEmpty)
        XCTAssertFalse(rig.http.calls.contains { $0.contains("themoviedb") })
    }

    /// Con «Calificación en Letterboxd», cada película se pregunta ahí: las que no llegan no salen y la página va en su orden.
    func testConLetterboxdSePreguntaYSeOrdena() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        func page(_ avg: String) -> Data { Data(#"<meta property="og:url" content="https://letterboxd.com/film/x/" /><meta name="twitter:data2" content="\#(avg) out of 5" /><body data-tmdb-id="1">"#.utf8) }
        rig.http.raw["https://letterboxd.com/imdb/tt0000001/"] = page("3.2")
        rig.http.raw["https://letterboxd.com/imdb/tt0000002/"] = page("4.6")
        rig.http.raw["https://letterboxd.com/imdb/tt0000003/"] = page("4.1")
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = movies(); f.minLetterboxd = 4; f.sort = .letterboxd
        model.filter = f
        await model.search()
        XCTAssertEqual(model.results.map(\.imdb), ["tt0000002", "tt0000003"], "sin la de 3.2 y en orden de Letterboxd")
        XCTAssertEqual(model.results.first?.letterboxdRating, 4.6)
    }

    /// Letterboxd sí contesta pero ninguna llega a tus estrellas: TMDB tiene títulos (`total` > 0), así que el vacío no pide
    /// la salida (sus cuentas son de TMDB y volverían a dar vacío; revisión 6 del 14 dic 2026).
    func testLetterboxdQueQuitaTodoNoPideLaSalida() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        func page(_ avg: String) -> Data { Data(#"<meta property="og:url" content="https://letterboxd.com/film/x/" /><meta name="twitter:data2" content="\#(avg) out of 5" /><body data-tmdb-id="1">"#.utf8) }
        for id in 1...3 { rig.http.raw["https://letterboxd.com/imdb/tt000000\(id)/"] = page("3.\(id)") }
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = movies(); f.minLetterboxd = 4.5; f.genres = ["terror"]
        model.filter = f
        await model.search()
        XCTAssertFalse(model.letterboxdDown)
        XCTAssertFalse(model.failed)
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertEqual(model.total, 3)
        XCTAssertNil(model.rescueTask, "ninguna cuenta de la salida")
    }

    /// Igual, ordenando por Letterboxd: el número llega aparte (`onCount`), después de las filas. El vacío lo espera antes de
    /// decidir; sin número parecía cero y pedía las cuentas de la salida (revisión 7 del 14 dic 2026).
    func testConElNumeroAparteElVacioLoEsperaAntesDePedirLaSalida() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        func page(_ avg: String) -> Data { Data(#"<meta property="og:url" content="https://letterboxd.com/film/x/" /><meta name="twitter:data2" content="\#(avg) out of 5" /><body data-tmdb-id="1">"#.utf8) }
        for id in 1...3 { rig.http.raw["https://letterboxd.com/imdb/tt000000\(id)/"] = page("3.\(id)") }
        rig.http.holdFor = { url in
            guard (url.removingPercentEncoding ?? url).contains("vote_count.gte=100") else { return }
            try? await Task.sleep(nanoseconds: 800_000_000)   // el número, tarde
        }
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = movies(); f.minLetterboxd = 4.5; f.sort = .letterboxd; f.genres = ["terror"]
        model.filter = f
        await model.search()
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertFalse(model.failed)
        XCTAssertNil(model.rescueTask, "TMDB tiene títulos: ninguna cuenta de la salida")
    }

    /// Letterboxd no contesta en la segunda página: esa página no se pierde en silencio; se ofrece «Reintentar» y al
    /// reintentar llega (30 nov 2026).
    func testUnaPaginaSinLetterboxdSePuedeReintentar() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        func page(_ avg: String) -> Data { Data(#"<meta property="og:url" content="https://letterboxd.com/film/x/" /><meta name="twitter:data2" content="\#(avg) out of 5" /><body data-tmdb-id="1">"#.utf8) }
        for id in 1...3 { rig.http.raw["https://letterboxd.com/imdb/tt000000\(id)/"] = page("4.\(id)") }
        for id in 4...5 {
            rig.http.prefix["\(tmdb)/movie/\(id)?"] = ["id": .int(id), "title": .string("Película \(id)"), "imdb_id": .string("tt000000\(id)"), "release_date": "2020-05-01"]
        }
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = movies(); f.minLetterboxd = 4; f.sort = .letterboxd
        model.filter = f
        // La primera página trae 1–3; la segunda, 4 y 5 (sin Letterboxd todavía); después ya no hay.
        let first = try XCTUnwrap(rig.http.prefix.keys.first { $0.hasSuffix("discover/movie") })
        rig.http.prefix[first] = nil
        rig.http.prefix["\(first)?"] = ["results": [], "total_results": 5, "total_pages": 2]
        await model.search()
        // La de las filas (con el piso de «Mejor calificadas»; la del número va sin él).
        // (el número y las filas se piden a la vez: se distinguen por el piso, no por el orden)
        let asked = try XCTUnwrap(rig.http.calls.last { $0.contains("discover/movie") && $0.contains("page=1") && $0.contains("vote_count.gte=300") })
        rig.http.json[asked] = ["results": [["id": 1], ["id": 2], ["id": 3]], "total_results": 5, "total_pages": 2]
        rig.http.json[asked.replacingOccurrences(of: "page=1", with: "page=2")] = ["results": [["id": 4], ["id": 5]], "total_results": 5, "total_pages": 2]
        for id in 4...5 { rig.http.statuses["https://letterboxd.com/imdb/tt000000\(id)/"] = 503 }   // Letterboxd no contesta
        model.filter.hideWatched.toggle()   // otra búsqueda con las páginas ya puestas (lo mismo a TMDB)
        await model.search()
        XCTAssertEqual(model.results.count, 3)
        XCTAssertTrue(model.moreFailed, "la segunda no llegó: «Reintentar» al final")
        for id in 4...5 { rig.http.statuses["https://letterboxd.com/imdb/tt000000\(id)/"] = nil; rig.http.raw["https://letterboxd.com/imdb/tt000000\(id)/"] = page("4.\(id)") }
        await model.more()
        XCTAssertEqual(Set(model.results.map(\.imdb)), ["tt0000001", "tt0000002", "tt0000003", "tt0000004", "tt0000005"],
                       "al reintentar, la página que faltaba llega")
    }

    /// «Series» con Letterboxd puesto (de antes, o el orden «Mejor calificadas en Letterboxd», que se queda al limpiar) sí
    /// busca: antes no pedía nada y salía «Nada con esos filtros» (Fernando, 1 nov 2026: Animación, 7 o más, cero).
    func testSeriesConLetterboxdSiBusca() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        rig.http.prefix["\(tmdb)/discover/tv"] = ["results": [["id": 7, "vote_average": .double(8.4)]], "total_results": 1]
        rig.http.prefix["\(tmdb)/tv/7?"] = ["id": 7, "name": "Una serie", "external_ids": ["imdb_id": "tt0000007"], "first_air_date": "2019-01-01"]
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = plain(); f.format = .series; f.genres = ["animacion"]; f.minRating = 7; f.minLetterboxd = 2; f.sort = .letterboxd
        model.filter = f
        await model.search()
        XCTAssertEqual(model.total, 1)
        XCTAssertEqual(model.results.map(\.imdb), ["tt0000007"])
        XCTAssertFalse(rig.http.calls.contains { $0.contains("letterboxd.com") }, "en series no se pregunta a Letterboxd")
    }

    /// «Todo»: el número se parte en películas y series, cada uno con lo que dice TMDB de su búsqueda.
    func testElNumeroSeParteEnPeliculasYSeries() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        rig.http.prefix["\(tmdb)/discover/tv"] = ["results": [], "total_results": 380]
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1]], "total_results": 860]
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = plain(); f.genres = ["comedia"]
        model.filter = f
        await model.search()
        XCTAssertEqual(model.count, FilterCount(movies: 860, series: 380))
        XCTAssertEqual(model.total, 1240)
    }

    /// Si Letterboxd no contesta, se dice: antes se tiraban todas como de 0 estrellas y salía «Nada con esos filtros».
    func testLetterboxdQueNoContestaSeDice() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = movies(); f.minLetterboxd = 3
        model.filter = f
        await model.search()
        XCTAssertTrue(model.letterboxdDown)
        XCTAssertTrue(model.failed)
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertNil(model.rescueTask, "es un error («Reintentar»): no pide las cuentas de la salida")
    }

    // MARK: el número del botón «Ver resultados»

    /// Al cambiar el filtro, tras la espera, el botón sabe cuántos saldrían (lo de TMDB, por tipo); otro cambio cancela la
    /// pregunta vieja, y volver a un filtro ya contado no pregunta otra vez.
    func testElBotonCuentaTrasLaEsperaYCancelaLoViejo() async throws {
        AdvancedFilterModel.previewDelay = .milliseconds(30)
        defer { AdvancedFilterModel.previewDelay = .milliseconds(500) }
        let rig = try ServicesRig(tmdbKey: "K")
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [], "total_results": 860]
        rig.http.prefix["\(tmdb)/discover/tv"] = ["results": [], "total_results": 380]
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter.years = 2000...2010
        model.filter.genres = ["drama"]
        model.filter.genres = ["comedia"]   // antes de que pase la espera: el de Drama no se pregunta
        await model.previewTask?.value
        XCTAssertEqual(model.preview, .init(count: FilterCount(movies: 860, series: 380), upTo: false))
        XCTAssertFalse(rig.http.calls.contains { $0.contains("with_genres=18") }, "lo viejo se canceló")
        let asked = rig.http.calls.count
        model.filter.genres = ["drama"]; model.previewTask?.cancel()
        model.filter.genres = ["comedia"]
        XCTAssertEqual(model.preview?.count.total, 1240, "ya contado: al instante")
        XCTAssertEqual(rig.http.calls.count, asked, "sin preguntar otra vez")
    }

    /// Con Letterboxd o con duración en series, es un máximo («Ver hasta…»); con cero, «Nada con estos filtros».
    func testHastaConLetterboxdYCeroEsNada() async throws {
        AdvancedFilterModel.previewDelay = .milliseconds(1)
        defer { AdvancedFilterModel.previewDelay = .milliseconds(500) }
        let rig = try ServicesRig(tmdbKey: "K")
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [], "total_results": 12]
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter.years = 2000...2010
        model.filter.minLetterboxd = 4
        await model.previewTask?.value
        XCTAssertEqual(model.preview, .init(count: FilterCount(movies: 12, series: 0), upTo: true))
        model.filter.minLetterboxd = nil; model.filter.format = .series; model.filter.genres = ["terror"]
        await model.previewTask?.value
        XCTAssertEqual(model.preview?.count.total, 0, "Series + Terror: TMDB no tiene, sin preguntar")
    }

    /// Premios sin clave de TMDB: se cuentan de los ganadores que trae la app. Sin clave y sin premios: sin número.
    func testPremiosSinClaveSeCuentanYSinPremiosNoHayNumero() async throws {
        let rig = try ServicesRig()
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter.genres = ["drama"]
        XCTAssertNil(model.preview, "sin clave de TMDB no hay de dónde contar")
        model.filter.awards = ["oscar"]
        await model.previewTask?.value
        XCTAssertEqual(model.preview?.count.total, model.filter.awardWinners().count)
        XCTAssertGreaterThan(model.preview?.count.total ?? 0, 0)
    }

    /// Si TMDB no contesta, el botón no inventa un número.
    func testSinRespuestaNoHayNumero() async throws {
        AdvancedFilterModel.previewDelay = .milliseconds(1)
        defer { AdvancedFilterModel.previewDelay = .milliseconds(500) }
        let rig = try ServicesRig(tmdbKey: "K")
        rig.http.offline = true
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter.genres = ["drama"]
        await model.previewTask?.value
        XCTAssertNil(model.preview)
    }

    /// «Ver resultados» enseña la página que ya trajo la cuenta del cajón, sin pedirla otra vez, y sus pósters se piden desde
    /// el cajón (Fer, 13 dic 2026: «mejorar el tiempo de carga de los pósters en búsqueda muchísimo»).
    func testLaPaginaDelCajonSeUsaAlVerResultados() async throws {
        AdvancedFilterModel.previewDelay = .milliseconds(1)
        defer { AdvancedFilterModel.previewDelay = .milliseconds(500) }
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1, "poster_path": "/uno.jpg"], ["id": 3]], "total_results": 2]
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.warming = true   // el cajón abierto
        var warmed: [String] = []
        model.prefetchPosters = { warmed += $0 }
        model.filter = movies()
        await model.previewTask?.value
        XCTAssertEqual(warmed, ["https://image.tmdb.org/t/p/w342/uno.jpg"], "el póster de la celda, desde el cajón")
        await model.search()
        XCTAssertEqual(rig.http.calls.filter { $0.contains("/discover/") && $0.contains("page=1") }.count, 1, "la primera página no se pide otra vez")
        XCTAssertEqual(model.results.map(\.imdb), ["tt0000001", "tt0000003"])
        XCTAssertEqual(model.results.first?.poster, "https://image.tmdb.org/t/p/w342/uno.jpg", "el mismo póster que ya se pidió")
    }

    /// Cambiar el filtro mientras carga no deja dos cargas a la vez: sin títulos repetidos y sin brincarse páginas.
    func testUnaSolaCargaALaVez() async throws {
        AdvancedFilterModel.previewDelay = .seconds(30)   // sin la cuenta del cajón: solo las cargas de páginas
        defer { AdvancedFilterModel.previewDelay = .milliseconds(500) }
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.filter = movies()
        let first = Task { await model.search() }
        await Task.yield()
        model.filter.minRating = 6
        let second = Task { await model.search() }
        let third = Task { await model.more() }
        await first.value; await second.value; await third.value
        XCTAssertEqual(model.results.map(\.imdb), ["tt0000001", "tt0000002", "tt0000003"], "una vez cada uno")
        XCTAssertFalse(model.isLoading)
        let pages = rig.http.calls.filter { $0.contains("vote_average.gte=6.0") && $0.contains("/discover/") }
        XCTAssertEqual(pages.filter { $0.contains("page=1") }.count, 1, "la primera página, una sola vez: \(rig.http.calls.filter { $0.contains("/discover/") })")
    }

    /// A → B → A: el número de A vuelve (antes se borraba al cambiar y la puerta quedaba sin número; revisión del 14 dic 2026).
    /// Y ordenar no lo borra: es el mismo número.
    func testElNumeroVuelveConAbA() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        let a = movies()
        model.filter = a
        await model.search()
        XCTAssertEqual(model.total, 3)
        model.filter.sort = .newest
        XCTAssertEqual(model.total, 3, "ordenar no cambia el número")
        var b = a; b.genres = ["drama"]
        model.filter = b
        XCTAssertNil(model.total, "otra búsqueda: aún no se sabe")
        model.filter = a
        XCTAssertEqual(model.total, 3, "de vuelta en A, su número")
    }

    /// Con el cajón abierto encima de los resultados, cambiar el filtro detiene la carga vieja: no sigue pidiendo páginas
    /// del filtro de antes (antes hasta cinco).
    func testLaCargaViejaNoSigueConElCajonAbierto() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1], ["id": 2], ["id": 3]], "total_results": 3, "total_pages": 50]
        let model = AdvancedFilterModel(rig.services, watched: { ["tt0000001", "tt0000002", "tt0000003"] })   // todo visto: pediría más
        model.filter = movies()
        rig.http.prefixDelays["\(tmdb)/discover/"] = 20
        let loading = Task { await model.search() }
        let old = { rig.http.calls.filter { $0.contains("discover/movie") && !$0.contains("with_genres") }.count }
        try await until { old() > 0 }   // la primera página va en camino (sin esperar un tiempo fijo)
        model.filter.genres = ["drama"]   // en el cajón
        let atChange = old()
        await loading.value
        XCTAssertLessThanOrEqual(old() - atChange, 5, "la carga vieja paró: \(old() - atChange) páginas después del cambio")
    }

    /// Espera a que algo pase, sin un tiempo fijo (con tope de 2 s).
    func until(_ done: @escaping () -> Bool) async throws {
        var left = 2000
        while !done(), left > 0 { left -= 1; try await Task.sleep(nanoseconds: 1_000_000) }
        let ok = done(); XCTAssertTrue(ok, "no pasó")
    }

    /// A → B → A con el cajón abierto: la página que llegó mientras estabas en B se guarda para A (antes se tiraba y, al
    /// volver, se brincaba esa página).
    func testAbAConElCajonAbiertoNoPierdeUnaPagina() async throws {
        AdvancedFilterModel.previewDelay = .seconds(30)
        defer { AdvancedFilterModel.previewDelay = .milliseconds(500) }
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        for id in 4...6 {
            rig.http.prefix["\(tmdb)/movie/\(id)?"] = ["id": .int(id), "title": .string("Película \(id)"), "imdb_id": .string("tt000000\(id)"), "release_date": "2020-05-01"]
        }
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1], ["id": 2], ["id": 3]], "total_results": 6, "total_pages": 2]
        rig.http.prefixDelays["\(tmdb)/discover/"] = 30
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.warming = true
        let a = movies()
        model.filter = a
        let loading = Task { await model.search() }
        try await until { rig.http.calls.contains { $0.contains("/discover/movie") } }
        let second = rig.http.calls.first { $0.contains("/discover/movie") }!.replacingOccurrences(of: "page=1", with: "page=2")
        rig.http.json[second] = ["results": [["id": 4], ["id": 5], ["id": 6]], "total_results": 6, "total_pages": 2]
        try await until { rig.http.calls.contains(second) }   // la página 2 va en camino
        model.filter.genres = ["drama"]   // B, en el cajón
        await loading.value
        model.filter = a                 // de vuelta en A
        await model.more()
        XCTAssertEqual(model.results.map(\.imdb), (1...6).map { "tt000000\($0)" }, "la página 2 no se perdió")
        XCTAssertEqual(rig.http.calls.filter { $0 == second }.count, 1, "sin pedirla otra vez")
    }

    /// «Mejor calificadas» dice «hasta»; al llegar al final, el número es el de las que salieron de verdad.
    func testHastaHastaQueSeAcaban() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1], ["id": 2], ["id": 3]], "total_results": 1758, "total_pages": 1]
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = movies(); f.sort = .rating
        model.filter = f
        XCTAssertTrue(model.countUpTo, "antes de cargar: «hasta»")
        await model.search()
        XCTAssertTrue(model.exhausted)
        XCTAssertEqual(model.total, 3, "el de verdad")
        XCTAssertFalse(model.countUpTo, "ya no dice «hasta»")
    }

    /// Con el cajón cerrado, contar pide solo el número (una página de cada búsqueda, para su total), no las filas con el
    /// piso de «Mejor calificadas» además.
    func testConElCajonCerradoSoloElNumero() async throws {
        AdvancedFilterModel.previewDelay = .milliseconds(1)
        defer { AdvancedFilterModel.previewDelay = .milliseconds(500) }
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        var f = movies(); f.sort = .rating
        model.filter = f
        await model.previewTask?.value
        XCTAssertEqual(model.preview?.count.total, 3)
        XCTAssertEqual(rig.http.calls.filter { $0.contains("/discover/") }.count, 1, "solo la cuenta: \(rig.http.calls)")
    }

    /// A → B → A rápido también espera: no se pregunta tres veces.
    func testAbARapidoEspera() async throws {
        AdvancedFilterModel.previewDelay = .milliseconds(30)
        defer { AdvancedFilterModel.previewDelay = .milliseconds(500) }
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        let model = AdvancedFilterModel(rig.services, watched: { [] })
        model.warming = true
        let a = movies()
        model.filter = a
        await model.previewTask?.value
        let asked = rig.http.calls.count
        var b = a; b.genres = ["drama"]
        model.filter = b
        model.filter = a
        model.filter = b
        model.filter = a
        await model.previewTask?.value
        XCTAssertLessThanOrEqual(rig.http.calls.filter { $0.contains("/discover/") }.count - rig.http.calls.prefix(asked).filter { $0.contains("/discover/") }.count, 1)
    }

    /// «Que acabe antes de las…»: a otra hora es otro número (antes se guardaba uno solo para todas las horas).
    func testAntesDeLasCuentaLaHora() {
        var nine = movies(); nine.length = .before; nine.nowMinute = 21 * 60
        var eleven = nine; eleven.nowMinute = 23 * 60
        XCTAssertNotEqual(AdvancedFilterModel.countKey(nine), AdvancedFilterModel.countKey(eleven))
    }

    /// Si una búsqueda no contestó la primera página, el número llega con la siguiente (antes se pedía y se tiraba).
    func testElNumeroQueNoLlegoEnLaPrimeraLlegaEnLaSiguiente() async throws {
        let delay = AdvancedFilterModel.previewDelay
        AdvancedFilterModel.previewDelay = .seconds(60)   // solo cuenta la búsqueda, no la vista previa
        defer { AdvancedFilterModel.previewDelay = delay }
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1, "vote_average": .double(8.1)], ["id": 2], ["id": 3]], "total_results": 3, "total_pages": 50]
        let model = AdvancedFilterModel(rig.services)
        model.filter = plain()   // películas y series: las series no contestan la primera vez
        await model.search()
        XCTAssertEqual(model.results.count, 3)
        XCTAssertNil(model.count, "a medias no hay número")
        rig.http.prefix["\(tmdb)/discover/tv"] = ["results": [], "total_results": 4, "total_pages": 1]
        await model.more()
        XCTAssertEqual(model.count, FilterCount(movies: 3, series: 4), "llegó con la página siguiente")
    }

    /// Con «Mejor calificadas» los resultados salen sin esperar al número, y el número se pone cuando llega (revisión 5 del 14
    /// dic 2026).
    func testLosResultadosNoEsperanAlNumero() async throws {
        let delay = AdvancedFilterModel.previewDelay
        AdvancedFilterModel.previewDelay = .seconds(60)
        defer { AdvancedFilterModel.previewDelay = delay }
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        var f = movies(); f.sort = .rating
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1, "vote_average": .double(8.1)], ["id": 2], ["id": 3]], "total_results": 40, "total_pages": 50]
        let latch = Latch()
        rig.http.holdFor = { if $0.contains("/discover/"), !$0.contains("vote_count.gte=300") { await latch.wait() } }   // el número espera
        let model = AdvancedFilterModel(rig.services)
        model.filter = f
        let back = expectation(description: "los resultados salieron sin el número")
        let going = Task { await model.search(); back.fulfill() }
        await fulfillment(of: [back], timeout: 10)
        XCTAssertEqual(model.results.count, 3)
        XCTAssertNil(model.count)
        await latch.open()
        await going.value
        try await until { model.count != nil }
        XCTAssertEqual(model.count?.movies, 40)
    }

    /// Al buscar con el cursor del cajón, una vista previa nueva ya no lo cancela: su número llega (revisión 7 del 14 dic 2026).
    func testElCursorDelCajonConservaSuNumero() async throws {
        let delay = AdvancedFilterModel.previewDelay
        AdvancedFilterModel.previewDelay = .milliseconds(1)
        defer { AdvancedFilterModel.previewDelay = delay }
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        var f = movies(); f.sort = .rating
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1, "vote_average": .double(8.1)], ["id": 2], ["id": 3]], "total_results": 40, "total_pages": 50]
        let latch = Latch()
        rig.http.holdFor = { if $0.contains("/discover/"), !$0.contains("vote_count.gte=300") { await latch.wait() } }
        let model = AdvancedFilterModel(rig.services)
        model.filter = f
        model.warming = true   // el cajón abierto: la vista previa trae la primera página y su cursor
        try await until { model.previewCursor != nil }
        let back = expectation(description: "buscó con el cursor del cajón")
        let going = Task { await model.search(); back.fulfill() }
        await waitOrOpen(back, latch)
        await going.value
        XCTAssertNil(model.previewCursor, "lo adoptó")
        model.schedulePreview()   // otra vista previa: antes cancelaba la anterior y, con ella, el número del cursor adoptado
        await latch.open()
        try await until { model.count != nil }
        XCTAssertEqual(model.count?.movies, 40)
    }

    /// Un número guardado de otro filtro (otro día, otra búsqueda) no se queda al buscar mientras llega el suyo.
    func testElNumeroGuardadoDeOtroFiltroNoSeQueda() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        let f = movies()
        rig.services.kv.set(AdvancedFilterModel.savedKey, data: try JSONEncoder().encode(f))
        rig.services.kv.set(AdvancedFilterModel.countKey, data: try JSONEncoder().encode(FilterCount(movies: 999, series: 0)))   // sin de qué filtro
        let latch = Latch()
        rig.http.holdFor = { if $0.contains("/discover/") { await latch.wait() } }
        let model = AdvancedFilterModel(rig.services)
        XCTAssertEqual(model.count?.movies, 999, "al abrir, el último que viste")
        let going = Task { await model.search() }
        for _ in 0..<20 { await Task.yield() }
        XCTAssertNil(model.count, "al buscar, no el de otro filtro")
        await latch.open()
        await going.value
        XCTAssertEqual(model.count?.movies, 3, "el suyo")
        // Y el que sí es de este filtro se queda al volver a buscar (otra sesión).
        let again = AdvancedFilterModel(rig.services)
        XCTAssertEqual(again.countFor, AdvancedFilterModel.countKey(f))
    }

    /// Con el cajón abierto, F → B → F y buscar enseguida: el número del cursor de F llega sin pedir la página 2 (antes,
    /// cancelar la vista previa de F cancelaba su número aunque ya lo tuviera el modelo).
    func testElCursorDelCajonEsDelModelo() async throws {
        let delay = AdvancedFilterModel.previewDelay
        AdvancedFilterModel.previewDelay = .milliseconds(1)
        defer { AdvancedFilterModel.previewDelay = delay }
        let rig = try ServicesRig(tmdbKey: "K")
        // Una página llena (20 con ficha): buscar no pide más páginas para llenar la pantalla.
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": .array((1...20).map { ["id": .int($0), "vote_average": .double(8)] }), "total_results": 40, "total_pages": 50]
        for id in 1...20 {
            rig.http.prefix["\(tmdb)/movie/\(id)?"] = ["id": .int(id), "title": .string("Película \(id)"), "imdb_id": .string(String(format: "tt%07d", id)), "release_date": "2005-05-01"]
        }
        var f = movies(); f.sort = .rating; f.hideWatched = false
        let latch = Latch()
        rig.http.holdFor = { if $0.contains("/discover/"), $0.contains("vote_count.gte=100&") { await latch.wait() } }   // el número
        let model = AdvancedFilterModel(rig.services)
        model.filter = f
        model.warming = true   // el cajón abierto: la vista previa trae la primera página y su cursor
        try await until { model.previewCursor != nil }
        AdvancedFilterModel.previewDelay = .seconds(60)   // las vistas previas de B y de F otra vez no llegan a contar
        var b = f; b.years = 1990...1999
        model.filter = b
        model.filter = f
        let back = expectation(description: "buscó con el cursor del cajón")
        let going = Task { await model.search(); back.fulfill() }
        await waitOrOpen(back, latch)
        await going.value
        XCTAssertNil(model.previewCursor, "lo adoptó")
        XCTAssertFalse(rig.http.calls.contains { $0.contains("page=2") })
        await latch.open()
        try await until { model.count != nil }
        XCTAssertEqual(model.count?.movies, 40)
        XCTAssertFalse(rig.http.calls.contains { $0.contains("page=2") }, "sin pedir la página 2")
    }

    /// El número de A que llega tarde no se pone si ya cambiaste a B sin buscar (antes salía el de A con el filtro B).
    func testElNumeroDeOtroFiltroNoSePone() async throws {
        let delay = AdvancedFilterModel.previewDelay
        AdvancedFilterModel.previewDelay = .seconds(60)
        defer { AdvancedFilterModel.previewDelay = delay }
        let rig = try ServicesRig(tmdbKey: "K")
        stockTMDB(rig)
        var a = movies(); a.sort = .rating
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1, "vote_average": .double(8.1)], ["id": 2], ["id": 3]], "total_results": 40, "total_pages": 50]
        let latch = Latch()
        rig.http.holdFor = { if $0.contains("/discover/"), !$0.contains("vote_count.gte=300") { await latch.wait() } }
        let model = AdvancedFilterModel(rig.services)
        model.filter = a
        let back = expectation(description: "los resultados salieron sin el número")
        let going = Task { await model.search(); back.fulfill() }
        await waitOrOpen(back, latch)
        await going.value
        XCTAssertNil(model.count)
        var b = a; b.years = 1990...1999
        model.filter = b   // sin buscar
        await latch.open()
        try await until { model.previews[AdvancedFilterModel.countKey(a)] != nil }   // llegó el de A
        for _ in 0..<20 { await Task.yield() }
        XCTAssertNil(model.count, "el número de A no es el de B")
        model.filter = a
        XCTAssertEqual(model.count?.movies, 40, "al volver a A, el suyo")
    }

    /// Con premios el número es el de los ganadores de verdad: nunca «hasta», aunque se ordene por calificación.
    func testConPremiosNuncaHasta() {
        var f = movies(); f.sort = .rating; f.awards = ["oscar"]
        XCTAssertFalse(AdvancedFilterModel.upTo(f))
        f.awards = []
        XCTAssertTrue(AdvancedFilterModel.upTo(f))
    }
}
