import XCTest
@testable import OrbitalCore

/// El motor fresco conectado en el iPhone: impresiones sin TV, el `motor` de /api/foryou, los huecos del Top 10 (T10-1 B) y
/// que una serie de una fila no se tome por capítulo (f291f820 de la TV).
final class MotorWiringTests: XCTestCase {
    func testImpressionsTireTheNextTurnAndLotsAreIdempotent() {
        let kv = InMemoryKeyValueStore(), memory = MotorImpressions(kv: kv)
        let turn = Motor.turn(of: 1_796_605_200, zone: { _ in -21600 })
        memory.shown("band", ids: ["video:tt1", "tt2", "game:3"], at: turn.start + 60, turnStart: turn.start, day: 20794)
        memory.shown("mosaic", ids: ["tt1"], at: turn.start + 120, turnStart: turn.start, day: 20794)
        // Dentro del mismo turno no cambia nada; en el siguiente, cansa.
        XCTAssertEqual(memory.fatigue(turnStart: turn.start), [:])
        XCTAssertEqual(memory.fatigue(turnStart: turn.ends), ["tt1": 2, "tt2": 2, "game:3": 2])
        // Un solo lote (la misma hora), con su id; entregado se olvida, y reintentar con el mismo id no duplica en la TV.
        let lots = memory.pendingLots
        XCTAssertEqual(lots.count, 1)
        XCTAssertEqual(lots[0].shown["band"], ["game:3", "tt1", "tt2"])
        XCTAssertEqual(lots[0].json["id"]?.string, lots[0].id)
        XCTAssertEqual(MotorImpressions(kv: kv).pendingLots, lots)   // sobrevive a cerrar la app
        memory.delivered([lots[0].id])
        XCTAssertTrue(memory.pendingLots.isEmpty)
    }

    func testConsoleMotorIsReadAsTheTVSendsIt() throws {
        let json = try XCTUnwrap(JSON.parse(Data("""
        {"because": {"seed": "tt0903747", "seeds_used": {"tt0903747": 20427}}, "day_number": 20427,
         "turn": {"day": 20427, "ends": 1765018800.0, "number": 61283, "slot": "noche", "start": 1764982800.0}}
        """.utf8)))
        let m = try XCTUnwrap(ConsoleMotor(json))
        XCTAssertEqual(m.turn, Motor.Turn(day: 20427, slot: "noche", number: 61283, start: 1_764_982_800, ends: 1_765_018_800))
        XCTAssertEqual(m.seed, "tt0903747")
        XCTAssertEqual(m.seedsUsed, ["tt0903747": 20427])
        XCTAssertNil(ConsoleMotor(nil))
    }

    /// La TV le pone video_id «tt…:1:1» a toda serie; solo es capítulo si trae «episode» (como «Sigue T3 E5»).
    func testASeriesInARowIsNotAnEpisode() throws {
        let series = try XCTUnwrap(JSON.parse(Data(#"{"kind":"series","meta_id":"tt0096697","video_id":"tt0096697:1:1","episode":null}"#.utf8)))
        XCTAssertNil(RemoteForYou.nextFrom(series))
        let next = try XCTUnwrap(JSON.parse(Data(#"{"kind":"series","meta_id":"tt0096697","video_id":"tt0096697:7:11","episode":"T7 E11"}"#.utf8)))
        XCTAssertEqual(RemoteForYou.nextFrom(next)?.episode, 11)
    }

    /// T10-1 B: JustWatch conserva el puesto oficial y un título sin IMDb queda como hueco con su nombre.
    func testJustWatchKeepsOfficialRanksAndGaps() throws {
        let json = try XCTUnwrap(JSON.parse(Data("""
        {"data":{"streamingCharts":{"edges":[
          {"node":{"content":{"title":"Uno","externalIds":{"imdbId":"tt1"}}}},
          {"node":{"content":{"title":"Sin IMDb","externalIds":{}}}},
          {"node":{"content":{"title":"Tres","externalIds":{"imdbId":"tt3"}}}}]}}}
        """.utf8)))
        let entries = Charts.parseJustWatch(json)
        XCTAssertEqual(entries.map(\.rank), [1, 2, 3])
        XCTAssertEqual(entries.map(\.isGap), [false, true, false])
        XCTAssertEqual(entries[1].title, "Sin IMDb")
    }
}
