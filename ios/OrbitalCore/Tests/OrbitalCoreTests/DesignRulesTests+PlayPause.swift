import XCTest

/// Un solo play/pausa en el reproductor (Fernando, 6 dic 2026): el de los controles y el que sale un momento tras pausar con dos
/// dedos o con doble toque eran dos piezas distintas, en lugares distintos, y a veces se veían las dos. Ahora es el mismo
/// `PlayPauseButton`, al centro del video, y nunca se dibujan dos. Regla en `docs/ios-interfaz.md` § «Un solo play/pausa».
extension DesignRulesTests {
    func testThePlayerHasOnePlayPauseButton() throws {
        let player = try sources().filter { ($0.name.hasPrefix("Player") || $0.name.hasPrefix("PlayerScreen")) }
        XCTAssertFalse(player.isEmpty)
        var wrong: [String] = []
        for file in player {
            for (i, line) in file.lines.enumerated() {
                let code = line.components(separatedBy: "//").first ?? line
                // El glifo suelto de play/pausa solo vive dentro del componente (un botón con texto, «Seguir viendo», es otra cosa).
                if code.contains("Image(systemName:") && (code.contains("\"pause.fill\"") || code.contains("\"play.fill\"")) && file.name != "PlayerControls.swift" {
                    wrong.append("\(file.name):\(i + 1) un play/pausa fuera de PlayPauseButton")
                }
                if code.contains("PlayPauseButton(") && !["PlayerControls.swift", "PlayerScreen+Panel.swift", "PlayerScreen+Controles.swift"].contains(file.name) {
                    wrong.append("\(file.name):\(i + 1) PlayPauseButton fuera del centro del video")
                }
                if code.contains("flashSymbol") { wrong.append("\(file.name):\(i + 1) vuelve el ícono suelto de pausa") }
            }
        }
        XCTAssertEqual(wrong, [], "un solo play/pausa en el reproductor")

        let panel = try XCTUnwrap(player.first { $0.name == "PlayerScreen+Panel.swift" }).lines.joined(separator: "\n")
        XCTAssertEqual(panel.components(separatedBy: "PlayPauseButton(").count - 1, 1, "el botón grande se crea en un solo lugar (`transport`)")
        // Con controles o tras el gesto, el mismo punto (`centerPlayPause`) y nunca los dos: ramas del mismo `if`.
        let stage = try XCTUnwrap(player.first { $0.name == "PlayerScreen.swift" }).lines.joined(separator: "\n")
        XCTAssertEqual(stage.components(separatedBy: "centerPlayPause(model)").count - 1, 2, "con y sin controles, el mismo botón en el mismo punto")
        XCTAssertTrue(stage.contains("} else if notices.playPauseFlash"), "el destello es la otra rama de los controles: nunca los dos a la vez")
    }
}
