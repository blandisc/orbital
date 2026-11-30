import Foundation
import XCTest
@testable import OrbitalCore

final class GameEnginesTests: XCTestCase {
    private func state(aqui: String, acordada: String, at: Double) -> EngineLink.SaveState {
        let json = #"{"aqui":"\#(aqui)","acordada":"\#(acordada)","nota":"","fecha":\#(at)}"#
        return try! JSONDecoder().decode(EngineLink.SaveState.self, from: Data(json.utf8))
    }

    /// Orbital nunca dice «ya está en la TV» con un estado de antes de que abrieras el juego (UX1-B).
    func testNeverClaimsTheTVHasItWithoutProof() {
        let opened = Date(timeIntervalSince1970: 1000)
        XCTAssertEqual(GameSaveNews.from(state(aqui: "a", acordada: "a", at: 900), since: opened), .uploading)
        XCTAssertEqual(GameSaveNews.from(nil, since: opened), .uploading)
        XCTAssertEqual(GameSaveNews.from(state(aqui: "b", acordada: "b", at: 1100), since: opened), .reachedTV)
        XCTAssertEqual(GameSaveNews.from(state(aqui: "b", acordada: "a", at: 1100), since: opened), .waiting)
    }

    func testBeforePlaying() {
        XCTAssertEqual(GameSaveNews.from(state(aqui: "a", acordada: "a", at: 900), since: nil), .agreed(at: Date(timeIntervalSince1970: 900)))
        XCTAssertEqual(GameSaveNews.from(state(aqui: "b", acordada: "a", at: 900), since: nil), .waiting)
        XCTAssertEqual(GameSaveNews.from(nil, since: nil), .unknown)
    }

    /// Cada juego abre un motor conocido, y Orbital puede preguntar por todos (si falta uno en Info.plist, canOpenURL miente).
    func testEveryGameOpensAQueriedEngine() throws {
        for game in PhoneGame.known {
            XCTAssertEqual(game.launch.scheme, game.engine.scheme, game.id)
            XCTAssertTrue(GameEngine.queriedSchemes.contains(game.engine.scheme), game.id)
        }
        let yml = try String(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().appendingPathComponent("../../../App/project.yml").standardized, encoding: .utf8)
        for scheme in GameEngine.queriedSchemes { XCTAssertTrue(yml.contains(scheme), "Falta \(scheme) en LSApplicationQueriesSchemes") }
    }

    func testMatchesTheTVTitles() {
        XCTAssertEqual(PhoneGame.matching(tvTitle: "Pikmin (USA)")?.id, "pikmin")
        XCTAssertEqual(PhoneGame.matching(tvTitle: "Luigi’s Mansion 3")?.id, "lm3")
        XCTAssertEqual(PhoneGame.matching(tvTitle: "Call of Duty: Black Ops II")?.id, "bo2")
        XCTAssertEqual(PhoneGame.matching(tvTitle: "Pokémon Esmeralda")?.id, "emerald")
        XCTAssertNil(PhoneGame.matching(tvTitle: "Super Smash Bros. Ultimate"))
    }

    /// Las partidas que se juntan solas usan los mismos ids que la TV (orbital/saves.py).
    func testPartidasMatchTheTVSlots() {
        let slots: Set = ["pikmin", "xbox360-perfiles", "mario-party-superstars", "god-of-war-3", "xbox-disco"]
        for game in PhoneGame.known { if let p = game.partida { XCTAssertTrue(slots.contains(p), p) } }
    }
}

final class LibraryGamesTests: XCTestCase {
    func testReadsTheTVGamesWithTheirArt() throws {
        let json = JSON.parse(Data(#"{"games":[{"id":"emu:switch/Luigi's Mansion 3.nsp","title":"Luigi's Mansion 3","system":"Nintendo Switch","last_played":1000,"playtime":3600,"favorite":true,"hero":true,"logo":false},{"title":"sin id"}]}"#.utf8))
        let games = OrbitalRemote.parseGames(json, base: URL(string: "https://legion.ts.net:8711"))
        XCTAssertEqual(games.count, 1)
        let lm = try XCTUnwrap(games.first)
        XCTAssertEqual(lm.lastPlayed, Date(timeIntervalSince1970: 1000))
        XCTAssertEqual(lm.playtimeSeconds, 3600)
        XCTAssertTrue(lm.favorite)
        XCTAssertNil(lm.logo)
        XCTAssertEqual(lm.hero?.absoluteString, "https://legion.ts.net:8711/api/art/emu:switch%2FLuigi's%20Mansion%203.nsp?kind=hero")
    }

    /// NB4 paso 1: lo que pesa un juego, si se puede bajar, y la lista de sus archivos (como la manda la TV:
    /// tests/test_phone_games.py).
    func testReadsTheSizeAndTheFilesToDownload() throws {
        let json = JSON.parse(Data(#"{"games":[{"id":"emu:gba:1","title":"Pokemon - Esmeralda","system":"Game Boy Advance","phone":"emerald","size":16777216,"file":true},{"id":"emu:gba:2","title":"Otro","system":"Game Boy Advance"}]}"#.utf8))
        let games = OrbitalRemote.parseGames(json, base: nil)
        XCTAssertEqual(games.map(\.bytes), [16_777_216, 0])
        XCTAssertEqual(games.map(\.file), [true, false], "una TV de antes no dice nada: no se baja")
        let files = try XCTUnwrap(OrbitalRemote.parseGameFiles(JSON.parse(Data(#"{"id":"emu:gba:1","phone":"emerald","size":16777216,"version":"3f2a","files":[{"path":"GOW3/PS3_GAME/EBOOT.BIN","size":16777216,"mtime":1}]}"#.utf8))))
        XCTAssertEqual(files.files, [.init(path: "GOW3/PS3_GAME/EBOOT.BIN", bytes: 16_777_216)])
        XCTAssertEqual(files.version, "3f2a")
        XCTAssertNil(OrbitalRemote.parseGameFiles(JSON.parse(Data(#"{"id":"x","version":"v","files":[]}"#.utf8))), "sin archivos no hay nada que bajar")
        let url = try XCTUnwrap(OrbitalRemote.gameFileURL(base: URL(string: "https://legion.ts.net:8711")!, id: "emu:gba:1", path: "GOW3/PS3 GAME/a&b.bin"))
        XCTAssertEqual(url.absoluteString, "https://legion.ts.net:8711/api/companion/games/file?id=emu:gba:1&path=GOW3/PS3%20GAME/a%26b.bin")
    }

    /// NB4: la ficha sabe dónde está el juego por lo que dejó quien lo baja en el llavero compartido.
    func testWhereTheGameIsFollowsTheDownload() throws {
        func state(_ nota: String, _ done: Int64 = 50) -> EngineLink.DownloadState { .init(bajado: done, total: 200, nota: nota) }
        XCTAssertEqual(PhoneGame.placement(file: true, state: nil), .phone, "los que se copiaron a mano siguen aquí")
        XCTAssertEqual(PhoneGame.placement(file: true, state: state("bajando")), .downloading(0.25, stopped: false))
        XCTAssertEqual(PhoneGame.placement(file: true, state: state("pausa")), .downloading(0.25, stopped: true))
        XCTAssertEqual(PhoneGame.placement(file: true, state: state("sin red")), .downloading(0.25, stopped: true))
        XCTAssertEqual(PhoneGame.placement(file: true, state: state("listo", 200)), .phone)
        XCTAssertEqual(PhoneGame.placement(file: true, state: state("quitado", 0)), .tv(downloadable: true))
        XCTAssertEqual(PhoneGame.placement(file: false, state: state("quitado", 0)), .tv(downloadable: false), "TV de antes: no hay qué bajar")
        let json = Data(#"{"version":"v","bajado":10,"total":40,"nota":"bajando","fecha":1}"#.utf8)
        let states = EngineLink.decodeDownloads([("bajada.gow3", json), ("estado.pikmin", json), ("bajada.roto", Data("x".utf8))])
        XCTAssertEqual(states.keys.sorted(), ["gow3"])
        XCTAssertEqual(states["gow3"]?.fraction, 0.25)
    }

    func testOurEnginesDownloadThemselvesTheOthersThroughOrbital() throws {
        let gow = try XCTUnwrap(PhoneGame.of("gow3"))
        XCTAssertEqual(gow.downloadURL(.pausa, tvID: "emu:ps3:1 a")?.absoluteString,
                       "mx.iracheta.orbital.olympus://orbital-bajar?juego=gow3&tv=emu:ps3:1%20a&hacer=pausa")
        XCTAssertNil(PhoneGame.of("emerald")?.downloadURL(.bajar, tvID: "x"), "Delta no es nuestra: baja Orbital")
        XCTAssertNil(PhoneGame.of("bo2")?.downloadURL(.bajar, tvID: "x"))
        XCTAssertTrue(PhoneGame.of("emerald")?.canDownload ?? false)
        XCTAssertFalse(gow.canDownload, "Olympus todavía no sabe bajar: sin botón que no haga nada")
    }
}
