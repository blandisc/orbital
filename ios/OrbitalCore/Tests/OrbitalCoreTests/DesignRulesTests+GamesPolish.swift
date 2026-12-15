import XCTest

/// El pulido de Juegos tras la prueba de Fer en su iPhone (4 dic 2026, compilación 3173). Reglas en `docs/ios-interfaz.md`
/// § «Juegos: lo que se ve sin la TV y con las piezas de siempre».
extension DesignRulesTests {
    /// Juegos avisa de la TV con la misma pieza que Inicio (`DegradedNotice`, con «Reintentar» y «Descartar») y solo a quien ya
    /// tenía una TV con internet; no arma su propio aviso.
    func testGamesSaysTheTVIsOffWithTheSameNoticeAsHome() throws {
        let home = try XCTUnwrap(sources(["Screens"]).first { $0.name == "GamesHome.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(home.contains("DegradedNotice(state: .down(.orbital)"), "Juegos no usa el aviso de siempre")
        XCTAssertFalse(home.contains("DSProblem(title: Text(\"La TV no responde\")"), "Juegos armó su propio aviso de la TV")
        let at = try XCTUnwrap(home.range(of: "DegradedNotice(state: .down(.orbital)")).lowerBound
        let gate = String(home[home.index(at, offsetBy: -260)..<at])
        XCTAssertTrue(gate.contains("isConfigured"), "avisa a quien nunca conectó una TV")
        XCTAssertTrue(gate.contains("isOnline"), "sin internet ya lo dice «Sin internet»")
        XCTAssertTrue(String(home[at...].prefix(400)).contains("dismiss:"), "el aviso no deja descartarlo")
    }

    /// Un juego se ve igual en toda lista: la fila de «En tu iPhone» y «Para bajar» lleva la línea de datos de la ficha, el arte
    /// guardado manda sobre el de la TV, la barra de espacio nombra las consolas y no hay barras de avance a mano.
    func testGamesListsCarryTheFactsAndUseTheCatalogPieces() throws {
        let files = try sources(["Screens", "Platform"])
        func text(_ name: String) throws -> String { try XCTUnwrap(files.first { $0.name == name }, name).lines.joined(separator: "\n") }
        XCTAssertTrue(try text("GamesHome.swift").contains("dataParts.joined"), "la fila de una lista no lleva los datos de la ficha")
        XCTAssertTrue(try text("GamesCatalog.swift").contains("full.map(Self.memory.offline)"), "con la TV, el arte guardado no manda")
        XCTAssertTrue(try text("GameDownloads.swift").contains("GamesCatalog.keepArt"), "el arte no se guarda al abrir la app")
        let phone = try text("GamesPhoneView.swift")
        XCTAssertFalse(phone.contains("Otras consolas"), "la barra de espacio dice «otras consolas» sin nombrarlas")
        XCTAssertTrue(phone.contains("Otras: "), "la barra de espacio no nombra las demás consolas")
        for file in files where file.path.contains("Screens/Games/") {
            XCTAssertFalse(file.lines.contains { $0.contains("ProgressView(value:") }, "\(file.name): barra de avance a mano; usa `DSProgress`")
        }
    }

    /// JF-B + OD-B (Fernando, 4 dic 2026): el pie de la ficha de un juego no repite lo que ya dice otra parte. «Al abrir», «Fuera
    /// de casa» y «Mando» no vuelven: el modo rápido se avisa junto a «Jugar», OneDrive solo habla junto a «Bajar» cuando fuera de
    /// casa no se podrá bajar, y el mando vive en Ajustes y en la pausa.
    func testGameDetailFooterDoesNotRepeatWhatTheRestSays() throws {
        let detail = try XCTUnwrap(sources(["Screens"]).first { $0.name == "GameDetailView.swift" }).lines.joined(separator: "\n")
        for row in ["GameFact(label: \"Al abrir\"", "GameFact(label: \"Fuera de casa\"", "GameFact(label: \"Mando\""] {
            XCTAssertFalse(detail.contains(row), "volvió la fila \(row) al pie de la ficha")
        }
        XCTAssertTrue(detail.contains("Text(\"Modo rápido: "), "lo que le falta al modo rápido se avisa junto a «Jugar»")
        XCTAssertTrue(detail.contains("case .problem(let missing) = RapidModeProbe.quickState()"), "con el modo rápido listo no se dice nada")
        XCTAssertTrue(detail.contains("oneDriveLine(game)"), "la ficha ya no avisa de OneDrive junto a «Bajar»")
        for phrase in ["Aún no se puede bajar fuera de casa", "No se guarda en OneDrive · Fuera de casa no se podrá bajar"] {
            XCTAssertTrue(detail.contains(phrase), "falta el aviso «\(phrase)»")
        }
    }

    /// Fer (4 dic 2026): «el póster más grande y que no desaparezca al bajar». La portada de Juegos de pie es más alta que la de
    /// Inicio, no se desvanece ni se encoge al desplazar (sin `collapses`) y no depende de lo desplazado.
    func testGamesHeroStaysBigAndDoesNotVanishOnScroll() throws {
        let home = try XCTUnwrap(sources(["Screens"]).first { $0.name == "GamesHome.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(home.contains("DS.Games.heroAspect"), "la portada de Juegos perdió su proporción propia (más alta que la de Inicio)")
        XCTAssertFalse(home.contains("collapses: true"), "la portada de Juegos no se desvanece al desplazar")
    }

    /// Fer (11 dic 2026): «cuando le haces scroll para abajo aparece una tarjeta negra arriba con el nombre de un juego y Jugar;
    /// quítalo». La portada de Juegos sube con la página: no hay barra fija que la reemplace.
    func testGamesHasNoStickyBarOnScroll() throws {
        let home = try XCTUnwrap(sources(["Screens"]).first { $0.name == "GamesHome.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(home.contains("GamesHeroBar("), "volvió la barra fija de Juegos al bajar")
        XCTAssertFalse(try sources(["Screens"]).contains { $0.lines.contains { $0.contains("struct GamesHeroBar") } }, "volvió la barra fija de Juegos")
    }

    /// Fer (11 dic 2026): «la lista en tu iPhone de juegos no aparece completa». La fila «En tu iPhone» trae todo lo que está aquí,
    /// aunque también salga en la portada o en «Seguir jugando».
    func testTheOnPhoneRowIsComplete() throws {
        let home = try XCTUnwrap(sources(["Screens"]).first { $0.name == "GamesHome.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(home.contains("let phone = catalog.downloading + GameOrder.recent.apply(catalog.onPhone)\n"),
                      "la fila «En tu iPhone» vuelve a esconder juegos que están en el iPhone")
    }

    /// Fer (11 dic 2026): «un botón que sea como el regresar a Orbital y que salga una notificación que diga para regresar a
    /// Orbital pica esto»; 13 dic 2026: «que le piques y te saque el menú de pausa». Con mando no hay botones en la pantalla:
    /// el botón de inicio abre la pausa (que tiene «Volver a Orbital»), el aviso de mando conectado lo dice (también con el
    /// mando que ya estaba al abrir) y al salir el botón vuelve a ser de iOS.
    func testThePadHomeButtonGoesBackToOrbital() throws {
        let files = try sources(["Screens", "Platform"])
        let pads = try XCTUnwrap(files.first { $0.name == "GamePads.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(pads.contains("buttonHome"), "el botón de inicio del mando no se mira")   // que lo vigile `VigiaDeInicio` lo cuida HomeButtonRuleTests
        let inside = try XCTUnwrap(files.first { $0.name == "GameInsideView.swift" }).lines.joined(separator: "\n")
        // PM-A (14 dic 2026): el mismo botón la cierra si ya está abierta (`homePressed`).
        XCTAssertEqual(inside.components(separatedBy: "GamePads.onHome(pad) { homePressed() }").count
                       + inside.components(separatedBy: "GamePads.onHome(pad, pause: { homePressed() })").count - 2, 2,
                       "el botón de inicio abre la pausa con el mando que se conecta y con el que ya estaba")
        XCTAssertTrue(inside.contains("if paused { closePause() } else { askPause() }"), "abierta, el botón de inicio la cierra")
        XCTAssertTrue(inside.contains("Para la pausa, pica"), "el aviso de mando conectado no dice qué hace el botón")
        // Al salir, el botón de inicio vuelve a ser de iOS: `HomeButtonRuleTests.testLeavingStopsTheWatch`.
    }
}
