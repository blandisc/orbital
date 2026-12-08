import XCTest
@testable import OrbitalCore

/// El logo de metahub dice el nombre en inglés: junto a un nombre que ya llegó traducido (TMDB en tu idioma, el Top 10 de tu
/// país, la saga) solo va si dice lo mismo (7 dic 2026: «The Lord of the Rings» junto a «El Señor de los Anillos»).
final class TranslatedTitleLogoTests: XCTestCase {
    private func details(title: String, english: String?) -> TmdbDetails {
        TmdbDetails(kind: "movie", tmdbID: 120, imdb: "tt0120737", title: title, year: 2001, overview: "",
                    runtime: nil, seasons: nil, episodes: nil, poster: nil, backdrop: nil, englishTitle: english)
    }

    func testTranslatedTmdbTitleGoesWithoutTheEnglishLogo() {
        let row = TmdbRow(kind: "movie", id: 120)
        let lotr = ForYou.suggestion(details(title: "El Señor de los Anillos: La Comunidad del Anillo",
                                             english: "The Lord of the Rings: The Fellowship of the Ring"), row: row, reason: .recommended)
        XCTAssertNil(lotr?.logo, "el logo en inglés no va junto al nombre en español")
        XCTAssertNil(ForYou.suggestion(details(title: "Amélie", english: nil), row: row, reason: .recommended)?.logo, "sin saber qué dice, nombre en letra")
        XCTAssertNotNil(ForYou.suggestion(details(title: "Oppenheimer", english: "Oppenheimer"), row: row, reason: .recommended)?.logo)
    }

    func testEnglishTitleOnlyForEnglishOriginals() throws {
        let en = try XCTUnwrap(JSON.parse(Data(#"{"original_language":"en","original_title":"The Lord of the Rings"}"#.utf8)))
        let ja = try XCTUnwrap(JSON.parse(Data(#"{"original_language":"ja","original_title":"千と千尋の神隠し"}"#.utf8)))
        XCTAssertEqual(Tmdb.englishTitle(en), "The Lord of the Rings")
        XCTAssertNil(Tmdb.englishTitle(ja))
    }

    /// Ninguna fila con nombre traducido pone el logo de metahub a ciegas (Top 10, fichas de TMDB).
    func testNoBlindLogoNextToTranslatedNames() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let suggestions = try String(contentsOf: root.appendingPathComponent("Sources/OrbitalCore/ForYou+Suggestions.swift"), encoding: .utf8)
        XCTAssertFalse(suggestions.contains("logo: String(format: metahubLogo"), "una fila de TMDB llega traducida: el logo pasa por `says:`")
        let foryou = try String(contentsOf: root.appendingPathComponent("Sources/OrbitalCore/ForYou.swift"), encoding: .utf8)
        let chart = try XCTUnwrap(foryou.range(of: "func chartSuggestion")).upperBound
        XCTAssertFalse(foryou[chart...].prefix(600).contains("metahubLogo"), "el Top 10 trae el nombre de tu país: sin logo en inglés")
    }

    /// Con el nombre traducido (o una obra que no es en inglés, como el anime): el logo de TMDB en tu idioma o sin texto.
    func testTranslatedTitleUsesTheLocalLogo() {
        let row = TmdbRow(kind: "movie", id: 120)
        var lotr = details(title: "El Señor de los Anillos", english: "The Lord of the Rings")
        lotr.localLogo = "https://image.tmdb.org/t/p/w500/es.png"
        XCTAssertEqual(ForYou.suggestion(lotr, row: row, reason: .recommended)?.logo, "https://image.tmdb.org/t/p/w500/es.png")
        var anime = details(title: "El viaje de Chihiro", english: nil)
        anime.localLogo = "https://image.tmdb.org/t/p/w500/null.png"
        XCTAssertEqual(ForYou.suggestion(anime, row: row, reason: .recommended)?.logo, "https://image.tmdb.org/t/p/w500/null.png")
        var oppen = details(title: "Oppenheimer", english: "Oppenheimer")
        oppen.localLogo = "https://image.tmdb.org/t/p/w500/es.png"
        XCTAssertEqual(ForYou.suggestion(oppen, row: row, reason: .recommended)?.logo, Artwork.logoURL(metaID: "tt0120737"))
    }

    func testLocalLogoPicksYourLanguageThenTextless() throws {
        let all = #"{"images":{"logos":[{"file_path":"/en.png","iso_639_1":"en","vote_average":9},{"file_path":"/null.png","iso_639_1":null,"vote_average":5},{"file_path":"/es.png","iso_639_1":"es","vote_average":3}]}}"#
        let noEs = #"{"images":{"logos":[{"file_path":"/en.png","iso_639_1":"en"},{"file_path":"/null.png","iso_639_1":null}]}}"#
        let onlyEn = #"{"images":{"logos":[{"file_path":"/en.png","iso_639_1":"en"}]}}"#
        XCTAssertEqual(Tmdb.localLogo(try XCTUnwrap(JSON.parse(Data(all.utf8))), language: "es-MX"), Tmdb.image(.string("/es.png")))
        XCTAssertEqual(Tmdb.localLogo(try XCTUnwrap(JSON.parse(Data(noEs.utf8))), language: "es-MX"), Tmdb.image(.string("/null.png")))
        XCTAssertNil(Tmdb.localLogo(try XCTUnwrap(JSON.parse(Data(onlyEn.utf8))), language: "es-MX"))
    }
}
