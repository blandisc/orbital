import XCTest

/// El pulido de Juegos (1 dic 2026; Fernando, en su Duo: «están sin metadata, están feas, los espacios» y «la página que te
/// aparece justo antes de lanzar Delta está muy fea»), medido y tocado en la muestra (`-demo-games`).
final class GamesPolishUITests: XCTestCase {
    private func launch(_ extra: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-games", "-demo-tab", "4"] + extra
        app.launch()
        return app
    }

    private func text(_ app: XCUIApplication, _ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    /// La página de una consola (PC-A · PB-A, Fernando, 3 dic 2026): abre con su vitrina (la foto, sus datos y «Seguir con…»)
    /// y el nombre no se repite en la barra; al bajar, el nombre pasa junto a «‹», en el mismo renglón. Game Boy Advance es su
    /// consola y su caja es cuadrada, con la portada completa; con pocos juegos no hay orden ni filtros.
    func testConsoleTitleSitsBesideBack() {
        let app = launch(["-demo-games-console", "gba"])
        XCTAssertTrue(app.descendants(matching: .any)["console-showcase"].waitForExistence(timeout: 60), "la vitrina de la consola")   // la primera apertura en frío del SE tarda
        let bar = app.navigationBars.firstMatch
        XCTAssertFalse(bar.staticTexts["Game Boy Advance"].exists, "con la vitrina a la vista, el nombre no va en la barra")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Recientes")).firstMatch.exists, "con pocos juegos, sin orden")
        // Tocar un juego abre su ficha y «‹» regresa.
        let game = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Pokémon Esmeralda")).firstMatch
        XCTAssertTrue(game.waitForExistence(timeout: 5))
        // La caja con su nombre: cuadrada mide su ancho más el nombre (~40 pt); la de 3:4 de antes, un tercio más.
        XCTAssertLessThan(game.frame.height, game.frame.width * 1.25, "la caja de GBA, cuadrada (no 3:4)")
        game.tap()
        XCTAssertTrue(app.staticTexts["Detalles"].waitForExistence(timeout: 5), "abrió la ficha")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["console-showcase"].waitForExistence(timeout: 5), "regresó a la consola")
    }

    /// Al bajar por una consola con muchos juegos, la vitrina sale y su nombre aparece junto a «‹», en el mismo renglón.
    func testConsoleNameMovesToTheBarWhenTheShowcaseLeaves() {
        let app = launch(["-demo-games-console", "switch"])
        XCTAssertTrue(app.descendants(matching: .any)["console-showcase"].waitForExistence(timeout: 60))
        app.swipeUp(); app.swipeUp()
        let bar = app.navigationBars.firstMatch
        let title = bar.staticTexts["Switch"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "el nombre en la barra al salir la vitrina")
        let back = bar.buttons.firstMatch
        XCTAssertLessThanOrEqual(abs(title.frame.midY - back.frame.midY), 2, "el título y «‹» en el mismo renglón")
        XCTAssertLessThan(title.frame.minX, app.windows.firstMatch.frame.midX, "a la izquierda, junto a «‹»")
    }


    /// La ficha trae lo que la TV sabe del juego, con los márgenes parejos.
    func testGameCardShowsWhatTheTVKnows() {
        let app = launch(["-demo-game", "emerald"])
        let about = text(app, "Recorre Hoenn")
        XCTAssertTrue(about.waitForExistence(timeout: 20), "de qué trata")
        XCTAssertTrue(text(app, "Game Boy Advance · 2004 · Rol").exists, "la línea de datos con el año y el género")
        let details = app.staticTexts["Detalles"]
        XCTAssertTrue(details.exists)
        XCTAssertTrue(text(app, "Game Freak").exists, "el estudio")
        let window = app.windows.firstMatch.frame
        let play = app.buttons["Jugar"]
        XCTAssertTrue(play.exists)
        let left = play.frame.minX
        XCTAssertEqual(about.frame.minX, left, accuracy: 1, "de qué trata alinea con «Jugar»")
        XCTAssertEqual(details.frame.minX, left, accuracy: 1, "«Detalles» alinea con «Jugar»")
        // «Jugar» llena el renglón (JD-C: las tarjetas van debajo): lo que sobra a la derecha es el mismo margen de la izquierda.
        let more = play.frame.maxX
        let column = window.width > window.height ? window.midX : window.minX   // JH-A: acostado, lo tuyo va en la mitad derecha
        XCTAssertEqual(window.maxX - more, left - column, accuracy: 1, "márgenes iguales a los lados")
        let fold = app.buttons["game-about-more"]
        if fold.exists {   // «más» solo si de verdad se corta
            fold.tap()
            XCTAssertTrue(app.buttons["game-about-more"].waitForExistence(timeout: 3))
        }
    }

    /// Un juego sin ficha en la TV (una TV de antes): sin huecos ni «Detalles» vacío.
    func testGameWithoutFactsHasNoHoles() {
        let app = launch(["-demo-game", "mkds"])
        XCTAssertTrue(app.staticTexts["Detalles"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["game-about-more"].exists)
        XCTAssertTrue(text(app, "Dónde").exists, "Detalles trae lo que sí se sabe")
    }

    /// El telón antes de abrir la app de consola: la caja al centro, el nombre y «Abriendo Delta…»; «Cerrar» regresa.
    func testCurtainSaysWhatHappens() {
        let app = launch(["-demo-game", "emerald", "-demo-game-launch", "-demo-game-hold", "-demo-engines"])
        let opening = text(app, "Abriendo Delta")
        XCTAssertTrue(opening.waitForExistence(timeout: 20), "dice qué pasa ahora")
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(opening.frame.midX, window.midX, accuracy: 2, "al centro")
        XCTAssertTrue(text(app, "con Delta").exists, "con qué app se abre")
        let close = app.buttons["Cerrar"]
        XCTAssertGreaterThanOrEqual(close.frame.height, 44 - 0.5)   // 43.99 por redondeo en el Duo
        close.tap()
        XCTAssertTrue(app.staticTexts["Detalles"].waitForExistence(timeout: 5), "regresó a la ficha")
    }

    /// PSP es su propia consola, con su nombre en la barra.
    func testPSPIsItsOwnConsole() {
        let app = launch(["-demo-games-console", "psp"])
        XCTAssertTrue(app.descendants(matching: .any)["console-showcase"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.staticTexts["PSP"].exists, "su nombre, en su vitrina")
        XCTAssertTrue(text(app, "God of War").exists)
    }

    /// La página de una consola ordena y filtra como toda lista (Fernando, 2 dic 2026: «la de ordenado se ve mal… los mismos
    /// componentes»): «↕ Recientes» a la izquierda y el círculo de filtros a la derecha, no un selector de seis partes.
    func testConsoleSortsAndFiltersLikeEveryList() {
        let app = launch(["-demo-games-console", "switch"])
        let sort = app.buttons["list-sort"], filters = app.buttons["list-filters"]
        XCTAssertTrue(sort.waitForExistence(timeout: 60) && filters.exists, "el orden y los filtros de toda lista")
        XCTAssertFalse(app.buttons["A–Z"].exists, "los órdenes ya no son partes de un selector")
        XCTAssertGreaterThanOrEqual(filters.frame.height, 44 - 0.5)
        filters.tap()
        let phone = app.buttons["En tu iPhone"]
        XCTAssertTrue(phone.waitForExistence(timeout: 5), "los filtros en un menú")
        phone.tap()
        XCTAssertEqual(filters.value as? String, "1 puesto", "el círculo dice que hay un filtro")
        XCTAssertFalse(text(app, "Splatoon 3").exists, "lo que no está en tu iPhone se va")
    }

    /// PJ-A (Fernando, 2 dic 2026): cada juego sale una sola vez en la portada y «Favoritos» es una puerta de la tira de
    /// consolas, no otra fila con los mismos juegos.
    func testEachGameOnceAndFavoritesIsADoor() {
        let app = launch([])
        XCTAssertTrue(app.buttons["games-hero-info"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Jugar aquí"].exists, "el destacado dice dónde se juega")
        let door = app.buttons["games-favorites"]
        for _ in 0..<6 where !door.exists || !door.isHittable { app.swipeUp() }
        XCTAssertFalse(app.staticTexts["Los que marcaste"].exists, "ya no hay fila de Favoritos")
        door.tap()
        XCTAssertTrue(app.navigationBars["Tus juegos"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["list-filters"].value as? String, "1 puesto", "abre con Favoritos puesto")
    }

    /// EJ-A (Fernando, 2 dic 2026): cada caja dice cómo está su juego, y lo que antes se veía igual ya no. En pausa, esperando
    /// wifi y sin red son tres; la bajada que falló no se ve como «se puede bajar»; lo que solo vive en la TV dice algo.
    func testEachBoxSaysItsState() {
        let app = launch(["-demo-game-states"])
        XCTAssertTrue(app.buttons["games-on-phone"].waitForExistence(timeout: 30))
        for expected in ["Metroid Prime, en pausa", "Call of Duty: Black Ops II, sigue al tener wifi", "Dante's Inferno, sin red",
                         "Splatoon 3, bajando"] {
            XCTAssertTrue(text(app, expected).exists, "una caja dice: \(expected)")
        }
        // PJ-A: The Wind Waker ya está arriba (destacado o «Seguir jugando») y no se repite abajo; allá trae el aviso.
        let hero = app.otherElements["games-hero"]
        for _ in 0..<3 where !app.staticTexts["Revisa tu partida"].exists && !text(app, "revisa tu partida").exists {
            hero.swipeLeft()
        }
        XCTAssertTrue(app.staticTexts["Revisa tu partida"].exists || text(app, "revisa tu partida").exists,
                      "el aviso de la partida no se pierde")
        let tv = app.staticTexts["En la TV"]
        for _ in 0..<4 where !tv.exists || !tv.isHittable { app.swipeUp() }
        XCTAssertTrue(text(app, "Mario Kart Wii, no se pudo bajar").exists, "la que falló no parece nunca bajada")
        XCTAssertTrue(text(app, "Halo 2, solo en la TV").exists)
    }

    /// DS-A: «Bajando» y «En tu iPhone» son una sola fila; lo que baja va al frente. «Juegos en tu iPhone» ya no es un botón
    /// arriba junto a los ajustes (Fernando, 4 dic 2026): el encabezado de la fila lo abre. DS-B: el destacado ya no dice
    /// «Seguir jugando» (esa es la fila de abajo).
    func testOneRowForYourPhoneAndADoorAlwaysThere() {
        let app = launch(["-demo-game-states"])
        let head = app.buttons["games-on-phone"]
        XCTAssertTrue(head.waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["Bajando"].exists, "ya no hay fila «Bajando» aparte")
        XCTAssertTrue(text(app, "1 bajando").exists, "solo cuenta lo que sí baja (lo detenido no)")
        XCTAssertTrue(text(app, "Lo último que jugaste").exists, "el destacado no repite «Seguir jugando»")
        XCTAssertFalse(app.navigationBars.buttons["games-downloads"].exists, "ya no hay botón arriba")
        head.tap()
        XCTAssertTrue(app.navigationBars["Juegos en tu iPhone"].waitForExistence(timeout: 5))
    }

    /// Descargas en un solo lugar (Fernando, 1 dic 2026): al bajar un juego, la portada lo pone primero con cuánto va, y
    /// la página dice el avance, la velocidad y cuánto falta; al terminar pasa a «En tu iPhone».
    /// JP-A (Fernando, 1 dic 2026): tu juego al frente con «Jugar» y la ficha a un toque, y filas por estado; las consolas al final.
    func testHomeIsAShowcaseWithRowsByState() {
        let app = launch([])
        XCTAssertTrue(app.buttons["games-hero-info"].waitForExistence(timeout: 30), "la ficha a un toque junto a «Jugar»")
        XCTAssertTrue(app.staticTexts["En tu iPhone"].exists)
        let tv = app.staticTexts["En la TV"], consoles = app.staticTexts["Tus consolas"]
        for _ in 0..<6 where !consoles.exists || !consoles.isHittable { app.swipeUp() }
        XCTAssertTrue(tv.exists && consoles.exists)
        XCTAssertLessThan(tv.frame.minY, consoles.frame.minY, "las consolas quedan al final, como atajo")
        app.buttons["games-hero-info"].firstMatch.tap()
    }

    /// JH-B (Fer, 5 dic 2026): la portada de Juegos nunca sale de la pantalla. De pie la grande se ve y la barra no; al bajar
    /// queda la barra fija arriba con el nombre y «Jugar» legibles; al volver arriba regresa la grande.
    func testHeroTurnsIntoABarWhenScrollingAndBack() {
        let app = launch([])
        let play = app.buttons["games-hero-play"].firstMatch, bar = app.otherElements["games-hero-bar"]
        XCTAssertTrue(play.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["games-hero-bar-play"].exists, "arriba, solo la portada grande")
        app.swipeUp(); app.swipeUp()
        let barPlay = app.buttons["games-hero-bar-play"].firstMatch
        XCTAssertTrue(barPlay.waitForExistence(timeout: 5) && barPlay.frame.minY > 50, "al bajar, «Jugar» sigue a la vista en la barra")
        XCTAssertTrue(bar.staticTexts["Luigi's Mansion 3"].exists, "la barra dice el nombre del juego")
        XCTAssertLessThan(barPlay.frame.minY, 200, "la barra va fija arriba")
        XCTAssertTrue(barPlay.isEnabled, "«Jugar» de la barra se puede tocar")
        barPlay.tap()   // la muestra no abre el juego (ni con la grande): basta con que el toque llegue sin romper nada
        XCTAssertTrue(app.buttons["games-hero-bar-play"].waitForExistence(timeout: 5), "la barra sigue ahí tras tocar «Jugar»")
    }

    func testHeroComesBackWhenScrollingToTheTop() {
        let app = launch([])
        XCTAssertTrue(app.buttons["games-hero-play"].waitForExistence(timeout: 30))
        app.swipeUp(); app.swipeUp()
        XCTAssertGreaterThan(app.buttons["games-hero-bar-play"].firstMatch.frame.minY, 50)
        XCTAssertLessThan(app.buttons["games-hero-play"].firstMatch.frame.maxY, 0, "la grande ya subió")
        for _ in 0..<4 { app.swipeDown() }
        XCTAssertGreaterThan(app.buttons["games-hero-play"].firstMatch.frame.minY, 100, "arriba regresa la portada grande")
        XCTAssertFalse(app.buttons["games-hero-bar-play"].firstMatch.exists, "y la barra se va")
    }

    /// Todas las pastillas de la portada miden lo mismo (Fernando, 2 dic 2026): «Jugar» y la de la ficha, del mismo alto.
    func testHeroPillsAreTheSameHeight() {
        let app = launch([])
        let play = app.buttons["games-hero-play"].firstMatch, info = app.buttons["games-hero-info"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 30) && info.exists)
        print("PASTILLAS jugar=\(play.frame) ficha=\(info.frame)")
        XCTAssertEqual(play.frame.height, info.frame.height, accuracy: 1, "«Jugar» y la ficha, del mismo alto")
        XCTAssertEqual(play.frame.midY, info.frame.midY, accuracy: 1, "en el mismo renglón")
    }

    /// La misma regla en la portada de Inicio: «Ver» y «Ver en la TV» del mismo alto.
    func testHomeHeroPillsAreTheSameHeight() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-tab", "0"]
        app.launch()
        let tv = app.buttons.matching(identifier: "Ver en la TV").firstMatch
        XCTAssertTrue(tv.waitForExistence(timeout: 30), "«Ver en la TV» en la portada")
        let watch = app.buttons.matching(NSPredicate(format: "label == 'Ver' OR label == 'Ver la serie'")).firstMatch
        XCTAssertTrue(watch.exists)
        print("PASTILLAS ver=\(watch.frame) tv=\(tv.frame)")
        XCTAssertEqual(watch.frame.height, tv.frame.height, accuracy: 1, "«Ver» y «Ver en la TV», del mismo alto")
    }

    /// JF-A: la ficha trae las piezas con ícono (jugadores, género, estudio…); JH-A: acostado, lo tuyo va a la derecha.
    func testFichaHasIconPiecesAndTwoSidesLyingDown() {
        let app = launch(["-demo-game", "emerald"])
        let tiles = app.descendants(matching: .any)["game-fact-tiles"]
        XCTAssertTrue(tiles.waitForExistence(timeout: 20), "las piezas con ícono")
        XCTAssertTrue(text(app, "Jugadores").exists && text(app, "Estudio").exists)
        let window = app.windows.firstMatch.frame
        if window.width > window.height {
            XCTAssertGreaterThanOrEqual(app.buttons["Jugar"].frame.minX, window.midX - 1, "acostado, «Jugar» va en el lado derecho")
        }
    }

    /// Tocar la actividad en vivo de un juego que baja abre Juegos › Descargas, no las de películas (Fernando, 1 dic 2026).
    func testTheLiveActivityOfAGameOpensGameDownloads() {
        let app = XCUIApplication()
        continueAfterFailure = false
        app.launchArguments = ["-demo", "-demo-mute", "-demo-no-idle", "-demo-games", "-demo-tab", "0", "-demo-free-tabs"]
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30) || app.buttons["Inicio"].waitForExistence(timeout: 5))
        app.open(URL(string: "orbital-ios://downloads?kind=game")!)
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]   // «¿Abrir en Orbital?» del sistema
        if ask.waitForExistence(timeout: 5) { ask.tap() }
        XCTAssertTrue(app.navigationBars["Juegos en tu iPhone"].waitForExistence(timeout: 10), "Juegos › Descargas")
        XCTAssertTrue(app.staticTexts["En tu iPhone"].waitForExistence(timeout: 5), "la de los juegos, no Biblioteca")
    }

    func testDownloadsInOnePlace() {
        let app = launch(["-demo-game", "mp"])
        let get = app.buttons["Bajar de la TV"]
        XCTAssertTrue(get.waitForExistence(timeout: 60))
        get.tap()
        XCTAssertTrue(text(app, "/s · faltan").waitForExistence(timeout: 5), "la ficha dice la velocidad y cuánto falta")
        app.navigationBars.buttons.firstMatch.tap()
        let head = app.buttons["games-on-phone"]
        XCTAssertTrue(head.waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, "1 bajando").exists, "la portada dice que algo baja")
        head.tap()
        XCTAssertTrue(app.navigationBars["Juegos en tu iPhone"].waitForExistence(timeout: 5))
        XCTAssertTrue(text(app, "Bajando").exists)
        XCTAssertTrue(text(app, "/s · faltan").exists, "velocidad y cuánto falta")
        XCTAssertTrue(text(app, "Con su actualización").exists, "los extras de lo que ya está aquí")
        XCTAssertTrue(app.staticTexts["En tu iPhone"].exists)
        // CD-B: al terminar (la muestra baja en ~10 s), el aviso de arriba con su caja y «Jugar», y pasa a «En tu iPhone».
        let ready = text(app, "Metroid Prime ya está en tu iPhone")
        XCTAssertTrue(ready.waitForExistence(timeout: 25), "el aviso de que ya está")
        XCTAssertFalse(text(app, "Bajando").exists, "ya no baja nada")
        let play = app.buttons["Jugar"]
        XCTAssertTrue(play.exists)
        play.tap()
        // Lleva a su ficha y abre el juego: el telón («Abriendo…») o, la primera vez, la guía de antes del primer juego.
        let deadline = Date().addingTimeInterval(8)
        var arrived = false
        while Date() < deadline, !arrived {
            arrived = text(app, "Abriendo").exists || app.staticTexts["Detalles"].exists
            if !arrived { _ = app.wait(for: .runningForeground, timeout: 0.5) }
        }
        XCTAssertTrue(arrived, "«Jugar» lleva a su ficha y abre el juego")
    }

    /// CD-B en la ficha: al terminar de bajar ahí mismo no sale el aviso (la ficha lo celebra).
    func testTheCardCelebratesWithoutANotice() {
        let app = launch(["-demo-game", "mp"])
        let get = app.buttons["Bajar de la TV"]
        XCTAssertTrue(get.waitForExistence(timeout: 60))
        get.tap()
        XCTAssertTrue(app.buttons["Jugar"].waitForExistence(timeout: 25), "quedó lista para jugar")
        XCTAssertFalse(text(app, "ya está en tu iPhone").exists, "en su ficha, sin aviso encima")
    }
}
