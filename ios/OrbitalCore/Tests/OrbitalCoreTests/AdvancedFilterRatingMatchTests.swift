import XCTest
@testable import OrbitalCore

/// Calificación con los dos puntajes (Fer, 15 dic 2026: «que tenga un puntaje arriba de esto en los dos servicios o en
/// cualquiera de los dos»): «Las dos» pide que pase en el público y en Letterboxd; «Cualquiera», que pase en uno.
final class AdvancedFilterRatingMatchTests: XCTestCase {
    private func rating(_ f: AdvancedFilter, _ kind: String) -> String? {
        Dictionary(f.params(kind: kind), uniquingKeysWith: { $1 })["vote_average.gte"]
    }
    private func movie(tmdb: Double?, letterboxd: Double?) -> Suggestion {
        var s = Suggestion(kind: "movie", imdb: "tt1", title: "Una", poster: "p", wide: "w", reason: .popular)
        s.tmdbRating = tmdb; s.letterboxdRating = letterboxd
        return s
    }

    func testDeEntradaPideLasDos() {
        var f = AdvancedFilter()
        XCTAssertEqual(f.ratingMatch, .all)
        f.minRating = 7; f.minLetterboxd = 4
        XCTAssertFalse(f.ratingEither)
        XCTAssertEqual(f.kinds, ["movie"], "Letterboxd no califica series")
        XCTAssertFalse(f.passesRatings(movie(tmdb: 8, letterboxd: 3.5)))
        XCTAssertTrue(f.passesRatings(movie(tmdb: 8, letterboxd: 4.1)))
    }

    func testCualquieraBastaUno() {
        var f = AdvancedFilter()
        f.minRating = 7; f.minLetterboxd = 4; f.ratingMatch = .any
        XCTAssertTrue(f.ratingEither)
        XCTAssertTrue(f.passesRatings(movie(tmdb: 7.2, letterboxd: 3.1)), "pasa por el público")
        XCTAssertTrue(f.passesRatings(movie(tmdb: 6.4, letterboxd: 4.2)), "pasa por los cinéfilos")
        XCTAssertFalse(f.passesRatings(movie(tmdb: 6.4, letterboxd: 3.1)))
        // Se pide el piso más bajo de los dos (lo que podría pasar por cualquiera); las series entran por el público.
        XCTAssertEqual(rating(f, "movie"), "\(min(7, AdvancedFilter.tmdbFloor(letterboxd: 4)))")
        XCTAssertEqual(f.kinds, ["movie", "series"])
        XCTAssertEqual(rating(f, "series"), "7.0")
    }

    func testConUnoSoloNoCambiaNada() {
        var f = AdvancedFilter()
        f.minLetterboxd = 4; f.ratingMatch = .any
        XCTAssertFalse(f.ratingEither)
        XCTAssertEqual(f.kinds, ["movie"])
        XCTAssertFalse(f.passesRatings(movie(tmdb: 9, letterboxd: 3)))
    }

    func testSeGuarda() throws {
        var f = AdvancedFilter()
        f.ratingMatch = .any
        let back = try JSONDecoder().decode(AdvancedFilter.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(back.ratingMatch, .any)
    }
}
