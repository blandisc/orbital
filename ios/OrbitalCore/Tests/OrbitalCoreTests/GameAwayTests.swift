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
        away.left("halo2", since: since)
        away.save(defaults)
        var deCero = GameAway.load(defaults)   // Orbital abre en frío
        XCTAssertEqual(deCero.pause()?.id, "halo2")
        XCTAssertEqual(deCero.welcome()?.since, since, "«jugaste 40 min» cuenta desde que te fuiste, no desde que volvió")
    }

    /// Punto 10: la activación llegó antes que la dirección (más de 400 ms): la vuelta ya se había dado por hecha. La pausa
    /// la deshace (se cancela «subiendo a la TV») y al quedarte en Orbital se da otra vez, con el mismo «desde cuándo».
    func testALatePauseUndoesTheWelcome() {
        let since = Date(timeIntervalSince1970: 1_800_000_000), now = since.addingTimeInterval(2400)
        var away = GameAway()
        away.left("pikmin", since: since)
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
}
