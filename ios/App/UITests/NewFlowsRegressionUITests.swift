import XCTest

/// Regresión de los flujos nuevos (Inicio nuevo, Para ti B, el mazo, el filtro avanzado, Lo que ves y el Wrapped,
/// Colecciones, calificar y el cielo), con toques de verdad en modo demo. Se corre en un iPhone grande y en el SE.
/// (Lo de Canales, la portada del mosaico, «La temporada» y «Tuyo» ya lo cubren HomeNewUITests y ParaTiBUITests.)
final class NewFlowsRegressionUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func launch(tab: Int, _ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-trakt", "-demo-tmdb", "-demo-console", "-demo-airings", "-demo-because", "-demo-tab", "\(tab)",
                               "-demo-mode", "lists", "-demo-appearance", "dark", "-demo-no-idle"] + extra
        app.launch()
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name; a.lifetime = .keepAlways
        add(a)
    }

    private func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }

    /// Baja hasta que el elemento se puede tocar (o se rinde a las 25 vueltas).
    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<25 where !element.exists || !element.isHittable { app.swipeUp(velocity: .slow) }
    }

    // MARK: Inicio

    /// Inicio de arriba abajo: la franja del tipo, «Lo nuevo de lo tuyo» (con su calendario), «Por lo que viste» y Canales.
    func testInicioDeArribaAbajo() {
        launch(tab: 0)
        XCTAssertTrue(any("home-kind-filter").waitForExistence(timeout: 20), "la franja del tipo")
        XCTAssertFalse(app.buttons["home-filters"].exists, "Inicio ya no lleva el filtro (vive en Buscar)")
        shot("inicio-arriba")
        let calendar = app.buttons["release-calendar"]
        scrollTo(calendar)
        XCTAssertTrue(calendar.waitForExistence(timeout: 10), "«Lo nuevo de lo tuyo» con su calendario")
        shot("inicio-lo-nuevo")
        calendar.tap()
        // Inicio ya no tiene barra de navegación (el encabezado propio, HE1-B, 4 nov): el calendario se reconoce por su título.
        XCTAssertTrue(app.staticTexts["De las series que sigues"].waitForExistence(timeout: 10), "abre el calendario")
        shot("calendario")
        app.swipeDown(velocity: .fast)   // cierra la hoja
        let because = any("because-deck")
        scrollTo(because)
        XCTAssertTrue(because.waitForExistence(timeout: 10), "«Por lo que viste»")
        let channels = app.staticTexts["Canales"].firstMatch
        scrollTo(channels)
        XCTAssertTrue(channels.waitForExistence(timeout: 10), "Canales")
        shot("inicio-canales")
    }

    /// «Por lo que viste»: tocar la carta abre la ficha de ese título; solo aventarla (o ‹ ›) pasa a otro (Fernando, 1 dic 2026:
    /// tocar «Porque viste Mike Tyson Mysteries» saltaba a la siguiente).
    func testBecauseCardOpensItsTitle() {
        launch(tab: 0)
        XCTAssertTrue(any("home-kind-filter").waitForExistence(timeout: 20), "Inicio")
        let deck = any("because-deck")
        scrollTo(deck)
        XCTAssertTrue(deck.waitForExistence(timeout: 10), "«Por lo que viste»")
        let first = deck.label
        deck.swipeLeft()
        let changed = NSPredicate(format: "label != %@", first)
        expectation(for: changed, evaluatedWith: deck)
        waitForExpectations(timeout: 5)
        let second = deck.label
        deck.tap()
        XCTAssertTrue(app.buttons["title-status"].waitForExistence(timeout: 20), "tocar la carta abre su ficha")
        shot("porque-viste-ficha")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(deck.waitForExistence(timeout: 10))
        XCTAssertEqual(deck.label, second, "tocar no pasó a otra carta")
    }

    /// El filtro avanzado desde Buscar hasta abrir una ficha.
    func testFiltroAvanzadoHastaUnaFicha() {
        launch(tab: 2)
        let door = app.buttons["browse-filters"]
        XCTAssertTrue(door.waitForExistence(timeout: 20))
        door.tap()
        XCTAssertTrue(any("advanced-filter").waitForExistence(timeout: 10), "se abre el cajón")
        let results = app.buttons["filter-results"]
        XCTAssertTrue(results.waitForExistence(timeout: 10), "«Ver resultados»")
        shot("filtro")
        results.tap()
        let first = app.buttons["filter-result"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 20), "llegan resultados")
        shot("filtro-resultados")
        first.tap()
        XCTAssertTrue(app.buttons["title-status"].waitForExistence(timeout: 20), "se abre la ficha")
        shot("filtro-ficha")
    }

    /// Entrada A (31 oct 2026): un mosaico de la puerta abre el cajón con ese filtro abierto ahí mismo (sin otra
    /// pantalla); la regla elige una década, el mosaico lo dice, y «Ver resultados» abre los resultados en Buscar con su
    /// cuadrito.
    func testFiltroSeAbreDentroDelCajon() {
        launch(tab: 2)
        let era = app.buttons["browse-filter-era"]
        XCTAssertTrue(era.waitForExistence(timeout: 20))
        era.tap()
        XCTAssertTrue(any("filter-year-ruler").waitForExistence(timeout: 10), "la regla se abre dentro del cajón")
        XCTAssertTrue(app.buttons["filter-era"].exists, "los demás mosaicos siguen a la vista")
        app.buttons["filter-decade-1990"].tap()
        XCTAssertTrue(app.buttons["filter-era"].label.contains("90"), "el mosaico dice la década")
        shot("filtro-epoca")
        // En una pantalla baja (el Duo cerrado) «Tiempo» queda bajo la barra de «Limpiar · Ver resultados»: se sube el cajón,
        // como lo haría el dedo (antes el toque caía en «Limpiar»).
        let length = app.buttons["filter-length"], bar = app.buttons["filter-results"]
        for _ in 0..<4 where length.frame.maxY > bar.frame.minY - 8 {
            any("filter-year-ruler").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 2.5))
                .press(forDuration: 0.05, thenDragTo: any("filter-year-ruler").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -0.5)))
        }
        length.tap()
        XCTAssertTrue(any("filter-ends-by").waitForExistence(timeout: 5), "otro mosaico cambia el panel")
        XCTAssertFalse(any("filter-year-ruler").exists, "y cierra el anterior")
        app.buttons["filter-results"].tap()
        XCTAssertTrue(any("filter-square-era").waitForExistence(timeout: 15), "los resultados dicen lo filtrado")
        shot("filtro-resultados-cuadritos")
    }

    /// La pastilla de calificar sale con lo que terminaste hace poco, y la ✕ la quita.
    func testCalificarYQuitarLaPastilla() {
        launch(tab: 0, ["-demo-rate"])
        let pill = any("rating-reminder")
        XCTAssertTrue(pill.waitForExistence(timeout: 20), "sale la pastilla de calificar")
        shot("calificar")
        var questions = Set<String>()
        for _ in 0..<3 {
            let question = pill.staticTexts.firstMatch
            XCTAssertTrue(question.waitForExistence(timeout: 4))
            let before = question.label
            XCTAssertTrue(questions.insert(before).inserted, before)
            app.buttons["rating-reminder-dismiss"].tap()
            let prior = pill.staticTexts.matching(NSPredicate(format: "label == %@", before)).firstMatch
            XCTAssertTrue(prior.waitForNonExistence(timeout: 3), before)
        }
        XCTAssertTrue(pill.waitForNonExistence(timeout: 3), "se agotaron las pendientes")
    }

    // MARK: Para ti

    /// «Desliza y guarda»: el mazo guarda, descarta, se desliza y se cierra.
    func testElMazoGuardaDescartaYSeCierra() {
        launch(tab: 1)
        let card = app.buttons["paraTi-decide"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        app.buttons["Desliza y guarda"].firstMatch.tap()
        let deck = any("match-deck")
        XCTAssertTrue(deck.waitForExistence(timeout: 10), "se abre el mazo")
        shot("mazo")
        app.buttons["match-save"].tap()
        app.buttons["match-discard"].tap()
        deck.swipeLeft(velocity: .fast)
        deck.swipeRight(velocity: .fast)
        XCTAssertTrue(app.buttons["decide-close"].exists, "sigue el mazo tras pasar cuatro cartas")
        shot("mazo-tras-cartas")
        app.buttons["decide-close"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 10), "se cierra y vuelve a Para ti")
    }

    /// «Decide por mí» tiene una sola puerta (DE2): la tarjeta de Explorar abre «Elige entre tres»; el dado ya no está en la barra.
    func testDecidePorMiAbreElSorteo() {
        launch(tab: 1)
        let door = app.buttons["paraTi-decide"]
        XCTAssertTrue(door.waitForExistence(timeout: 20))
        XCTAssertFalse(app.navigationBars.buttons["Decide por mí"].exists, "sin dado en la barra")
        door.tap()
        XCTAssertTrue(app.buttons["decide-watch"].waitForExistence(timeout: 15), "abre en «Elige entre tres»")
        XCTAssertFalse(any("match-deck").exists)
        shot("decide")
    }

    /// El menú de secciones baja a su grupo, también recién abierto (los círculos se quitaron el 31 oct; lo de abajo de
    /// Para ti se arma al saltar si aún no estaba).
    func testElMenuBajaASuGrupo() {
        launch(tab: 1)
        let menu = app.buttons["paraTi-sections"]
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        menu.tap()
        app.buttons["Temporadas"].firstMatch.tap()
        XCTAssertTrue(app.buttons["season-now"].waitForExistence(timeout: 10), "llega a Temporadas")
        shot("menu-temporadas")
    }

    /// Lo que ves (con el cielo detrás) abre el Wrapped y se cierra.
    func testLoQueVesYElWrapped() throws {
        try XCTSkipIf(true, "El Wrapped está apagado por ahora (Fernando, 31 oct 2026, commit 1a87a4a7): WatchingView ya no tiene «watching-wrapped». Quita el skip cuando vuelva.")
        launch(tab: 1, ["-demo-open", "watching"])
        let wrapped = app.buttons["watching-wrapped"]
        XCTAssertTrue(wrapped.waitForExistence(timeout: 20), "«Lo que ves»")
        shot("lo-que-ves")
        wrapped.tap()
        XCTAssertTrue(any("wrapped").waitForExistence(timeout: 10), "se abre el Wrapped")
        shot("wrapped")
        app.buttons["wrapped-close"].tap()
        XCTAssertTrue(wrapped.waitForExistence(timeout: 10), "vuelve a «Lo que ves»")
    }

    /// Colecciones (la repisa del canon) abre.
    func testColeccionesAbre() {
        launch(tab: 1, ["-demo-open", "repisa"])
        let shelf = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'repisa-'")).firstMatch
        XCTAssertTrue(shelf.waitForExistence(timeout: 20), "se abre Colecciones con sus colecciones")
        shot("colecciones")
        shelf.tap()
        XCTAssertTrue(app.navigationBars.element(boundBy: 0).waitForExistence(timeout: 10), "abre una colección")
        app.waitForSettled(timeout: 10)   // los pósters ya cargaron (Fernando, 31 oct 2026: en el Óscar no salía ninguno)
        shot("coleccion")
    }

    /// «Ya la vi» en Colecciones pregunta cuándo (como Trakt) y, con «Otro día…», deja elegir la fecha.
    func testYaLaViPreguntaCuando() {
        launch(tab: 1, ["-demo-open", "repisa"])
        let shelf = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'repisa-'")).firstMatch
        XCTAssertTrue(shelf.waitForExistence(timeout: 20))
        shelf.tap()
        let item = app.buttons["repisa-item"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "una que aún no ves")
        item.tap()
        let seen = app.buttons["repisa-seen"]
        XCTAssertTrue(seen.waitForExistence(timeout: 10), "«Ya la vi»")
        seen.tap()
        let other = app.buttons["watched-other"]
        XCTAssertTrue(other.waitForExistence(timeout: 10), "pregunta «¿Cuándo la viste?»")
        XCTAssertTrue(app.buttons["watched-now"].exists && app.buttons["watched-release"].exists && app.buttons["watched-unknown"].exists)
        shot("cuando-la-viste")
        other.tap()
        let done = app.buttons["watched-when-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10), "el calendario para elegir el día")
        shot("otro-dia")
        done.tap()
        XCTAssertTrue(any("repisa-moment").waitForExistence(timeout: 10), "a la repisa")
    }

    func testEpisodeSynopsisOpensWithoutPlaying() {
        launch(tab: 2, ["-demo-title", "series:tt0386676"])
        let disclosure = app.buttons.matching(identifier: "episode-synopsis-more").firstMatch
        scrollTo(disclosure)
        XCTAssertTrue(disclosure.waitForExistence(timeout: 10))
        XCTAssertEqual(disclosure.label, "más")
        XCTAssertGreaterThan(disclosure.frame.midX, app.windows.firstMatch.frame.midX,
                             "el botón queda a la derecha, separado de la calificación")
        disclosure.tap()
        XCTAssertEqual(disclosure.label, "menos")
        shot("sinopsis-episodio-completa")
        disclosure.tap()
        XCTAssertEqual(disclosure.label, "más")
    }

    /// En la ficha de una serie, marcar un episodio abre «¿Cuándo la viste?»; si faltan los anteriores, pregunta si también
    /// los marca. Luego la temporada completa con «Cuando salió cada episodio».
    func testMarcarEpisodioYTemporada() {
        launch(tab: 2, ["-demo-title", "series:tt0386676"])
        let more = app.buttons.matching(identifier: "episode-more").element(boundBy: 3)
        for _ in 0..<10 where !(more.exists && more.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(more.waitForExistence(timeout: 20), "el ··· de un episodio")
        more.tap()
        let mark = app.buttons["Marcar como visto"]
        XCTAssertTrue(mark.waitForExistence(timeout: 5))
        mark.tap()
        XCTAssertTrue(app.buttons["watched-now"].waitForExistence(timeout: 10), "«¿Cuándo la viste?»")
        shot("episodio-cuando")
        app.buttons["watched-release"].tap()
        let yes = app.buttons["watched-earlier-yes"]
        XCTAssertTrue(yes.waitForExistence(timeout: 5), "pregunta por los anteriores")
        shot("episodio-anteriores")
        yes.tap()
        let watched = app.buttons["title-watched"]   // F1: marcar la temporada desde el mosaico «Vista»
        for _ in 0..<6 where !(watched.exists && watched.isHittable) { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(watched.waitForExistence(timeout: 10))
        watched.tap()
        // Dentro de un menú de iOS el identificador no llega: se busca por su nombre («Temporada 1 · 3 de 22 vistos»).
        let season = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Temporada'")).firstMatch
        XCTAssertTrue(season.waitForExistence(timeout: 5), "el menú de «Vista» trae la temporada")
        season.tap()
        XCTAssertTrue(app.buttons["watched-release"].waitForExistence(timeout: 10), "la temporada con «Cuando salió cada episodio»")
        shot("temporada-cuando")
    }

    /// Buscar con el cielo detrás se usa normal: se abre el campo y se escribe.
    func testBuscarConCielo() {
        launch(tab: 2)
        XCTAssertTrue(app.navigationBars["Buscar"].waitForExistence(timeout: 20))
        let field = app.searchFields.firstMatch
        if !field.exists { app.tabBars.buttons["Buscar"].tap() }
        XCTAssertTrue(field.waitForExistence(timeout: 10), "el campo de búsqueda")
        field.tap()
        field.typeText("dune")
        shot("buscar")
    }
}
