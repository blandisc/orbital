import XCTest

/// DH-B y AJ-A (6 dic 2026): cuando Orbital quita solo las franjas pintadas, el aviso deja deshacerlo con ↺, y el ajuste se puede
/// apagar en Ajustes › Reproductor y en el «⋯» del reproductor (el mismo valor). Regla en `docs/ios-interfaz.md`.
extension DesignRulesTests {
    func testAutomaticFramingCanBeUndoneAndTurnedOff() throws {
        let screens = try sources(["Screens"])
        func text(_ name: String) throws -> String { try XCTUnwrap(screens.first { $0.name == name }, name).lines.joined(separator: "\n") }
        let gestures = try text("PlayerScreen+Gestos.swift")
        XCTAssertTrue(gestures.contains("label: \"Deshacer\""), "«Orbital ajustó la imagen» trae ↺ «Deshacer»")
        XCTAssertTrue(gestures.contains("topPill(\"Imagen original\""), "tras deshacer, «Imagen original»")
        let bars = try text("PlayerScreen+Rayas.swift")
        XCTAssertTrue(bars.contains("guard stripPaintedBars, framing.keepBarsFor != current.videoID"), "apagado o deshecho, no ajusta ni avisa")
        let key = "@AppStorage(\"strip-painted-bars\")"
        XCTAssertTrue(try text("PlayerScreen.swift").contains(key) && text("SettingsView.swift").contains(key), "el mismo valor en Ajustes y en el reproductor")
        XCTAssertTrue(try text("PlayerScreen+Controles.swift").contains("\"player-strip-bars\""), "el interruptor también en el «⋯»")
    }
}
