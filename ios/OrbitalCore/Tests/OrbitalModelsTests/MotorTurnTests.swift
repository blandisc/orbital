import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Lo que depende del turno se vuelve a acomodar al cambiar el turno, también con la app abierta (auditoría del motor,
/// 7 dic 2026): el turno no se congela, Inicio usa la semilla de la TV y el mosaico guardado de otro turno no sobrevive.
@MainActor
final class MotorTurnTests: XCTestCase {
    func testTheTurnChangesWithTheAppOpen() async throws {
        let rig = try ServicesRig()
        let turn = ForYou.localTurn(rig.clock.now)
        rig.clock.now = Date(timeIntervalSince1970: turn.ends - 30)   // a medio minuto de las 12:00, las 19:00 o las 5:00
        let model = ParaTiModel(rig.services)
        await model.load()
        let before = model.motorTurn
        XCTAssertEqual(model.secondsToTurnEnd, 30, accuracy: 0.5)
        await model.turnOver()
        XCTAssertEqual(model.motorTurn, before, "antes de que acabe, no cambia nada")
        rig.clock.advance(31)   // la pantalla sigue abierta
        await model.turnOver()
        XCTAssertEqual(model.motorTurn.number, before.number + 1, "el turno nuevo sin salir de la pantalla")
    }

    func testTheSavedMosaicOfAnotherTurnDoesNotSurvive() async throws {
        let rig = try ServicesRig()
        let forYou = rig.services.forYou
        let old = Suggestion(kind: "movie", imdb: "tt0000001", title: "Viejo", year: 2000, runtime: 90, poster: "", wide: "", reason: .recommended)
        let turn = ForYou.localTurn(rig.clock.now).number
        await forYou.saveMosaic([old], turn: turn - 1)
        let other = await forYou.cachedMosaic(turn: turn)
        XCTAssertTrue(other.isEmpty, "el de otro turno no se enseña al abrir")
        let model = ParaTiModel(rig.services)
        await model.load()
        XCTAssertFalse(model.mosaic.contains { $0.imdb == old.imdb })
        // En el mismo turno sí se queda (no se cambia bajo el dedo).
        await forYou.saveMosaic([old], turn: turn)
        let same = await forYou.cachedMosaic(turn: turn)
        XCTAssertEqual(same.map(\.imdb), [old.imdb])
    }

    func testHomeBecauseUsesTheTVSeed() async throws {
        let api = "https://api.trakt.tv"
        let shows = [("tt0386676", "tt1266020"), ("tt14452776", "tt15677150"), ("tt11280740", "tt14688458")]
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        rig.http.json["\(api)/sync/history?limit=40&extended=full"] = .array(shows.enumerated().map { i, s in
            ["type": "episode", "watched_at": .string("2025-10-0\(i + 1)T20:00:00.000Z"),
             "show": ["title": "Serie", "year": 2020, "ids": ["imdb": .string(s.0)]]]
        })
        for s in shows {
            rig.http.json["\(api)/shows/\(s.0)/related?limit=15&extended=full"] = [["title": "Relacionada", "year": 2021, "ids": ["imdb": .string(s.1)]]]
        }
        rig.services.forYouFromConsole = true
        rig.services.settings.update { $0.orbitalAddress = "tv.example"; $0.orbitalEnabled = true }
        rig.secrets.set(SecretKey.orbitalToken, "tok")
        let tvSeed = shows[2].0
        rig.http.json["https://tv.example/api/foryou"] = ["lists": [], "mosaic": [], "motor": [
            "because": ["seed": .string(tvSeed), "seeds_used": [:]], "day_number": 20427,
            "turn": ["day": 20427, "ends": 1765018800, "number": 61283, "slot": "noche", "start": 1764982800]]]
        let model = BecauseModel(rig.services)
        await model.load()
        XCTAssertEqual(model.because?.seed.imdb, tvSeed, "Inicio usa la semilla de la TV, como Para ti")
        XCTAssertNil(rig.services.forYou.impressions.seedsUsed[tvSeed], "la semilla es de la TV: el iPhone no la anota como suya")
    }

    func testTheMomentWeekIsISO() {
        let utc = TimeZone(identifier: "UTC")!
        // 1 ene 2027 es viernes: semana 53 de 2026 en ISO (la TV); en la cuenta de EE. UU. sería la 1.
        XCTAssertEqual(Motor.isoWeek(Date(timeIntervalSince1970: 1_798_761_600), timeZone: utc), 53)
        XCTAssertEqual(Motor.isoWeek(Date(timeIntervalSince1970: 1_799_366_400), timeZone: utc), 1)   // viernes 8 ene 2027
    }

    func testTheTVOffsetComesFromItsTurn() {
        let turn = Motor.turn(of: 1_796_605_200, zone: { _ in -21600 })
        XCTAssertEqual(turn.utcOffset, -21600)
    }
}
