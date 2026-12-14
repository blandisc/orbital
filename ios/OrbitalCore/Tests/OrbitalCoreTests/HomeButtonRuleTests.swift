import XCTest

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
            for line in text.components(separatedBy: "\n") where line.contains("pressedChangedHandler") && !line.contains("///") {
                XCTAssertFalse(line.contains("home") || line.contains("inicio") || line.contains("Home"),
                               "\(name): el botón de inicio se vigila con VigiaDeInicio, no con su manejador (el emulador lo pisa)")
            }
        }
        let pads = swiftFiles("App/Sources").first { $0.0 == "GamePads.swift" }?.1 ?? ""
        XCTAssertTrue(pads.contains("VigiaDeInicio("), "los juegos de dentro de Orbital vigilan el botón de inicio")
        let boton = swiftFiles("Engines/OrbitalPartidas/Sources").first { $0.0 == "BotonDeInicio.swift" }?.1 ?? ""
        XCTAssertTrue(boton.contains("VigiaDeInicio {") && boton.contains("BotonOrbital.poner()"),
                      "las apps de consola vigilan el botón de inicio y ponen el botoncito para volver")
    }

    func testWithAPadThereIsAQuietWayToThePause() {
        let inside = swiftFiles("App/Sources").first { $0.0 == "GameInsideView.swift" }?.1 ?? ""
        XCTAssertTrue(inside.contains("pads.connected") && inside.contains("game-quiet-pause"),
                      "con mando (sin piel) queda el botoncito que abre la pausa")
        let session = swiftFiles("App/Sources").first { $0.0 == "GameSession.swift" }?.1 ?? ""
        XCTAssertTrue(session.contains(".onOpenURL") && session.contains("pauseAway"),
                      "orbital-ios://pausa abre la pausa del juego que dejaste en su app de consola")
    }
}
