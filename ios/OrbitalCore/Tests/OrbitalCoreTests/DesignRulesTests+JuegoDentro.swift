import XCTest

/// Una sola pausa de juego, oscura y con la salida a la vista (docs/ios-interfaz.md). 2 dic: Fer no encontraba cómo volver del
/// menú de un juego. 3 dic (PX-B): la pausa clara no se leía sobre un juego claro, y la de muestra y la de dentro eran dos.
extension DesignRulesTests {
    func testGamePausesAreTheSamePause() throws {
        let all = try sources([""])
        let piece = try XCTUnwrap(all.first { $0.name == "GamePause.swift" }, "¿dónde quedó la pausa de los juegos?").lines.joined(separator: "\n")
        XCTAssertTrue(piece.contains("\"Cerrar y seguir jugando\""), "la pausa trae el ✕ que cierra y sigue")
        XCTAssertTrue(piece.contains("\"Volver a Orbital\""), "la salida de la pausa se llama «Volver a Orbital» y siempre se ve")
        for line in piece.components(separatedBy: "\n") where line.contains(".glassEffect(") {
            XCTAssertTrue(line.contains(".tint(DS.scrimStrong)"), "la pausa es de vidrio oscuro (el claro no se lee sobre un juego claro): \(line)")
        }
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
}
