import XCTest
@testable import OrbitalModels

/// EN6 (LU-1, 3 dic 2026): la saga en mosaico sale solo si ya viste una y faltan 1 o 2 de las estrenadas.
final class SagaTests: XCTestCase {
    private func part(_ n: Int, watched: Bool, year: Int = 2020) -> SagaPart { SagaPart(imdb: "tt\(n)", title: "Parte \(n)", year: year, watched: watched) }

    func testShowsWhenOneOrTwoAreMissing() {
        let saga = Saga.pick(name: "Dune", parts: [part(1, watched: true), part(2, watched: false)], thisYear: 2026)
        XCTAssertEqual(saga?.next.imdb, "tt2")
        XCTAssertEqual(saga?.watchedCount, 1)
        XCTAssertEqual(saga?.total, 2)
        XCTAssertNotNil(Saga.pick(name: "X", parts: [part(1, watched: true), part(2, watched: false), part(3, watched: false)], thisYear: 2026))
    }

    func testHiddenWhenNothingSeenAllSeenOrThreeMissing() {
        XCTAssertNil(Saga.pick(name: "X", parts: [part(1, watched: false), part(2, watched: false)], thisYear: 2026))
        XCTAssertNil(Saga.pick(name: "X", parts: [part(1, watched: true), part(2, watched: true)], thisYear: 2026))
        XCTAssertNil(Saga.pick(name: "X", parts: [part(1, watched: true)] + (2...4).map { part($0, watched: false) }, thisYear: 2026))
    }

    func testUnreleasedPartsDoNotCount() {
        let saga = Saga.pick(name: "X", parts: [part(1, watched: true), part(2, watched: false), part(3, watched: false, year: 2028)], thisYear: 2026)
        XCTAssertEqual(saga?.total, 2)
        XCTAssertEqual(saga?.next.imdb, "tt2")
    }

    /// SG-A (7 dic 2026): las frases de la TV. «Te quedaste en la primera» solo si la única vista es la primera (Dune: si
    /// viste la segunda, «Te faltan 2»).
    func testThePhraseMatchesTheTV() {
        let first = Saga(name: "D", parts: [part(1, watched: true), part(2, watched: false), part(3, watched: false)], next: part(2, watched: false))
        XCTAssertEqual(first.phrase, .stoppedAtFirst)
        let second = Saga(name: "D", parts: [part(1, watched: false), part(2, watched: true), part(3, watched: false)], next: part(1, watched: false))
        XCTAssertEqual(second.phrase, .left(2))
        let one = Saga(name: "D", parts: [part(1, watched: true), part(2, watched: true), part(3, watched: false)], next: part(3, watched: false))
        XCTAssertEqual(one.phrase, .oneLeft)
    }

    func testUnderEachPosterOnlyItsOwnNameWithoutYear() {
        XCTAssertEqual(Saga.partName("Dune: Parte Dos", saga: "Dune - Colección"), "Parte Dos")
        XCTAssertEqual(Saga.partName("Dune", saga: "Dune - Colección"), "Dune")
        XCTAssertEqual(Saga.partName("Beetlejuice Beetlejuice (2024)", saga: "Beetlejuice - Colección"), "Beetlejuice")
        XCTAssertEqual(Saga.partName("Matrix Reloaded", saga: "Matrix"), "Reloaded")
    }
}
