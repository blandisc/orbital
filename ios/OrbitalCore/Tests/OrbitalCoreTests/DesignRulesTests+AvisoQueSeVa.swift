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
        let hold = try XCTUnwrap(tokens.range(ofRegex: #"reminderHold: Duration = \.seconds\((\d+)\)"#).map { String(tokens[$0]) })
        let seconds = Int(hold.filter(\.isNumber)) ?? 0
        XCTAssertGreaterThanOrEqual(seconds, 8, "La pastilla de calificar dura al menos lo que su aviso en la TV (8 s)")

        let host = try code("RatingReminderHost.swift")
        // Cuándo corre su tiempo lo decide `NoticeClock.runs` (probada con valores en `RemoteRulesTests`): no con el dedo o el
        // puntero, otro aviso encima, calificando, la fila abierta ni VoiceOver.
        XCTAssertTrue(host.contains("NoticeClock.runs(") && host.contains("Task.nap(for: DS.Rating.reminderHold)"), "Su tiempo corre con la regla común")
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
        // El fundido de salida nunca es nil (devuelve `Animation`, no `Animation?`) ni mira «Reducir movimiento», y dura lo de entrar.
        let leave = try XCTUnwrap(motion.range(ofRegex: #"static func leave\(_ reduce: Bool\) -> Animation \{[^\n]*"#).map { String(motion[$0]) },
                                  "El fundido de salida devuelve una animación, nunca nil")
        XCTAssertFalse(leave.contains("reduce ?") || leave.contains("nil"), "Con «Reducir movimiento» también se funde: \(leave)")
        XCTAssertTrue(leave.contains("DesignTokens.Motion.enter"), "El fundido de salida dura lo de entrar (suave)")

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
        // «Se ve mejor con el Duo abierto» (al abrir un juego en el Duo cerrado) llega y se va igual: nunca `base`, que es nil.
        let play = try code("GamePlayView.swift")
        XCTAssertTrue(play.contains("withAnimation(DS.Motion.noticeIn(reduceMotion)) { outerNotice = true }")
                      && play.contains("withAnimation(DS.Motion.leave(reduceMotion)) { outerNotice = false }"),
                      "GamePlayView: «Se ve mejor con el Duo abierto» llega con `noticeIn` y se va con `leave`")

        // Las píldoras con un botón (`DSToastPill` con `action:` o `iconAction:`: «Orbital ajustó la imagen · ↺», «Volviste a ese
        // momento · Deshacer») también se detienen con el dedo o el puntero encima (`noticeInUse`).
        var pills = 0
        for file in files where file.name != "ComponentPreviews.swift" && file.name != "PlayerIndicators.swift" && file.name != "PlayerTopNotice.swift" {
            let text = file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            var rest = text[...]
            while let use = rest.range(ofRegex: #"(iconAction|action): \.init\("#) {
                let before = String(rest[..<use.lowerBound].suffix(400))
                rest = rest[use.upperBound...]
                guard before.contains("DSToastPill(") || before.contains("topPill(") else { continue }
                guard let call = [before.range(of: "DSToastPill(", options: .backwards), before.range(of: "topPill(", options: .backwards)].compactMap({ $0 }).max(by: { $0.lowerBound < $1.lowerBound }),
                      !before[call.upperBound...].contains("\n\n") else { continue }
                pills += 1
                XCTAssertTrue(String(rest.prefix(400)).contains(".noticeInUse"),
                              "\(file.name): una píldora con botón que se va sola se detiene con el dedo o el puntero encima (`.noticeInUse`)")
            }
        }
        XCTAssertGreaterThanOrEqual(pills, 2, "no encontré las píldoras con botón («Orbital ajustó la imagen», «Volviste a ese momento»)")

        // Cualquier aviso que aparece o se va con `withAnimation` lo hace con fundido también con «Reducir movimiento»:
        // `DS.Motion.noticeIn` al llegar y `DS.Motion.leave` al irse, nunca `base`/`enter`/`spring` (nil ahí: de golpe).
        let noticeState = #"(notices\.notice|subtitleToast|zoomToast|framedToast|env\.handoff|ui\.handoff) ="#
        for file in files {
            for line in file.lines where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                guard let call = line.range(ofRegex: #"withAnimation\(DS\.Motion\.(base|enter|spring)\([^)]*\)\) \{[^}]*"#) else { continue }
                XCTAssertNil(line[call].range(ofRegex: noticeState),
                             "\(file.name): un aviso llega con `DS.Motion.noticeIn` y se va con `DS.Motion.leave`: \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        // La cola de avisos del reproductor espera a que el de ahora se cierre de verdad, no su tiempo por su lado (con el dedo
        // encima, el siguiente lo quitaba).
        for file in files {
            XCTAssertFalse(file.lines.contains { $0.contains("Task.nap(nanoseconds: Toast.duration") }, "\(file.name): la cola espera a que el aviso se cierre (`noticeGonePoll`)")
        }
    }

    /// Ningún reloj del reproductor sigue vivo al cerrar: cada tarea propia de `PlayerScreen` (`@State var x: Task<…>?`) y de sus
    /// estados (`@State var x = Player…State()`: avisos, zoom, candado, arrastres), con tipo o sin él, sola o en lista
    /// (`[Task<…>]`), `var` o `let`, se cancela en el `onDisappear` de `PlayerScreen` (la cola que espera a un aviso retenía la
    /// pantalla entera, y el candado que se esconde volvía a soltar la cola ya cerrado).
    func testPlayerNoticeTimersStopOnClose() throws {
        func groups(_ pattern: String, _ line: String) -> [String]? {
            let regex = try? NSRegularExpression(pattern: pattern)
            guard let m = regex?.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { return nil }
            return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: line).map { String(line[$0]) } ?? "" }
        }
        let task = #"(?:var|let) (\w+)\s*(?::\s*\[?\s*Task\b|=\s*\[?\s*Task\b)"#
        let files = try sources(["Screens"])
        let lines = try XCTUnwrap(files.first { $0.name == "PlayerScreen.swift" }).lines
        let screen = lines.joined(separator: "\n")
        let close = try XCTUnwrap(screen.range(of: "Ningún reloj de la pantalla sigue vivo al cerrar").map { String(screen[$0.lowerBound...].prefix(900)) })
        func cancels(_ name: String) -> Bool { close.range(ofRegex: #"(?<![\w.])"# + NSRegularExpression.escapedPattern(for: name) + #"\b"#) != nil }
        var tasks = 0
        // Las de la pantalla misma (`hideTask`, `frozenTask`…).
        for line in lines {
            guard let g = groups(#"^    @State (?:private )?"# + task, line) else { continue }
            tasks += 1
            XCTAssertTrue(cancels(g[0]), "\(g[0]) se cancela al cerrar el reproductor (`onDisappear`)")
        }
        // Las de sus estados.
        let owners = lines.compactMap { groups(#"@State (?:private )?var (\w+)(?:: \w+)? = (Player\w+State)\(\)"#, $0) }
        XCTAssertGreaterThanOrEqual(owners.count, 5, "no encontré los estados del reproductor")
        for owner in owners {
            for line in try XCTUnwrap(files.first { $0.name == "\(owner[1]).swift" }, "\(owner[1]).swift").lines {
                guard let g = groups(#"^    (?:@\w+ )*(?:(?:private|fileprivate|public) )?"# + task, line) else { continue }
                tasks += 1
                XCTAssertTrue(cancels("\(owner[0]).\(g[0])"), "\(owner[0]).\(g[0]) se cancela al cerrar el reproductor (`onDisappear`)")
            }
        }
        XCTAssertGreaterThanOrEqual(tasks, 11, "no encontré las tareas del reproductor")
    }
}
