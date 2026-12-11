import XCTest
@testable import OrbitalModels
import OrbitalCore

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

    /// La que falta se estrena en unos días: aún no cuenta (va en «Llega pronto»), aunque sea de este año (11 dic 2026).
    func testAPartComingOutThisMonthIsNotTheNextOne() {
        var soon = part(3, watched: false, year: 2026); soon.release = "2026-12-18"
        var out = part(2, watched: true, year: 2026); out.release = "2026-03-01"
        XCTAssertNil(Saga.pick(name: "F", parts: [part(1, watched: true), out, soon], thisYear: 2026, today: "2026-12-11"))
        XCTAssertEqual(Saga.pick(name: "F", parts: [part(1, watched: true), out, soon], thisYear: 2026, today: "2026-12-18")?.next.imdb, soon.imdb)
    }

    /// La saga que regresa tras descansar vuelve a durar sus días: la racha empieza otra vez (11 dic 2026).
    func testASagaBackFromRestGetsItsDaysAgain() {
        let impressions = MotorImpressions(kv: InMemoryKeyValueStore())
        let day = 86_400.0, start = 1_800_000_000.0
        for t in stride(from: 0.0, through: 3 * day, by: day / 3) { impressions.shown("saga", ids: ["tt7"], at: start + t, turnStart: start + t, day: Int((start + t) / day)) }
        XCTAssertTrue(Motor.sagaTired(impressions.record("tt7"), now: start + 3 * day + 1), "tres días en pantalla sin abrirla: cansa")
        let back = start + 11 * day   // ocho días sin salir
        XCTAssertFalse(Motor.sagaTired(impressions.record("tt7"), now: back), "tras descansar, sale")
        impressions.shown("saga", ids: ["tt7"], at: back, turnStart: back, day: Int(back / day))
        XCTAssertFalse(Motor.sagaTired(impressions.record("tt7"), now: back + day / 3), "y no se cansa en el siguiente turno")
    }
}
