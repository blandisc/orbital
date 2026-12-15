import XCTest
@testable import OrbitalCore

/// El filtro avanzado traducido a TMDB /discover: cada elección con su parámetro, por tipo.
final class AdvancedFilterTests: XCTestCase {
    func dict(_ p: [(String, String)]) -> [String: String] { Dictionary(p, uniquingKeysWith: { $1 }) }

    func testSinFiltrosEsLoPopularConUnPisoDeVotos() {
        var f = AdvancedFilter()
        f.currentYear = 2026; f.today = "2026-12-14"
        XCTAssertTrue(f.isEmpty)
        XCTAssertEqual(f.kinds, ["movie", "series"])
        let p = dict(f.params(kind: "movie"))
        XCTAssertEqual(p["sort_by"], "popularity.desc")
        XCTAssertEqual(p["vote_count.gte"], "100", "lo que la gente ve, no rarezas de moda en otro país")
        XCTAssertEqual(p["primary_release_date.lte"], "2024-12-31", "lo de antes del año pasado, con el piso de siempre")
        // Lo del año pasado y este va aparte, con su piso bajo (aún tiene pocos votos), y nunca lo que aún no se estrena.
        let recent = dict(f.params(f.asks.first { $0.kind == "movie" && $0.recent }!))
        XCTAssertEqual(recent["primary_release_date.gte"], "2025-01-01")
        XCTAssertEqual(recent["primary_release_date.lte"], "2026-12-14")
        XCTAssertEqual(recent["vote_count.gte"], "30")
        XCTAssertEqual(f.asks.count, 4, "dos tipos, cada uno con lo de antes y lo reciente")
        let tv = dict(f.params(kind: "series"))
        XCTAssertEqual(tv["vote_count.gte"], "50")
        XCTAssertEqual(tv["without_genres"], "10762,10763,10764,10766,10767", "sin noticieros, realities, telenovelas, entrevistas ni infantiles")
        XCTAssertNil(p["with_genres"])
    }

    func testDondeVerlaYElOrden() {
        var f = AdvancedFilter()
        f.providers = [337, 8]; f.region = "MX"; f.sort = .newest; f.today = "2026-10-30"; f.currentYear = 2026
        XCTAssertEqual(f.activeCount, 1, "las plataformas cuentan; el orden no")
        f.years = 2025...2026
        let m = dict(f.params(kind: "movie"))
        XCTAssertEqual(m["with_watch_providers"], "8|337")
        XCTAssertEqual(m["watch_region"], "MX")
        XCTAssertEqual(m["with_watch_monetization_types"], "flatrate|free|ads")
        XCTAssertEqual(m["sort_by"], "primary_release_date.desc")
        XCTAssertEqual(m["primary_release_date.lte"], "2026-10-30", "lo más nuevo, sin lo que aún no se estrena")
        f.sort = .rating; f.years = nil
        XCTAssertEqual(dict(f.params(kind: "series"))["sort_by"], "vote_average.desc")
        XCTAssertEqual(dict(f.params(kind: "series"))["vote_count.gte"], "50", "ordenar no sube el piso: el número no cambia al ordenar")
        XCTAssertEqual(dict(f.params(kind: "movie"))["vote_count.gte"], "100")
        f.countries = ["MX"]
        XCTAssertEqual(dict(f.params(kind: "movie"))["vote_count.gte"], "20", "de un país donde se vota poco, el piso baja")
        f.countries = ["MX", "US"]
        let floors = f.asks.filter { $0.kind == "movie" && !$0.recent }.map { a in (a.countries, dict(f.params(a))["vote_count.gte"]) }
        XCTAssertEqual(floors.map(\.0), [["US"], ["MX"]], "Estados Unidos y México en búsquedas aparte")
        XCTAssertEqual(floors.map(\.1), ["100", "20"], "México no baja el piso de Estados Unidos (antes 14 244 → 20 001)")
    }

    func testSeGuardaYSeRecupera() throws {
        var f = AdvancedFilter()
        f.genres = ["terror"]; f.years = 1980...1989; f.providers = [8]; f.hideWatched = false; f.sort = .rating
        let back = try JSONDecoder().decode(AdvancedFilter.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(back, f)
    }

    /// Lo guardado por otra versión: un campo que esta no entiende toma el valor de siempre y el resto del filtro se queda
    /// (`c.saved`; revisión 7 del 14 dic 2026).
    func testUnCampoDeOtraVersionNoTiraElFiltro() throws {
        let json = #"{"genres":["terror"],"sort":"zz","fame":3,"length":null,"genreMatch":"x","genreOrder":5,"excludedOrder":[1]}"#
        let f = try JSONDecoder().decode(AdvancedFilter.self, from: Data(json.utf8))
        let fresh = AdvancedFilter()
        XCTAssertEqual(f.genres, ["terror"])
        XCTAssertEqual(f.sort, fresh.sort)
        XCTAssertEqual(f.fame, fresh.fame)
        XCTAssertEqual(f.length, fresh.length)
        XCTAssertEqual(f.genreMatch, fresh.genreMatch)
        XCTAssertEqual(f.genreOrder, ["terror"], "sin orden guardado, el del catálogo")
        XCTAssertEqual(f.excludedOrder, [])
    }

    func testGeneroEpocaYTiempoEnPeliculasYSeries() {
        var f = AdvancedFilter()
        f.genres = ["terror", "comedia"]; f.excluded = ["animacion"]
        f.years = 1990...1999; f.length = .short
        let m = dict(f.params(kind: "movie"))
        XCTAssertEqual(m["with_genres"], "27,35", "los dos a la vez: cada género acota")
        XCTAssertEqual(m["without_genres"], "16")
        XCTAssertEqual(m["primary_release_date.gte"], "1990-01-01")
        XCTAssertEqual(m["primary_release_date.lte"], "1999-12-31")
        XCTAssertEqual(m["with_runtime.lte"], "95")
        XCTAssertEqual(m["with_runtime.gte"], "60", "sin cortometrajes")
        XCTAssertEqual(f.kinds, ["movie"], "Terror no existe en series: ninguna serie tiene los dos")
        f.genres = ["comedia"]
        let s = dict(f.params(kind: "series"))
        XCTAssertEqual(s["with_genres"], "35")
        XCTAssertEqual(s["first_air_date.gte"], "1990-01-01")
        XCTAssertNil(s["with_runtime.lte"], "en series TMDB casi no trae el largo del capítulo: se revisa con la ficha")
        XCTAssertTrue(f.fits(kind: "series", runtime: 25))
        XCTAssertFalse(f.fits(kind: "series", runtime: 55))
        XCTAssertTrue(f.fits(kind: "series", runtime: nil), "sin dato, no se tira")
        XCTAssertEqual(s["without_genres"], "16,10762,10763,10764,10766,10767")
        XCTAssertEqual(f.activeCount, 3)
    }

    func testSeriesEnEmisionYTerminadasSoloConFormatoSeries() {
        var f = AdvancedFilter()
        f.format = .series; f.seriesStatus = .airing
        XCTAssertEqual(f.kinds, ["series"])
        XCTAssertEqual(dict(f.params(kind: "series"))["with_status"], "0|2")
        f.seriesStatus = .ended
        XCTAssertEqual(dict(f.params(kind: "series"))["with_status"], "3|4")
        f.format = .all
        XCTAssertNil(dict(f.params(kind: "series"))["with_status"], "con «Todo» no aplica")
    }

    func testQueTanConocida() {
        var f = AdvancedFilter()
        f.fame = .gems
        let g = dict(f.params(kind: "movie"))
        XCTAssertEqual(g["vote_count.lte"], "3000")
        XCTAssertEqual(g["vote_average.gte"], "7.2")
        XCTAssertEqual(g["sort_by"], "popularity.desc", "las joyas que sí se reconocen, no la de 9.8 con 40 votos")
        f.fame = .blockbusters
        XCTAssertEqual(f.kinds, ["movie"], "las taquilleras son películas")
        XCTAssertEqual(dict(f.params(kind: "movie"))["sort_by"], "revenue.desc")
        f.fame = .niche
        XCTAssertEqual(dict(f.params(kind: "movie"))["vote_count.lte"], "500")
        f.minRating = 8
        f.fame = .gems
        XCTAssertEqual(dict(f.params(kind: "movie"))["vote_average.gte"], "8.0", "gana la calificación más alta")
    }

    func testOrigenYEstudios() {
        var f = AdvancedFilter()
        f.countries = ["MX", "ES"]; f.studios = [41077, 3]
        XCTAssertEqual(dict(f.params(kind: "movie"))["with_origin_country"], "ES|MX")
        XCTAssertEqual(dict(f.params(kind: "movie"))["with_companies"], "3|41077")
        XCTAssertEqual(dict(f.params(kind: "series"))["with_companies"], "3|41077", "las series también por estudio (antes salían de cualquiera)")
    }

    /// «Que acabe antes de las…» con menos de una hora: no se piden películas; con «Películas», no se busca y se dice por qué.
    func testAntesDeLasSinTiempoParaUnaPelicula() {
        var f = AdvancedFilter()
        f.length = .before; f.endsBy = 23.5; f.nowMinute = 22 * 60 + 50
        XCTAssertTrue(f.noMovieFits)
        XCTAssertEqual(f.kinds, ["series"])
        f.format = .movie
        XCTAssertEqual(f.kinds, [])
        XCTAssertEqual(f.nothing, .noMovieFits)
        f.nowMinute = 20 * 60
        XCTAssertFalse(f.noMovieFits)
        XCTAssertEqual(f.kinds, ["movie"])
    }

    /// En series, Acción y Aventura son un solo género: pedir uno y quitar el otro ya no deja cero series.
    func testParejaDeGenerosEnSeries() {
        var f = AdvancedFilter()
        f.genres = ["accion"]; f.excluded = ["aventura"]
        let p = dict(f.params(kind: "series"))
        XCTAssertEqual(p["with_genres"], "10759")
        XCTAssertFalse((p["without_genres"] ?? "").split(separator: ",").contains("10759"))
        XCTAssertEqual(dict(f.params(kind: "movie"))["without_genres"], "12", "en películas sí se quita Aventura")
    }

    /// «Series + Terror»: no se busca y los resultados dicen que TMDB no tiene Terror en series.
    func testSeriesConGeneroSoloDePeliculasDiceElPorque() {
        var f = AdvancedFilter()
        f.format = .series; f.genres = ["terror"]
        XCTAssertEqual(f.nothing, .seriesGenres(["Terror"]))
    }

    /// «Repartido por décadas» desde 1900: empieza en 1900 (antes se brincaba hasta 1950).
    func testRepartidoDesdeAntesDe1950() {
        var f = AdvancedFilter()
        f.years = AdvancedFilter.classics; f.spread = true
        XCTAssertEqual(f.decades.first, 1900...1909)
        XCTAssertEqual(f.decades.last, 1980...1989)
    }

    func testDiscoverUnePeliculasYSeriesEnElOrdenDelFiltro() async throws {
        let http = FakeHTTP()
        let tmdb = Tmdb(http: http, key: "K")
        for (kind, rows) in [("movie", [(1, 9.0, "2001"), (2, 5.0, "2019"), (3, 1.0, "1990")]), ("tv", [(10, 7.0, "2010"), (20, 3.0, "2022")])] {
            http.prefix["https://api.themoviedb.org/3/discover/\(kind)"] = ["results": .array(rows.map { ["id": .int($0.0), "popularity": .double($0.1), "release_date": .string($0.2 + "-01-01")] })]
        }
        var f = AdvancedFilter()
        let popular = try await tmdb.discover(f)
        XCTAssertEqual(popular.map(\.id), [1, 10, 2, 20, 3], "por popularidad, juntas (y la repetida de lo reciente, una vez)")
        f.sort = .newest
        // Cada búsqueda ya viene en su orden; aquí la de prueba no lo está, así que basta ver que no intercala a ciegas.
        let newest = try await tmdb.discoverPage(f).rows
        XCTAssertEqual(Set(newest.map(\.key)).count, newest.count, "sin repetidos")
    }

    /// «Más nuevas» con «Todo»: películas y series unidas por fecha, no una y una (Fer, 13 dic 2026); de una página a otra,
    /// `FilterCursorTests.testElOrdenNoSeRompeEntrePaginas`.

    func testGenerosSoloDePeliculasYLoRecienEstrenado() {
        var f = AdvancedFilter()
        f.genres = ["terror"]
        XCTAssertEqual(f.kinds, ["movie"], "Terror no existe en series: con «Todo» no salen series de otro género")
        f.genres = ["terror", "comedia"]
        XCTAssertEqual(f.kinds, ["movie"], "agregar Comedia no enciende las series: ninguna es de Terror")
        XCTAssertEqual(f.moviesOnlyGenres.map(\.slug), ["terror"])
        f.format = .series; f.genres = ["terror"]
        XCTAssertEqual(f.kinds, [], "«Series + Terror» no trae todas las series: no hay")
        f.format = .all
        f.currentYear = 2026; f.years = 2026...2026
        XCTAssertEqual(dict(f.params(kind: "movie"))["vote_count.gte"], "30", "lo de este año aún tiene pocos votos")
    }

    func testQueAcabeAntesDeUnaHora() {
        var f = AdvancedFilter()
        f.length = .before; f.endsBy = 23.5; f.nowMinute = 21 * 60
        XCTAssertEqual(f.minutesLeft, 150)
        XCTAssertEqual(dict(f.params(kind: "movie"))["with_runtime.lte"], "150")
        f.endsBy = 1; f.nowMinute = 23 * 60
        XCTAssertEqual(f.minutesLeft, 120, "la 1 am después de las 11 pm es la de mañana")
        f.nowMinute = 99
        XCTAssertNotEqual(f, f.withoutClock)
        XCTAssertEqual(f.withoutClock, { var g = f; g.nowMinute = 5; return g.withoutClock }(), "la hora no cambia la búsqueda")
    }

    func testRepartidoPorDecadas() async throws {
        var f = AdvancedFilter()
        f.currentYear = 2026; f.years = 1985...2004
        XCTAssertEqual(f.decades, [1985...1989, 1990...1999, 2000...2004])
        f.years = nil
        XCTAssertEqual(f.decades.first, 1950...1959)
        XCTAssertEqual(f.decades.last, 2020...2026)
        f.spread = true; f.format = .movie; f.years = 1990...2009
        XCTAssertEqual(f.activeCount, 2)
        let http = FakeHTTP()
        let tmdb = Tmdb(http: http, key: "K")
        http.prefix["https://api.themoviedb.org/3/discover/movie"] = ["results": .array([["id": .int(7)]]), "total_results": .int(40)]
        let found = try await tmdb.discoverCounting(f)
        XCTAssertEqual(f.asks.count, 2, "una búsqueda por década")
        XCTAssertEqual(found.rows.count, 1, "el mismo título en dos búsquedas sale una vez")
        XCTAssertEqual(found.total, 80)
        XCTAssertEqual(found.count, FilterCount(movies: 80, series: 0), "por tipo: solo películas")
        XCTAssertEqual(dict(f.params(f.asks[0]))["primary_release_date.lte"], "1999-12-31")
    }

    func testPremiosSonSusGanadores() {
        var f = AdvancedFilter()
        f.awards = ["oscar"]
        XCTAssertEqual(f.activeCount, 1)
        let all = f.awardWinners()
        XCTAssertFalse(all.isEmpty)
        XCTAssertTrue(all.allSatisfy { $0.kind == "movie" })
        f.years = 2010...2019
        XCTAssertTrue(f.awardWinners().allSatisfy { (2010...2019).contains($0.year ?? 0) })
        f.format = .series
        XCTAssertTrue(f.awardWinners().isEmpty, "el Óscar no tiene series")
        f.format = .all; f.awards = ["emmy"]; f.years = nil
        XCTAssertTrue(f.awardWinners().allSatisfy { $0.kind == "series" })
        let first = f.awardWinners()[0].imdb
        XCTAssertFalse(f.awardWinners(hiding: [first]).contains { $0.imdb == first }, "lo que ya viste no sale")
    }

    func testLoGuardadoDeAntesSeLeeIgual() throws {
        let old = #"{"format":"movie","seriesStatus":"any","genres":["terror"],"excluded":[],"length":"short","fame":"any","countries":[],"studios":[],"providers":[],"region":"MX","hideWatched":true,"sort":"popular"}"#
        let f = try JSONDecoder().decode(AdvancedFilter.self, from: Data(old.utf8))
        XCTAssertEqual(f.format, .movie); XCTAssertEqual(f.genres, ["terror"]); XCTAssertEqual(f.length, .short)
        XCTAssertTrue(f.awards.isEmpty); XCTAssertFalse(f.spread)
        var g = f; g.awards = ["palm"]; g.spread = true; g.years = 1990...1999
        let back = try JSONDecoder().decode(AdvancedFilter.self, from: JSONEncoder().encode(g))
        XCTAssertEqual(back.withoutClock, g.withoutClock)
    }

    /// Letterboxd califica películas: ordenar o pedir un mínimo ahí deja solo películas y pide a TMDB las mejor calificadas.
    func testLetterboxdSoloPeliculas() throws {
        var f = AdvancedFilter()
        f.minLetterboxd = 4
        XCTAssertEqual(f.kinds, ["movie"])
        XCTAssertTrue(f.usesLetterboxd)
        XCTAssertEqual(f.activeCount, 1)
        XCTAssertEqual(dict(f.params(kind: "movie"))["vote_average.gte"], "7.2", "solo las que pueden llegar a ★4 (el número ya no es «todas»)")
        f.minLetterboxd = nil; f.sort = .letterboxd
        XCTAssertEqual(f.kinds, ["movie", "series"], "ordenar por Letterboxd no quita las series: ordenar no cambia el número")
        XCTAssertFalse(f.letterboxdSort, "con series ordena como «Mejor calificadas»")
        XCTAssertFalse(f.sorts.contains(.letterboxd), "ni se ofrece")
        XCTAssertEqual(dict(f.params(kind: "movie"))["sort_by"], "vote_average.desc")
        f.format = .movie
        XCTAssertTrue(f.letterboxdSort)
        XCTAssertTrue(f.sorts.contains(.letterboxd))
        f.format = .series
        f.minLetterboxd = 3.5
        XCTAssertEqual(f.kinds, ["series"], "con «Series», Letterboxd no cuenta: antes no se buscaba nada")
        XCTAssertFalse(f.usesLetterboxd)
        XCTAssertNil(f.activeLetterboxd, "ni se enseña puesto")
        XCTAssertEqual(f.activeCount, 1, "solo «Series»: ★3.5 no filtra series y no suma al «Filtros · N»")
        XCTAssertEqual(dict(f.params(kind: "series"))["sort_by"], "vote_average.desc", "ordena como «Mejor calificadas»")
        let back = try JSONDecoder().decode(AdvancedFilter.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(back.minLetterboxd, 3.5)
        XCTAssertEqual(back.sort, .letterboxd)
    }

    /// Regla: agregar un género nunca agranda lo que sale (Fer, 13 dic 2026: «pones un filtro más… y te dan más resultados»).
    func testAgregarUnGeneroNuncaAgranda() {
        let slugs = Tmdb.filterGenres.map(\.slug)
        for a in slugs { for b in slugs where b != a {
            var one = AdvancedFilter(); one.genres = [a]
            var two = one; two.genres.insert(b)
            XCTAssertTrue(Set(two.kinds).isSubset(of: Set(one.kinds)), "\(a)+\(b) enciende un tipo que \(a) solo no tenía")
            for kind in two.kinds {
                let g1 = dict(one.params(kind: kind))["with_genres"] ?? ""
                let g2 = dict(two.params(kind: kind))["with_genres"] ?? ""
                XCTAssertFalse(g2.contains("|"), "los géneros se piden todos, no cualquiera")
                XCTAssertTrue(Set(g1.split(separator: ",")).isSubset(of: Set(g2.split(separator: ","))), "\(a)+\(b) en \(kind)")
            }
        } }
    }
}

/// La ficha de una serie trae lo que dura un capítulo (TMDB no manda `runtime` en series).
final class TmdbSeriesRuntimeTests: XCTestCase {
    func testLaSerieTraeLaDuracionDelCapitulo() async throws {
        let http = FakeHTTP()
        let tmdb = Tmdb(http: http, key: "K")
        http.prefix["https://api.themoviedb.org/3/tv/7?"] = ["id": 7, "name": "Una", "external_ids": ["imdb_id": "tt7"], "episode_run_time": .array([.int(48)])]
        http.prefix["https://api.themoviedb.org/3/tv/8?"] = ["id": 8, "name": "Otra", "external_ids": ["imdb_id": "tt8"], "episode_run_time": .array([]), "last_episode_to_air": ["runtime": 22]]
        let a = try await tmdb.details(kind: "series", tmdbID: 7)
        let b = try await tmdb.details(kind: "series", tmdbID: 8)
        XCTAssertEqual(a.runtime, 48)
        XCTAssertEqual(b.runtime, 22, "si no hay, la del último capítulo")
    }
}
