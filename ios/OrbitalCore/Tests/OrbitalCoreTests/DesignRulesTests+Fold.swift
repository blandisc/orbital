import XCTest

/// En el iPhone Duo abierto nada cae en el pliegue (Fernando, 30 nov 2026: «una app súper checada… que haga sentido respecto a
/// este nuevo form factor»). Las cuadrículas a lo ancho de la ventana (Buscar, Biblioteca, tus listas, los canales, los
/// resultados) se arman con `DS.Fold`: la mitad de las columnas en cada pantalla y la bisagra entre las dos de en medio.
/// Regla en `docs/ios-interfaz.md` § «iPhone Duo».
extension DesignRulesTests {
    func testGridsSplitAtTheDuoFold() throws {
        // Lo que nunca va a lo ancho del Duo: dentro de una hoja o una columna (los filtros, el avatar, los ajustes, las
        // acciones de la ficha), adornos de las lecciones, el calendario (siete días no se parten), el mosaico de una portada,
        // la bienvenida.
        let inside = ["StoryScenes", "Collections.swift", "Deck.swift", "SettingsParts", "AdvancedFilterEditors", "Onboarding/",
                      "ReleaseCalendar", "TitleView.swift",
                      "GameMoments.swift"]   // «Tus momentos» (MO-B) va en su hoja
        let loose = try sources().filter { f in !inside.contains { f.path.contains($0) } }.flatMap { f in
            f.lines.filter { $0.contains("LazyVGrid(columns:") && !$0.contains("Fold") && !$0.contains("fold") && !$0.contains("pairColumns") && !$0.contains("rankedColumns") }
                .map { "\(f.path): \($0.trimmingCharacters(in: .whitespaces))" }
        }
        XCTAssertEqual(loose, [], "Una cuadrícula a lo ancho sin DS.Fold: en el Duo abierto una columna cae en el pliegue")
    }

    /// Las filas de Inicio que se deslizan (Seguir viendo, Canales, el Top 10) dejan el pliegue entre dos tarjetas en reposo:
    /// en el Duo abierto, dos por mitad (`DS.Fold.cardWidth` y `DS.Fold.pause`, o los pares de `HomeBoard.duo`). Antes la segunda
    /// de Canales quedaba encima del pliegue y el póster 2 del Top 10 tocaba su orilla (Fernando, 30 nov 2026: «pulida»).
    /// FD1-B: el arte cruza el pliegue, el texto no. El nombre bajo un póster o una lista se recorre (`clearsFold`, también si la tarjeta cruza todo el pliegue) y el
    /// título de Biblioteca y Buscar, al deslizar, se queda a la izquierda (centrado caía en la bisagra; 30 nov 2026).
    func testTextUnderPostersAndTabTitlesAvoidTheFold() throws {
        let all = try sources()
        for name in ["Design/Rail.swift", "Design/SavedTabs.swift"] {
            let text = try XCTUnwrap(all.first { $0.path.hasSuffix(name) }).lines.joined(separator: "\n")
            XCTAssertTrue(text.contains(".clearsFold()"), "\(name): el nombre bajo la portada no esquiva el pliegue (`clearsFold`)")
        }
        for name in ["DownloadsView.swift", "BrowseView.swift", "Games/GamesHome.swift", "ParaTiView.swift"] {
            let text = try XCTUnwrap(all.first { $0.path.hasSuffix(name) }).lines.joined(separator: "\n")
            XCTAssertTrue(text.contains(".dsTabTitle("), "\(name): el título centrado cae en el pliegue del Duo")
        }
        // El selector (Guardado: Mi lista · Viendo · Vistas · Listas) cabe en la mitad izquierda: «Listas» caía en el pliegue.
        let selector = try XCTUnwrap(all.first { $0.path.hasSuffix("Design/Selector.swift") }).lines.joined(separator: "\n")
        XCTAssertTrue(selector.contains("DS.Fold.half"), "el selector cruza el pliegue del Duo")
    }

    func testHomeRowsRestWithTheFoldBetweenCards() throws {
        let rows = try sources().filter { ["HomeChannels.swift", "HomeTopTen.swift"].contains(where: $0.path.hasSuffix) }
        XCTAssertEqual(rows.count, 2, "las filas de Inicio")
        for f in rows {
            let text = f.lines.joined(separator: "\n")
            XCTAssertTrue(text.contains("DS.Fold.cardWidth("), "\(f.path): la fila no se parte en el pliegue del Duo")
        }
        // Y toda fila de pósters (`DS.Poster.railWidth`): tres por mitad («Mi lista» de Biblioteca dejaba uno partido, 30 nov 2026).
        let imagery = try XCTUnwrap(sources().first { $0.path.hasSuffix("Tokens+Imagery.swift") }).lines.joined(separator: "\n")
        XCTAssertTrue(imagery.contains("if let fold = Fold.cardWidth(perHalf: 3) { return fold }"), "las filas de pósters no se parten en el pliegue del Duo")
        let home = try XCTUnwrap(sources().first { $0.path.hasSuffix("Screens/HomeView.swift") })
        XCTAssertTrue(home.lines.contains { $0.contains("HomeBoard.duoPairWidth") }, "Seguir viendo: los pares, uno por mitad")
    }

    /// Descargas en el Duo abierto y acostado: dos columnas, una por mitad, con `FoldHalves` (antes una lista de 720 al centro
    /// que el pliegue partía a media tarjeta). Y lo que se abre desde la Biblioteca en filas se apila por valor: con
    /// `navigationDestination(item:)` las series descargadas y las carpetas de Mi media no abrían. Dentro de la serie, la
    /// temporada no pone su propio título (la barra decía «La Oficina. La Oficina»). Revisión del 1 dic 2026.
    func testDownloadsSplitsAtTheFoldAndOpensWhatItLists() throws {
        let all = try sources()
        let downloads = try XCTUnwrap(all.first { $0.path.hasSuffix("Screens/DownloadsView.swift") }).lines.joined(separator: "\n")
        XCTAssertTrue(downloads.contains("FoldHalves(splits: true"), "Descargas no se parte en el pliegue del Duo")
        XCTAssertTrue(downloads.contains("storageCard(model)") && downloads.contains(".padding(.horizontal, DS.Space.s4 + DS.Space.s1)"),
                      "partida, «Orbital usa…» va arriba a todo lo ancho y a la orilla de las tarjetas de abajo")
        XCTAssertFalse(downloads.contains("navigationDestination(item:"), "Descargas o Mi media abiertas con `item`: lo de adentro no abre")
        XCTAssertTrue(downloads.contains(".navigationDestination(for: Part.self)"), "Descargas y Mi media no se apilan por valor")
        let series = try XCTUnwrap(all.first { $0.path.hasSuffix("Screens/DownloadSeriesViews.swift") }).lines.joined(separator: "\n")
        XCTAssertTrue(series.contains("SeasonTitle(title: popsWhenEmpty ?"), "la temporada dentro de la serie repite el título en la barra")
    }

    /// De pie en el Duo, las fichas (película y juego) empiezan su título después del pliegue.
    func testStandingDetailsStartAfterTheFold() throws {
        let game = try XCTUnwrap(sources().first { $0.path.hasSuffix("Games/GameDetailView.swift") })
        XCTAssertTrue(game.lines.contains { $0.contains("WindowMetrics.duoFoldTop + WindowMetrics.foldWidth") }, "la ficha del juego deja su título en el pliegue")
    }

    /// FD1-B: sin franja para el arte. Las tarjetas usan la costura (`DS.Fold.seam`); el hueco del pliegue (`DS.Fold.gap`) es
    /// solo para el texto y los botones (`DS.TitleAction.duoFoldGap`).
    func testArtHasNoStripAtTheFold() throws {
        let using = try sources().filter { f in f.lines.contains { $0.contains("DS.Fold.gap") } }.map { ($0.path as NSString).lastPathComponent }
        // Solo el texto parte la pantalla en el pliegue: el token de la ficha; las pantallas que se parten usan `FoldHalves`.
        XCTAssertEqual(Set(using), ["Tokens+TitleStage.swift"], "una fila o cuadrícula volvió a dejar franja en el pliegue, o una pantalla nueva se parte a mano: usa FoldHalves")
    }

    /// Acostado, las pantallas de una columna centrada se parten en dos mitades: Aprende (escena | texto y botones) y Ajustes
    /// (lista | página). Antes su texto y sus botones cruzaban el pliegue (revisión de producto, 30 nov 2026).
    func testCenteredScreensSplitAtTheFold() throws {
        for name in ["LessonView.swift", "SettingsView+Mac.swift", "OnboardingWelcome.swift", "Guide.swift"] {
            let f = try XCTUnwrap(sources().first { $0.path.hasSuffix("/" + name) })
            XCTAssertTrue(f.lines.contains { $0.contains("FoldHalves(") }, "\(name): una columna centrada cruza el pliegue, o se parte a mano en vez de con FoldHalves")
        }
    }

    /// Con el Duo abierto y acostado, toda hoja se abre en la mitad derecha (no centrada encima del pliegue) y a la medida de lo
    /// que trae; `DuoOpenUITests.testSheetsOpenInTheRightHalf` mide su aire en pixeles (30 nov 2026).
    /// Hoja o panel se decide al abrir: girar o doblar el Duo con la hoja abierta la dejaba «abierta» sin verse (30 nov 2026).
    func testSheetOrPanelIsDecidedOnOpen() throws {
        let sheet = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "AppSheet.swift" }).lines.joined(separator: "\n")
        XCTAssertEqual(sheet.components(separatedBy: "latched ?? DuoSideSheet.on").count - 1, 2, "FlagSheet e ItemSheet fijan hoja o panel al abrir")
    }

    func testSheetsOpenBesideTheFold() throws {
        let f = try XCTUnwrap(sources().first { $0.path.hasSuffix("/AppSheet.swift") }).lines.joined(separator: "\n")
        XCTAssertTrue(f.contains("DuoSideCover(shown: isPresented && side") && f.contains("DuoSideCover(shown: item != nil && side") && f.contains("FitsItsContent"),
                      "una hoja vuelve a salir centrada encima del pliegue del Duo")
    }

    /// DX3: con el Duo de pie o sobre la mesa, «Decide por mí» enseña los carteles arriba del pliegue y decide abajo.
    func testDecideSplitsOnTheTable() throws {
        let f = try XCTUnwrap(sources().first { $0.path.hasSuffix("/DecideView.swift") })
        let text = f.lines.joined(separator: "\n")
        XCTAssertTrue(text.contains("WindowMetrics.duoFoldTop") && text.contains("if duoTable {\n                    Color.clear.frame(height: WindowMetrics.foldWidth") && text.contains("if controlsBelow { modeControls(m) }") && text.contains("tableCenter"),
                      "«Decide por mí» de pie: carteles arriba del pliegue, datos y botones abajo")
    }

    /// Acostado: carteles a lo ancho y tan grandes como quepan; el nombre y los botones, en dos mitades (30 nov 2026).
    func testDecideNamesAndButtonsSplitWhenOpen() throws {
        let f = try XCTUnwrap(sources().first { $0.path.hasSuffix("/DecideView.swift") })
        XCTAssertTrue(f.lines.contains { $0.contains("FoldHalves(splits: bookSplit)") }, "«Decide por mí» acostado: el nombre y «Ver» cruzan el pliegue")
    }

    /// Con el Duo abierto y acostado (669 de alto), «Decide por mí» achica sus carteles para que «Ver» quepa en la pantalla.
    func testDecideFitsTheOpenDuo() throws {
        let f = try XCTUnwrap(sources().first { $0.path.hasSuffix("/DecideView.swift") })
        let text = f.lines.joined(separator: "\n")
        XCTAssertTrue(text.contains("bookTrioWidth") && text.contains("tableTrioWidth ?? bookTrioWidth"),
                      "«Decide por mí» acostado: los carteles se achican lo justo para que quepan sus datos y botones")
    }

    /// DX2: con el control abierto a la derecha del Duo, los carteles se arrastran hasta él y empiezan en la TV, con la misma
    /// acción de «Ver en la TV».
    func testPostersDragToTheTV() throws {
        let rail = try XCTUnwrap(sources().first { $0.path.hasSuffix("/Rail.swift") }).lines.joined(separator: "\n")
        let root = try XCTUnwrap(sources().first { $0.path.hasSuffix("/RootView.swift") }).lines.joined(separator: "\n")
        let hinge = try XCTUnwrap(sources(["Platform"]).first { $0.name == "DuoHinge.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(rail.contains(".dragsToTV(route)"), "la portada común se puede arrastrar al control")
        XCTAssertTrue(root.contains("takesDropsForTV(env)") && root.contains("\\.dropsOnTV"), "el control del Duo recibe los carteles")
        XCTAssertTrue(hinge.contains("env.playOnTV("), "soltar usa la misma acción que «Ver en la TV»")
    }

    /// Lo que empieza después del pliegue mide ya con la hoja asentada: medido mientras subía, se quedaba en el pliegue
    /// («Dile a Orbital» en el control de pie, 30 nov 2026).
    func testAfterFoldMeasuresOnceSettled() throws {
        let hinge = try XCTUnwrap(sources(["Platform"]).first { $0.name == "DuoHinge.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(hinge.contains("|| !settled") && hinge.contains("DS.Motion.tabSettle"), "la medida se fija cuando la hoja ya se asentó")
    }

    /// Los estados vacíos y de error no se centran encima del pliegue: con el Duo abierto van en la mitad izquierda.
    func testEmptyStatesAvoidTheFold() throws {
        let f = try XCTUnwrap(sources().first { $0.name == "Feedback.swift" }).lines.joined(separator: "\n")
        XCTAssertGreaterThanOrEqual(f.components(separatedBy: "DS.Fold.splits ? DS.Fold.half").count - 1, 2, "DSEmptyState y DSDegradedNotice van en la mitad izquierda con el Duo abierto")
    }

    /// Los avisos flotantes toman su ancho de una sola pieza (`noticeWidth`): con el Duo abierto van en la mitad derecha.
    func testNoticesAvoidTheFold() throws {
        let using = try sources(["Design", "Screens", "Platform"]).filter { f in f.lines.contains { $0.contains("DS.Toast.maxWidth") } }.map { ($0.path as NSString).lastPathComponent }
        XCTAssertEqual(Set(using), ["DuoHinge.swift"], "un aviso flotante arma su ancho a mano: usa .noticeWidth()")
    }

    /// Un juego sin arte enseña el control, no la cinta de cine.
    func testGamesWithoutArtShowAController() throws {
        let f = try XCTUnwrap(sources().first { $0.path.hasSuffix("/GamesHome.swift") })
        XCTAssertTrue(f.lines.contains { $0.contains("missingSymbol: DS.Symbol.missingGame") }, "el destacado de Juegos sin arte enseña una película")
        let art = try XCTUnwrap(sources().first { $0.path.hasSuffix("/GamesView.swift") })
        XCTAssertTrue(art.lines.contains { $0.contains("Image(systemName: DS.Symbol.missingGame)") }, "la ficha y las cajas de un juego sin arte quedan vacías")
    }
}
