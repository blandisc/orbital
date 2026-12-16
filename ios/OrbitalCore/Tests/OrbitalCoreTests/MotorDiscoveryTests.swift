import XCTest
@testable import OrbitalCore

final class MotorDiscoveryTests: XCTestCase {
    private func item(_ key: String, kind: String = "movie", runtime: Int? = nil) -> Suggestion {
        Suggestion(kind: kind, imdb: key, title: key, runtime: runtime, poster: "", wide: "", reason: .recommended)
    }

    func testCanonicalCollectionContext() {
        let topics = Motor.collectionTopics(Canon.awards())
        let anchor = "tt15398776"
        XCTAssertTrue(topics[anchor]?.contains("award:oscar") == true)
        var query = Motor.Discovery(topics: topics)
        query.anchor = anchor
        query.context = "award:oscar"
        let choices = Motor.discover([item("tt28607951"), item("tt2543164")], request: query, turn: 2)
        XCTAssertEqual(choices.first?.imdb, "tt28607951")
        XCTAssertEqual(choices.first?.topic, "award:oscar")
    }

    func testSharedRoutes() throws {
        let data = try Fixtures.json("motor/caminos.json")
        let items = try XCTUnwrap(data["items"]?.array).map {
            item($0["key"]?.string ?? "", kind: $0["kind"]?.string ?? "", runtime: $0["runtime"]?.intValue)
        }
        func strings(_ v: JSON?) -> [String] { (v?.array ?? []).compactMap(\.string) }
        for test in try XCTUnwrap(data["cases"]?.array) {
            let input = try XCTUnwrap(test["input"])
            let topics = try XCTUnwrap((input["topics"] ?? data["topics"])?.object)
            var query = Motor.Discovery(topics: topics.mapValues { strings($0) })
            query.anchor = input["anchor"]?.string
            query.context = input["context"]?.string
            query.intent = input["intent"]?.string
            query.kind = input["kind"]?.string
            query.maxMinutes = input["max_minutes"]?.intValue
            query.provider = input["provider"]?.string
            query.affinity = Set(strings(input["affinity"]))
            query.exclude = Set(strings(input["exclude"]))
            query.confirmed = (input["confirmed"]?.object ?? [:]).mapValues { strings($0) }
            let fatigue = (input["fatigue"]?.object ?? [:]).mapValues { $0.intValue ?? 0 }
            let expected = try XCTUnwrap(test["expected"]?.array).map { strings($0) }
            for sample in [items, Array(items.reversed())] {
                let result = Motor.discover(sample, request: query, turn: input["turn"]?.intValue ?? 1, fatigue: fatigue)
                XCTAssertEqual(result.map { [$0.imdb, $0.topic ?? ""] }, expected, test["name"]?.string ?? "")
            }
        }
    }

    func testPilotRoutes() throws {
        let rows = try XCTUnwrap(Fixtures.json("motor/recorrido-piloto.json").array)
        var topics = [String: [String]]()
        var items = [Suggestion]()
        for row in rows {
            let key = try XCTUnwrap(row["key"]?.string)
            items.append(item(key, kind: try XCTUnwrap(row["kind"]?.string)))
            topics[key] = try XCTUnwrap(row["topics"]?.array).compactMap(\.string)
        }
        var query = Motor.Discovery(topics: topics)
        for origin in items {
            query.anchor = origin.imdb
            let paths = Motor.discover(items, request: query, turn: 2)
            XCTAssertEqual(paths.count, 2)
            for path in paths {
                let topic = try XCTUnwrap(path.topic)
                XCTAssertTrue(origin.imdb != path.imdb && topics[origin.imdb]?.contains(topic) == true)
                XCTAssertTrue(topics[path.imdb]?.contains(topic) == true)
            }
        }
        query.anchor = "tt2543164"
        XCTAssertEqual(Motor.discover(items, request: query, turn: 2).map(\.imdb), ["tt6803046", "tt5753856"])
        query.exclude = Set(topics.keys)
        XCTAssertTrue(Motor.discover(items, request: query, turn: 2).isEmpty)
    }

    func testConflictingEvidence() {
        var query = Motor.Discovery(topics: [:])
        query.maxMinutes = 90
        XCTAssertTrue(Motor.discover([item("tt1", runtime: 80), item("movie:tt1", runtime: 120)], request: query, turn: 0).isEmpty)
        query.maxMinutes = nil
        XCTAssertTrue(Motor.discover([item("tt1"), item("tt1", kind: "series")], request: query, turn: 0).isEmpty)
    }

    func testAliasesBeforeLimits() {
        let keys = ["video:tt1", "movie:tt1", "tt2"]
        let picks = Motor.explorePicks([("a", keys)], watched: [], turn: 1, fatigue: ["tt2": 2])
        XCTAssertEqual(picks, [["video:tt1", "tt2"]])
        let batch = Motor.Batch(top: false, items: keys.map { item($0) })
        let wall = Motor.arrangeMosaic([batch], games: [], turn: 1, fatigue: ["tt2": 2], perSource: 2)
        XCTAssertEqual(wall.map(\.imdb), ["video:tt1", "tt2"])
    }

    func testDiscoveryRespectsTheTopLimit() {
        let rows = (0..<192).map { item("tt\($0)") }
        let batches = stride(from: 0, to: 192, by: 16).map { start in
            Motor.Batch(top: start < 64, items: Array(rows[start..<(start + 16)]))
        }
        let tops = Array(rows.prefix(64))
        let wall = Motor.arrangeMosaic(batches, games: [], turn: 1, fatigue: [:], discovery: tops)
        XCTAssertEqual(Set(wall.map(\.imdb)).count, 96)
        XCTAssertEqual(wall.filter { tops.contains($0) }.count, 28)
    }
}
