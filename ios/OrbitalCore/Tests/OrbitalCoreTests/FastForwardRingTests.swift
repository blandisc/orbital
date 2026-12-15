import XCTest
@testable import OrbitalCore

final class FastForwardRingTests: XCTestCase {
    /// Mantener, bajar hasta el candado y seguir bajando: se queda fijo (en 3181 se reiniciaba).
    func testTheTouchThatLocksNeverUnlocks() {
        XCTAssertEqual(FastForwardRing.step(locked: false, drains: false, moved: 40, distance: 80), .fill(0.5))
        XCTAssertEqual(FastForwardRing.step(locked: false, drains: false, moved: 80, distance: 80), .lock)
        XCTAssertNil(FastForwardRing.step(locked: true, drains: false, moved: 200, distance: 80))
    }

    /// Lo que se ve lleno queda fijo (revisión del 14 dic 2026): con el líquido lleno al 90 %, el candado cae ahí; antes caía
    /// al 100 % y, si soltabas viéndolo lleno, volvía a 1×. Al quitarlo, se vacía desde ese mismo punto: el primer tramo del
    /// dedo ya se nota (no hay un 10 % muerto).
    func testItLocksWhereItLooksFull() {
        XCTAssertEqual(FastForwardRing.step(locked: false, drains: false, moved: 68, distance: 80, full: 0.9), .fill(0.85))
        XCTAssertEqual(FastForwardRing.step(locked: false, drains: false, moved: 72, distance: 80, full: 0.9), .lock)
        guard case .drain(let left)? = FastForwardRing.step(locked: true, drains: true, moved: 4, distance: 80, full: 0.9) else {
            return XCTFail("moverlo un poco ya lo vacía")
        }
        XCTAssertLessThan(left / 0.9, 1, "el primer tramo al quitarlo ya se ve: lo que se ve baja de lleno")
        XCTAssertEqual(FastForwardRing.step(locked: true, drains: true, moved: 80, distance: 80, full: 0.9), .unlock)
    }

    /// Ya fijo y manteniendo quieto, un temblor del dedo no cuenta (revisión del 14 dic 2026): medio punto lo volvía a llenar,
    /// cancelaba el tiempo del candado y ya no se abría solo. Pasado el margen, sí vacía.
    func testATremorDoesNotRefillWhileUnlocking() {
        XCTAssertNil(FastForwardRing.step(locked: true, drains: true, moved: 0.5, distance: 60, full: 0.9, deadZone: 6))
        XCTAssertNil(FastForwardRing.step(locked: true, drains: true, moved: -5.9, distance: 60, full: 0.9, deadZone: 6))
        guard case .drain? = FastForwardRing.step(locked: true, drains: true, moved: 12, distance: 60, full: 0.9, deadZone: 6) else {
            return XCTFail("pasado el margen, moverlo lo vacía")
        }
        // El margen se resta (revisión de 40610ebf4): pasarlo por poco sigue casi lleno; 13 pt brincaban a 80 %.
        guard case .drain(let edge)? = FastForwardRing.step(locked: true, drains: true, moved: 12.01, distance: 60, full: 0.9, deadZone: 12) else {
            return XCTFail("pasado el margen por poco, lo vacía")
        }
        XCTAssertEqual(edge, 0.9, accuracy: 0.001, "a deadZone+ε sigue en lo que se ve lleno")
        guard case .drain(let thirteen)? = FastForwardRing.step(locked: true, drains: true, moved: 13, distance: 60, full: 0.9, deadZone: 12) else {
            return XCTFail("13 pt lo vacían")
        }
        XCTAssertGreaterThan(thirteen, 0.85, "13 pt apenas lo vacían")
        XCTAssertEqual(FastForwardRing.step(locked: true, drains: true, moved: 60, distance: 60, full: 0.9, deadZone: 12), .unlock, "los 60 pt lo sueltan")
    }

    /// Al quitarlo, el tiempo y el dedo lo vacían a la vez: lo que se ve es lo más vacío de los dos, y el dedo solo
    /// cancela el tiempo cuando ya va adelante (revisión de 40610ebf4: 13 pt a los 0.3 s cancelaban el candado).
    func testTimeAndFingerDrainTogether() {
        let early = FastForwardRing.draining(finger: 0.88, full: 0.9, elapsed: 0.3, unlockAfter: 0.4)
        XCTAssertEqual(early.level, 0.225, accuracy: 0.001, "a los 0.3 s el tiempo ya lo dejó en 25 %: el dedo no lo vuelve a llenar")
        XCTAssertFalse(early.fingerLeads, "el dedo va atrás: el tiempo sigue y lo suelta a los 0.4 s")
        let fast = FastForwardRing.draining(finger: 0.1, full: 0.9, elapsed: 0.1, unlockAfter: 0.4)
        XCTAssertEqual(fast.level, 0.1, accuracy: 0.001)
        XCTAssertTrue(fast.fingerLeads, "el dedo va adelante: manda el dedo")
        XCTAssertEqual(FastForwardRing.draining(finger: 0.9, full: 0.9, elapsed: 0, unlockAfter: 0.4).level, 0.9, accuracy: 0.001)
        XCTAssertEqual(FastForwardRing.draining(finger: 0.9, full: 0.9, elapsed: 1, unlockAfter: 0.4).level, 0)
        // Con «Reducir movimiento» el aviso ya se ve vacío: 45 pt a los 0.25 s no lo vuelven a un tercio ni cancelan el tiempo.
        let still = FastForwardRing.draining(finger: 0.28, full: 0.9, elapsed: 0.25, unlockAfter: 0.4, reduceMotion: true)
        XCTAssertEqual(still.level, 0)
        XCTAssertFalse(still.fingerLeads, "sin animación el tiempo sigue y lo suelta a los 0.4 s")
    }

    /// El aviso que nace mientras lo quitas va lleno; si no, enseña lo que lleva (revisión de 40610ebf4).
    func testThePillIsBornFullWhileUnlocking() {
        XCTAssertEqual(FastForwardRing.visible(startsFull: true, reach: 0), 1)
        XCTAssertEqual(FastForwardRing.visible(startsFull: true, reach: 0.3), 1)
        XCTAssertEqual(FastForwardRing.visible(startsFull: false, reach: 0.3), 0.3)
        XCTAssertEqual(FastForwardRing.visible(startsFull: false, reach: 0), 0)
        XCTAssertEqual(FastForwardRing.visible(startsFull: false, reach: 1.4), 1)
    }

    /// Un toque nuevo con el ×2 fijo: moverlo lo vacía y, vacío, lo suelta.
    func testANewTouchDrainsALockedRing() {
        XCTAssertEqual(FastForwardRing.step(locked: true, drains: true, moved: -20, distance: 80), .drain(0.75))
        XCTAssertEqual(FastForwardRing.step(locked: true, drains: true, moved: 80, distance: 80), .unlock)
    }

    /// Estados del aviso (regla 16, 5 dic 2026; una sola cápsula desde el 10 dic): vidrio nativo que se llena de un líquido
    /// turquesa hasta su orilla, y el candado es solo el símbolo turquesa dentro de la misma cápsula (nada de insignia, aro ni
    /// vidrio aparte, ni desenfoque a mano), con movimiento y vibración con nombre. Sin vibrar al soltar ni cuando el ×2 se
    /// quita solo.
    func testSpeedPillIsNativeGlassThatMorphsAndHapticsOnlyOnUserActions() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("App/Sources")
        func read(_ path: String) throws -> String { try SourceCache.text(root.appendingPathComponent(path)) }
        let indicators = try read("Design/PlayerIndicators.swift")
        let start = try XCTUnwrap(indicators.range(of: "struct DSSpeedPill"))
        let end = try XCTUnwrap(indicators.range(of: "/// Un aviso breve", range: start.upperBound..<indicators.endIndex))
        let pill = String(indicators[start.lowerBound..<end.lowerBound])
        // Un solo elemento (Fernando, 10 dic 2026): una cápsula de vidrio que se llena por dentro y se estira para el candado;
        // nada de una insignia aparte que se parte del vidrio.
        for needed in [".glassEffect(", "SpeedLock(", "keyframeAnimator", "DS.Motion.speedMorph"] {
            XCTAssertTrue(pill.contains(needed), "el aviso del ×2 es una sola cápsula de vidrio con el candado adentro: falta \(needed)")
        }
        XCTAssertEqual(pill.components(separatedBy: ".glassEffect(").count - 1, 1, "un solo vidrio: el candado va dentro de la cápsula")
        XCTAssertFalse(pill.contains("GlassEffectContainer") || pill.contains("glassEffectID"), "no se parte en dos vidrios")
        for forbidden in [".blur(", "Material", "UIVisualEffectView", ".ultraThin", ".thin"] {
            XCTAssertFalse(pill.contains(forbidden), "nada de desenfoque a mano en el aviso del ×2: \(forbidden)")
        }
        // El candado y el anillo se ven sobre video claro y oscuro (Fer, 3201: candado blanco sobre vidrio blanco): turquesa
        // de la marca sobre vidrio oscuro, nunca el papel (`DS.accent` es blanco en oscuro), y con ≥ 3:1 de contraste.
        XCTAssertFalse(pill.contains("DS.accent"), "el anillo y el candado del ×2 son turquesa, no el color de acento (blanco)")
        XCTAssertTrue(pill.contains("foregroundStyle(DS.live)") && pill.contains("DS.live.opacity(DS.PlayerPanel.speedLiquidTop)"), "candado turquesa y el líquido turquesa traslúcido que llena la cápsula")
        let glyph = try XCTUnwrap(DesignTokens.palette["teal-300"]), glass = try XCTUnwrap(DesignTokens.palette["ink-1000"])
        XCTAssertGreaterThanOrEqual(DesignTokens.contrast(glyph, glass), 3, "el candado se lee sobre el vidrio oscuro")
        let motion = try read("Design/Tokens.swift")
        XCTAssertTrue(motion.contains("func speedAppear(") && motion.contains("func speedMorph("), "el movimiento del ×2 tiene nombre")
        let rapido = try read("Screens/PlayerScreen+Rapido.swift")
        XCTAssertTrue(rapido.contains("speedPillTransition") && rapido.contains("guard !reduceMotion else { return .opacity }"), "con «Reducir movimiento», solo se desvanece")
        XCTAssertTrue(rapido.contains("`FastForwardHold` cuenta desde ahí"), "el anillo parte de 0 donde está el dedo al empezar")
        XCTAssertTrue(rapido.contains("!framing.pinching"), "pellizcar no es un ×2")
        let gestos = try read("Screens/PlayerScreen+Gestos.swift")
        XCTAssertTrue(gestos.contains("FastForwardHold(") && !gestos.contains("LongPressGesture(minimumDuration: DS.Timing.fastForwardStart"), "el ×2 dura lo que el dedo siga puesto: reconocedor de iOS, no la pulsación larga de SwiftUI")
        XCTAssertTrue(gestos.contains("trigger: drag.isFastForwarding, condition: { _, now in now }"), "no vibra al soltar")
        XCTAssertTrue(gestos.contains("now && drag.fastForwardHolding"), "el golpe del candado es solo al fijarlo con el dedo")
    }

    /// El candado que se abre (Fer, 8 dic 2026): usa los tokens con nombre, respeta «Reducir movimiento» (solo fundido, sin salto)
    /// y no vibra (el video sigue corriendo).
    func testLockOpensWithTokensAndRespectsReduceMotion() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("App/Sources")
        let indicators = try SourceCache.text(root.appendingPathComponent("Design/PlayerIndicators.swift"))
        let start = try XCTUnwrap(indicators.range(of: "struct DSSpeedPill"))
        let end = try XCTUnwrap(indicators.range(of: "/// Un aviso breve", range: start.upperBound..<indicators.endIndex))
        let badge = String(indicators[start.lowerBound..<end.lowerBound])
        for needed in ["DS.Motion.lockSymbol(reduceMotion)", "DS.Motion.lockOpen(reduceMotion)", "if reduceMotion", "lock.open.fill", "SpeedLockKeys"] {
            XCTAssertTrue(badge.contains(needed), "el candado del ×2 se abre con tokens y respeta Reducir movimiento: falta \(needed)")
        }
        XCTAssertFalse(badge.contains("Haptic") || badge.contains("sensoryFeedback"), "el candado no vibra mientras ves")
        let tokens = try SourceCache.text(root.appendingPathComponent("Design/Tokens.swift"))
        XCTAssertTrue(tokens.contains("lockSymbol(_ reduce: Bool) -> ContentTransition { reduce ? .opacity"), "con Reducir movimiento, solo fundido")
        XCTAssertTrue(tokens.contains("lockOpen(_ reduce: Bool) -> Animation? { reduce ? nil"), "con Reducir movimiento, sin resorte")
    }

    /// El ×2 sin flechitas (Fer, 15 dic 2026: «las flechitas que salen rápido a la derecha… quítalas»): «2×» solo, que rueda
    /// de «1×» al aparecer sin estar fijo, y el candado a su lado al fijarse.
    func testSpeedPillHasNoArrows() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("App/Sources")
        let indicators = try SourceCache.text(root.appendingPathComponent("Design/PlayerIndicators.swift"))
        let start = try XCTUnwrap(indicators.range(of: "struct DSSpeedPill"))
        let end = try XCTUnwrap(indicators.range(of: "/// Un aviso breve", range: start.upperBound..<indicators.endIndex))
        let pill = String(indicators[start.lowerBound..<end.lowerBound])
        for needed in ["if showsLock {", ".contentTransition(.numericText(", "!locked else { shown = true; return }"] {
            XCTAssertTrue(pill.contains(needed), "el ×2: falta \(needed)")
        }
        XCTAssertNil(pill.range(of: "Chevron"), "el ×2 no lleva flechitas")
        XCTAssertNil(indicators.range(of: "struct SpeedChevron"), "las flechitas del ×2 ya no existen")
    }

    /// Lo que se va y lo que entra no se enciman, y nada brinca de la nada (crítica del 11 dic 2026): la ola se va antes de
    /// que entre el candado, el candado no se encoge al cerrarse y el líquido nace como un círculo con un fundido, no como
    /// una rayita pegada a la orilla.
    /// Lo que se ve lleno es donde cae el candado (`speedLiquidFullAt`): nunca más que lleno ni menos que vacío; el líquido nace
    /// como un círculo (no una rayita) y llega al ancho entero, y la línea de luz se apaga al verse lleno.
    func testTheLiquidLooksFullWhereItLocks() {
        let full = 0.9
        XCTAssertEqual(FastForwardRing.reach(level: full, full: full), 1, "lleno justo donde se fija")
        XCTAssertEqual(FastForwardRing.reach(level: 0.45, full: full), 0.5, accuracy: 1e-9)
        XCTAssertEqual(FastForwardRing.reach(level: 1.3, full: full), 1, "un resorte que se pasa no lo desborda")
        XCTAssertEqual(FastForwardRing.reach(level: -0.2, full: full), 0, "ni lo deja en negativo")
        XCTAssertEqual(FastForwardRing.liquidWidth(width: 120, height: 40, reach: 0), 0, "vacío no se dibuja")
        XCTAssertEqual(FastForwardRing.liquidWidth(width: 120, height: 40, reach: 0.01), 40.8, accuracy: 1e-9, "desde el primer poquito, un círculo")
        XCTAssertEqual(FastForwardRing.liquidWidth(width: 120, height: 40, reach: 1), 120, "lleno, de orilla a orilla")
        XCTAssertEqual(FastForwardRing.liquidWidth(width: 120, height: 40, reach: 2), 120, "nunca más ancho que la cápsula")
        XCTAssertEqual(FastForwardRing.edgeLight(reach: 1, strength: 0.6, from: 0.05), 0, "lleno, sin trazo sobre la orilla")
        XCTAssertEqual(FastForwardRing.edgeLight(reach: 0.02, strength: 0.6, from: 0.05), 0, "apenas empieza, sin línea")
        XCTAssertEqual(FastForwardRing.edgeLight(reach: 0.5, strength: 0.6, from: 0.05), 0.3, accuracy: 1e-9, "a medias, se ve")
    }

    /// Para fijar el ×2 se recorre lo mismo hacia cualquier lado (Fer, 15 dic 2026: «hacia los lados tienes que hacer muchísimo
    /// más»): el reconocedor manda el movimiento entero y el círculo cuenta la distancia, no solo lo vertical.
    func testLockingDistanceIsTheSameInEveryDirection() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("App/Sources")
        let hold = try SourceCache.text(root.appendingPathComponent("Screens/PlayerGestureRecognizers.swift"))
        let rapido = try SourceCache.text(root.appendingPathComponent("Screens/PlayerScreen+Rapido.swift"))
        XCTAssertTrue(hold.contains("let moved: (CGSize) -> Void"), "el ×2 recibe el movimiento a lo ancho y a lo alto")
        XCTAssertTrue(rapido.contains("moved: Double(hypot(translation.width - start.width, translation.height - start.height))"),
                      "el círculo del ×2 se llena con la distancia, sea cual sea la dirección")
    }

    func testSpeedPillPiecesDoNotOverlapOrPop() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("App/Sources")
        let indicators = try SourceCache.text(root.appendingPathComponent("Design/PlayerIndicators.swift"))
        let tokens = try SourceCache.text(root.appendingPathComponent("Design/Tokens.swift"))
        XCTAssertTrue(indicators.contains("FastForwardRing.liquidWidth("), "el ancho del líquido sale de la cuenta probada (`testTheLiquidLooksFullWhereItLocks`)")
        XCTAssertTrue(indicators.contains(".opacity(min(1, reach / DS.PlayerPanel.speedLiquidFadeIn))"), "el líquido aparece con fundido")
        XCTAssertFalse(tokens.contains(".replace.downUp"), "el candado no se encoge al cerrarse")
        // Apareció ya fija: el candado no vuelve a caer como si se fijara.
        XCTAssertTrue(indicators.contains("arrives: !(bornLocked ?? locked)"), "el candado no cae si ya estaba fijo")
        // Con «Reducir movimiento» el candado aparece en su tamaño (antes crecía de chiquito aunque nada debía moverse).
        XCTAssertTrue(indicators.contains("initialValue: arrives && !reduceMotion ? Pose("), "con Reducir movimiento, el candado no crece")
        // Al soltar, el aviso se va con su salida (la animación vive junto al `if`, no en quien cambia el estado).
        let screen = try SourceCache.text(root.appendingPathComponent("Screens/PlayerScreen.swift"))
        XCTAssertTrue(screen.contains("value: speedPillVisible)"), "el aviso se desvanece al irse")
        // Al quitar el candado no se vuelve a llenar un instante: primero el candado, luego deja de vaciarse.
        let rapido = try SourceCache.text(root.appendingPathComponent("Screens/PlayerScreen+Rapido.swift"))
        XCTAssertFalse(rapido.contains("drag.fastForwardDrains = false\n            withAnimation(DS.Motion.base(reduceMotion)) { drag.fastForwardLocked = false }"),
                       "no se deja de vaciar antes de quitar el candado")
        XCTAssertTrue(rapido.contains("&& PlayerPresentation.loadKind(holder.model) != .now"), "sin aviso del ×2 sobre la pantalla de carga")
        XCTAssertEqual(rapido.components(separatedBy: "{ drag.fastForwardLocked = false }\n            drag.fastForwardDrains = false").count - 1, 2)
    }

    /// Brillo por debajo del mínimo del iPhone (Fernando, 11 dic 2026: «demostrarlo de manera gráfica»): la columna marca el
    /// mínimo del iPhone y, al pasarlo, el relleno se vuelve turquesa y sale la luna.
    func testBrightnessShowsWhereTheIPhoneMinimumIs() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("App/Sources")
        let indicators = try SourceCache.text(root.appendingPathComponent("Design/PlayerIndicators.swift"))
        let start = try XCTUnwrap(indicators.range(of: "struct DSGestureIndicator"))
        let end = try XCTUnwrap(indicators.range(of: "struct DSLoader", range: start.upperBound..<indicators.endIndex))
        let gauge = String(indicators[start.lowerBound..<end.lowerBound])
        for needed in ["kind == .brightness && level < floor", "extraDark ? DS.live : DS.text", "\"moon.fill\"", "Capsule().fill(extraDark ? DS.live",
                       "DS.Gesture.extraDimFloorShare", "variableValue: kind == .volume ? level : nil", "\"speaker.slash.fill\""] {
            XCTAssertTrue(gauge.contains(needed), "el indicador de brillo enseña el mínimo del iPhone: falta \(needed)")
        }
        // Una raya sola, sin el dibujito del iPhone al lado (Fer, 13 dic 2026: «no me encanta»).
        XCTAssertFalse(gauge.contains("\"iphone\""), "la marca del mínimo va sin ícono del iPhone")
        let gestos = try SourceCache.text(root.appendingPathComponent("Screens/PlayerScreen+Gestos.swift"))
        XCTAssertTrue(gestos.contains("let floor = kind == .brightness ? -DS.Gesture.extraDimMax : 0"), "el brillo sigue bajando después del mínimo del sistema")
    }

    /// Con el brillo hasta arriba sobre una escena blanca, la columna llena de blanco y su marca se perdían en el
    /// fondo (Fer, 11 dic 2026): llevan una orilla oscura.
    func testGestureIndicatorReadsOnAWhiteScene() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("App/Sources")
        let indicators = try SourceCache.text(root.appendingPathComponent("Design/PlayerIndicators.swift"))
        XCTAssertTrue(indicators.contains(".strokeBorder(DS.backdropDeep.opacity(DS.Gesture.indicatorRim)"), "la columna lleva orilla oscura")
        XCTAssertTrue(indicators.contains(".shadow(color: DS.backdropDeep.opacity(DS.Gesture.floorMarkHalo)"), "la marca del mínimo lleva orilla oscura")
    }
}
