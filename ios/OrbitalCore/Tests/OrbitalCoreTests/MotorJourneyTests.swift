import XCTest
@testable import OrbitalCore

final class MotorJourneyTests: XCTestCase {
    func row(_ i: Int, kind: String = "movie", year: Int = 2000) -> Suggestion {
        Suggestion(kind: kind, imdb: "tt\(i)", title: "Film \(i)", year: year, poster: "p", wide: "w", reason: .recommended)
    }
    var labels: [Motor.Theme] {
        [Motor.Theme(id: "a", es: "a", en: "a", ids: ["tt1", "tt2", "tt3", "tt8"]),
         Motor.Theme(id: "b", es: "b", en: "b", ids: ["tt1", "tt4"])]
    }
    func testFullJourney() throws {
        let rows = (1...8).map { row($0) }
        var j = Motor.Journey(items: rows, labels: labels, year: 2026, turn: 4, affinity: ["tt1"])
        XCTAssertEqual(j.scene?.focus, "tt1")
        XCTAssertEqual(j.scene?.topic, "a")
        XCTAssertEqual(j.scene, Motor.Journey(items: rows.reversed(), labels: labels, year: 2026, turn: 4, affinity: ["tt1"]).scene)
        j.toggleFinalist()
        let before = j.scene
        let choices = j.branches()
        XCTAssertEqual(Set(choices.map(\.topic)).count, 2)
        XCTAssertEqual(Set(choices.map(\.imdb)).count, 2)
        XCTAssertEqual(before?.ids.count, Motor.Journey.sceneLimit)
        j.follow(try XCTUnwrap(choices.first))
        XCTAssertFalse(j.branches().contains { $0.imdb == "tt1" })
        j.back()
        XCTAssertEqual(before, j.scene)
        j.skip()
        XCTAssertFalse(j.scene?.ids.contains("tt1") == true)
        XCTAssertFalse(j.branches().contains { $0.imdb == "tt1" })
        j.undo()
        XCTAssertEqual(before, j.scene)
        j.reshuffle()
        XCTAssertNotEqual(before?.topic, j.scene?.topic)
        XCTAssertEqual(j.finalists, ["tt1"])
        for i in 0..<Motor.Journey.sceneLimit { j.select(i); if j.scene?.focus != "tt1" { j.toggleFinalist() } }
        XCTAssertEqual(j.finalists.count, 3)
        let kept = Array(j.finalists.dropFirst())
        let current = j.scene
        j.removeFinalist("tt1")
        XCTAssertEqual(j.finalists, kept)
        XCTAssertEqual(j.scene, current)
    }
    func testFollowingAnIdeaOnlyAddsUnseenTitlesFromItsTheme() throws {
        let themes = [Motor.Theme(id: "a", es: "", en: "", ids: ["tt1", "tt2", "tt3", "tt8"]),
                      Motor.Theme(id: "b", es: "", en: "", ids: ["tt1", "tt4", "tt5", "tt6", "tt7"])]
        let titles = (1...8).map { row($0) }
        let initial = (0..<40).lazy.map { turn in
            Motor.Journey(items: titles, labels: themes, year: 2026, turn: turn, affinity: ["tt1"])
        }.first { $0.scene?.topic == "a" }
        var journey = try XCTUnwrap(initial)
        let first = try XCTUnwrap(journey.scene)
        let path = try XCTUnwrap(journey.branches().first { $0.topic == "b" })
        journey.follow(path)
        let next = try XCTUnwrap(journey.scene)
        XCTAssertEqual(next.focus, path.imdb)
        XCTAssertEqual(Set(next.ids), ["tt4", "tt5", "tt6", "tt7"])
        journey.back()
        XCTAssertEqual(journey.scene, first)
    }

    func testEligibilityAndInsufficientData() {
        var watching = row(8); watching.reason = .watching
        var missing = row(9); missing.wide = ""
        var dup = row(2); dup.imdb = "movie:tt2"
        let rows = [row(1), row(2), dup, row(3, kind: "series"), row(4, year: 2031), row(5), watching, missing]
        let j = Motor.Journey(items: rows, labels: labels, year: 2026, turn: 2, kind: "movie", excluded: ["video:tt5"])
        XCTAssertEqual(Set(j.titles.keys), ["tt1", "tt2"])
        XCTAssertNil(j.scene)
        XCTAssertTrue(j.branches().isEmpty)
    }

    func testMixVisitsNewTopicsBeforeRepeating() throws {
        let rows = (1...9).map { row($0) }
        let tags = (0..<3).map { i in
            Motor.Theme(id: String(i), es: "", en: "", ids: rows[(i*3)..<(i*3+3)].map(\.imdb))
        }
        var j = Motor.Journey(items: rows, labels: tags, year: 2026, turn: 4)
        var seen = Set<String>()
        for _ in 0..<3 {
            XCTAssertTrue(seen.insert(try XCTUnwrap(j.scene?.topic)).inserted)
            j.reshuffle()
        }
    }

    func testRepeatExposureRenewsExpiredAttributionButKeepsSaves() {
        let signals = JourneySignals()
        signals.show(["tt1", "tt2"], topic: "Original", at: 100)
        signals.save("tt2", add: true, at: 101)
        signals.show(["tt1", "tt2"], topic: "Nuevo", at: 2000)
        signals.open("tt1", at: 2010)
        signals.save("tt1", add: true, at: 2011)
        signals.record(ProgressEvent(kind: "movie", metaID: "tt1", videoID: "tt1", originalTitle: "",
                                     position: 600, duration: 4000, watched: 600, at: 2610), stopped: false)
        let summary = signals.summary(at: 2610)
        XCTAssertEqual(summary.opened, 1)
        XCTAssertEqual(summary.saved, 2)
        XCTAssertEqual(summary.interests, ["Nuevo"])
        XCTAssertEqual(summary.firstPlayDelay, 10)
    }

    func testOnlyActualPlayingTimeCounts() {
        let signals = JourneySignals()
        signals.show(["tt1", "tt2"], topic: "Señales", at: 100)
        var e = ProgressEvent(kind: "movie", metaID: "tt1", videoID: "tt1", originalTitle: "", position: 3700,
                              duration: 4000, watched: 10, at: 150)
        signals.record(e, stopped: true)
        XCTAssertEqual(signals.summary(at: 150).started, 0)
        signals.open("tt1", at: 120)
        signals.save("tt1", add: true, at: 125)
        signals.record(e, stopped: true)
        let initial = signals.summary(at: 150)
        XCTAssertEqual(initial.sustained, 0)
        XCTAssertEqual(initial.earlyStops, 1)
        XCTAssertEqual(initial.savedThenPlayed, 1)
        e.at = 750; e.watched = 590; e.channel = true
        signals.record(e, stopped: true)
        XCTAssertEqual(signals.summary(at: 750).sustained, 0)
        e.channel = false
        signals.record(e, stopped: false)
        XCTAssertEqual(signals.summary(at: 750).interests, ["Señales"])
        XCTAssertEqual(signals.summary(at: 8 * Motor.day).exposed, 0)
        signals.reset()
        XCTAssertEqual(signals.summary(at: 750).opened, 0)
    }
}
