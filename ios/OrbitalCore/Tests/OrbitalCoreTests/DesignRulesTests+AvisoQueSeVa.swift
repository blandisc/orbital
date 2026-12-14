import XCTest

/// Un aviso que se va solo te deja tocarlo (Fer, 14 dic 2026, de «¿Qué tal…?» al terminar una película: «desaparece muy rápido
/// y abruptamente»). Regla en `docs/ios-interfaz.md` § «Un aviso que se va solo te deja tocarlo»: dura lo suficiente (al menos
/// los 8 s de su aviso en la TV), su tiempo no corre con el dedo o el puntero encima, tapado por otro aviso ni con VoiceOver,
/// y se va con un fundido (`DS.Motion.leave`), nunca de golpe.
extension DesignRulesTests {
    func testAutoHidingNoticesLetYouReachThem() throws {
        let files = try sources(["Screens", "Design"])
        func code(_ name: String) throws -> String {
            let file = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            return file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        }
        // Cuánto dura: con calma, al menos lo de la TV (`UNDO_MS` = 8 s en main.js).
        let tokens = try code("Tokens+Rating.swift")
        let hold = try XCTUnwrap(tokens.range(of: #"reminderHold: Duration = \.seconds\((\d+)\)"#, options: .regularExpression).map { String(tokens[$0]) })
        let seconds = Int(hold.filter(\.isNumber)) ?? 0
        XCTAssertGreaterThanOrEqual(seconds, 8, "La pastilla de calificar dura al menos lo que su aviso en la TV (8 s)")

        let host = try code("RatingReminderHost.swift")
        for pause in ["!touching", "!hovering", "!covered", "!voiceOver", "!busy"] {
            XCTAssertTrue(host.contains(pause), "Su tiempo no corre con \(pause.dropFirst()) (el dedo, el puntero, otro aviso encima, VoiceOver)")
        }
        XCTAssertTrue(host.contains("@GestureState private var touching"), "El dedo en cualquier parte de la pastilla detiene su tiempo (y se suelta solo si el gesto se cancela)")
        // Tapada por otro aviso se funde y espera: no se quita con un `if` de afuera (eso la borraba de golpe y sin su tiempo).
        XCTAssertFalse(host.contains("env.notices.current == nil, env.ui.bottomBars == 0 {"), "Tapada por otro aviso no se quita de golpe")
        XCTAssertTrue(host.contains("RatingReminderHost(covered:"), "Lo que la tapa llega como `covered`")
        // Se va con un fundido suave, nunca con la animación corta de siempre.
        for value in ["value: tucked", "value: covered"] {
            XCTAssertTrue(host.contains(".animation(DS.Motion.leave(reduceMotion), \(value))"), "Al irse (\(value)) se funde con `DS.Motion.leave`")
        }
        XCTAssertTrue(host.contains("model.current == nil ? DS.Motion.leave(reduceMotion)"), "Al calificar la última, también se funde")
        let motion = try code("Tokens+Player.swift")
        XCTAssertTrue(motion.contains("static func leave(_ reduce: Bool) -> Animation { .easeInOut(duration: DesignTokens.Motion.enter) }"),
                      "El fundido de salida es suave (el tiempo de entrada) y nunca nil: con «Reducir movimiento» también se funde")

        // El aviso de siempre (`Toast`): con VoiceOver no se va solo.
        let toast = try code("PlayerControls.swift")
        XCTAssertTrue(toast.contains("if voiceOver { UIAccessibility.post(notification: .layoutChanged, argument: nil); return }"),
                      "Con VoiceOver, un aviso no se va solo")
    }
}
