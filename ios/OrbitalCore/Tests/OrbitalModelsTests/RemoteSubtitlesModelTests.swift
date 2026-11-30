import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// «Buscar más subtítulos» desde el control (SB1-A · SB2-B · SB3-A, 30 nov 2026): lo que hace la hoja con lo que contesta la TV.
@MainActor
final class RemoteSubtitlesModelTests: XCTestCase {
    let url = "https://tv.example/api/companion/subtitles"

    func make(_ http: FakeHTTP, capabilities: Set<String>? = ["subtitle_choices"]) -> RemoteSubtitlesModel {
        let book = TVContractBook()
        var remote = OrbitalRemote(http: http, address: "tv.example", token: "x")
        remote.contracts = book
        if let capabilities { book.record(TVContract(api: 1, capabilities: capabilities), for: remote.base) }
        return RemoteSubtitlesModel(remote: { remote })
    }

    func fixture(_ name: String) throws -> JSON { try XCTUnwrap(Fixtures.json("contract/\(name).json")["response"]) }

    func testOpeningTheSheetBringsTheList() async throws {
        let http = FakeHTTP()
        http.json[url] = try fixture("companion_subtitles")
        let model = make(http)
        await model.load()
        XCTAssertEqual(model.list?.mine.count, 4)
        XCTAssertFalse(model.unavailable)
        XCTAssertFalse(model.loading)
    }

    func testPuttingOneSaysItWhenTheTVCouldNot() async throws {
        let http = FakeHTTP()
        http.json[url] = ["detail": "No pude bajar ese subtítulo (¿sin internet?)"]
        http.statuses[url] = 409
        let model = make(http)
        let ok = await model.apply("u:1")
        XCTAssertFalse(ok)
        XCTAssertEqual(model.problem, "No pude bajar ese subtítulo (¿sin internet?)", "lo que dice la TV, tal cual")
        XCTAssertNil(model.applying, "el renglón deja de decir «Poniendo…»")
    }

    func testWhilePuttingOneTheRestWaits() async throws {
        let http = FakeHTTP()
        http.json[url] = try fixture("companion_subtitles_apply")
        http.delays[url] = 300
        let model = make(http)
        async let first = model.apply("u:0ed77bd7f995")
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(model.applying, "u:0ed77bd7f995")
        XCTAssertTrue(model.busy)
        let second = await model.apply("u:6cee1ffc7c85")
        XCTAssertFalse(second, "no se piden dos a la vez")
        _ = await first
        XCTAssertEqual(http.calls.count, 1)
    }

    func testAnOldTVKeepsTheTracksOfAlways() async throws {
        let http = FakeHTTP()
        let model = make(http, capabilities: ["now_playing"])
        await model.load()
        XCTAssertTrue(model.unavailable)
        XCTAssertTrue(http.calls.isEmpty, "nada viajó a la TV")
        // En vivo o sin video, la TV contesta 409: también las pistas de siempre.
        let live = FakeHTTP()
        live.json[url] = ["detail": "No hay un video abierto"]
        live.statuses[url] = 409
        let m2 = make(live)
        await m2.load()
        XCTAssertTrue(m2.unavailable)
    }

    func testAdjustTimeAndThisOneDidNotWork() async throws {
        let http = FakeHTTP()
        http.json[url] = try fixture("companion_subtitles_delay")
        let model = make(http)
        await model.delay(0.5)
        XCTAssertEqual(model.list?.delayLabel, "0,5 s después")
        http.json[url] = try fixture("companion_subtitles_reject_no_more")
        await model.reject()
        XCTAssertEqual(model.list?.message, "No hay más en español")
        let sent = http.bodies(url).compactMap { JSON.parse($0)?["action"]?.string }
        XCTAssertEqual(sent, ["delay", "reject"])
    }
}
