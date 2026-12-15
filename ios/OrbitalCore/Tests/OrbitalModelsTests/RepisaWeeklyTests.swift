import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// «Esta semana»: la tabla llega y se guarda un día, las listas escritas salen al instante, las de MDBList cuando llegan, la
/// que no llega no deja una tarjeta vacía y sin red se usa la última tabla.
@MainActor
final class RepisaWeeklyTests: XCTestCase {
    let table = ExploreTable(rotate: 4, lists: [
        ExploreList(id: "escrita", title: "Escrita", about: "x", items: [.init(id: "tt0096697:2:3", kind: "episode", title: "La casita del horror I", year: 1990)]),
        ExploreList(id: "famosa", title: "Famosa", about: "x", mdblist: "u/famosa"),
        ExploreList(id: "perdida", title: "Perdida", about: "x", mdblist: "u/perdida"),
    ])

    func stock(_ rig: ServicesRig) throws {
        rig.http.json[ExploreTable.url.absoluteString] = try XCTUnwrap(JSON.parse(JSONEncoder().encode(table)))
        rig.http.json["https://mdblist.com/lists/u/famosa/json"] = [["title": "Uno", "imdb_id": "tt1", "mediatype": "movie", "release_year": 2001]]
    }

    /// «Hoy» a medias no queda como fresco: si la segunda vuelta falla, se enseña la primera y la próxima carga la vuelve a
    /// pedir (antes quedaba un día con 3 títulos; revisión 4 del 14 dic 2026).
    func testHoyAMediasNoQuedaFresco() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        var f = AdvancedFilter(); f.years = 2000...2010; f.format = .movie
        let mood = ExploreTable(rotate: 4, lists: [], recipes: [ExploreRecipe(id: "\(ExploreTable.moodPrefix)risa", title: "Risa", about: "x", filter: f)])
        rig.http.json[ExploreTable.url.absoluteString] = try XCTUnwrap(JSON.parse(JSONEncoder().encode(mood)))
        let tmdb = "https://api.themoviedb.org/3"
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1], ["id": 2], ["id": 3]], "total_results": 150, "total_pages": 50]
        for id in 1...3 {
            rig.http.prefix["\(tmdb)/movie/\(id)?"] = ["id": .int(id), "title": .string("Película \(id)"), "imdb_id": .string("tt000000\(id)"), "release_date": "2005-05-01"]
        }
        rig.http.statusesContaining = ["page=2": 500]   // la segunda vuelta no contesta
        let clock = rig.clock
        let model = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        await model.loadWeekly()
        let id = "hoy-\(ExploreTable.moodPrefix)risa"
        XCTAssertEqual(model.collection(id)?.items.count, 3, "la primera vuelta se enseña")
        rig.http.statusesContaining = [:]
        clock.now = clock.now.addingTimeInterval(3600)
        let asked = rig.http.calls.filter { $0.contains("/discover/") }.count
        let again = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        await again.loadWeekly()
        XCTAssertGreaterThan(rig.http.calls.filter { $0.contains("/discover/") }.count, asked, "a medias: se vuelve a pedir")
    }

    /// Un estante de «Hoy» no pide el número (solo los pósters), y si la segunda vuelta contesta sin nada más, lo que hay
    /// es todo: queda fresco (revisión 5 del 14 dic 2026).
    func testHoySinNumeroYCompletoSiNoHayMas() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        var f = AdvancedFilter(); f.years = 2000...2010; f.format = .movie; f.sort = .rating
        let mood = ExploreTable(rotate: 4, lists: [], recipes: [ExploreRecipe(id: "\(ExploreTable.moodPrefix)risa", title: "Risa", about: "x", filter: f)])
        rig.http.json[ExploreTable.url.absoluteString] = try XCTUnwrap(JSON.parse(JSONEncoder().encode(mood)))
        let tmdb = "https://api.themoviedb.org/3"
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1], ["id": 2], ["id": 3]], "total_results": 6, "total_pages": 2]
        for id in 1...3 {
            rig.http.prefix["\(tmdb)/movie/\(id)?"] = ["id": .int(id), "title": .string("Película \(id)"), "imdb_id": .string("tt000000\(id)"), "release_date": "2005-05-01"]
        }
        let clock = rig.clock
        let model = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        await model.loadWeekly()
        let discover = rig.http.calls.filter { $0.contains("/discover/") }
        XCTAssertFalse(discover.isEmpty)
        XCTAssertTrue(discover.allSatisfy { $0.contains("vote_count.gte=300") }, "solo las filas, sin el número: \(discover)")
        clock.now = clock.now.addingTimeInterval(3600)
        let again = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        await again.loadWeekly()
        XCTAssertEqual(rig.http.calls.filter { $0.contains("/discover/") }.count, discover.count, "contestó todo: fresco, no se vuelve a pedir")
    }

    /// Dos búsquedas y la página 2 de una falla: lo que trae la segunda vuelta no es todo (no se acabó ni llegó a lo pedido):
    /// no queda fresco.
    func testHoyConUnaQueFallaNoEsTodo() async throws {
        let rig = try ServicesRig(tmdbKey: "K")
        var f = AdvancedFilter(); f.years = 2000...2010
        let mood = ExploreTable(rotate: 4, lists: [], recipes: [ExploreRecipe(id: "\(ExploreTable.moodPrefix)risa", title: "Risa", about: "x", filter: f)])
        rig.http.json[ExploreTable.url.absoluteString] = try XCTUnwrap(JSON.parse(JSONEncoder().encode(mood)))
        let tmdb = "https://api.themoviedb.org/3"
        rig.http.prefix["\(tmdb)/discover/movie"] = ["results": [["id": 1], ["id": 2], ["id": 3]], "total_results": 6, "total_pages": 2]
        rig.http.prefix["\(tmdb)/discover/tv"] = ["results": [["id": 11], ["id": 12]], "total_results": 4, "total_pages": 2]
        for id in 1...3 {
            rig.http.prefix["\(tmdb)/movie/\(id)?"] = ["id": .int(id), "title": .string("Película \(id)"), "imdb_id": .string("tt000000\(id)"), "release_date": "2005-05-01"]
        }
        for id in 11...12 {
            rig.http.prefix["\(tmdb)/tv/\(id)?"] = ["id": .int(id), "name": .string("Serie \(id)"), "external_ids": ["imdb_id": .string("tt00000\(id)")], "first_air_date": "2005-05-01"]
        }
        rig.http.statusFor = { $0.contains("/discover/tv") && $0.contains("page=2") ? 500 : nil }   // las películas se acaban; las series fallan
        let clock = rig.clock
        let model = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        await model.loadWeekly()
        let id = "hoy-\(ExploreTable.moodPrefix)risa"
        XCTAssertEqual(model.collection(id)?.items.isEmpty, false, "la primera vuelta se enseña")
        rig.http.statusFor = nil
        clock.now = clock.now.addingTimeInterval(3600)
        let asked = rig.http.calls.filter { $0.contains("/discover/") }.count
        let again = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        await again.loadWeekly()
        XCTAssertGreaterThan(rig.http.calls.filter { $0.contains("/discover/") }.count, asked, "faltaba una: se vuelve a pedir")
    }

    func testLaTablaLlegaYCadaListaSaleCuandoTieneTitulos() async throws {
        let rig = try ServicesRig()
        try stock(rig)
        let clock = rig.clock
        let model = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        XCTAssertTrue(model.weekly.isEmpty)
        await model.loadWeekly()
        XCTAssertEqual(model.weekly.map(\.id), ["escrita", "famosa"], "la que no llegó no sale")
        XCTAssertEqual(model.collection("escrita")?.items.first?.episode?.show, "tt0096697")
        XCTAssertEqual(model.collection("famosa")?.items.map(\.imdb), ["tt1"])
        XCTAssertEqual(model.weeklyList("famosa")?.title, "Famosa")
        // Otra sesión, sin red: la tabla y la lista guardadas salen al abrir.
        rig.http.offline = true
        clock.now = clock.now.addingTimeInterval(2 * 86400)
        let again = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        XCTAssertEqual(again.weekly.filter { !$0.items.isEmpty }.map(\.id), ["escrita", "famosa"])
        await again.loadWeekly()
        XCTAssertEqual(again.weekly.map(\.id), ["escrita", "famosa"])
    }

    /// «Esta temporada» no enseña una y luego la cambia por otra: si le toca a una lista que aún no llega, espera (Fer, 15 dic
    /// 2026: salía la Navidad de Los Simpson, escrita en la tabla, y al llegar «Las 100 de Navidad» se quitaba).
    func testEstaTemporadaNoCambiaDeListaAlTerminarDeCargar() async throws {
        let rig = try ServicesRig()
        let season = ExploreTable(rotate: 4, lists: [
            ExploreList(id: "simpsons-navidad", title: "Navidad en Springfield", from: "12-01", to: "01-06",
                        items: [.init(id: "tt0096697:1:1", kind: "episode", title: "Especial de Navidad", year: 1989)]),
            ExploreList(id: "navidad-100", title: "Las 100 de Navidad", from: "12-01", to: "01-06", mdblist: "u/navidad"),
        ])
        rig.http.json[ExploreTable.url.absoluteString] = try XCTUnwrap(JSON.parse(JSONEncoder().encode(season)))
        rig.http.json["https://mdblist.com/lists/u/navidad/json"] = [["title": "Mi pobre angelito", "imdb_id": "tt0099785", "mediatype": "movie", "release_year": 1990]]
        // Un turno de diciembre en que le toca a la que se pide a internet.
        var day = DateComponents(); day.year = 2026; day.month = 12; day.day = 15; day.hour = 9
        var when = try XCTUnwrap(Calendar.current.date(from: day))
        for _ in 0..<12 {
            let t = Motor.turn(of: when.timeIntervalSince1970, zone: Motor.zone())
            let prev = Motor.turn(of: t.start - 1, zone: Motor.zone()).start
            if Motor.pickSeason(["simpsons-navidad", "navidad-100"], turn: t.number, turnStart: t.start, previousStart: prev) == ["navidad-100"] { break }
            when = when.addingTimeInterval(8 * 3600)
        }
        rig.clock.now = when
        let latch = Latch()
        rig.http.holdFor = { url in if url.contains("mdblist") { await latch.wait() } }
        let clock = rig.clock
        let model = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        let loading = Task { await model.loadWeekly() }
        for _ in 0..<100 where !model.seasonLoading || model.weeklyLists.isEmpty { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(model.seasonLoading)
        let during = model.exploreEntries.filter { $0.section == .season }.map(\.id)
        await latch.open()
        await loading.value
        let after = model.exploreEntries.filter { $0.section == .season }.map(\.id)
        XCTAssertEqual(after, ["navidad-100"])
        XCTAssertTrue(during.isEmpty || during == after, "mientras carga no enseña otra que luego se quita: \(during)")
    }

    /// Volver a Explorar al rato no vuelve a leer ni a pedir nada (cada visita congelaba la Mac ~0.2 s, 23 nov 2026); pasados
    /// diez minutos, sí.
    func testVolverAExplorarAlRatoNoVuelveACargar() async throws {
        let rig = try ServicesRig()
        try stock(rig)
        let clock = rig.clock
        let model = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        await model.loadWeekly()
        let asked = rig.http.calls.count
        var changes = 0
        let watch = model.onChange { changes += 1 }
        clock.now = clock.now.addingTimeInterval(RepisaModel.weeklyMaxAge - 60)
        await model.loadWeekly()
        XCTAssertEqual(rig.http.calls.count, asked, "nada a la red")
        XCTAssertEqual(changes, 0, "ni repinta Explorar")
        clock.now = clock.now.addingTimeInterval(120)
        await model.loadWeekly()
        XCTAssertGreaterThan(changes, 0, "ya caducó: se vuelve a armar")
        watch.cancel()
    }

    /// Un capítulo que ya viste (tu avance en Trakt) cuenta como visto en su lista, igual que una película.
    func testLosCapitulosQueYaVisteCuentan() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        try stock(rig)
        rig.http.json["https://api.trakt.tv/shows/tt0096697/progress/watched?hidden=false&specials=false"] =
            ["seasons": [["number": 2, "episodes": [["number": 3, "completed": true]]]]]
        let clock = rig.clock
        let model = RepisaModel(rig.services, watched: { [] }, clock: { clock.now })
        await model.loadWeekly()
        XCTAssertTrue(model.watched.contains("tt0096697:2:3"))
        XCTAssertEqual(model.collection("escrita").map { $0.seen(model.watched) }, 1)
        await model.load()
        XCTAssertTrue(model.watched.contains("tt0096697:2:3"), "al volver a leer lo visto no se pierde")
    }
}
