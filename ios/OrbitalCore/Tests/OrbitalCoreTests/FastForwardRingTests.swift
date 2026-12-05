import XCTest
@testable import OrbitalCore

final class FastForwardRingTests: XCTestCase {
    /// Mantener, bajar hasta el candado y seguir bajando: se queda fijo (en 3181 se reiniciaba).
    func testTheTouchThatLocksNeverUnlocks() {
        XCTAssertEqual(FastForwardRing.step(locked: false, drains: false, moved: 40, distance: 80), .fill(0.5))
        XCTAssertEqual(FastForwardRing.step(locked: false, drains: false, moved: 80, distance: 80), .lock)
        XCTAssertNil(FastForwardRing.step(locked: true, drains: false, moved: 200, distance: 80))
    }

    /// Un toque nuevo con el ×2 fijo: moverlo lo vacía y, vacío, lo suelta.
    func testANewTouchDrainsALockedRing() {
        XCTAssertEqual(FastForwardRing.step(locked: true, drains: true, moved: -20, distance: 80), .drain(0.75))
        XCTAssertEqual(FastForwardRing.step(locked: true, drains: true, moved: 80, distance: 80), .unlock)
    }

    /// Estados del aviso (regla 16, 5 dic 2026): vidrio nativo que se parte y se junta (nunca un desenfoque a mano ni una vista
    /// cambiada por otra), con movimiento y vibración con nombre. Sin vibrar al soltar ni cuando el ×2 se quita solo.
    func testSpeedPillIsNativeGlassThatMorphsAndHapticsOnlyOnUserActions() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("App/Sources")
        func read(_ path: String) throws -> String { try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
        let indicators = try read("Design/PlayerIndicators.swift")
        let start = try XCTUnwrap(indicators.range(of: "struct DSSpeedPill"))
        let end = try XCTUnwrap(indicators.range(of: "/// Un aviso breve", range: start.upperBound..<indicators.endIndex))
        let pill = String(indicators[start.lowerBound..<end.lowerBound])
        for needed in ["GlassEffectContainer", ".glassEffect(", "glassEffectID(\"pill\"", "glassEffectID(\"lock\"", "DS.Motion.speedMorph"] {
            XCTAssertTrue(pill.contains(needed), "el aviso del ×2 es vidrio nativo que se parte y se junta: falta \(needed)")
        }
        for forbidden in [".blur(", "Material", "UIVisualEffectView", ".ultraThin", ".thin"] {
            XCTAssertFalse(pill.contains(forbidden), "nada de desenfoque a mano en el aviso del ×2: \(forbidden)")
        }
        let motion = try read("Design/Tokens.swift")
        XCTAssertTrue(motion.contains("func speedAppear(") && motion.contains("func speedMorph("), "el movimiento del ×2 tiene nombre")
        let rapido = try read("Screens/PlayerScreen+Rapido.swift")
        XCTAssertTrue(rapido.contains("speedPillTransition") && rapido.contains("guard !reduceMotion else { return .opacity }"), "con «Reducir movimiento», solo se desvanece")
        XCTAssertTrue(rapido.contains("!framing.pinching"), "pellizcar no es un ×2")
        let gestos = try read("Screens/PlayerScreen+Gestos.swift")
        XCTAssertTrue(gestos.contains("trigger: drag.isFastForwarding, condition: { _, now in now }"), "no vibra al soltar")
        XCTAssertTrue(gestos.contains("now && drag.fastForwardHolding"), "el golpe del candado es solo al fijarlo con el dedo")
    }
}
