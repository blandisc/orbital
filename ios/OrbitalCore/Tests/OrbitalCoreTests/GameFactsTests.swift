@testable import OrbitalCore
import XCTest

/// La ficha de un juego en el iPhone trae lo mismo que la de la TV (pulido de Juegos, 1 dic 2026: Fernando vio las fichas
/// «sin metadata»). La TV lo manda en `/api/companion/games` (`tests/test_companion_games_fast.py`).
final class GameFactsTests: XCTestCase {
    func testReadsWhatTheGameIsAbout() throws {
        let json = JSON.parse(Data(#"{"games":[{"id":"a","title":"Pokemon - Esmeralda","system":"gba","description":"Una aventura en Hoenn.","year":"2004-09-16","genres":["Rol","","Aventura"],"developer":"Game Freak","players":"1"},{"id":"b","title":"Viejo","system":"gba"}]}"#.utf8))
        let games = OrbitalRemote.parseGames(json, base: nil)
        let emerald = try XCTUnwrap(games.first)
        XCTAssertEqual(emerald.about, "Una aventura en Hoenn.")
        XCTAssertEqual(emerald.year, 2004)
        XCTAssertEqual(emerald.genres, ["Rol", "Aventura"])
        XCTAssertEqual(emerald.developer, "Game Freak")
        XCTAssertEqual(emerald.players, "1")
        let old = try XCTUnwrap(games.last)
        XCTAssertNil(old.about, "una TV de antes no manda ficha")
        XCTAssertNil(old.year)
        XCTAssertEqual(old.genres, [])
    }

    /// La ficha de los juegos sigue el idioma de fichas del iPhone (Fernando, 3 dic 2026: «si elijo inglés, la ficha de los
    /// juegos en inglés»): la lista se pide con `?lang=`; sin idioma (o una TV de antes, que no lo conoce), como siempre.
    func testAsksForTheGamesInTheMetadataLanguage() async throws {
        let http = FakeHTTP()
        http.json["https://tv.example/api/companion/games?lang=en"] = ["games": [["id": "a", "title": "A", "system": "gba", "genres": ["Role-Playing"]]]]
        http.json["https://tv.example/api/companion/games"] = ["games": [["id": "a", "title": "A", "system": "gba", "genres": ["Rol"]]]]
        var remote = OrbitalRemote(http: http, address: "tv.example", token: "secreto")
        remote.metadataLanguage = "en-US"
        let english = try await remote.games()?.first?.genres
        XCTAssertEqual(english, ["Role-Playing"])
        remote.metadataLanguage = nil
        let asTheTV = try await remote.games()?.first?.genres
        XCTAssertEqual(asTheTV, ["Rol"])
        XCTAssertEqual(http.calls, ["https://tv.example/api/companion/games?lang=en", "https://tv.example/api/companion/games"])
    }

    /// La portada y el fondo se piden a su tamaño (la TV guarda la reducción); el logo, entero.
    func testAsksForTheArtAtTheSizeItIsSeen() throws {
        let json = JSON.parse(Data(#"{"games":[{"id":"a","title":"A","system":"gba","hero":true,"logo":true}]}"#.utf8))
        let game = try XCTUnwrap(OrbitalRemote.parseGames(json, base: URL(string: "https://tv.example:8711")).first)
        XCTAssertTrue(game.cover?.absoluteString.hasSuffix("kind=cover&w=1000") == true)
        XCTAssertTrue(game.hero?.absoluteString.hasSuffix("kind=hero&w=1920") == true)
        XCTAssertTrue(game.logo?.absoluteString.hasSuffix("kind=logo") == true)
    }
}
