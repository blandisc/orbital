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
        for pause in ["!inUse", "!covered", "!voiceOver", "!busy"] {
            XCTAssertTrue(host.contains(pause), "Su tiempo no corre con \(pause.dropFirst()) (el dedo o el puntero, otro aviso encima, VoiceOver)")
        }
        XCTAssertTrue(host.contains(".noticeInUse { inUse = $0 }"), "El dedo o el puntero sobre la pastilla detienen su tiempo")
        XCTAssertTrue(host.contains("busy = false; inUse = false"), "Al irse (tapada o calificada) nada se queda «en uso»: si no, ya no se iría")
        XCTAssertTrue(host.contains("@GestureState private var touching"), "El dedo se suelta solo si el gesto se cancela")
        XCTAssertTrue(host.contains("onContinuousHover(coordinateSpace: .global)") && !host.contains(".onHover"), "El puntero con `MacPointer`, no `.onHover`")
        // Tapada por otro aviso no se quita con un `if` de afuera (la borraba de golpe y sin su tiempo), y no se encima con él.
        XCTAssertFalse(host.contains("env.notices.current == nil, env.ui.bottomBars == 0 {"), "Tapada por otro aviso no se quita de golpe")
        XCTAssertTrue(host.contains("RatingReminderHost(covered:"), "Lo que la tapa llega como `covered`")
        XCTAssertTrue(host.contains(".animation(covered ? nil : DS.Motion.leave(reduceMotion), value: covered)"), "Tapada se quita sin encimarse; al volver, se funde")
        XCTAssertTrue(host.contains(".animation(DS.Motion.leave(reduceMotion), value: tucked)"), "Al irse sola se funde con `DS.Motion.leave`")
        XCTAssertTrue(host.contains("model.current == nil ? DS.Motion.leave(reduceMotion)"), "Al calificar la última, también se funde")
        let motion = try code("Tokens+Player.swift")
        XCTAssertTrue(motion.contains("static func leave(_ reduce: Bool) -> Animation { .easeInOut(duration: DesignTokens.Motion.enter) }"),
                      "El fundido de salida es suave (el tiempo de entrada) y nunca nil: con «Reducir movimiento» también se funde")

        // El aviso de siempre (`Toast`): su tiempo no corre con el dedo o el puntero encima ni con VoiceOver, y vuelve a correr si
        // VoiceOver se apaga (`task(id:)`).
        let toast = try code("PlayerControls.swift")
        XCTAssertTrue(toast.contains(".noticeInUse { inUse = $0 }"), "`Toast`: el dedo o el puntero encima detienen su tiempo")
        XCTAssertTrue(toast.contains(".task(id: \"\\(voiceOver)|\\(inUse)\")"), "`Toast`: su tiempo depende de VoiceOver y de si lo usas")
        XCTAssertTrue(toast.contains("if voiceOver { UIAccessibility.post(notification: .layoutChanged, argument: nil); return }"), "Con VoiceOver, un aviso no se va solo")
        XCTAssertTrue(toast.contains("if !Task.isCancelled { dismiss() }"), "Un tiempo cancelado (lo tocaste) no lo cierra")

        // Cada lugar que pone un `Toast` lo hace llegar e irse con un fundido: `DS.Motion.notice` (nunca `.move`), su salida con
        // `DS.Motion.leave` y nunca una animación que con «Reducir movimiento» es nil (`enter`/`base`): eso es salir de golpe.
        var sites = 0
        for file in files {
            let text = file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            var rest = text[...]
            while let use = rest.range(of: "Toast(") {
                let before = rest[..<use.lowerBound].last
                rest = rest[use.upperBound...]
                guard before.map({ !$0.isLetter && $0 != "." }) ?? true else { continue }   // `DSToastPill(`, `struct Toast(`…
                sites += 1
                let block = String(rest.prefix(1500))
                let call = block.components(separatedBy: ".transition(").first ?? block
                XCTAssertTrue(block.contains(".transition(DS.Motion.notice(reduceMotion))"), "\(file.name): un `Toast` llega y se va con `DS.Motion.notice`")
                XCTAssertFalse(call.contains("DS.Motion.base(") || call.contains("DS.Motion.enter("), "\(file.name): al cerrar un `Toast`, `DS.Motion.leave` (con «Reducir movimiento» `base`/`enter` son nil: sale de golpe)")
            }
            XCTAssertFalse(text.contains(".animation(DS.Motion.enter(reduceMotion), value: env.notices.current)")
                           || text.contains(".animation(DS.Motion.enter(reduceMotion), value: ui.handoff)"),
                           "\(file.name): un aviso que se va lo hace con `DS.Motion.leave` (con «Reducir movimiento» `enter` es nil)")
        }
        XCTAssertGreaterThanOrEqual(sites, 3, "no encontré los avisos (la raíz, «Sigue en tu Orbital» y el del reproductor)")
    }
}
