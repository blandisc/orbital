import XCTest
@testable import OrbitalCore

/// LR-A y ME-A (7 dic 2026): Descubre y los momentos de Inicio dan exactamente lo mismo que la TV
/// (`orbital/foryou/rotation.py`), con la batería común `tests/fixtures/motor/descubre.json` y `momento.json`.
final class MotorRotationFixtureTests: XCTestCase {
    func cases(_ name: String) throws -> [(String, JSON, JSON)] {
        try XCTUnwrap(Fixtures.json("motor/\(name).json")["cases"]?.array).map {
            ($0["name"]?.string ?? "", $0["input"] ?? .null, $0["expected"] ?? .null)
        }
    }

    func records(_ j: JSON?) -> [String: [Double]] {
        (j?.object ?? [:]).mapValues { ($0.array ?? []).map { $0.doubleValue ?? 0 } }
    }

    func testDescubre() throws {
        for (name, i, e) in try cases("descubre") {
            let t = i["turn"]
            let got = Motor.pickLists((i["ids"]?.array ?? []).compactMap(\.string), turn: t?["number"]?.intValue ?? 0,
                                      turnStart: t?["start"]?.doubleValue ?? 0, previousStart: t?["previous_start"]?.doubleValue ?? 0,
                                      records: records(i["records"]))
            XCTAssertEqual(got, (e.array ?? []).compactMap(\.string), name)
        }
    }

    func momentTitles(_ j: JSON?) -> [MomentTitle] {
        (j?.array ?? []).map { MomentTitle(imdb: $0["imdb"]?.string, title: $0["title"]?.string ?? "", year: $0["year"]?.intValue,
                                           image: $0["image"]?.string, hero: $0["hero"]?.string) }
    }

    func testMomento() throws {
        for (name, i, e) in try cases("momento") {
            let t = i["turn"]
            switch i["fn"]?.string ?? "pick_moment" {
            case "director_of":
                let watched = (i["watched"]?.array ?? []).map { ($0["title"]?.string ?? "", ($0["directors"]?.array ?? []).compactMap(\.string)) }
                let got = Motor.directorOf(watched.map { (title: $0.0, directors: $0.1) })
                XCTAssertEqual(got?.director, e["director"]?.string, name)
                XCTAssertEqual(got?.because, e["because"]?.string, name)
                XCTAssertEqual(got?.seen, e["seen"]?.intValue, name)
            case "decade_of":
                let d = Motor.decade(birthYear: i["birth_year"]?.intValue)
                XCTAssertEqual(d, e["decade"]?.intValue, name)
                XCTAssertEqual(d.map(Motor.decadeLabel), e["label"]?.string, name)
            case "sunday_afternoon":
                XCTAssertEqual(Motor.sundayAfternoon(day: t?["day"]?.intValue ?? 0, slot: t?["slot"]?.string ?? ""), e.bool, name)
            case "eligible_moments":
                let got = Motor.eligibleMoments(director: i["director"]?.bool ?? false, sightSoundLeft: i["sight_sound_left"]?.intValue ?? 0,
                                                decade: i["decade"]?.bool ?? false, cahiers: i["cahiers"]?.bool ?? false,
                                                day: t?["day"]?.intValue ?? 0, slot: t?["slot"]?.string ?? "",
                                                extra: (i["extra"]?.array ?? []).compactMap(\.string))
                XCTAssertEqual(got, (e.array ?? []).compactMap(\.string), name)
            case "moment_fits":
                XCTAssertEqual(Motor.momentFits(momentTitles(i["titles"]), watched: Set((i["watched"]?.array ?? []).compactMap(\.string))), e.bool, name)
            case "moment_items":
                let start = t?["start"]?.doubleValue ?? 0
                let got = Motor.momentItems(momentTitles(i["titles"]), watched: Set((i["watched"]?.array ?? []).compactMap(\.string)),
                                            turn: t?["number"]?.intValue ?? 0, fatigue: Motor.fatigueMap(records(i["impressions"]), turnStart: start))
                XCTAssertEqual(got.map(\.motorID), (e.array ?? []).compactMap(\.string), name)
            default:
                let got = Motor.pickMoment((i["candidates"]?.array ?? []).compactMap(\.string), turn: t?["number"]?.intValue ?? 0,
                                           turnStart: t?["start"]?.doubleValue ?? 0, previousStart: t?["previous_start"]?.doubleValue ?? 0,
                                           records: records(i["records"]))
                XCTAssertEqual(got, e.string, name)
            }
        }
    }

    func testDescubreNuncaRepiteElTurnoAnterior() {
        let ids = (0..<8).map { "l\($0)" }
        var seen = Set<String>()
        for turn in 62000..<62400 {
            let now = Motor.turnSlice(ids, turn: turn, count: 2)
            XCTAssertTrue(Set(now).isDisjoint(with: Motor.turnSlice(ids, turn: turn - 1, count: 2)))
            seen.formUnion(now)
        }
        XCTAssertEqual(seen, Set(ids))
    }

    /// OE-A: Explorar nunca repite una película; las de temporada rotan por turno (`explorar-sin-repetir.json`).
    func testExplorarSinRepetir() throws {
        let all = try cases("explorar-sin-repetir")
        XCTAssertFalse(all.isEmpty)
        for (name, i, e) in all {
            let t = i["turn"]
            if i["fn"]?.string == "pick_season" {
                let got = Motor.pickSeason((i["ids"]?.array ?? []).compactMap(\.string), turn: t?["number"]?.intValue ?? 0,
                                           turnStart: t?["start"]?.doubleValue ?? 0, previousStart: t?["previous_start"]?.doubleValue ?? 0,
                                           records: records(i["records"]),
                                           filled: i["filled"].map { Set(($0.array ?? []).compactMap(\.string)) })
                XCTAssertEqual(got, (e.array ?? []).compactMap(\.string), name)
                continue
            }
            if i["fn"]?.string == "pick_lists" {
                let got = Motor.pickLists((i["ids"]?.array ?? []).compactMap(\.string), turn: t?["number"]?.intValue ?? 0,
                                          turnStart: t?["start"]?.doubleValue ?? 0, previousStart: t?["previous_start"]?.doubleValue ?? 0,
                                          records: records(i["records"]), count: i["count"]?.intValue ?? Motor.listsPerTurn,
                                          filled: i["filled"].map { Set(($0.array ?? []).compactMap(\.string)) })
                XCTAssertEqual(got, (e.array ?? []).compactMap(\.string), name)
                continue
            }
            let entries = (i["entries"]?.array ?? []).map { (id: $0.array?[0].string ?? "", items: ($0.array?[1].array ?? []).compactMap(\.string)) }
            let got = Motor.explorePicks(entries, watched: Set((i["watched"]?.array ?? []).compactMap(\.string)),
                                         turn: t?["number"]?.intValue ?? 0, fatigue: [:])
            XCTAssertEqual(got, (e.array ?? []).map { ($0.array ?? []).compactMap(\.string) }, name)
            let flat = got.flatMap { $0 }
            XCTAssertEqual(flat.count, Set(flat).count, "\(name): una película repetida en Explorar")
        }
    }
}

