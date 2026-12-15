import XCTest

/// Una sola pausa de juego, oscura y con la salida a la vista (docs/ios-interfaz.md). 2 dic: Fer no encontraba cómo volver del
/// menú de un juego. 3 dic (PX-B): la pausa clara no se leía sobre un juego claro, y la de muestra y la de dentro eran dos.
extension DesignRulesTests {
    func testGamePausesAreTheSamePause() throws {
        let all = try sources([""])
        let piece = try XCTUnwrap(all.first { $0.name == "GamePause.swift" }, "¿dónde quedó la pausa de los juegos?").lines.joined(separator: "\n")
        XCTAssertTrue(piece.contains("\"Cerrar y seguir jugando\""), "la pausa se cierra con Esc (y VoiceOver lo dice)")
        XCTAssertTrue(piece.contains("\"Volver a Orbital\""), "la salida de la pausa se llama «Volver a Orbital» y siempre se ve")
        // De vidrio oscuro: la pausa se pinta en modo oscuro (`GamePauseStage`) y lee sobre su velo (PV-A).
        let stage = try XCTUnwrap(all.first { $0.name == "GamePauseStage.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(stage.contains(".environment(\\.colorScheme, .dark)"), "la pausa es de vidrio oscuro (el claro no se lee sobre un juego claro)")
        for name in ["GameInsideView.swift", "GamePlayView.swift"] {
            let text = try XCTUnwrap(all.first { $0.name == name }).lines.joined(separator: "\n")
            XCTAssertTrue(text.contains("GamePauseStage(") && text.contains("GamePause("), "\(name): su pausa es `GamePause`")
            // Sube desde abajo en los dos (antes una aparecía con fundido y la otra de golpe; crítica del 3 dic).
            XCTAssertTrue(text.contains("pause.gamePauseTransition()"), "\(name): la pausa entra con `gamePauseTransition()`")
            // Todo aviso sobre un juego es de vidrio oscuro: el claro tomaba el color del juego (×3 verde sobre verde).
            let pills = text.components(separatedBy: "DSToastPill(").dropFirst()
            for pill in pills where !(pill.prefix(while: { $0 != "\n" }) + pill.split(separator: "\n", maxSplits: 2).dropFirst().prefix(1).joined()).contains("dark: true") {
                XCTFail("\(name): un aviso sobre el juego va oscuro (`dark: true`): DSToastPill(\(pill.prefix(60))")
            }
        }
        for file in try sources(["Screens"]) where file.lines.contains(where: { $0.contains(".title) · en pausa\")") }) {
            XCTFail("\(file.name): arma su propia pausa; usa `GamePause`")
        }
    }

    /// Un solo botón de Orbital en todos los juegos (Fer, 14 dic 2026: «pulir el botoncito de orbital para que siempre
    /// aparezca … muy pequeño, elegante, minimalista, transparente»). Dentro de Orbital (GBA, GB/GBC, DS y el de muestra) es
    /// `GameOrbitalButton`, que dibuja la pieza de las apps de consola (`BotonOrbitalVista`): nadie arma otro botón de pausa
    /// sobre el juego, sale siempre que la piel no enseña su «Orbital» (también en el DS y con «Botones» apagado), y el botón
    /// de inicio del mando queda de respaldo.
    func testOneOrbitalButtonInEveryGame() throws {
        let all = try sources([""])
        let piece = try XCTUnwrap(all.first { $0.name == "GamePause.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(piece.contains("struct GameOrbitalButton") && piece.contains("BotonOrbitalVista(accion:"),
                      "el botón de Orbital de los juegos es la pieza de OrbitalPartidas, la misma de Xbox y GameCube")
        for name in ["GameInsideView.swift", "GamePlayView.swift"] {
            let text = try XCTUnwrap(all.first { $0.name == name }).lines.joined(separator: "\n")
            XCTAssertTrue(text.contains("GameOrbitalButton {"), "\(name): el botón de la pausa es `GameOrbitalButton`")
            XCTAssertFalse(text.contains("label: \"Pausa\""), "\(name): ningún otro botón de pausa sobre el juego")
        }
        let inside = try XCTUnwrap(all.first { $0.name == "GameInsideView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(inside.contains("ReglaDelBotonOrbital.seVe(mando: pads.hidesSkin, botonesEnPantalla:"),
                      "sale siempre que la piel no se ve: con mando (el criterio del motor) o con «Botones» apagado")
        XCTAssertFalse(inside.contains("showsQuietPause"), "también en el DS")
        XCTAssertTrue(inside.contains("GamePads.onHome("), "el botón de inicio del mando queda de respaldo")
        let consola = try String(contentsOf: Self.iosRoot.appendingPathComponent("Engines/OrbitalPartidas/Sources/OrbitalPartidas/BotonDeInicio.swift"), encoding: .utf8)
        XCTAssertTrue(consola.contains("BotonOrbitalVista {") && consola.contains("ReglaDelBotonOrbital.seVe(mando: hayMando, botonesEnPantalla:"),
                      "las apps de consola ponen la misma pieza con la misma regla")
    }

    /// PP-1 y PP-2B (Fer, 14 dic 2026): el título de la pausa es solo el nombre del juego, en las cinco consolas; y «Guardar»
    /// vive en el encabezado de «Tus momentos» (visible aunque no haya ninguno), no entre las teclas de arriba.
    func testThePauseSaysJustTheGameAndSavesWithTheMoments() throws {
        let all = try sources([""])
        let piece = try XCTUnwrap(all.first { $0.name == "GamePause.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(piece.contains("· en pausa"), "PP-1: el título es solo el nombre del juego")
        let strip = try XCTUnwrap(piece.components(separatedBy: "struct GameMomentStrip").dropFirst().first)
        let header = try XCTUnwrap(strip.components(separatedBy: "if moments.isEmpty").first)
        XCTAssertTrue(header.contains("Button(action: save)") && header.contains("pause-moments-save"),
                      "PP-2B: «Guardar» va en el encabezado de «Tus momentos», también sin momentos")
        let inside = try XCTUnwrap(all.first { $0.name == "GameInsideView.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(inside.contains("GamePauseKey(GamePauseKey.save"), "PP-2B: arriba quedan solo Sonido y Acelerar")
        XCTAssertTrue(strip.contains("ForEach(0 ..< InsideStates.pauseGaps(moments.count)"),
                      "los huecos de la fila salen de `InsideStates.pauseGaps` (con 4 o más momentos, ninguno; nunca un rango al revés)")
        let consolas = try String(contentsOf: Self.iosRoot.appendingPathComponent("Engines/OrbitalPartidas/Sources/OrbitalPartidas/PausaOrbital.swift"), encoding: .utf8)
            + String(contentsOf: Self.iosRoot.appendingPathComponent("Engines/OrbitalPartidas/Sources/OrbitalPartidas/TelonDeJuego.swift"), encoding: .utf8)
        XCTAssertFalse(consolas.contains("en pausa\"") || consolas.contains("enPausa("), "PP-1 también en DukeX e iCube")
    }

    /// Un juego se queda en la orientación en que lo tienes (Fer, 14 dic 2026: «cuando está en modo acostado y le pico que no
    /// se pueda mover de orientación, se quede en modo acostado»): solo permite esa y solo gira cuando el teléfono avisa que
    /// lo giraste. Con «cualquiera menos de cabeza», el candado de giro de iOS lo mandaba a vertical.
    func testTheGameKeepsItsSide() throws {
        let inside = try XCTUnwrap(try sources([""]).first { $0.name == "GameInsideView.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(inside.contains("rotate(allowed: .allButUpsideDown"), "el juego permite solo su lado, no cualquiera")
        XCTAssertTrue(inside.contains("Orientation.rotate(allowed: side, to: side)"), "abre y gira a un solo lado")
        XCTAssertTrue(inside.contains("Orientation.deviceDidRotate"), "gira solo cuando giraste el teléfono")
    }

    private static var iosRoot: URL {
        var url = URL(fileURLWithPath: #filePath)
        while url.lastPathComponent != "ios" { url.deleteLastPathComponent() }
        return url
    }

    /// Un juego que se juega dentro de Orbital es de Orbital (docs/ios-interfaz.md, 2 dic 2026): «con Delta» solo lo escribe
    /// `GameItem.playedWith`, que lo calla cuando se juega dentro. Fer vio «con Delta» en tres lugares a la vez.
    func testOnlyPlayedWithNamesTheConsoleApp() throws {
        let namesTheApp = try NSRegularExpression(pattern: #"(?<!Abrir )con \\\((phone\.)?engine"#)   // «Abrir con…» sí la nombra
        for file in try sources(["Screens"]) where file.name != "GameItem+Ficha.swift" {
            for line in file.lines where namesTheApp.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                XCTFail("\(file.name): «con <app>» se escribe con `playedWith`, que no nombra la app si se juega dentro: \(line)")
            }
        }
    }

    /// Todo juego que se abre dentro trae su partida de la TV antes y la manda al salir (2 dic 2026: Kirby se abrió sin su
    /// partida). `openInside` espera `antesDeJugar` antes de abrir el motor, y `leave` llama `alSalir`.
    func testInsideGamesBringTheirSaveFirst() throws {
        let launch = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "GameLaunchView.swift" }).lines.joined(separator: "\n")
        let fetch = try XCTUnwrap(launch.range(of: "partidas.antesDeJugar(espera:"), "GameLaunchView ya no trae la partida antes de jugar")
        let open = try XCTUnwrap(launch.range(of: "InsideLaunch.open("), "¿cambió cómo se abre un juego dentro?")
        XCTAssertLessThan(fetch.lowerBound, open.lowerBound, "la partida de la TV se trae antes de abrir el motor")
        XCTAssertTrue(launch.contains("DS.Games.curtain - (ContinuousClock.now - started)"), "JR: la TV tiene lo que dura el telón, no más (abrir un juego no espera 5 s)")
        let inside = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "GameInsideView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(inside.contains("partidas.alSalir()"), "al salir del juego, la partida se manda a la TV")
    }

    /// El tiempo que se le pide a iOS se devuelve una sola vez y cada quien tiene el suyo (11 dic 2026: se cerraba dos veces
    /// al guardar, y una segunda preparación del modo rápido pisaba la primera). La vibración y la luz van al jugador 1.
    func testBackgroundTimeEndsOnceAndPadsFollowPlayerOne() throws {
        let all = try sources(["Screens", "Platform"])
        for s in all {
            let code = s.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
            if s.name == "RapidLaunch.swift" || s.name == "GameInsideView.swift" {
                XCTAssertEqual(code.components(separatedBy: "endBackgroundTask(").count - 1, s.name == "GameInsideView.swift" ? 1 : 0, "\(s.name): usa `TareaDeFondo`, que la cierra una sola vez (solo ella llama a iOS)")
            }
        }
        let pads = try XCTUnwrap(all.first { $0.name == "GamePads.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(pads.contains("pads.first?.light") || pads.contains("guard let pad = pads.first"), "vibración y luz al mando del jugador 1 (`playerOne`)")
        let inside = try XCTUnwrap(all.first { $0.name == "GameInsideView.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(inside.contains("UIApplication.shared.beginBackgroundTask(withName: \"orbital.guardarJuego\")"), "guardar al irse usa `TareaDeFondo`")
    }

    /// Sin «Acomodar botones» (Fer, 13 dic 2026: «quitar la pantalla de personalización de posición de los controles»): la
    /// pausa no ofrece mover los botones; van donde los pone Delta.
    func testNoButtonsEditor() throws {
        let screens = try sources(["Screens", "Platform"])
        XCTAssertFalse(screens.contains { $0.name == "GameButtonsEditor.swift" }, "el editor de botones se quitó")
        for s in screens {
            let code = s.lines.joined(separator: "\n")
            XCTAssertFalse(code.contains("Acomodar botones") || code.contains("OrbitalPiel"), "\(s.name): sin el editor de botones")
        }
        // Sus textos tampoco se quedan en el catálogo (revisión del 14 dic 2026).
        let catalog = try String(contentsOf: repo.appendingPathComponent("ios/App/Resources/Localizable.xcstrings"), encoding: .utf8)
        for key in ["A tu medida", "Acomodar botones", "Acomodar: no se guardó (%@)", "Ahí no cabe: el botón Orbital no tendría lugar",
                    "Esta piel no se puede acomodar", "No se puede acomodar", "Esta piel no trae acomodo para esta postura"] {
            XCTAssertFalse(catalog.contains("\"\(key)\": {"), "«\(key)» era del editor de botones: fuera de Localizable.xcstrings")
        }
    }

    /// Los avisos dentro del juego («Volviste a ese momento · Deshacer», «Momento guardado»…) no se van mientras tienes el
    /// dedo o el puntero encima, y se van fundiéndose, también con «Reducir movimiento» (Fer, 14 dic 2026: «desaparece muy
    /// rápido y abruptamente»).
    func testGameNoticesWaitWhileHeldAndFadeOut() throws {
        let file = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "GameInsideView.swift" })
        let code = file.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        XCTAssertTrue(code.contains("        }\n        .noticeInUse { inUse = $0 }"), "el dedo o el puntero sobre cualquier aviso detienen su tiempo")
        XCTAssertTrue(code.contains("guard let notice, !inUse else { return }"), "con el dedo encima no corre su tiempo")
        XCTAssertFalse(code.contains("withAnimation(DS.Motion.base(reduceMotion)) { showsHoldHint"), "la pista de «Mantén» también se funde")
        XCTAssertTrue(code.contains(".task(id: \"\\(String(describing: notice))|\\(inUse)|\\(voiceOver)\")"), "si VoiceOver se apaga, su tiempo vuelve a correr")
        XCTAssertTrue(code.contains("noticePill(notice).id(paused)"), "al abrir la pausa cambia de esquina sin deslizarse")
        XCTAssertTrue(code.contains("notice == nil ? DS.Motion.leave(reduceMotion)"), "al irse se funde con `DS.Motion.leave`")
        XCTAssertFalse(code.contains(".animation(DS.Motion.base(reduceMotion), value: notice)"), "con «Reducir movimiento» `base` es nil: sale de golpe")
    }

    /// PZ-C · PZH-1 · PZM-A (Fer, 14 dic 2026: «Vamos con tu sugerencia, solamente pule el que es acostado»): el juego a la
    /// vista, la franja con tu partida arriba, la barra con «Volver» y «Seguir» (en ese orden: «Seguir» en el rincón del
    /// pulgar) abajo; lo de vez en cuando como íconos o en «Más»; la línea de la partida corta; los avisos nunca bajo el vidrio.
    func testThePauseLeavesTheGameInView() throws {
        let all = try sources([""])
        func code(_ name: String) throws -> String { try XCTUnwrap(all.first { $0.name == name }, name).lines.joined(separator: "\n") }
        let piece = try code("GamePause.swift")
        let actions = try XCTUnwrap(piece.components(separatedBy: "private var actions: some View").last)
        let back = try XCTUnwrap(actions.range(of: "pause-back")), resume = try XCTUnwrap(actions.range(of: "pause-resume"))
        XCTAssertLessThan(back.lowerBound, resume.lowerBound, "«Volver» y luego «Seguir», ancho, en el rincón del pulgar")
        XCTAssertFalse(piece.contains("DSRow("), "lo de vez en cuando va como íconos, no como renglones")
        XCTAssertFalse(piece.contains("Sigues justo aquí al volver. Tu avance va a la TV") || piece.contains("Solo en este iPhone"), "sin las frases de cada vez")
        let inside = try code("GameInsideView.swift")
        XCTAssertFalse(inside.contains("Tu partida: guárdala desde el menú del juego"), "PZM-A: «Aún sin guardar en el juego»")
        XCTAssertTrue(inside.contains("\"Aún sin guardar en el juego\"") && inside.contains("Guardada en el juego \\(savedAgo) · va a la TV"), "PZM-A")
        XCTAssertTrue(inside.contains(".overlay(alignment: noticeSpot)") && inside.contains("GamePauseFormKey.self"), "los avisos se acomodan a la pausa")
        XCTAssertTrue(inside.contains("more: moreKeys"), "Trucos y Piel van como teclas")
    }

    /// PV-A (Fer, 14 dic 2026: «Como el reproductor»): la pausa de un juego se ve como los controles del reproductor, controles
    /// sueltos en vidrio oscuro, sin paneles. Falla si vuelve una franja, una barra o una tarjeta de vidrio detrás de varios
    /// controles, o si una tecla deja de ser el círculo del reproductor.
    func testThePauseLooksLikeThePlayerControls() throws {
        let all = try sources([""])
        func code(_ name: String) throws -> String { try XCTUnwrap(all.first { $0.name == name }, name).lines.joined(separator: "\n") }
        let piece = try code("GamePause.swift"), stage = try code("GamePauseStage.swift")
        let consola = try String(contentsOf: Self.iosRoot.appendingPathComponent("Engines/OrbitalPartidas/Sources/OrbitalPartidas/PausaOrbital.swift"), encoding: .utf8)
        for (name, text) in [("GamePause", piece), ("GamePauseStage", stage), ("PausaOrbital", consola)] {
            XCTAssertFalse(text.contains("gamePauseGlass") || text.contains("GamePauseGlass") || text.contains("vidrioDePausa(forma)"),
                           "\(name): sin franja ni barra de vidrio (PV-A)")
            // Un panel es un vidrio en un rectángulo redondeado; en la pausa el vidrio va en círculos y cápsulas (y en «Todos»).
            let panels = text.components(separatedBy: "\n").filter { $0.contains("glassEffect(") && $0.contains("RoundedRectangle") && !$0.contains("DS.Radius.sm") }
            XCTAssertTrue(panels.isEmpty, "\(name): sin paneles de vidrio detrás de varios controles: \(panels)")
            XCTAssertFalse(text.contains("RadialGradient(") || text.contains("dsSecondaryButton"), "\(name): sin brillos ni cajitas")
        }
        XCTAssertTrue(piece.contains("PlayerCircleGlyph(symbol: symbol, tint:"), "cada tecla es el círculo de los botones del reproductor")
        XCTAssertTrue(piece.contains("ArtVeil(kind:"), "el nombre y los controles se leen sobre el velo del reproductor (`ArtVeil`), nunca un degradado a mano")
        XCTAssertFalse(piece.contains("LinearGradient("), "el velo es `ArtVeil`")
        XCTAssertTrue(piece.contains("Tus momentos · \\(total) de \\(InsideStates.keep)") && piece.contains("Momentos · \\(total)"),
                      "tus momentos son una cápsula con la cuenta (de lado, corta)")
        XCTAssertTrue(piece.contains("DS.scrimStrong.mix(with: DS.switchOn, by: DS.Games.pauseResumeTint)"), "«Seguir» es vidrio teñido de turquesa")
        let play = try code("GamePlayView.swift")
        XCTAssertTrue(play.contains(".overlay { if paused { pause.gamePauseTransition() } }"),
                      "la pausa de muestra respeta la zona segura (en el Duo cerrado el nombre quedaba bajo la cámara)")
    }
}
