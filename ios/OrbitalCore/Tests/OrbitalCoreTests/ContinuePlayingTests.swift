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
        ContinuePlaying.pick(library, states: states, downloads: downloads, playedHere: { here[$0] }, now: now, withinDays: 14).map(\.game.id)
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

    func testNewestFirst() {
        let a = game("xbox/bf2", "Star Wars Battlefront II", "xbox", played: 10 * 86_400)
        let b = game("ns/lm3", "Luigi's Mansion 3", "switch", played: 2 * 86_400)
        let c = game("ns/mk8", "Mario Kart 8 Deluxe", "switch", played: 5 * 86_400)
        XCTAssertEqual(pick([a, b, c]), [b.id, c.id, a.id])
    }

    /// El disco de Xbox es de todos los juegos de Xbox aunque la biblioteca tenga uno solo: su fecha no lo sube.
    func testTheXboxDiscNeverSaysWhichGame() {
        let halo = game("xbox/halo", "Halo", "xbox", played: 20 * 86_400, partida: "xbox-disco")
        let disco = EngineLink.SaveState(aqui: "a", acordada: "a", nota: "", fecha: now.timeIntervalSince1970 - 60)
        XCTAssertEqual(pick([halo], states: ["xbox-disco": disco], downloads: [PhoneGame.localID(halo.id): listo]), [],
                       "20 días sin jugarlo: el disco reciente puede ser de otro juego")
    }

    /// La tarjeta dice la misma fecha que la ordenó, y una fecha del futuro (hora movida) no cuenta.
    func testTheCardSaysTheDateThatPutItThereAndNoFuture() {
        let pikmin = game("gc/pikmin", "Pikmin (USA)", "gc", played: 30 * 86_400)
        let state = EngineLink.SaveState(aqui: "a", acordada: "a", nota: "", fecha: now.timeIntervalSince1970 - 3 * 86_400)
        let r = ContinuePlaying.pick([pikmin], states: ["pikmin": state], downloads: [:], playedHere: { _ in nil }, now: now, withinDays: 14)
        XCTAssertEqual(r.first?.last, Date(timeIntervalSince1970: state.fecha))
        XCTAssertEqual(ContinuePlaying.days(since: r[0].last, now: now), 3, "«hace 3 días», no la fecha de la TV (30)")
        let futuro = game("ns/lm3", "Luigi's Mansion 3", "switch", played: -30 * 86_400)
        XCTAssertEqual(pick([futuro, pikmin], states: ["pikmin": state]), [pikmin.id], "una fecha de dentro de un mes no queda primero")
    }
}
