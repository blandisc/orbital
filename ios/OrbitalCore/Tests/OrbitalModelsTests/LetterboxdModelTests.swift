import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Letterboxd en el iPhone: conectar con tu usuario lee tu diario y lo cruza con su IMDb (por TMDB), un usuario que no existe
/// se dice, lo que solo está en Letterboxd se ofrece pasar a Trakt (con el día y tus estrellas) y desconectar lo olvida todo.
@MainActor
final class LetterboxdModelTests: XCTestCase {
    /// 30 nov 2026: lo importado vive en los cachés; si iOS los vació, ya no dice «importado» con «Tus reseñas» vacío.
    func testIfIOSEmptiedTheCachesItNoLongerSaysImported() throws {
        let rig = try ServicesRig()
        rig.services.kv.set(LetterboxdModel.importedKey, data: try JSONEncoder().encode(Date()))
        let model = LetterboxdModel(rig.services)
        XCTAssertFalse(model.connected, "sin lo importado, Ajustes ofrece importarlo otra vez")
        XCTAssertNil(rig.services.kv.data(LetterboxdModel.importedKey))
    }

    let rss = """
    <rss><channel><item> <title>The Invite, 2026 - ★★★★</title> <link>https://letterboxd.com/fer/film/the-invite-2026/</link>
    <guid isPermaLink="false">letterboxd-review-1</guid> <letterboxd:watchedDate>2026-11-01</letterboxd:watchedDate>
    <letterboxd:rewatch>No</letterboxd:rewatch> <letterboxd:filmTitle>The Invite</letterboxd:filmTitle> <letterboxd:filmYear>2026</letterboxd:filmYear>
    <letterboxd:memberRating>4.0</letterboxd:memberRating> <letterboxd:memberLike>Yes</letterboxd:memberLike> <tmdb:movieId>950028</tmdb:movieId>
    <description><![CDATA[ <p><img src="x"/></p> <p>Una cena que se tuerce.</p> ]]></description> </item></channel></rss>
    """

    func testConectarLeeTuDiarioYLoCruzaConIMDb() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID", tmdbKey: "K")
        rig.http.raw["https://letterboxd.com/fer/rss/"] = Data(rss.utf8)
        rig.http.prefix["https://api.themoviedb.org/3/movie/950028?"] = ["id": 950028, "title": "The Invite", "imdb_id": "tt31000001", "release_date": "2026-10-01"]
        let model = LetterboxdModel(rig.services)
        XCTAssertFalse(model.connected)
        let problem = await model.connect(" @Fer ")
        XCTAssertNil(problem)
        XCTAssertEqual(model.user, "fer")
        let entry = try XCTUnwrap(model.reviews.first)
        XCTAssertEqual(entry.imdb, "tt31000001")
        XCTAssertEqual(entry.review, "Una cena que se tuerce.")
        XCTAssertEqual(model.entry(imdb: "tt31000001")?.rating, 4)
        XCTAssertEqual(model.averageRating, 4)
        XCTAssertEqual(LetterboxdModel(rig.services).entries.count, 1, "queda guardado en el iPhone")

        // Lo que Trakt no tiene: al historial con su día y con sus estrellas (8 de 10).
        XCTAssertEqual(model.missingInTrakt(watched: ["tt31000001"]).count, 0)
        let missing = model.missingInTrakt(watched: [])
        // Trakt sin contestar «lo que ya viste»: no se manda nada (antes mandaba todo el diario otra vez).
        let offline = await model.passToTrakt(missing)
        XCTAssertNil(offline)
        XCTAssertTrue(rig.http.bodies("https://api.trakt.tv/sync/history").isEmpty)
        rig.http.json["https://api.trakt.tv/sync/watched/movies"] = []
        rig.http.json["https://api.trakt.tv/sync/watched/shows?extended=full"] = []
        rig.http.json["https://api.trakt.tv/sync/history"] = ["added": ["movies": 1]]
        rig.http.json["https://api.trakt.tv/sync/ratings"] = ["added": ["movies": 1]]
        let passed = await model.passToTrakt(missing)
        XCTAssertEqual(passed, 1)
        let history = try XCTUnwrap(JSON.parse(try XCTUnwrap(rig.http.bodies("https://api.trakt.tv/sync/history").last)))
        XCTAssertEqual(history["movies"]?.array?.first?["ids"]?["imdb"]?.string, "tt31000001")
        XCTAssertEqual(history["movies"]?.array?.first?["watched_at"]?.string?.prefix(10), "2026-11-01")
        let rating = try XCTUnwrap(JSON.parse(try XCTUnwrap(rig.http.bodies("https://api.trakt.tv/sync/ratings").last)))
        XCTAssertEqual(rating["movies"]?.array?.first?["rating"]?.intValue, 8)

        model.disconnect()
        XCTAssertFalse(model.connected)
        XCTAssertTrue(LetterboxdModel(rig.services).entries.isEmpty)
    }

    func testUnUsuarioQueNoExisteSeDice() async throws {
        let rig = try ServicesRig()
        rig.http.statuses["https://letterboxd.com/nadie/rss/"] = 404
        let model = LetterboxdModel(rig.services)
        let problem = await model.connect("nadie")
        XCTAssertEqual(problem, "No encontré ese usuario en Letterboxd")
        XCTAssertNil(model.user)
        let blank = await model.connect("dos palabras")
        XCTAssertNotNil(blank)
    }

    /// La pantalla vuelve a empezar su tarea mientras se busca la película de una reseña nueva: la búsqueda no se cancela y
    /// la reseña queda con su película (30 nov 2026).
    func testCancelarAQuienLeyoNoDejaLaResenaSinPelicula() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID", tmdbKey: "K")
        rig.http.raw["https://letterboxd.com/fer/rss/"] = Data(rss.utf8)
        rig.http.prefix["https://api.themoviedb.org/3/movie/950028?"] = ["id": 950028, "title": "The Invite", "imdb_id": "tt31000001", "release_date": "2026-10-01"]
        let probe = LetterboxdModel(rig.services)
        _ = await probe.connect("fer")
        let tmdbURL = try XCTUnwrap(rig.http.calls.first { $0.hasPrefix("https://api.themoviedb.org/3/movie/950028?") })
        probe.disconnect()
        rig.http.delays[tmdbURL] = 300
        let model = LetterboxdModel(rig.services)
        let reading = Task { _ = await model.connect("fer") }
        for _ in 0..<100 where rig.http.calls.filter({ $0 == tmdbURL }).count < 2 { try await Task.sleep(nanoseconds: 5_000_000) }
        reading.cancel()
        await reading.value
        XCTAssertEqual(model.reviews.first?.imdb, "tt31000001")
    }

    /// Desconectas mientras llega tu diario: no vuelve a llenarse ni a guardarse.
    func testDesconectarMientrasLlegaElDiarioNoLoRegresa() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID", tmdbKey: "K")
        rig.http.raw["https://letterboxd.com/fer/rss/"] = Data(rss.utf8)
        rig.http.prefix["https://api.themoviedb.org/3/movie/950028?"] = ["id": 950028, "title": "The Invite", "imdb_id": "tt31000001", "release_date": "2026-10-01"]
        let model = LetterboxdModel(rig.services)
        _ = await model.connect("fer")
        rig.http.delays["https://letterboxd.com/fer/rss/"] = 300
        let reading = Task { await model.load(force: true) }
        try await Task.sleep(nanoseconds: 50_000_000)
        model.disconnect()
        await reading.value
        XCTAssertTrue(model.entries.isEmpty)
        XCTAssertTrue(LetterboxdModel(rig.services).entries.isEmpty, "ni guardado para la próxima vez")
    }
}

