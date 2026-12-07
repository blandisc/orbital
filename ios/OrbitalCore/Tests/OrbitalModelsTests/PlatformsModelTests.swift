import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// FR-5 A · Tus plataformas: sin TV se guardan en el iPhone; con TV que dice «platforms», la TV manda (GET/PUT).
@MainActor
final class PlatformsModelTests: XCTestCase {
    let url = "https://tv.example/api/foryou/platforms"

    func make(_ http: FakeHTTP, kv: KeyValueStore, address: String = "tv.example", capabilities: Set<String> = ["platforms"]) -> PlatformsModel {
        let book = TVContractBook()
        var remote = OrbitalRemote(http: http, address: address, token: "x")
        remote.contracts = book
        book.record(TVContract(api: 1, capabilities: capabilities), for: remote.base)
        return PlatformsModel(kv: kv) { remote }
    }

    func testWithoutTVTheyLiveInTheIPhone() async {
        let kv = InMemoryKeyValueStore(), http = FakeHTTP()
        let model = make(http, kv: kv, address: "")
        XCTAssertEqual(model.choices.map(\.brand), ["netflix", "disney", "hbo", "prime", "appletv", "paramount", "crunchyroll"])
        await model.toggle("hbo"); await model.toggle("netflix")
        XCTAssertEqual(model.chosen, ["netflix", "hbo"], "en el orden de la lista")
        XCTAssertEqual(Taste.platforms(kv), ["netflix", "hbo"])
        await model.toggle("hbo")
        XCTAssertEqual(Taste.platforms(kv), ["netflix"])
        await model.clear()
        XCTAssertEqual(Taste.platforms(kv), [])
        XCTAssertTrue(http.calls.isEmpty)
    }

    func testWithTheTVTheTVDecides() async throws {
        let kv = InMemoryKeyValueStore(), http = FakeHTTP()
        Taste.setPlatforms(["prime"], kv)
        http.json[url] = try XCTUnwrap(Fixtures.json("contract/foryou_platforms.json")["response"])
        let model = make(http, kv: kv)
        await model.load()
        XCTAssertEqual(model.chosen, [], "la TV no tiene ninguna")
        XCTAssertEqual(Taste.platforms(kv), [], "y el iPhone se queda con las de la TV")
        http.json[url] = try XCTUnwrap(Fixtures.json("contract/foryou_platforms_put.json")["response"])
        await model.toggle("hbo")
        XCTAssertEqual(JSON.parse(try XCTUnwrap(http.bodies(url).last))?["platforms"]?.array?.compactMap(\.string), ["hbo"])
        XCTAssertEqual(model.chosen, ["netflix", "hbo"], "lo que contesta la TV")
        XCTAssertEqual(Taste.platforms(kv), ["netflix", "hbo"])
    }

    func testAnOlderTVLeavesThemInTheIPhone() async {
        let kv = InMemoryKeyValueStore(), http = FakeHTTP()
        let model = make(http, kv: kv, capabilities: ["foryou"])
        await model.load()
        await model.toggle("disney")
        XCTAssertEqual(Taste.platforms(kv), ["disney"])
        XCTAssertTrue(http.calls.isEmpty)
    }

    func testATVNotYetAskedLeavesThemInTheIPhone() async {
        let kv = InMemoryKeyValueStore(), http = FakeHTTP()
        let model = PlatformsModel(kv: kv) { var r = OrbitalRemote(http: http, address: "tv.example", token: "x"); r.contracts = TVContractBook(); return r }
        await model.toggle("disney")
        XCTAssertEqual(Taste.platforms(kv), ["disney"])
        XCTAssertTrue(http.calls.isEmpty)
    }

    func testWhenTheTVSaysNoNothingChanges() async {
        let kv = InMemoryKeyValueStore(), http = FakeHTTP()
        http.statuses[url] = 422
        let model = make(http, kv: kv)
        await model.toggle("disney")
        XCTAssertEqual(model.chosen, [])
        XCTAssertTrue(model.problem)
        XCTAssertEqual(Taste.platforms(kv), [])
    }

    /// Contesta cada PUT con lo que le mandaron; el primero tarda (una red lenta) y llega después del segundo.
    final class SlowFirstPut: HTTPClient, @unchecked Sendable {
        var puts = 0
        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            puts += 1
            if puts == 1 { try await Task.sleep(for: .milliseconds(300)) }
            let sent = JSON.parse(request.body ?? Data())?["platforms"] ?? .array([])
            return HTTPResponse(status: 200, data: JSON.object(["platforms": sent, "choices": .array([])]).serialized())
        }
    }

    /// Tres toques seguidos con la TV: la respuesta vieja que llega tarde no desmarca lo que marcaste después (7 dic 2026).
    /// Y «Quitar todas» quita las palomitas al instante, sin esperar a la TV.
    func testALateAnswerNeverUndoesTheLastTap() async throws {
        let kv = InMemoryKeyValueStore(), http = SlowFirstPut()
        let book = TVContractBook()
        var remote = OrbitalRemote(http: http, address: "tv.example", token: "x")
        remote.contracts = book
        book.record(TVContract(api: 1, capabilities: ["platforms"]), for: remote.base)
        let model = PlatformsModel(kv: kv) { remote }
        let first = Task { await model.toggle("netflix") }
        await Task.yield()
        await model.toggle("hbo")
        await first.value
        XCTAssertEqual(model.chosen, ["netflix", "hbo"])
        XCTAssertEqual(Taste.platforms(kv), ["netflix", "hbo"])
        let clearing = Task { await model.clear() }
        await Task.yield()
        XCTAssertEqual(model.chosen, [], "las palomitas se van antes de que conteste la TV")
        await clearing.value
        XCTAssertEqual(model.chosen, [])
    }
}
