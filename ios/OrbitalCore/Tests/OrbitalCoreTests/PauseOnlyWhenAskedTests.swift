import XCTest

/// La tarjeta de pausa sale solo cuando tú la pides (Fer, 11 dic 2026: «no me gusta que aparezca cuando no lo pedí»). Centro de
/// control, una llamada, abrir el Duo o soltar el mando congelan el juego en silencio; nunca abren la tarjeta.
final class PauseOnlyWhenAskedTests: XCTestCase {
    func testThePauseCardOpensOnlyFromTheUser() throws {
        var url = URL(fileURLWithPath: #filePath)
        while url.lastPathComponent != "ios" { url.deleteLastPathComponent() }
        let source = try String(contentsOf: url.appendingPathComponent("App/Sources/Screens/Games/GameInsideView.swift"), encoding: .utf8)
        let solas = source.components(separatedBy: "\n").filter {
            $0.contains("paused = true") && !$0.contains("Demo.has(")
        }
        XCTAssertEqual(solas, [], "Algo abre la pausa sin que la pidas")
        XCTAssertFalse(source.contains("GCControllerDidDisconnect"), "Soltar el mando no abre la pausa")
    }
}
