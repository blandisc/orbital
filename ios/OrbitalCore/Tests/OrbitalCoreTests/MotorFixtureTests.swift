import XCTest
@testable import OrbitalCore

/// M-A · la batería compartida del motor fresco (`tests/fixtures/motor/*.json`, la escribe la TV con
/// `tests/test_motor_fixtures.py`): la copia Swift da exactamente lo mismo que `orbital/foryou/motor.py`.
final class MotorFixtureTests: XCTestCase {
    struct Item: MotorTitle {
        let key: String, id: String
        init(_ j: JSON) {
            key = j["key"]?.string ?? ""
            id = Motor.titleID(key: key, metaID: j["meta_id"]?.string, imdb: j["imdb"]?.string)
        }
        var motorID: String { id }
    }

    func cases(_ name: String) throws -> [(String, JSON, JSON)] {
        try XCTUnwrap(Fixtures.json("motor/\(name).json")["cases"]?.array).map {
            ($0["name"]?.string ?? "", $0["input"] ?? .null, $0["expected"] ?? .null)
        }
    }

    static func zone(_ z: JSON?) -> Motor.Zone {
        let changes = (z?["changes"]?.array ?? []).map { ($0.array?[0].doubleValue ?? 0, $0.array?[1].doubleValue ?? 0) }
        return { t in changes.last { t >= $0.0 }?.1 ?? changes.first?.1 ?? 0 }
    }

    func impressions(_ j: JSON?) -> [String: [Double]] {
        (j?.object ?? [:]).mapValues { ($0.array ?? []).map { $0.doubleValue ?? ($0.bool == true ? 1 : 0) } }
    }

    func testTurno() throws {
        for (name, i, e) in try cases("turno") {
            let t = try XCTUnwrap(i["t"]?.doubleValue), zone = Self.zone(i["zone"])
            XCTAssertEqual(zone(t), i["utc_offset"]?.doubleValue, name)
            let turn = Motor.turn(of: t, zone: zone)
            XCTAssertEqual(Motor.dayNumber(t, offset: i["utc_offset"]?.doubleValue ?? 0), e["day_number"]?.intValue, name)
            XCTAssertEqual(turn.day, e["turn_day"]?.intValue, name)
            XCTAssertEqual(turn.slot, e["slot"]?.string, name)
            XCTAssertEqual(turn.number, e["turn"]?.intValue, name)
            XCTAssertEqual(turn.start, e["turn_start"]?.doubleValue, name)
            XCTAssertEqual(turn.ends, e["turn_ends"]?.doubleValue, name)
        }
    }

    func testSemilla() throws {
        for (name, i, e) in try cases("semilla") {
            let related = Set((i["with_related"]?.array ?? []).compactMap(\.string))
            let used = (i["used"]?.object ?? [:]).compactMapValues(\.intValue)
            let seed = Motor.pickSeed(i["seeds"]?.array ?? [], imdbOf: { $0["imdb"]?.string }, day: i["day"]?.intValue ?? 0,
                                      used: used, hasRelated: { related.contains($0["imdb"]?.string ?? "") })
            XCTAssertEqual(seed?["imdb"]?.string, e["seed"]?.string, name)
        }
    }

    func testBanda() throws {
        for (name, i, e) in try cases("banda") {
            if let moods = i["moods"]?.array {
                let got = (i["turns"]?.array ?? []).map { Motor.pickMood(moods.compactMap(\.string), turn: $0.intValue ?? 0) }
                XCTAssertEqual(got, (e["moods"]?.array ?? []).map(\.string), name)
                continue
            }
            let fatigue = Motor.fatigueMap(impressions(i["impressions"]), turnStart: i["turn"]?["start"]?.doubleValue ?? 0)
            let got = Motor.bandItems((i["fits"]?.array ?? []).map(Item.init), taken: Set((i["taken"]?.array ?? []).compactMap(\.string)),
                                      turn: i["turn"]?["number"]?.intValue ?? 0, fatigue: fatigue, count: i["count"]?.intValue ?? 0)
            XCTAssertEqual(got.map(\.key), (e["items"]?.array ?? []).compactMap(\.string), name)
        }
    }

    func testMosaico() throws {
        for (name, i, e) in try cases("mosaico") {
            let fatigue = Motor.fatigueMap(impressions(i["impressions"]), turnStart: i["turn"]?["start"]?.doubleValue ?? 0)
            let batches = (i["batches"]?.array ?? []).map { Motor.Batch(top: $0["top"]?.bool ?? false, items: ($0["items"]?.array ?? []).map(Item.init)) }
            let got = Motor.arrangeMosaic(batches, games: (i["games"]?.array ?? []).map(Item.init), turn: i["turn"]?["number"]?.intValue ?? 0,
                                          fatigue: fatigue, watched: Set((i["watched"]?.array ?? []).compactMap(\.string)),
                                          hidden: (i["hidden"]?.array ?? []).compactMap(\.string),
                                          discovery: (i["discovery"]?.array ?? []).map(Item.init),
                                          size: i["size"]?.intValue ?? 96, perSource: i["per_source"]?.intValue ?? 16)
            XCTAssertEqual(got.map(\.key), (e["keys"]?.array ?? []).compactMap(\.string), name)
        }
    }

    /// El hash es el mismo del mazo (MatchDeckModel.hash) y el de la TV: un valor conocido.
    func testHashIsTheDeckHash() {
        XCTAssertEqual(Motor.fnvOrder(20000, "tt1"), 14_233_795_111_171_664_182)
        XCTAssertEqual(Motor.dayNumber(-1, offset: 0), -1)
        XCTAssertEqual(Motor.titleID(key: "game:12"), "game:12")
        XCTAssertEqual(Motor.titleID(key: "video:tt0096697:7:11"), "video:tt0096697:7:11")
        XCTAssertEqual(Motor.titleID(key: "video:tt0096697"), "tt0096697")
    }
}
