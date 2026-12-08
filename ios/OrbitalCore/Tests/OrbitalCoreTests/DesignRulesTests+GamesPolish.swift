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
        XCTAssertTrue(home.contains("heroScroll.distance = y"),
                       "la barra de la portada ya no sigue lo desplazado")   // JH-B: lo desplazado solo alimenta la barra
    }

    /// JH-B (Fer, 5 dic 2026: «que no desaparezca cuando le des para abajo»): la portada de Juegos nunca sale de la pantalla;
    /// al bajar queda una barra fija con su arte, su nombre y el mismo botón «Jugar». El botón es una sola pieza para las dos,
    /// la barra se funde sin encoger con «Reducir movimiento» y no hay una copia por aparato.
    func testGamesHeroNeverLeavesTheScreen() throws {
        let home = try XCTUnwrap(sources(["Screens"]).first { $0.name == "GamesHome.swift" }).lines.joined(separator: "\n")
        let bar = try XCTUnwrap(sources(["Screens"]).first { $0.name == "GamesHeroBar.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(home.contains("GamesHeroBar("), "la portada de Juegos ya no se vuelve una barra al bajar")
        XCTAssertTrue(bar.contains("GamesHeroAction(game: game"), "la barra no usa el mismo botón que la portada")
        XCTAssertTrue(bar.contains("reduceMotion ? 1"), "la barra se encoge aunque pidas reducir movimiento")
        XCTAssertFalse(bar.contains("isPad") || bar.contains("isPhone"), "la barra no distingue aparatos")
        XCTAssertTrue(bar.contains("games-hero-bar"), "la barra perdió su identificador")
    }
}
