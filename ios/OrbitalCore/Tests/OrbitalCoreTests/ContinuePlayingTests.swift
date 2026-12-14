import Foundation
import XCTest
@testable import OrbitalCore

/// «Seguir jugando» en Inicio (Fer, 13 dic 2026: «a veces no está jalando»): cualquier juego con app aquí que esté en el
/// iPhone, no solo los cinco conocidos; con la fecha de su partida aunque abrieras su app directo; nunca uno que solo está en
/// la TV ni la fecha de una partida que comparten varios juegos.
final class ContinuePlayingTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    private func game(_ id: String, _ title: String, _ system: String, played: Double? = nil, partida: String? = nil,
                      file: Bool = true) -> OrbitalRemote.LibraryGame {
        var g = OrbitalRemote.LibraryGame(id: id, title: title, system: system, lastPlayed: played.map { now.addingTimeInterval(-$0) },
                                          playtimeSeconds: 0, favorite: false)
        g.partida = partida; g.file = file
        return g
    }

    private func pick(_ library: [OrbitalRemote.LibraryGame], states: [String: EngineLink.SaveState] = [:],
                      downloads: [String: EngineLink.DownloadState] = [:], here: [String: Date] = [:]) -> [String] {
        ContinuePlaying.pick(library, states: states, downloads: downloads, playedHere: { here[$0] }, now: now, withinDays: 14).map(\.id)
    }

    private let listo = EngineLink.DownloadState(bajado: 1, total: 1, nota: "listo")

    func testAnyGameOnThisPhoneCountsNotOnlyTheKnownFive() {
        let kirby = game("gba/kirby", "Kirby & the Amazing Mirror", "gba", partida: "gba-kirby-the-amazing-mirror-usa")
        let id = PhoneGame.localID(kirby.id)
        XCTAssertEqual(pick([kirby], downloads: [id: listo], here: [kirby.id: now.addingTimeInterval(-3600)]), [kirby.id],
                       "Kirby jugado dentro de Orbital sale en «Seguir jugando»")
        XCTAssertEqual(pick([kirby], here: [kirby.id: now.addingTimeInterval(-3600)]), [],
                       "si no está bajado en este iPhone, no se ofrece seguirlo aquí")
    }

    func testTheSaveDateCountsEvenIfYouOpenedTheAppDirectly() {
        let pikmin = game("gc/pikmin", "Pikmin (USA)", "gc", played: 30 * 86_400)
        let state = EngineLink.SaveState(aqui: "a", acordada: "a", nota: "", fecha: now.timeIntervalSince1970 - 50,
                                         jugada: now.timeIntervalSince1970 - 120)
        XCTAssertEqual(pick([pikmin], states: ["pikmin": state]), [pikmin.id], "la app de consola guardó hace 2 min: sale")
        XCTAssertEqual(pick([pikmin]), [], "sin nada de este iPhone y 30 días sin jugarlo en la TV: no sale")
    }

    func testNewestFirstAndSharedSavesDoNotSayWhichGame() {
        let bf2 = game("xbox/bf2", "Star Wars Battlefront II", "xbox", played: 10 * 86_400)
        let halo = game("xbox/halo", "Halo", "xbox", played: 5 * 86_400, partida: "xbox-disco")
        let disco = EngineLink.SaveState(aqui: "a", acordada: "a", nota: "", fecha: now.timeIntervalSince1970 - 60)
        let ids = pick([bf2, halo], states: ["xbox-disco": disco], downloads: [PhoneGame.localID(halo.id): listo])
        XCTAssertEqual(ids, [halo.id, bf2.id], "el disco de Xbox es de los dos: cuenta la fecha de la TV, el más nuevo primero")
    }
}
