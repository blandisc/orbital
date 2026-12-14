import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Buscar sin esperas de más (Fer, 13 dic 2026: «mejorar el tiempo de carga de los pósters en búsqueda muchísimo»): lo ya
/// buscado sale al instante aunque cierres la app, la fama de un título no se vuelve a preguntar, y la que llega tarde no
/// mueve lo que ya ves.
@MainActor
final class SearchSpeedTests: XCTestCase {
    func rig(tmdbKey: String = "") throws -> ServicesRig {
        let rig = try ServicesRig(tmdbKey: tmdbKey)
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
        SearchMemory.persistDelay = 1_000_000
        defer { SearchMemory.persistDelay = 2_000_000_000 }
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

    /// Con «Series» elegido, lo de arriba es lo que ves: las primeras series no se mueven aunque haya películas antes.
    func testLaFamaTardiaRespetaLoQueVesConElTipo() {
        func r(_ id: String, _ kind: String) -> SearchModel.Result { .init(kind: kind, metaID: id, title: id, originalTitle: id, poster: nil, year: "") }
        let now = [r("m1", "movie"), r("m2", "movie"), r("s1", "series"), r("s2", "series"), r("s3", "series")]
        let later = SearchModel.reordered(now, by: ["s3", "s2", "s1", "m2", "m1"], keepingFirst: 2, kind: "series")
        let series = later.filter { $0.kind == "series" }.map(\.metaID)
        XCTAssertEqual(Array(series.prefix(2)), ["s1", "s2"], "las dos series de arriba, quietas")
    }

    /// Lo de otro alfabeto sigue al final al reordenar.
    func testLaFamaTardiaDejaAlFinalLoDeOtroAlfabeto() {
        func r(_ id: String, _ title: String) -> SearchModel.Result { .init(kind: "movie", metaID: id, title: title, originalTitle: title, poster: nil, year: "") }
        let now = [r("a", "Star"), r("b", "スター"), r("c", "Stars")]
        let later = SearchModel.reordered(now, by: ["b", "c", "a"], keepingFirst: 1)
        XCTAssertEqual(later.map(\.metaID), ["a", "c", "b"])
    }

    /// Lo guardado sale con su fondo en «Mejor resultado» (antes, al volver a buscarlo, salía sin fondo).
    func testLoGuardadoSaleConFondo() async throws {
        SearchMemory.persistDelay = 1_000_000
        defer { SearchMemory.persistDelay = 2_000_000_000 }
        let rig = try rig(tmdbKey: "K")
        rig.http.prefix["https://api.themoviedb.org/3/find/"] = ["movie_results": [["backdrop_path": "/b.jpg"]], "tv_results": []]
        let model = SearchModel(rig.services)
        await model.search("star")
        let top = try XCTUnwrap(model.results.first)
        await model.search("")
        try await Task.sleep(nanoseconds: 50_000_000)   // se escribe (la espera de escribir, acortada)
        let other = SearchModel(rig.services)   // otra vez la app: lo guardado, sin fondos decididos
        let cinemeta = rig.http.calls.filter { $0.contains("cinemeta") }.count
        await other.search("star")
        XCTAssertEqual(rig.http.calls.filter { $0.contains("cinemeta") }.count, cinemeta, "salió de lo guardado, sin Cinemeta")
        for _ in 0..<100 where other.art[top.metaID] == nil { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertNotNil(other.art[top.metaID], "el fondo del mejor resultado se pide también en lo guardado")
    }

    /// «Borrar búsquedas recientes» borra también lo guardado de esas búsquedas.
    func testBorrarRecientesBorraLoGuardado() async throws {
        SearchMemory.persistDelay = 1_000_000
        defer { SearchMemory.persistDelay = 2_000_000_000 }
        let rig = try rig()
        let model = SearchModel(rig.services)
        await model.search("star")
        XCTAssertTrue(model.isRemembered("star"))
        model.clearRecent()
        XCTAssertFalse(model.isRemembered("star"))
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertFalse(SearchModel(rig.services).isRemembered("star"), "tampoco al volver a abrir")
    }

    /// Lo guardado vence al día, también si la app sigue abierta; la fama de uno de este año, al día; la de otros, a la semana.
    func testLoGuardadoVence() {
        var now = Date()
        let memory = SearchMemory(store: CacheStore(directory: nil, legacy: InMemoryKeyValueStore()), legacy: InMemoryKeyValueStore(), clock: { now })
        memory.remember([.init(kind: "movie", metaID: "tt1", title: "A", originalTitle: "A", poster: nil, year: "")], for: "k")
        memory.rememberFame(["tt1": 5, "tt2": 7], recent: ["tt2"])
        XCTAssertNotNil(memory.results("k"))
        now += SearchMemory.ttl + 1
        XCTAssertNil(memory.results("k"), "vence en memoria")
        XCTAssertNil(memory.fame("tt2"), "la de este año, un día")
        XCTAssertEqual(memory.fame("tt1"), 5, "la de otros, siete días")
    }

    /// Cada búsqueda guarda unos 40 resultados, y no más de 40 búsquedas.
    func testLoGuardadoTieneTope() {
        let memory = SearchMemory(store: CacheStore(directory: nil, legacy: InMemoryKeyValueStore()), legacy: InMemoryKeyValueStore())
        let many = (0..<100).map { SearchModel.Result(kind: "movie", metaID: "tt\($0)", title: "A", originalTitle: "A", poster: nil, year: "") }
        for i in 0..<50 { memory.remember(many, for: "q\(i)") }
        XCTAssertEqual(memory.results("q49")?.count, SearchMemory.perSearch)
        XCTAssertNil(memory.results("q0"), "la más vieja ya no")
    }

    /// Con otra sesión de Trakt, lo guardado de la anterior no sale.
    func testOtraSesionDeTraktNoVeLoGuardado() async throws {
        let rig = try ServicesRig(traktClientID: "CID")
        for q in ["star"] {
            rig.http.json["https://v3-cinemeta.strem.io/catalog/movie/top/search=\(q).json"] = ["metas": [["id": "tt11", "name": "Star", "poster": "https://images.metahub.space/poster/medium/tt11/img"]]]
            rig.http.json["https://v3-cinemeta.strem.io/catalog/series/top/search=\(q).json"] = ["metas": []]
        }
        rig.http.prefix["https://api.trakt.tv/search/"] = .array([])
        let model = SearchModel(rig.services)
        await model.search("star")
        XCTAssertTrue(model.isRemembered("star"))
        rig.secrets.set(SecretKey.traktTokens, #"{"access_token":"AT","refresh_token":"RT","expires_at":1760086400}"#)
        XCTAssertEqual(rig.services.trakt?.linked, true)
        XCTAssertFalse(model.isRemembered("star"), "la llave lleva la sesión de Trakt")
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

    /// Al teclear en ráfaga encima de búsquedas guardadas se espera (no parpadea); con la letra que llega después de una pausa,
    /// al borrar o al tocar una reciente, lo guardado sale sin esperar. Lo no buscado siempre espera (no una búsqueda por letra).
    func testAlEscribirSobreLoGuardadoSoloEsperaLaRafaga() {
        let burst = SearchModel.typingBurst
        XCTAssertTrue(SearchModel.waits(deleting: false, remembered: true, sinceLastKey: burst / 2), "en ráfaga: se espera")
        XCTAssertFalse(SearchModel.waits(deleting: false, remembered: true, sinceLastKey: burst), "tras una pausa: al instante")
        XCTAssertFalse(SearchModel.waits(deleting: false, remembered: true, sinceLastKey: .infinity), "de golpe (una reciente): al instante")
        XCTAssertFalse(SearchModel.waits(deleting: true, remembered: true, sinceLastKey: 0), "borrando: al instante")
        XCTAssertTrue(SearchModel.waits(deleting: true, remembered: false, sinceLastKey: 1), "borrando hacia algo no buscado: se espera")
        XCTAssertTrue(SearchModel.waits(deleting: false, remembered: false, sinceLastKey: 1), "lo no buscado: se espera")
    }

    /// Si otra búsqueda cancela el reloj del fondo, se queda el de metahub (antes se quedaba sin fondo).
    func testElFondoCanceladoSeVuelveAPedir() async throws {
        SearchModel.artWait = 5_000_000_000
        defer { SearchModel.artWait = 450_000_000 }
        let rig = try rig(tmdbKey: "K")
        rig.http.prefix["https://api.themoviedb.org/3/find/"] = ["movie_results": [["backdrop_path": "/b.jpg"]], "tv_results": []]
        rig.http.prefixDelays["https://api.themoviedb.org/3/find/"] = 1000
        let model = SearchModel(rig.services)
        let first = Task { await model.search("star") }
        while !rig.http.calls.contains(where: { $0.contains("/find/") }) { await Task.yield() }   // el fondo ya se pidió
        await model.search("x")   // otra búsqueda: se cancela el fondo de la anterior
        await first.value
        XCTAssertFalse(model.art.values.contains(""), "cancelado no es «vencido»: no se pone el de metahub para quitarlo luego")
        // Al volver a buscarlo, el fondo cancelado se vuelve a pedir (antes se quedaba con el de metahub para siempre).
        rig.http.prefixDelays = [:]
        let asked = rig.http.calls.filter { $0.contains("/find/") }.count
        await model.search("star")
        for _ in 0..<1000 where rig.http.calls.filter({ $0.contains("/find/") }).count == asked { await Task.yield() }
        XCTAssertGreaterThan(rig.http.calls.filter { $0.contains("/find/") }.count, asked, "se volvió a pedir")
    }

    /// Escribir letra por letra con el mismo título arriba: su fondo nunca pasa de uno a ninguno (antes: metahub → nada →
    /// TMDB, el parpadeo de «Mejor resultado»; revisión 4 del 14 dic 2026).
    func testElFondoNoParpadeaAlEscribir() async throws {
        SearchModel.artWait = 1_500_000_000
        defer { SearchModel.artWait = 450_000_000 }
        let rig = try rig(tmdbKey: "K")
        for kind in ["movie", "series"] {
            rig.http.json["https://v3-cinemeta.strem.io/catalog/\(kind)/top/search=sta.json"] = rig.http.json["https://v3-cinemeta.strem.io/catalog/\(kind)/top/search=star.json"]
        }
        rig.http.prefix["https://api.themoviedb.org/3/find/"] = ["movie_results": [["backdrop_path": "/b.jpg"]], "tv_results": []]
        rig.http.prefixDelays["https://api.themoviedb.org/3/find/"] = 2500
        let model = SearchModel(rig.services)
        var history: [String: [String?]] = [:]
        func note() {
            for id in Set(history.keys).union(model.art.keys) where history[id]?.last ?? nil != model.art[id] || history[id] == nil {
                history[id, default: []].append(model.art[id])
            }
        }
        let watch = model.onChange { note() }
        // Más rápido que `artWait`: cada letra cancela los fondos de la anterior (ahí salía el de metahub y luego se quitaba).
        for q in ["sta", "star", "stars", "star"] {
            await model.search(q)
            for _ in 0..<20 { await Task.yield(); note() }
        }
        for _ in 0..<200 { try await Task.sleep(nanoseconds: 10_000_000); note() }
        watch.cancel()
        history = history.mapValues { Array($0.drop { $0 == nil }) }   // antes de su primer fondo no cuenta
        XCTAssertFalse(history.isEmpty, "hubo fondos")
        for (id, seen) in history {
            let values = seen.compactMap { $0 }
            XCTAssertEqual(values.count, seen.count, "\(id) pasó de un fondo a ninguno: \(seen)")
            XCTAssertLessThanOrEqual(Set(values).count, 1, "\(id) cambió de fondo: \(seen)")
        }
    }

    /// Un resultado sin IMDb (TMDB no lo busca) lleva el de metahub ya: la portada no se queda esperando.
    func testSinIMDbElFondoSeDecideYa() async throws {
        let rig = try rig(tmdbKey: "K")
        rig.http.json["https://v3-cinemeta.strem.io/catalog/movie/top/search=kit.json"] = ["metas": [["id": "kitsu:1", "name": "Kit", "poster": "https://x/p.jpg"]]]
        rig.http.json["https://v3-cinemeta.strem.io/catalog/series/top/search=kit.json"] = ["metas": []]
        let model = SearchModel(rig.services)
        await model.search("kit")
        XCTAssertEqual(model.results.first?.metaID, "kitsu:1")
        XCTAssertEqual(model.art["kitsu:1"], "", "decidido: el de metahub")
    }

    /// «Borrar búsquedas recientes» detiene el «buscando…» de la que iba en camino.
    func testBorrarRecientesYaNoBusca() async throws {
        let rig = try rig()
        rig.http.prefixDelays["https://v3-cinemeta.strem.io/catalog/"] = 300
        let model = SearchModel(rig.services)
        let going = Task { await model.search("star") }
        while !model.isSearching { await Task.yield() }
        model.clearRecent()
        XCTAssertFalse(model.isSearching, "ya no busca")
        await going.value
        XCTAssertFalse(model.isSearching)
    }

    /// Las fichas de fama de una búsqueda vieja se cancelan: lo que espera la fama termina en cuanto llega otra búsqueda.
    func testLaFamaViejaSeCancela() async throws {
        let rig = try rig()
        rig.http.delays["https://v3-cinemeta.strem.io/meta/series/tt20.json"] = 5000
        let holder = RaceHolder()
        let start = Date()
        let waiting = Task { await SearchModel.fame(of: [(kind: "series", id: "tt20")], cinemeta: rig.services.cinemeta, limit: 5_000_000_000, race: { holder.race = $0 }) }
        while holder.race == nil { await Task.yield() }
        holder.race?.cancel()
        _ = await waiting.value
        XCTAssertLessThan(Date().timeIntervalSince(start), 1, "no esperó los 5 s")
    }

    /// «Borrar búsquedas recientes» mientras una búsqueda va en camino: al llegar, ya no se guarda.
    func testBorrarConUnaBusquedaEnCamino() async throws {
        SearchMemory.persistDelay = 1_000_000
        defer { SearchMemory.persistDelay = 2_000_000_000 }
        let rig = try rig()
        rig.http.prefixDelays["https://v3-cinemeta.strem.io/catalog/"] = 100
        let model = SearchModel(rig.services)
        let going = Task { await model.search("star") }
        while !rig.http.calls.contains(where: { $0.contains("/catalog/") }) { await Task.yield() }
        model.clearRecent()
        await going.value
        XCTAssertFalse(model.isRemembered("star"), "lo que llegó después de borrar no se guardó")
    }
}

@MainActor private final class RaceHolder { var race: FameRace? }
