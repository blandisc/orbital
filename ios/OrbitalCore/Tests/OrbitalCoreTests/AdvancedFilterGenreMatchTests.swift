import XCTest
@testable import OrbitalCore

/// BA-G (Fer, 14 dic 2026, como en la TV): con varios géneros, «Todos» pide los que los tienen todos (`with_genres` con «,»)
/// y «Cualquiera», los que tienen alguno (con «|»). Un género que no existe en series: con «Todos» no hay series; con
/// «Cualquiera», las series se piden solo con los que sí existen.
final class AdvancedFilterGenreMatchTests: XCTestCase {
    private func genres(_ f: AdvancedFilter, _ kind: String) -> String? {
        Dictionary(f.params(kind: kind), uniquingKeysWith: { $1 })["with_genres"]
    }

    func testDeEntradaSonTodos() {
        var f = AdvancedFilter()
        XCTAssertEqual(f.genreMatch, .all)
        f.genres = ["comedia", "drama"]
        XCTAssertEqual(genres(f, "movie"), "18,35")
        XCTAssertEqual(genres(f, "series"), "18,35")
    }

    func testCualquieraUsaLaBarra() {
        var f = AdvancedFilter()
        f.genres = ["comedia", "drama"]; f.genreMatch = .any
        XCTAssertEqual(genres(f, "movie"), "18|35")
        XCTAssertEqual(genres(f, "series"), "18|35")
        XCTAssertEqual(f.kinds, ["movie", "series"])
    }

    func testUnGeneroSinSeriesConTodosApagaLasSeries() {
        var f = AdvancedFilter()
        f.genres = ["terror", "comedia"]
        XCTAssertEqual(f.kinds, ["movie"], "ninguna serie es de Terror y Comedia a la vez: TMDB no tiene Terror en series")
        f.format = .series
        XCTAssertEqual(f.kinds, [])
        XCTAssertEqual(f.nothing, .seriesGenres(["Terror"]))
    }

    func testUnGeneroSinSeriesConCualquieraPideLasSeriesConLosQueSiExisten() {
        var f = AdvancedFilter()
        f.genres = ["terror", "comedia"]; f.genreMatch = .any
        XCTAssertEqual(f.kinds, ["movie", "series"])
        XCTAssertEqual(genres(f, "movie"), "27|35")
        XCTAssertEqual(genres(f, "series"), "35", "en series solo Comedia: Terror no existe ahí")
        f.format = .series
        XCTAssertEqual(f.kinds, ["series"])
        XCTAssertNil(f.nothing)
    }

    func testConCualquieraYSoloGenerosSinSeriesNoHaySeries() {
        var f = AdvancedFilter()
        f.genres = ["terror", "romance"]; f.genreMatch = .any
        XCTAssertEqual(f.kinds, ["movie"])
        f.format = .series
        XCTAssertEqual(f.kinds, [])
        XCTAssertNotNil(f.nothing)
    }

    /// Regla: con «Cualquiera», agregar un género nunca achica lo que sale (cada uno suma); con «Todos», nunca lo agranda
    /// (`AdvancedFilterTests.testAgregarUnGeneroNuncaAgranda`).
    func testConCualquieraAgregarUnGeneroNuncaAchica() {
        let slugs = Tmdb.filterGenres.map(\.slug)
        for a in slugs { for b in slugs where b != a {
            var one = AdvancedFilter(); one.genreMatch = .any; one.genres = [a]
            var two = one; two.genres.insert(b)
            XCTAssertTrue(Set(one.kinds).isSubset(of: Set(two.kinds)), "\(a)+\(b) apaga un tipo que \(a) solo tenía")
            for kind in one.kinds {
                let g1 = genres(one, kind) ?? "", g2 = genres(two, kind) ?? ""
                XCTAssertFalse(g2.contains(","), "con «Cualquiera» los géneros se piden con «|»")
                XCTAssertTrue(Set(g1.split(separator: "|")).isSubset(of: Set(g2.split(separator: "|"))), "\(a)+\(b) en \(kind)")
            }
        } }
    }

    func testSeGuardaYLoViejoSeLeeComoTodos() throws {
        var f = AdvancedFilter()
        f.genres = ["comedia"]; f.genreMatch = .any
        let back = try JSONDecoder().decode(AdvancedFilter.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(back.genreMatch, .any)
        let old = try JSONDecoder().decode(AdvancedFilter.self, from: Data(#"{"genres":["comedia","drama"]}"#.utf8))
        XCTAssertEqual(old.genreMatch, .all, "lo guardado antes de BA-G sigue pidiendo todos")
    }

    /// GO-B (Fer, 14 dic 2026): los géneros se dicen en el orden en que los marcaste, como la TV; la búsqueda no cambia.
    func testMarcarTerrorYLuegoComediaDiceTerrorPrimero() throws {
        var f = AdvancedFilter()
        f.genres.insert("terror"); f.genres.insert("comedia")
        XCTAssertEqual(f.chosenGenres.map(\.title), ["Terror", "Comedia"])
        XCTAssertEqual(f.rescueTries.map(\.way).prefix(3), [.anyGenre, .dropGenre("terror"), .dropGenre("comedia")])
        var g = AdvancedFilter()
        g.genres.insert("comedia"); g.genres.insert("terror")
        XCTAssertEqual(g.chosenGenres.map(\.slug), ["comedia", "terror"])
        XCTAssertEqual(f.params(kind: "movie").map { "\($0.0)=\($0.1)" }, g.params(kind: "movie").map { "\($0.0)=\($0.1)" }, "a TMDB le da igual el orden")
        f.genres.remove("terror"); f.genres.insert("terror")
        XCTAssertEqual(f.genreOrder, ["comedia", "terror"], "quitar y volver a marcar lo manda al final")
        f.genres.insert("drama")
        let back = try JSONDecoder().decode(AdvancedFilter.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(back.genreOrder, ["comedia", "terror", "drama"], "el orden se guarda")
    }

    /// GO-B llega a todas partes: los «No quiero», los avisos de series y lo que cuenta no depende del orden.
    func testElOrdenLlegaALosAvisosYNoCambiaLaCuenta() throws {
        var f = AdvancedFilter()
        f.format = .series
        f.genres.insert("terror"); f.genres.insert("romance")
        XCTAssertEqual(f.moviesOnlyGenres.map(\.slug), ["terror", "romance"], "el aviso de series, como el encabezado")
        XCTAssertEqual(f.nothing, .seriesGenres(["Terror", "Romance"]))
        f.excluded.insert("drama"); f.excluded.insert("comedia")
        XCTAssertEqual(f.chosenExcluded.map(\.slug), ["drama", "comedia"])
        let back = try JSONDecoder().decode(AdvancedFilter.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(back.excludedOrder, ["drama", "comedia"], "los «No quiero» también guardan su orden")
        var g = AdvancedFilter()
        g.format = .series
        g.genres.insert("romance"); g.genres.insert("terror"); g.excluded.insert("comedia"); g.excluded.insert("drama")
        XCTAssertNotEqual(f, g)
        XCTAssertEqual(f.withCatalogOrder, g.withCatalogOrder, "para contar y buscar, el orden no cuenta")
    }

    /// Los pares de series (Acción y Aventura, Ciencia ficción y Fantasía) también en el orden en que los marcaste: los dos
    /// géneros que pediste, al revés del catálogo (Ciencia ficción antes que Acción), y lo que quitaste en los dos órdenes.
    func testLosParesDeSeriesVanEnElOrdenEnQueLosMarcaste() {
        var f = AdvancedFilter()
        f.format = .series
        f.genres.insert("ciencia-ficcion"); f.genres.insert("accion")
        XCTAssertEqual(f.chosenGenres.map(\.title), ["Ciencia ficción", "Acción"], "lo pedido, como lo marcaste")
        f.excluded.insert("fantasia"); f.excluded.insert("aventura")
        XCTAssertEqual(f.seriesPairs.map(\.wanted), ["Ciencia ficción", "Acción"])
        XCTAssertEqual(f.seriesPairs.map(\.unwanted), ["Fantasía", "Aventura"])
        // Quitando primero Aventura (el orden del catálogo) y pidiendo al revés: manda lo que quitaste, cada uno con su par.
        var g = AdvancedFilter()
        g.format = .series
        g.genres.insert("ciencia-ficcion"); g.genres.insert("accion")
        g.excluded.insert("aventura"); g.excluded.insert("fantasia")
        XCTAssertEqual(g.seriesPairs.map(\.wanted), ["Acción", "Ciencia ficción"])
        XCTAssertEqual(g.seriesPairs.map(\.unwanted), ["Aventura", "Fantasía"])
    }

    /// Una salida que se queda (solo cambió el orden) se lleva el reloj de ahora: la hora de «Que acabe antes de…», el día y
    /// el año (antes se quedaba con los de cuando se contó).
    func testLaSalidaQueSeQuedaLlevaElRelojDeAhora() {
        var old = AdvancedFilter()
        old.genres = ["terror", "comedia"]; old.nowMinute = 600; old.today = "2026-12-13"; old.currentYear = 2025
        let rescue = old.rescueTries[0]
        var now = old
        now.nowMinute = 1_200; now.today = "2026-12-14"; now.currentYear = 2026; now.sort = .votes
        let kept = rescue.keeping(now).filter
        XCTAssertEqual(kept.nowMinute, 1_200)
        XCTAssertEqual(kept.today, "2026-12-14")
        XCTAssertEqual(kept.currentYear, 2026)
        XCTAssertEqual(kept.sort, .votes)
        XCTAssertEqual(kept.genreMatch, .any, "la salida sigue siendo la misma")
    }

    /// La cifra de los resultados (RS-B, revisión del 14 dic 2026): singular o plural en cada caso, «Más de» topado, «Hasta» y
    /// la nota de lo que ya viste pegada a la cifra.
    func testLaCifraDiceSingularPluralMasDeYHasta() {
        XCTAssertEqual(FilterCount(movies: 1).words(upTo: false, beforeWatched: false).key, "%@ título")
        XCTAssertEqual(FilterCount(movies: 24).words(upTo: false, beforeWatched: false).key, "%@ títulos")
        XCTAssertEqual(FilterCount(movies: 1).words(upTo: true, beforeWatched: false).key, "Hasta %@ título")
        XCTAssertEqual(FilterCount(series: 1758).words(upTo: true, beforeWatched: false).key, "Hasta %@ títulos")
        let big = FilterCount(movies: 25_000).words(upTo: true, beforeWatched: true)
        XCTAssertEqual(big.key, "Más de %@ títulos", "topado gana a «hasta»")
        XCTAssertEqual(big.shown, FilterCount.cap)
        XCTAssertTrue(big.beforeWatched)
        XCTAssertEqual(FilterCount(movies: 0).words(upTo: false, beforeWatched: false).key, "%@ títulos")
        XCTAssertFalse(FilterCount().words(upTo: false, beforeWatched: true).beforeWatched, "con cero, sin la nota")
        XCTAssertEqual(FilterCount.Words.beforeWatchedKey, "%@ antes de quitar lo que ya viste", "la cifra va primero y la nota pegada")
    }

    /// Un filtro guardado antes de GO-B (sin el orden) se lee igual, con los géneros en el orden del catálogo.
    func testLoGuardadoSinOrdenSeLeeEnElDelCatalogo() throws {
        let old = try JSONDecoder().decode(AdvancedFilter.self, from: Data(#"{"format":"movie","genres":["terror","comedia"]}"#.utf8))
        XCTAssertEqual(old.genres, ["terror", "comedia"])
        XCTAssertEqual(old.genreOrder, ["comedia", "terror"])
        XCTAssertEqual(old.format, .movie)
        let odd = try JSONDecoder().decode(AdvancedFilter.self, from: Data(#"{"genres":["drama"],"genreOrder":["terror","drama"]}"#.utf8))
        XCTAssertEqual(odd.genreOrder, ["drama"], "un orden que no cuadra con lo marcado no inventa géneros")
    }

    /// En series Fantasía y Ciencia ficción son un solo género de TMDB (10765): se pide una vez, con «Todos» y con «Cualquiera».
    func testEnSeriesFantasiaYCienciaFiccionSePidenUnaVez() {
        for match in AdvancedFilter.GenreMatch.allCases {
            var f = AdvancedFilter(); f.genreMatch = match
            f.genres = ["fantasia", "ciencia-ficcion"]
            XCTAssertEqual(genres(f, "series"), "10765", "\(match)")
            f.genres.insert("drama")
            XCTAssertEqual(genres(f, "series"), match == .any ? "18|10765" : "18,10765", "\(match)")
        }
    }

    /// C7 con cero (como la TV `rescueTries`): primero «Cualquiera» (solo con dos o más en «Todos»), luego cada género, luego
    /// los demás filtros; a lo más cinco. Cada salida cambia solo eso.
    func testConCeroPruebaPrimeroCualquieraLuegoCadaGeneroYLuegoLoDemas() {
        var f = AdvancedFilter()
        f.genres = ["terror", "comedia"]; f.years = 1990...1999; f.fame = .any
        let tries = f.rescueTries
        XCTAssertEqual(tries.map(\.way), [.anyGenre, .dropGenre("comedia"), .dropGenre("terror"), .drop("era")])
        XCTAssertEqual(tries[0].filter.genreMatch, .any)
        XCTAssertEqual(tries[0].filter.genres, f.genres, "«Cualquiera» no quita géneros")
        XCTAssertEqual(tries[1].filter.genres, ["terror"])
        XCTAssertNil(tries[3].filter.years)
        XCTAssertEqual(tries[3].filter.genres, f.genres)
        f.genreMatch = .any
        XCTAssertFalse(f.rescueTries.map(\.way).contains(.anyGenre), "ya en «Cualquiera»")
        XCTAssertEqual(f.rescueTries.map(\.way), [.drop("era")], "con «Cualquiera», quitar un género nunca da más: no gasta lugares")
        f.genres = ["terror"]; f.genreMatch = .all
        XCTAssertFalse(f.rescueTries.map(\.way).contains(.anyGenre), "con un solo género no hay «Cualquiera»")
        f.genres = Set(Tmdb.filterGenres.prefix(8).map(\.slug))
        XCTAssertEqual(f.rescueTries.count, AdvancedFilter.rescueLimit)
    }

    func testElNumeroTopaEnMasDeVeinteMil() {
        XCTAssertEqual(FilterCount.cap, 20_000)
        XCTAssertTrue(FilterCount(movies: 20_001).capped)
        XCTAssertFalse(FilterCount(movies: 20_000, series: 20_000).capped)
    }
}
