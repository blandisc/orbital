import XCTest
@testable import OrbitalCore

/// Siempre hay camino de regreso a Orbital desde un juego (Fer, 13 dic 2026: «el atajo del control a Orbital no funciona»).
/// El botón de inicio del mando se vigila con `VigiaDeInicio`: su `pressedChangedHandler` guarda uno solo y el emulador lo
/// pisaba. Con mando, además, un botoncito casi invisible abre la pausa (dentro de Orbital y en las apps de consola).
final class HomeButtonRuleTests: XCTestCase {
    private func ios() -> URL {
        var url = URL(fileURLWithPath: #filePath)
        while url.lastPathComponent != "ios" { url.deleteLastPathComponent() }
        return url
    }

    private func swiftFiles(_ folder: String) -> [(String, String)] {
        let base = ios().appendingPathComponent(folder)
        let all = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return all.filter { $0.pathExtension == "swift" && !$0.path.contains("/.build/") }
            .compactMap { url in (try? String(contentsOf: url, encoding: .utf8)).map { (url.lastPathComponent, $0) } }
    }

    func testTheHomeButtonIsWatchedNotHandled() {
        for (name, text) in swiftFiles("App/Sources") + swiftFiles("Engines/OrbitalPartidas/Sources") {
            // Solo `VigiaDeInicio` toca el manejador del botón de inicio, y encadenando el que ya tenía (nunca lo reemplaza).
            for line in text.components(separatedBy: "\n") where line.contains("pressedChangedHandler") && !line.contains("///") {
                let deInicio = line.contains("home") || line.contains("inicio") || line.contains("Home")
                XCTAssertFalse(deInicio && !text.contains("previo?(boton, valor, apretado)"),
                               "\(name): el botón de inicio se vigila con VigiaDeInicio, no con un manejador que el emulador pisa")
            }
        }
        let pads = swiftFiles("App/Sources").first { $0.0 == "GamePads.swift" }?.1 ?? ""
        XCTAssertTrue(pads.contains("VigiaDeInicio("), "los juegos de dentro de Orbital vigilan el botón de inicio (MFi)")
        XCTAssertTrue(pads.contains("toma: { !InsideGame.deltaUsesHome(productCategory: $0) }"),
                      "con Xbox, PlayStation o Switch Pro el botón ya es la pausa de Delta: no se vigila (pausaba y salía a la vez), mando por mando")
        let boton = swiftFiles("Engines/OrbitalPartidas/Sources").first { $0.0 == "BotonDeInicio.swift" }?.1 ?? ""
        XCTAssertTrue(boton.contains("VigiaDeInicio {") && boton.contains("BotonOrbital.poner()"),
                      "las apps de consola vigilan el botón de inicio y ponen el botoncito para volver")
        XCTAssertTrue(boton.contains("public static func terminar()"), "y lo quitan al terminar el juego")
    }

    func testWithAPadThereIsAQuietWayToThePause() {
        let inside = swiftFiles("App/Sources").first { $0.0 == "GameInsideView.swift" }?.1 ?? ""
        XCTAssertTrue(inside.contains("pads.connected") && inside.contains("game-quiet-pause"),
                      "con mando (sin piel) queda el botoncito que abre la pausa")
        let session = swiftFiles("App/Sources").first { $0.0 == "GameSession.swift" }?.1 ?? ""
        XCTAssertTrue(session.contains(".onOpenURL") && session.contains("pauseAway"),
                      "orbital-ios://pausa abre la pausa del juego que dejaste en su app de consola")
    }

    /// Delta usa el botón de inicio como su menú con todos los mandos que no son MFi, Joy-Con sueltos ni NES/SNES.
    func testDeltaOwnsTheHomeButtonOfMostPads() {
        XCTAssertTrue(InsideGame.deltaUsesHome(productCategory: "Xbox One"))
        XCTAssertTrue(InsideGame.deltaUsesHome(productCategory: "DualSense"))
        XCTAssertTrue(InsideGame.deltaUsesHome(productCategory: "Switch Pro Controller"))
        XCTAssertFalse(InsideGame.deltaUsesHome(productCategory: "MFi"), "GameSir, Backbone: Orbital lo vigila")
    }

    /// Al salir del juego el vigía se va aunque el mando ya no esté, y el DS no tiene el botoncito en su pantalla táctil.
    func testLeavingStopsTheWatchAndTheDSKeepsItsCorner() {
        let inside = swiftFiles("App/Sources").first { $0.0 == "GameInsideView.swift" }?.1 ?? ""
        let salir = inside.range(of: ".onDisappear {").map { String(inside[$0.upperBound...].prefix(300)) } ?? ""
        XCTAssertTrue(salir.contains("GamePads.stopHome()"), "sin depender de los mandos conectados")
        XCTAssertFalse(salir.contains("for pad in GamePads.pads"))
        XCTAssertTrue(inside.contains("InsideGame.showsQuietPause(console:"))
        XCTAssertFalse(InsideGame.showsQuietPause(console: "nds"))
        XCTAssertTrue(InsideGame.showsQuietPause(console: "gba"))
    }

    /// Volver con `orbital-ios://pausa` no es volver de jugar: sin «subiendo a la TV» ni reiniciar desde cuándo juegas.
    func testThePauseURLIsNotAWelcomeBack() {
        let session = swiftFiles("App/Sources").first { $0.0 == "GameSession.swift" }?.1 ?? ""
        XCTAssertTrue(session.contains("guard awayPause == nil, let visit = away.welcome() else { return }"))
        XCTAssertTrue(session.contains("if undo { returnCheck?.cancel()"), "la pausa que llega tarde deshace la vuelta (GameAwayTests)")
        XCTAssertTrue(session.contains("await session.returned(env: env)"), "la activación espera por si llega la pausa")
    }
}
