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

    /// Las partidas que se juntan solas usan los mismos ids que la TV (orbital/saves.py).
    func testPartidasMatchTheTVSlots() {
        let slots: Set = ["pikmin", "xbox360-perfiles", "mario-party-superstars", "god-of-war-3", "xbox-disco"]
        for game in PhoneGame.known { if let p = game.partida { XCTAssertTrue(slots.contains(p), p) } }
    }
}
