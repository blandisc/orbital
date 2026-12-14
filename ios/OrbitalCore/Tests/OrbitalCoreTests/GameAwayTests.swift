import Foundation
@testable import OrbitalCore
import XCTest

/// La pausa de un juego que sigue en su app de consola (`orbital-ios://pausa`), revisión del 14 dic 2026.
final class GameAwayTests: XCTestCase {
    /// Punto 9: iOS cerró Orbital mientras jugabas en DukeX. El botón de inicio abre Orbital de cero: igual sabe de qué juego
    /// es la pausa y desde cuándo juegas.
    func testThePauseSurvivesOrbitalBeingClosed() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "away-\(UUID().uuidString)"))
        let since = Date(timeIntervalSince1970: 1_800_000_000)
        var away = GameAway()
        away.left("halo2", since: since, now: since)
        away.save(defaults)
        var deCero = GameAway.load(defaults)   // Orbital abre en frío
        XCTAssertEqual(deCero.pause(now: since.addingTimeInterval(2400))?.id, "halo2")
        XCTAssertEqual(deCero.welcome(now: since.addingTimeInterval(2400))?.since, since, "«jugaste 40 min» cuenta desde que te fuiste, no desde que volvió")
    }

    /// Punto 10: la activación llegó antes que la dirección (más de 400 ms): la vuelta ya se había dado por hecha. La pausa
    /// la deshace (se cancela «subiendo a la TV») y al quedarte en Orbital se da otra vez, con el mismo «desde cuándo».
    func testALatePauseUndoesTheWelcome() {
        let since = Date(timeIntervalSince1970: 1_800_000_000), now = since.addingTimeInterval(2400)
        var away = GameAway()
        away.left("pikmin", since: since, now: since)
        XCTAssertEqual(away.welcome(now: now)?.id, "pikmin")
        let pausa = away.pause(now: now.addingTimeInterval(0.8))
        XCTAssertEqual(pausa?.id, "pikmin")
        XCTAssertEqual(pausa?.undo, true, "se cancela lo que la vuelta empezó")
        XCTAssertEqual(away.welcome(now: now.addingTimeInterval(30))?.since, since, "al quedarte, se da otra vez")
        // Mucho después, la pausa ya no deshace nada (es otra visita a la pausa, del último juego).
        let tarde = away.pause(now: now.addingTimeInterval(600))
        XCTAssertEqual(tarde?.undo, false)
        XCTAssertNil(away.playing)
    }

    func testSeguirKeepsCountingFromWhenYouLeft() {
        let since = Date(timeIntervalSince1970: 1_800_000_000)
        var away = GameAway()
        away.left("pikmin", since: since)
        away.left("pikmin", since: since.addingTimeInterval(900))   // «Seguir» desde la pausa
        XCTAssertEqual(away.playing?.since, since)
    }

    /// Tercera revisión, punto 1: Orbital abrió en frío con la pausa y el catálogo todavía no tenía el juego. La pausa espera
    /// a que cargue, y mientras tanto la activación no gasta la visita (antes salía «subiendo a la TV» y la pausa se perdía).
    func testAPauseWaitingForTheCatalogKeepsTheVisit() {
        let since = Date(timeIntervalSince1970: 1_800_000_000), now = since.addingTimeInterval(1200)
        var away = GameAway()
        away.left("halo2", phone: "xbox-halo2", since: since, now: since)
        let pausa = away.pause(now: now, asked: "xbox-halo2")
        XCTAssertEqual(pausa?.id, "halo2")
        away.holdPause("halo2", now: now)                       // el catálogo vacío no lo tiene todavía
        XCTAssertNil(away.welcome(now: now), "la activación no da la vuelta por hecha")
        XCTAssertEqual(away.resolvePendingPause(has: { _ in false }, busy: false, now: now.addingTimeInterval(1)), .wait,
                       "sigue esperando mientras no está")
        XCTAssertEqual(away.resolvePendingPause(has: { $0 == "halo2" }, busy: false, now: now.addingTimeInterval(2)), .show("halo2"),
                       "ya cargó: se abre la pausa")
        XCTAssertEqual(away.playing?.since, since, "y la visita sigue, con su «desde cuándo»")
    }

    /// Punto 5: la app dice de qué juego es la pausa y eso manda; lo que se recuerda caduca; y no se dice «Jugaste…» de
    /// una visita de horas.
    func testThePauseFollowsTheAppAndForgetsOldGames() {
        let since = Date(timeIntervalSince1970: 1_800_000_000)
        var away = GameAway()
        away.left("pikmin", phone: "gc-pikmin", since: since, now: since)
        away.left("halo2", phone: "xbox-halo2", since: since.addingTimeInterval(60), now: since.addingTimeInterval(60))
        _ = away.welcome(now: since.addingTimeInterval(600))
        let soon = since.addingTimeInterval(900)
        XCTAssertEqual(away.pause(now: soon, asked: "gc-pikmin")?.id, "gc-pikmin", "la de la app, aunque Orbital recuerde otro")
        XCTAssertEqual(away.pause(now: soon)?.id, "halo2", "una app de antes: el último que se fue")
        XCTAssertNil(away.pause(now: since.addingTimeInterval(GameAway.forgetAfter + 120)), "de ayer: ya no abre su pausa")
        XCTAssertEqual(GameAway.Visit(id: "halo2", since: since).played(until: since.addingTimeInterval(2400)), 2400)
        XCTAssertNil(GameAway.Visit(id: "halo2", since: since).played(until: since.addingTimeInterval(GameAway.playedCap + 1)),
                     "de horas: no se dice «Jugaste…»")
        var viejo = GameAway()
        viejo.left("halo2", since: since, now: since)
        XCTAssertNil(viejo.pause(now: since.addingTimeInterval(GameAway.forgetAfter + 1)), "tampoco el que nunca volvió")
    }

    /// Cuarta revisión, punto 1: una dirección `?juego=` sin ningún juego que se haya ido hace poco no abre pausa (un
    /// atajo, otra app, o lo de hace días).
    func testAnAskedPauseNeedsARecentVisit() {
        let since = Date(timeIntervalSince1970: 1_800_000_000)
        var nunca = GameAway()
        XCTAssertNil(nunca.pause(now: since, asked: "mk8"), "nunca se fue nada: no hay pausa")
        var viejo = GameAway()
        viejo.left("lm3", since: since, now: since)
        _ = viejo.welcome(now: since.addingTimeInterval(60))
        XCTAssertNil(viejo.pause(now: since.addingTimeInterval(GameAway.forgetAfter + 60), asked: "mk8"), "de ayer: tampoco")
        XCTAssertEqual(viejo.pause(now: since.addingTimeInterval(600), asked: "mk8")?.id, "mk8", "de hace poco: la de la app")
    }

    /// Cuarta revisión, punto 2: la pausa espera al catálogo como mucho `pendingFor`; después, y también con un juego
    /// abierto en Orbital, no sale y la vuelta sí se da por hecha.
    func testAWaitingPauseGivesUp() {
        let since = Date(timeIntervalSince1970: 1_800_000_000), now = since.addingTimeInterval(1200)
        var away = GameAway()
        away.left("halo2", since: since, now: since)
        away.holdPause("halo2", now: now)
        XCTAssertNil(away.welcome(now: now.addingTimeInterval(1)), "dentro del tope: espera")
        XCTAssertEqual(away.welcome(now: now.addingTimeInterval(GameAway.pendingFor + 0.5))?.id, "halo2",
                       "pasado el tope: volviste, y se dice cómo va tu avance")
        XCTAssertNil(away.pendingPause)

        var otra = GameAway()
        otra.left("halo2", since: since, now: since)
        otra.holdPause("halo2", now: now)
        XCTAssertEqual(otra.resolvePendingPause(has: { _ in false }, busy: false, now: now.addingTimeInterval(GameAway.pendingFor)), .drop)
        var abierto = GameAway()
        abierto.left("halo2", since: since, now: since)
        abierto.holdPause("halo2", now: now)
        XCTAssertEqual(abierto.resolvePendingPause(has: { _ in true }, busy: true, now: now), .drop,
                       "con un juego abierto en Orbital, la pausa no va encima")
    }
}
