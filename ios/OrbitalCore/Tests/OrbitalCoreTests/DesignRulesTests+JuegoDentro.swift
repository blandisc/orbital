import XCTest
import OrbitalCore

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
            // `TareaDeFondo` vive en GameSession.swift (salió de GameInsideView por su tope de renglones).
            if ["RapidLaunch.swift", "GameInsideView.swift", "GameSession.swift"].contains(s.name) { XCTAssertEqual(code.components(separatedBy: "endBackgroundTask(").count - 1, s.name == "GameSession.swift" ? 1 : 0, "\(s.name): usa `TareaDeFondo`, que la cierra una sola vez (solo ella llama a iOS)") }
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
    /// Con letra muy grande (AX5 en el Duo cerrado) el aviso quedaba «…» y «S…»: el ícono y el detalle se esconden y el título
    /// toma dos renglones y se achica antes de cortarse.
    func testToastsReadWholeWithVeryLargeText() throws {
        let pill = try XCTUnwrap(try sources(["Design"]).first { $0.name == "PlayerIndicators.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(pill.contains("if let symbol, !typeSize.isAccessibilitySize {"), "con letra muy grande, el aviso sin ícono")
        XCTAssertTrue(pill.contains(".contentTransition(.numericText()).lineLimit(2).minimumScaleFactor(DS.Size.statScale)"),
                      "el título en dos renglones y se achica")
        XCTAssertTrue(pill.contains("if let detail, !typeSize.isAccessibilitySize { detail.recipe(.caption).lineLimit(2).minimumScaleFactor(DS.Size.statScale) }"),
                      "el detalle en dos renglones y se achica; con letra muy grande, solo el título")
        XCTAssertTrue(pill.contains("            }\n            .fixedSize(horizontal: false, vertical: true)   // con letra muy grande"),
                      "el aviso toma el alto de sus dos renglones")
        // Regla 16 (15 dic 2026): el aviso de la app (`Toast`, el ámbar al volver de un juego) se cortaba en «E…» con letra muy
        // grande. Todo aviso que flota se lee entero: sin ícono ni dato con letra muy grande, y lo que tiene tope de renglones se achica.
        let design = try sources(["Design"])
        let toast = try XCTUnwrap(design.first { $0.name == "PlayerControls.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(toast.contains("if typeSize.isAccessibilitySize { EmptyView() } else if let art {"), "el aviso de la app, sin ícono con letra muy grande")
        XCTAssertTrue(toast.contains("if let detail, !typeSize.isAccessibilitySize { detail"), "el aviso de la app, sin dato con letra muy grande")
        XCTAssertTrue(toast.contains(".lineLimit(titleLines).minimumScaleFactor(DS.Size.statScale)"),
                      "con letra muy grande el título toma más renglones (en dos quedaba «…hazlo…»)")
        for (file, start) in [("PlayerControls.swift", "struct Toast: View"), ("PlayerIndicators.swift", "struct DSToastPill: View"), ("StoryScenes.swift", "struct SceneNotice: View")] {
            let lines = try XCTUnwrap(design.first { $0.name == file }).lines
            let from = try XCTUnwrap(lines.firstIndex { $0.hasPrefix(start) }, start)
            let to = lines[(from + 1)...].firstIndex { $0.hasPrefix("struct ") || $0.hasPrefix("extension ") } ?? lines.endIndex
            let cut = lines[from..<to].filter { $0.contains(".lineLimit(") && !$0.contains(".minimumScaleFactor(") }
            XCTAssertEqual(cut, [], "\(start): con tope de renglones y sin achicarse, la letra muy grande lo corta en «…»")
        }
    }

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
        // Revisión de 3cb2b184a (14 dic 2026): con `ViewThatFits`, «Tus momentos» iba dos veces y cada copia tenía su estado;
        // al abrirlo (o al salir «Guardando el momento…») dejaba de caber, saltaba a la otra copia y se cerraba solo. Y los
        // avisos se medían solo en la copia que cabía: en la que se desliza, «Momento guardado» caía encima del nombre.
        XCTAssertFalse(piece.contains("ViewThatFits("), "un solo ScrollView que se desliza solo si no cabe, sin copias")
        XCTAssertEqual(piece.components(separatedBy: "moments;").count - 1, 2, "«Tus momentos» va una vez de pie y una acostada")
        XCTAssertTrue(piece.contains("private var headBottom: CGFloat { headHeight + DS.Games.pauseAir * 2 }"),
                      "los avisos van bajo el nombre también cuando lo de arriba se desliza")
        XCTAssertTrue(piece.contains(".onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }"), "el nombre se mide en la única versión")
        XCTAssertTrue(piece.contains("above: scrolls ? paneHeight - scrollFrame.maxY : nil") && inside.contains("case .abajo: pauseSpot.above == nil ? .top : .bottom"),
                      "si lo de arriba se desliza, los avisos van justo encima de «Volver | Seguir» (debajo del nombre quedaban fuera)")
    }

    /// Regla 16 (15 dic 2026, la pasada final de capturas): la pausa no se encima con nada. Los botones de la pantalla se van
    /// todos por igual (L y R quedaban a todo color, Select y Start a medias detrás de «Guardado rápido»); con el DS de pie va
    /// del ancho de sus pantallas («Mario Kart DS» se salía por su orilla); acostada, el juego va junto a la columna (su nombre
    /// pasaba por debajo y se cortaba); y el letrero del juego no sale dos veces. Fuera de la pausa: con pocos juegos las cajas
    /// toman lo ancho (en el Duo abierto salían dos enormes con el nombre fuera) y un juego sin arte va sobre el color de su
    /// consola (franja gris).
    func testThePauseNeverOverlapsTheGameOrItsButtons() throws {
        let all = try sources([""])
        func code(_ name: String) throws -> String { try XCTUnwrap(all.first { $0.name == name }, name).lines.joined(separator: "\n") }
        let play = try code("GamePlayView.swift"), stage = try code("GamePauseStage.swift"), piece = try code("GamePause.swift")
        XCTAssertEqual(play.components(separatedBy: "GameTouchPad(").count - 1, play.components(separatedBy: ".pausedAway(paused)").count - 1,
                       "cada juego de botones de la pantalla se va en pausa")
        XCTAssertTrue(play.contains("func pausedAway(_ paused: Bool) -> some View { opacity(paused ? 0 : 1).allowsHitTesting(!paused)"),
                      "en pausa, los botones se van todos por igual y no se tocan")
        XCTAssertTrue(play.contains(".environment(\\.gamePauseWidth, dsWidth)") && play.contains("Self.dsScreenHeight(screen) * DS.Games.dsAspect")
                        && piece.contains(".frame(maxWidth: min(DS.Games.pauseWidth, gameWidth ?? .infinity), maxHeight: .infinity)"),
                      "con el DS de pie, la pausa va del ancho de sus pantallas")
        XCTAssertTrue(play.contains("GamePauseStage(screen: GameScreen(") && stage.contains("if case .lado(let left) = form, let frozen { game(frozen"),
                      "acostada, el juego de muestra va junto a la columna, como la foto congelada de los de verdad")
        XCTAssertTrue(play.contains("if !paused { Text(label ?? LocalizedStringKey(game.title))"), "en pausa, el nombre solo en la pausa")
        let consoles = try code("GamesView.swift")
        XCTAssertFalse(consoles.contains("count: 2) }"), "con pocos juegos, ni dos columnas fijas")
        XCTAssertTrue(consoles.contains("GridItem(.adaptive(minimum: DS.Games.gridFewMin)"), "con pocos juegos, tantas cajas como quepan")
        XCTAssertTrue(try code("Posters.swift").contains(".background { glow(DS.Games.ConsoleTint.color("),
                      "un juego sin arte va sobre el color de su consola, no sobre gris")
        // Lo que se acomoda en reposo arriba de las barras de abajo cuenta con la tira «Jugando en la consola» cuando está: la
        // tira tapaba la fila Favorito · Más · Bajar y «Ajustes para jugar».
        let projection = try code("Projection.swift"), ficha = try code("GameDetailView.swift"), fit = try code("GameDetailPieces.swift")
        XCTAssertTrue(projection.contains("environment(\\.tabAccessoryRoom, isEnabled ? DS.Toast.accessoryRoom : 0)"),
                      "la tira de abajo dice cuánto ocupa a todas las pantallas")
        XCTAssertTrue(ficha.contains("GameHeroFit.aspect(width: width, base: base, extra: extra, below: belowHero, accessory: accessoryRoom")
                        && fit.contains("let room = WindowMetrics.column.height - DS.Toast.clearance - accessory - extra - DS.Layout.titleToContent - below"),
                      "el arte de la ficha del juego cede hasta que la fila de acciones quede arriba de las pestañas y la tira")
        XCTAssertTrue(fit.contains("if abs(new - below.wrappedValue) >= 1"), "la fila se mide con umbral: sin él la ficha se congelaba")
    }

    /// PV-A (Fer, 14 dic 2026: «Como el reproductor»): la pausa de un juego se ve como los controles del reproductor, controles
    /// sueltos en vidrio oscuro, sin paneles. Falla si vuelve una franja, una barra o una tarjeta de vidrio detrás de varios
    /// controles, o si una tecla deja de ser el círculo del reproductor.
    func testThePauseLooksLikeThePlayerControls() throws {
        let all = try sources([""])
        func code(_ name: String) throws -> String { try XCTUnwrap(all.first { $0.name == name }, name).lines.joined(separator: "\n") }
        let piece = try code("GamePause.swift"), stage = try code("GamePauseStage.swift"), moments = try code("GameMoments.swift")
        let consola = try String(contentsOf: Self.iosRoot.appendingPathComponent("Engines/OrbitalPartidas/Sources/OrbitalPartidas/PausaOrbital.swift"), encoding: .utf8)
        // Sin paneles: cada vidrio es un círculo o una cápsula, recortado a su forma, y no hay otros.
        XCTAssertEqual(Self.pauseGlassOffenders(piece, kind: .orbital), [], "GamePause: solo círculos y cápsulas de vidrio")
        // CL-C (Fer, 14 dic 2026): la pausa, del color de lo que juegas, con la pieza de las hojas del reproductor.
        XCTAssertFalse(piece.contains(".glassEffect(.regular.interactive(), in:"), "GamePause: el vidrio gris de siempre ya no; va `playerSheetGlass`")
        XCTAssertEqual(piece.components(separatedBy: "sheetGlass: true, glyphSize:").count - 1, 2, "las teclas y «Guardar momento», en el vidrio teñido")
        for host in ["GameInsideView.swift", "GamePlayView.swift", "GameAwayPause.swift"] {
            XCTAssertTrue(try code(host).contains(".playerSheetTint(art: game.colorArt)"), "\(host): la pausa toma el color del juego")
        }
        // Con letra muy grande, acostada, el nombre y la línea se partían letra por letra: se achican (las dos pausas).
        XCTAssertTrue(piece.contains(".lineLimit(2).minimumScaleFactor(headShrink)") && piece.contains(".lineLimit(bigType ? 2 : nil).minimumScaleFactor(headShrink)")
                      && consola.contains(".lineLimit(2).minimumScaleFactor(achicarCabeza)"), "el nombre del juego se achica, no se parte letra por letra")
        XCTAssertTrue(piece.contains(".minimumScaleFactor(DS.Size.statScale).dsChromeType()"), "«Momentos · 2» con tope de letra: con letra muy grande quedaba «M…»")
        XCTAssertTrue(piece.contains("DS.Symbol.missingGame).font(DS.TextRecipe.secondary.font).foregroundStyle(DS.textMuted).dsChromeType()"),
                      "sin momentos, el ícono de la cápsula también con tope (con letra muy grande se salía de ella)")
        // Regla 16 (15 dic 2026): con letra muy grande, «Tus momentos» cortaba «hace…» y «Guard…», y el accesorio de la barra
        // («Elden Ring · Jugando en la consola») se salía y se encimaba sobre «Jugar».
        XCTAssertEqual(moments.components(separatedBy: ".momentCaption(big: typeSize.isAccessibilitySize)").count - 1, 2, "los pies de foto de los momentos se leen enteros")
        XCTAssertTrue(try code("Projection.swift").contains("tabViewBottomAccessory(isEnabled: isEnabled) { content().dsChromeType() }"),
                      "el accesorio de la barra de pestañas es una barra fija: su letra tiene tope")
        XCTAssertTrue(try code("GameDetailView.swift").contains("let base = typeSize.isAccessibilitySize ? DS.TitleAction.heroAspectMaxLarge"),
                      "con letra de accesibilidad el arte de la ficha del juego cede, como en la de una película: «Jugar» a la vista")
        XCTAssertTrue(piece.contains("private var headShrink: CGFloat { bigType ? DS.Games.pauseNameShrink : 1 }"), "el nombre, nunca más chico que con letra normal")
        XCTAssertTrue(piece.contains("let big = inline || typeSize.isAccessibilitySize") && piece.contains(".lineLimit(big ? 1 : 2).minimumScaleFactor(big ? DS.Games.pauseNameShrink : 1)"),
                      "«Todos» y las teclas: ícono con tope y nombre en un renglón que se achica")
        // Y la de las consolas (`PausaOrbital`): el color va resuelto en el pedido del buzón, con la misma cuenta.
        XCTAssertTrue(try code("GameLaunchView.swift").contains("tinte: await GamePauseTint.forConsole(tint, art: game.colorArt))"), "la pausa de la consola, del color del juego")
        XCTAssertTrue(stage.contains("group.addTask { try? await Task.sleep(for: DS.Games.pauseTintWait) }"), "un «Jugar» rápido espera el color un instante, con tope")
        XCTAssertTrue(stage.contains("Demo.sheetHue.flatMap(ArtColors.sheetColors(hue:)) ?? colors?.sheet)?.glass") && stage.contains("PlayerSheetTint.alpha]"),
                      "el color de la consola sale de la pieza de las hojas, no de valores copiados")
        XCTAssertEqual(Self.pauseGlassOffenders(stage, kind: .orbital), [], "GamePauseStage: sin vidrio propio")
        XCTAssertEqual(Self.pauseGlassOffenders(consola, kind: .consola), [], "PausaOrbital: solo vidrioDePausa(Circle()) y vidrioDePausa(Capsule())")
        XCTAssertEqual(piece.components(separatedBy: ".playerSheetGlass(in:").count - 1, 3,
                       "GamePause: «Volver» (cápsula y, de lado, círculo) y la cápsula de momentos, teñidos (las teclas usan el círculo del reproductor)")
        XCTAssertEqual(piece.components(separatedBy: ".glassEffect(").count - 1, 1, "GamePause: «Seguir», el único con su propio tinte")
        XCTAssertEqual(stage.components(separatedBy: ".glassEffect(").count - 1, 0)
        XCTAssertEqual(consola.components(separatedBy: ".vidrioDePausa(").count - 1, 4, "PausaOrbital: la tecla, «Volver» (círculo y cápsula) y «Seguir»")
        for (name, text) in [("GamePause", piece), ("GamePauseStage", stage), ("PausaOrbital", consola)] {
            XCTAssertFalse(text.contains("RadialGradient(") || text.contains("dsSecondaryButton"), "\(name): sin brillos ni cajitas")
        }
        XCTAssertTrue(piece.contains("PlayerCircleGlyph(symbol: symbol, tint:"), "cada tecla es el círculo de los botones del reproductor")
        XCTAssertTrue(piece.contains("GamePauseKeyLabel(name: Text(\"Todos\")"), "«Todos» es una tecla más, no una cajita")
        XCTAssertTrue(piece.contains("ArtVeil(kind:") && !piece.contains("LinearGradient("), "el velo es `ArtVeil`, nunca un degradado a mano")
        XCTAssertTrue(piece.contains("Tus momentos · \\(total) de \\(InsideStates.keep)") && piece.contains("Momentos · \\(total)"),
                      "tus momentos son una cápsula con la cuenta (de lado, corta)")
        XCTAssertTrue(piece.contains(".glassEffect(.regular.tint(DS.Games.pauseResumeTint).interactive(), in: Capsule())"), "«Seguir» es vidrio teñido de turquesa")
        let play = try code("GamePlayView.swift")
        XCTAssertTrue(play.contains(".overlay { if paused { pause.gamePauseTransition() } }"),
                      "la pausa de muestra respeta la zona segura (en el Duo cerrado el nombre quedaba bajo la cámara)")
        // Revisión de PV-A (14 dic 2026).
        XCTAssertEqual(piece.components(separatedBy: ".frame(maxWidth: .infinity, alignment: big ? .leading : .center)").count - 1, 2,
                       "las teclas (y «Más») en columnas iguales: los centros parejos")
        XCTAssertTrue(piece.contains("Spacer(minLength: 0)   // «Guardar» en la orilla"), "«Guardar» en la orilla derecha")
        XCTAssertTrue(piece.contains("@ScaledMetric(relativeTo: .subheadline) private var resumeHeight = DS.Games.pauseResume")
                      && piece.contains(".frame(width: actionHeight, height: actionHeight)") && piece.contains(".frame(maxWidth: .infinity, minHeight: actionHeight)"), "de lado, «Volver» del alto de «Seguir»")
        // Revisión de 4613064fb: con letra muy grande, de pie, una encima de la otra (lado a lado «Seguir» se cortaba). AX1-B
        // (Fer, 14 dic 2026): acostado, «Volver» sigue en su círculo junto a «Seguir», en un renglón; círculo e ícono con tope
        // (`pauseBackGlyph`) y «Seguir» con el resto, que se achica antes de cortarse (con el círculo creciendo quedaba «S…»).
        XCTAssertTrue(piece.contains("private var actionsStacked: Bool { bigType && !backIsCircle }")
                      && piece.contains("private var backIsCircle: Bool { layout.form.deLado && backWord == \"Volver\" }")
                      && piece.contains("let order = actionsStacked ? AnyLayout(VStackLayout(spacing: DS.Space.s2)) : AnyLayout(HStackLayout(spacing: DS.Space.s2))")
                      && piece.contains("if backIsCircle {   // acostado, también con letra muy grande (AX1-B)")
                      && piece.contains(".resizable().scaledToFit().fontWeight(DS.Weight.strong)\n                                .frame(width: DS.Games.pauseBackGlyph, height: DS.Games.pauseBackGlyph)")
                      && !piece.contains("resumeRow")
                      && piece.contains("actionLabel(resumeWord, symbol: \"play.fill\")\n                    .lineLimit(1).minimumScaleFactor(bigType ? DS.Games.pauseResumeShrink : DS.Size.statScale)")
                      && piece.contains("private var actionHeight: CGFloat { bigType ? DS.Games.pauseResume : resumeHeight }"),
                      "con letra muy grande, de pie «Volver» encima de «Seguir» y acostado en su círculo al lado, sin el alto escalado")
        // MD1-B (Fer, 14 dic 2026): acostado, el último momento llena el ancho de la columna.
        XCTAssertTrue(piece.contains("if layout.form.deLado { wide(last) } else { row }")
                      && piece.contains("GameMomentButton(moment: last, open: open, delete: delete, caption: false)"),
                      "acostado, el último momento a todo lo ancho, con cuándo fue y «Todos» debajo")
        XCTAssertTrue(piece.contains("symbol: \"play.fill\")\n                    .lineLimit(1).minimumScaleFactor(bigType ? DS.Games.pauseResumeShrink : DS.Size.statScale)")
                      && piece.contains("symbol: backSymbol)\n                        .lineLimit(1).minimumScaleFactor(DS.Size.statScale)"),
                      "«Seguir» y «Volver» en un renglón que se achica (acostado con letra muy grande se partían letra por letra)")
        XCTAssertTrue(piece.contains("if bigType { Text(title).recipe(.labelLarge, color: DS.text) } else { Label(title, systemImage: symbol).recipe(.labelLarge, color: DS.text) }")
                      && piece.components(separatedBy: "actionLabel(").count - 1 == 3,   // la definición y las dos acciones
                       "con letra muy grande, «Volver» y «Seguir» solo con la palabra (el ícono la cortaba)")
        // El velo acostado va del lado del juego y se voltea con la columna; los avisos de giro los enciende la pausa misma.
        XCTAssertTrue(piece.contains(".background { GamePauseVeil(form: layout.form).padding(left ? .trailing : .leading, -DS.Games.pauseSideVeil) }"),
                      "acostado, el velo se alarga hacia el juego (no hacia la orilla de la pantalla)")
        XCTAssertTrue(piece.contains(".scaleEffect(x: left ? 1 : -1)"), "acostado con la columna a la derecha, el velo se voltea")
        XCTAssertTrue(stage.contains(".onAppear { Orientation.beginDeviceNotifications() }")
                      && stage.contains(".onDisappear { Orientation.endDeviceNotifications() }"),
                      "la pausa enciende sus propios avisos de giro (la de regreso de una consola se abre sin el juego)")
        XCTAssertTrue(stage.contains("guard await Task.nap(for: DS.Games.pauseRotateSettle) else { return }"), "vuelve a ver la isla cuando termina de girar")
        // D2-C (15 dic 2026): la pausa que llega de una app de consola dice «Terminar y volver» y «Seguir jugando»; las
        // palabras son parámetros con «Volver» y «Seguir» de siempre.
        // Revisión del 15 dic 2026: acostado, «Terminar y volver» se escribe y con su propio ícono (no el círculo de «Volver»).
        XCTAssertTrue(piece.contains("actionLabel(backWord, symbol: backSymbol)") && piece.contains("var backSymbol = \"arrow.uturn.backward\"")
                      && piece.contains("actionLabel(resumeWord, symbol: \"play.fill\")")
                      && piece.contains("var backWord: LocalizedStringKey = \"Volver\"") && piece.contains("var resumeWord: LocalizedStringKey = \"Seguir\""),
                      "«Volver» y «Seguir» con la misma letra: la jerarquía la da el turquesa")
        XCTAssertTrue(piece.contains(".accessibilityLabel(key.name)"), "VoiceOver dice el nombre de la tecla, no su ícono")
        XCTAssertTrue(piece.contains(".accessibilityValue(expanded ? Text(\"Abierta\") : Text(\"Cerrada\"))"), "la cápsula dice si está abierta")
        XCTAssertTrue(piece.contains("GameMomentPhoto(photo: last.photo, round: true)") && !piece.contains("GameMomentPhoto(photo: moments.first?.photo)"),
                      "la foto de la cápsula, redonda como ella; sin momentos, solo el ícono")
        XCTAssertTrue(moments.components(separatedBy: ".strokeBorder(DS.hairline, lineWidth: DS.Stroke.hairline)").count - 1 == 2, "las fotos con su orilla: no se pierden en un juego oscuro")
        XCTAssertTrue(piece.contains("controlsTop: veilControls") && piece.contains("-DS.Games.pauseSideVeil)"),
                      "el velo pegado a los controles (de pie) y a la columna (acostado), no a partes fijas de la pantalla")
        XCTAssertEqual(stage.components(separatedBy: "ignoresSafeArea").count - 1, 1, "acostado, el juego respeta la zona segura (la isla); solo el fondo llega a la orilla")
        XCTAssertTrue(stage.contains(".background { DS.video.ignoresSafeArea() }"))
        // El velo de las consolas, con los valores del `ArtVeil` de Orbital (suave bajo el nombre, firme bajo los controles).
        let plan = try String(contentsOf: Self.iosRoot.appendingPathComponent("Engines/OrbitalPartidas/Sources/OrbitalPartidas/PlanDePausa.swift"), encoding: .utf8)
        XCTAssertTrue(plan.contains("veloArriba: Double = \(DesignTokens.Opacity.scrim), veloAbajo: Double = \(DesignTokens.Opacity.scrimStrong)"),
                      "el velo de PausaOrbital tiene los valores del de Orbital")
    }

    /// Qué de la pausa no es un control suelto de vidrio: un vidrio que no es círculo ni cápsula, un vidrio sin recortar (el
    /// tinte no llega a la orilla), un rectángulo redondeado o un material (un panel). En la de las consolas, el vidrio solo va
    /// en `vidrioDePausa` y se llama con un círculo o una cápsula escritos ahí (no una forma guardada en una variable).
    enum PauseKind { case orbital, consola }
    static func pauseGlassOffenders(_ text: String, kind: PauseKind) -> [String] {
        let lines = text.components(separatedBy: "\n")
        var offenders: [String] = []
        for (i, line) in lines.enumerated() {
            let code = line.components(separatedBy: "//").first ?? line
            if code.contains("RoundedRectangle") || code.contains(".rect(") || code.contains("Material") { offenders.append(line) }
            switch kind {
            case .orbital:
                guard code.contains(".glassEffect(") || code.contains(".playerSheetGlass(") else { continue }
                let shape = code.contains("in: Circle())") ? "Circle()" : code.contains("in: Capsule())") ? "Capsule()" : nil
                let next = i + 1 < lines.count ? lines[i + 1] : ""
                if shape == nil || !next.contains(".clipShape(\(shape ?? ""))") { offenders.append(line) }
            case .consola:
                if code.contains(".glassEffect("), !code.contains("in: forma)") { offenders.append(line) }
                if code.contains(".vidrioDePausa("), !code.contains(".vidrioDePausa(Circle()") && !code.contains(".vidrioDePausa(Capsule()") {
                    offenders.append(line)
                }
            }
        }
        return offenders
    }

    /// La prueba de arriba de verdad ve un panel: el viejo (una forma guardada en una variable, vidrio grande) y uno de la
    /// consola; y deja pasar un control suelto bien hecho.
    func testThePauseGlassCheckSeesAPanel() {
        let oldPanel = """
            let shape = RoundedRectangle(cornerRadius: DS.Games.pauseRadius, style: .continuous)
            content.background { shape.fill(.clear).glassEffect(.regular.tint(DS.scrimStrong), in: shape) }
            """
        XCTAssertEqual(Self.pauseGlassOffenders(oldPanel, kind: .orbital).count, 2)
        XCTAssertEqual(Self.pauseGlassOffenders("x.glassEffect(.regular, in: .rect(cornerRadius: 20))\n.clipShape(Capsule())", kind: .orbital).count, 2,
                       "un panel redondeado: la forma y el vidrio que no es círculo ni cápsula")
        XCTAssertEqual(Self.pauseGlassOffenders("Capsule().fill(.clear)\n.glassEffect(.regular.interactive(), in: Capsule())\n.padding()", kind: .orbital).count, 1,
                       "sin recortar, el tinte no llega a la orilla")
        XCTAssertEqual(Self.pauseGlassOffenders("let panel = Capsule()\nvista.vidrioDePausa(panel)", kind: .consola).count, 1)
        XCTAssertEqual(Self.pauseGlassOffenders("vista.background(.ultraThinMaterial)", kind: .consola).count, 1)
        XCTAssertEqual(Self.pauseGlassOffenders("Capsule().fill(.clear)\n.glassEffect(.regular.interactive(), in: Capsule())\n.clipShape(Capsule())", kind: .orbital), [])
        XCTAssertEqual(Self.pauseGlassOffenders("x.vidrioDePausa(Circle())\ny.vidrioDePausa(Capsule(), tinte: t)", kind: .consola), [])
    }
}
