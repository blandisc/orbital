import XCTest

/// El iPhone Duo abierto y acostado (951 × 669; el pliegue, ≈ 40 pt en medio). Solo corre ahí: en otro aparato se salta.
/// - DU4-A: el control de la TV va en la mitad derecha, del pliegue a la orilla; lo de la izquierda se sigue usando (las
///   pestañas cambian con el control abierto) y el control se cierra y se vuelve a abrir.
/// - DU2-B: en la ficha, lo que se hace termina antes del pliegue y la sinopsis empieza después.
final class DuoOpenUITests: XCTestCase {
    private func launch(_ extra: [String], standing: Bool = false) throws -> XCUIApplication {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "solo en iPhone")
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-free-tabs", "-demo-appearance", "dark"] + extra
        app.launch()
        let f = app.windows.firstMatch.frame
        try XCTSkipUnless(min(f.width, f.height) >= 600 && (f.width > f.height) != standing, "solo el Duo abierto")
        return app
    }

    /// XCUITest no gira el Duo: las de pie corren con el simulador ya de pie (`rotate` de la herramienta); acostado, se saltan.
    /// De pie, el pliegue cruza a lo ancho: de la mitad menos 20 a la mitad más 20.
    private func foldY(_ app: XCUIApplication) -> ClosedRange<CGFloat> {
        let mid = app.windows.firstMatch.frame.midY
        return (mid - 20)...(mid + 20)
    }

    /// Lo que cae en el pliegue: de la mitad menos 20 a la mitad más 20.
    private func fold(_ app: XCUIApplication) -> ClosedRange<CGFloat> {
        let mid = app.windows.firstMatch.frame.midX
        return (mid - 20)...(mid + 20)
    }

    func testTheRemoteTakesTheRightHalfAndTheLeftKeepsWorking() throws {
        let app = try launch(["-demo-tv-now", "-demo-open", "remote-full"])
        let close = app.buttons["remote-panel-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 30), "el control abre como panel, no como hoja")
        let pad = app.descendants(matching: .any)["Pad de la TV"]
        XCTAssertTrue(pad.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(pad.frame.minX, fold(app).upperBound, "el control empieza después del pliegue")
        XCTAssertLessThanOrEqual(pad.frame.maxX, app.windows.firstMatch.frame.maxX)

        let explore = app.tabBars.buttons["Explorar"]
        XCTAssertTrue(explore.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(explore.frame.maxX, fold(app).lowerBound, "las pestañas quedan en la mitad de la izquierda")
        explore.tap()
        XCTAssertTrue(explore.waitForSelected(timeout: 5), "con el control abierto, las pestañas se siguen tocando")
        XCTAssertTrue(close.exists, "y el control sigue abierto")

        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "el control se cierra")
    }

    func testTheTitleSplitsAtTheFold() throws {
        let app = try launch(["-demo-tmdb", "-demo-title", "series:tt0386676"])
        let play = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Continuar'")).firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 30))
        XCTAssertLessThanOrEqual(play.frame.maxX, fold(app).lowerBound, "«Continuar» termina antes del pliegue")
        let synopsis = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Sinopsis'")).firstMatch
        XCTAssertTrue(synopsis.exists)
        XCTAssertGreaterThanOrEqual(synopsis.frame.minX, fold(app).upperBound, "la sinopsis empieza después")
        XCTAssertTrue(app.buttons["Episodios"].firstMatch.exists)
        XCTAssertLessThan(app.buttons["Episodios"].firstMatch.frame.minY, app.windows.firstMatch.frame.maxY, "los episodios se asoman")
    }
}

extension DuoOpenUITests {
    /// IA1-A: acostado, la portada va a todo lo ancho con su texto y «Ver» en la mitad izquierda; «Seguir viendo» va debajo,
    /// en pares, uno por mitad, y el pliegue cae entre dos tarjetas (FD1-B). Ya no hay panel a la derecha.
    func testHomeFillsBothHalvesWithoutCrossingTheFold() throws {
        let app = try launch([])
        let watch = app.buttons.matching(NSPredicate(format: "label == 'Ver'")).firstMatch
        XCTAssertTrue(watch.waitForExistence(timeout: 30))
        XCTAssertLessThanOrEqual(watch.frame.maxX, fold(app).lowerBound, "«Ver» queda en la mitad izquierda")
        XCTAssertFalse(app.otherElements["home-board-panel"].exists, "sin panel que decida la mitad derecha")
        let head = app.buttons["home-all-continue"]
        XCTAssertTrue(head.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(head.frame.minY, watch.frame.maxY, "«Seguir viendo» va debajo de la portada")
        let tabs = Set(app.tabBars.buttons.allElementsBoundByIndex.map(\.label))
        let cards = app.buttons.allElementsBoundByIndex.filter {
            $0.frame.minY > head.frame.maxY && $0.frame.minY < head.frame.maxY + 60 && $0.frame.width > 120 && !tabs.contains($0.label)
        }
        XCTAssertGreaterThanOrEqual(cards.count, 2, "se ven tarjetas de «Seguir viendo»: \(app.buttons.allElementsBoundByIndex.filter { $0.frame.minY > head.frame.maxY }.prefix(6).map { "\($0.label) \($0.frame)" })")
        for card in cards where card.frame.maxX < app.windows.firstMatch.frame.maxX {
            // FD1-B: sin franja; en reposo el pliegue cae en la costura entre dos tarjetas: ninguna pasa por la mitad exacta.
            let middle = (fold(app).lowerBound + fold(app).upperBound) / 2
            XCTAssertFalse(card.frame.minX < middle && card.frame.maxX > middle, "«\(card.label)» queda partida por el pliegue")
        }
        XCTAssertTrue(app.otherElements["home-remote"].exists || app.buttons["home-remote"].exists, "el control va en el renglón de la hora")
    }

    /// De pie, la portada (con «Ver») termina antes del pliegue y «Seguir viendo» empieza después; en la ficha, el arte arriba
    /// y «Continuar» abajo, nunca en el pliegue.
    func testStandingSplitsAtTheFold() throws {
        let app = try launch([], standing: true)
        let watch = app.buttons.matching(NSPredicate(format: "label == 'Ver'")).firstMatch
        XCTAssertTrue(watch.waitForExistence(timeout: 30))
        XCTAssertLessThanOrEqual(watch.frame.maxY, foldY(app).lowerBound, "«Ver» queda en la mitad de arriba")
        let head = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Seguir viendo'")).firstMatch
        XCTAssertTrue(head.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(head.frame.minY, foldY(app).upperBound, "«Seguir viendo» empieza en la de abajo")

        let title = try launch(["-demo-tmdb", "-demo-title", "series:tt0386676"], standing: true)
        let play = title.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Continuar'")).firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 30))
        XCTAssertGreaterThanOrEqual(play.frame.minY, foldY(title).upperBound, "«Continuar» empieza después del pliegue")
        // De pie la ficha va en una columna: los episodios también tienen que armarse (antes quedaba un hueco bajo la sinopsis).
        title.swipeUp()
        let season = title.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Temporada'")).firstMatch
        XCTAssertTrue(season.waitForExistence(timeout: 10), "los episodios salen en la ficha del Duo de pie")
    }

    /// DU5-A de pie («control de mesa»): arriba lo que suena (el renglón con la pausa y su arte, hasta antes del pliegue) y el
    /// control desde después del pliegue. La pausa de arriba se toca de ida y vuelta. Antes la mitad de arriba quedaba vacía.
    func testStandingRemoteShowsWhatPlaysAboveTheFold() throws {
        let app = try launch(["-demo-tv-now", "-demo-open", "remote-full"], standing: true)
        let pause = app.buttons["Pausa"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 30))
        XCTAssertLessThanOrEqual(pause.frame.maxY, foldY(app).lowerBound, "lo que suena, en la mitad de arriba")
        let voice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Dile a Orbital'")).firstMatch
        XCTAssertTrue(voice.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(voice.frame.minY, foldY(app).upperBound, "el control empieza después del pliegue")
        pause.tap()
        let resume = app.buttons["Seguir viendo"].firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 10), "la pausa responde")
        resume.tap()
        XCTAssertTrue(app.buttons["Pausa"].firstMatch.waitForExistence(timeout: 10), "y vuelve")
    }
}

private extension XCUIElement {
    func waitForSelected(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline { if isSelected { return true }; usleep(200_000) }
        return isSelected
    }
}

extension DuoOpenUITests {
    /// Acostado, tocar un póster abre su ficha a pantalla completa, como de pie (Fernando, 1 dic 2026: en la mitad derecha
    /// «se abre como si fuera otra aplicación»; antes DX1). «Atrás» regresa a la lista.
    func testATitleOpensFullScreenLikeStanding() throws {
        let app = try launch(["-demo-tab", "2"])
        let posters = app.buttons.matching(identifier: "title-link")
        XCTAssertTrue(posters.firstMatch.waitForExistence(timeout: 30))
        posters.firstMatch.tap()
        let play = app.buttons["title-play"]
        XCTAssertTrue(play.waitForExistence(timeout: 15), "abre su ficha")
        XCTAssertFalse(app.buttons["title-panel-close"].exists, "no en un panel aparte")
        XCTAssertFalse(posters.firstMatch.isHittable, "la ficha tapa la lista: es la pantalla, no media")
        XCTAssertLessThanOrEqual(play.frame.maxY, barTop(app), "«Ver» se ve arriba de la barra sin deslizar")
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(posters.firstMatch.waitForExistence(timeout: 10), "«Atrás» regresa a la lista")
    }

    /// La ficha de un juego (7 dic 2026): con la portada de 420 pt, «Jugar» quedaba bajo la barra y la tira de lo que se juega.
    func testThePlayButtonOfAGameSitsAboveTheBar() throws {
        let app = try launch(["-demo-games", "-demo-tab", "4", "-demo-game", "emerald"])
        let play = app.buttons["Jugar"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 30), "abre la ficha del juego")
        XCTAssertLessThanOrEqual(play.frame.maxY, barTop(app), "«Jugar» se ve arriba de la barra sin deslizar")
        XCTAssertTrue(play.isHittable)
    }

    /// De pie (8 dic 2026, Fer: «sigue sin estar centrado como en las películas»): la ficha de un juego y la de una película
    /// ponen su botón principal al centro y del mismo ancho.
    func testTheGameHeadIsCenteredLikeAMovieStanding() throws { try assertGameHeadCentered(standing: true) }

    /// Acostado también al centro (Fernando, 8 dic 2026: «que esté centrada»; a la izquierda dejaba media pantalla vacía).
    func testTheGameHeadIsCenteredLyingDown() throws { try assertGameHeadCentered(standing: false) }

    private func assertGameHeadCentered(standing: Bool) throws {
        let app = try launch(["-demo-games", "-demo-tab", "4", "-demo-game", "emerald"], standing: standing)
        let play = app.buttons["Jugar"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 30), "abre la ficha del juego")
        let mid = app.windows.firstMatch.frame.midX
        XCTAssertEqual(play.frame.midX, mid, accuracy: 2, "«Jugar» al centro")
        XCTAssertLessThanOrEqual(play.frame.maxY, barTop(app), "y a la vista sin deslizar")
        let title = app.staticTexts["Pokémon Esmeralda"].firstMatch
        if title.exists { XCTAssertEqual(title.frame.midX, mid, accuracy: 2, "el nombre al centro") }
        // Todo en la misma columna (la captura de Pikmin del 8 dic: los mosaicos a la izquierda, la descripción a lo ancho y la
        // línea de datos bajo la pestaña de la orilla).
        let favorite = app.buttons["game-favorite"].firstMatch
        XCTAssertTrue(favorite.waitForExistence(timeout: 5))
        XCTAssertEqual(favorite.frame.minX, play.frame.minX, accuracy: 1, "los mosaicos empiezan donde «Jugar»")
        XCTAssertGreaterThan(play.frame.minX, 60, "lejos de la orilla (la pestaña lateral no tapa nada)")
        let about = app.buttons["game-about-more"].firstMatch
        if about.exists { XCTAssertGreaterThanOrEqual(about.frame.minX, play.frame.minX - 1, "la descripción, en la misma columna") }
    }

    /// Donde empieza lo que flota abajo: la barra de pestañas o, si está, la tira de lo que se juega o se ve.
    private func barTop(_ app: XCUIApplication) -> CGFloat {
        let bar = app.tabBars.firstMatch
        var top = bar.exists ? bar.frame.minY : app.windows.firstMatch.frame.maxY
        let strip = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Jugando en' OR label BEGINSWITH 'Viendo en'")).firstMatch
        if strip.exists { top = min(top, strip.frame.minY - 12) }   // la tira es más alta que su texto
        return top
    }

    /// Las hojas (Versión, Filtros) se abren en la mitad derecha, no centradas encima del pliegue; a la medida de lo que traen
    /// (sin hueco abajo) y tocar la izquierda oscurecida las cierra (30 nov 2026).
    func testSheetsOpenInTheRightHalf() throws {
        let app = try launch(["-demo-title", "series:tt0386676", "-demo-open", "sources"])
        let panel = app.descendants(matching: .any)["duo-side-panel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 30), "Versión abre en el panel de la derecha")
        XCTAssertTrue(app.buttons["sources-all"].waitForExistence(timeout: 15))
        sleep(3)   // que asiente el alto
        XCTAssertGreaterThanOrEqual(panel.frame.minX, fold(app).upperBound, "Versión empieza después del pliegue")
        XCTAssertLessThanOrEqual(panel.frame.maxX, app.windows.firstMatch.frame.maxX)
        EvenAir.assertEven(panel)
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.7)).tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "tocar la izquierda la cierra")
        XCTAssertTrue(app.buttons["sources-all"].waitForNonExistence(timeout: 2))
    }

    func testFiltersOpenInTheRightHalf() throws {
        let app = try launch(["-demo-tab", "2", "-demo-open", "filter-genre"])
        let panel = app.descendants(matching: .any)["duo-side-panel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 30), "Filtros abre en el panel de la derecha")
        XCTAssertGreaterThanOrEqual(panel.frame.minX, fold(app).upperBound, "Filtros empieza después del pliegue")
        let results = app.buttons["filter-results"]
        XCTAssertTrue(results.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(results.frame.minX, fold(app).upperBound, "«Ver resultados» no cae en el pliegue")
        results.tap()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "«Ver resultados» cierra el panel")
    }
}

/// El Duo cerrado (466 × 678, un teléfono ancho y bajo), 8 dic 2026: la portada de la ficha de un juego dejaba «Jugar» tapado
/// por la tira «Jugando en la consola» y las pestañas. Solo corre ahí.
final class DuoClosedGameUITests: XCTestCase {
    func testThePlayButtonOfAGameIsVisibleClosed() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "solo en iPhone")
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-free-tabs", "-demo-appearance", "dark",
                               "-demo-games", "-demo-tab", "4", "-demo-game", "emerald"]
        app.launch()
        let f = app.windows.firstMatch.frame
        try XCTSkipUnless(f.height < 700 && f.width > 430 && f.width < f.height, "solo el Duo cerrado de pie")
        let play = app.buttons["Jugar"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 30), "abre la ficha del juego")
        var top = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame.minY : f.maxY
        let strip = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Jugando en' OR label BEGINSWITH 'En pausa en'")).firstMatch
        if strip.exists { top = min(top, strip.frame.minY - 12) }
        XCTAssertLessThanOrEqual(play.frame.maxY, top, "«Jugar» a la vista, sobre la tira y las pestañas, sin deslizar")
    }
}
