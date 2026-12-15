import XCTest

/// En la Mac nada se mueve solo (Fernando, 22 nov 2026: «se siente súper lenta, ni siquiera la puedo mover… está inusable»).
/// El cielo, el muro de Explorar y los canales que se deslizan ponían al compositor de la Mac a 60–95 % con Orbital en reposo
/// (su monitor va a 165 Hz). Regla en `docs/ios-interfaz.md` § «En la Mac nada se mueve solo».
extension DesignRulesTests {
    /// Todo archivo con un adorno que se mueve sin que lo toques (un reloj de cuadros, una animación sin fin, el muro que baja)
    /// pregunta por `ThisDevice.ambientMotion`. Fuera: las lecciones y la bienvenida (se ven una vez), el reproductor, la
    /// ruleta y la luna de «actualizar» (corren solo mientras haces algo).
    func testAmbientMotionStaysStillOnTheMac() throws {
        let patterns = [#"TimelineView\(\.animation"#, #"CoreDrift\("#, #"SkySchedule\("#, #"repeatCount = \.infinity"#, #"\.repeatForever\("#, #"DS\.Timing\.mosaicDrift"#]
        let allowed = ["Lessons/", "Onboarding/", "Player", "Roulette", "RefreshOrbit", "Tokens+Lessons", "Brand", "MosaicBench"]
        var missing: [String] = []
        for file in try sources() where !allowed.contains(where: { file.path.contains($0) }) {
            let moves = patterns.contains { p in !hits(p, in: [file]).isEmpty }
            if moves, !file.lines.contains(where: { $0.contains("ThisDevice.ambientMotion") }) { missing.append(file.path) }
        }
        XCTAssertEqual(missing, [], "Se mueven solos sin preguntar por ThisDevice.ambientMotion (en la Mac, quietos)")
    }

    /// Cargar se ve igual en toda la app (Fernando, 23 nov 2026: en Descargas salía la ruedita del sistema y en Inicio la luna
    /// de Orbital): tirar para actualizar es siempre `orbitalRefreshable` (o `orbitalRefreshableList` en una lista), nunca
    /// `.refreshable` del sistema.
    /// Jalar para actualizar solo donde lo de la pantalla viene de internet y cambia sin que hagas nada (Fer, 15 dic 2026:
    /// «aparece en En este iPhone y le das para abajo y actualiza. No tiene sentido»). Lo que vive en el aparato (tus
    /// descargas, tus colecciones) no se jala; Biblioteca, solo con Trakt (sin él son puertas). Una pantalla nueva que quiera
    /// jalar entra a esta lista a propósito.
    func testPullToRefreshOnlyWhereSomethingComesFromTheInternet() throws {
        let allowed: Set<String> = ["HomeView.swift", "BrowseView.swift", "Games/GamesHome.swift", "LibraryHome.swift", "LibrarySavedView.swift",
                                    "SavedListScreen.swift", "SavedPileContent.swift", "SavedListsContent.swift", "WatchingView.swift",
                                    "ListsView.swift", "HistoryScreen.swift", "FollowedSeriesView.swift"]
        let pulls = try sources().filter { !$0.path.contains("RefreshOrbit") }.filter { f in
            f.lines.contains { ($0.contains(".orbitalRefreshable") || $0.contains(".orbitalRefreshableList")) && !$0.contains("func ") }
        }.map(\.path)
        let extra = pulls.filter { p in !allowed.contains { p.hasSuffix("/" + $0) } }
        XCTAssertEqual(extra, [], "Jalar para actualizar donde no hay nada que traer de internet")
        let library = try XCTUnwrap(try sources().first { $0.path.hasSuffix("LibraryHome.swift") }).lines.joined(separator: "\n")
        XCTAssertTrue(library.contains(".orbitalRefreshable(when: model.traktLinked)"), "Biblioteca se jala solo con Trakt")
    }

    func testPullToRefreshIsAlwaysTheOrbit() throws {
        let used = try sources().filter { !$0.path.contains("RefreshOrbit") }.flatMap { f in f.lines.filter { $0.contains(".refreshable {") || $0.contains(".refreshable{") }.map { "\(f.path): \($0)" } }
        XCTAssertEqual(used, [], "Tirar para actualizar con la ruedita del sistema: usa orbitalRefreshable / orbitalRefreshableList")
        // 14 dic 2026: Juegos y Biblioteca actualizaban sin que se viera nada (sin `refreshOrbitHost` la luna no tiene dónde pintarse).
        let hostless = try sources().filter { !$0.path.contains("RefreshOrbit") }.filter { f in
            f.lines.contains { $0.contains(".orbitalRefreshable") && !$0.contains("orbitalRefreshableList") && !$0.contains("func ") }
                && !f.lines.contains { $0.contains(".refreshOrbitHost(") }
        }.map(\.path)
        XCTAssertEqual(hostless, [], "Con orbitalRefreshable, el contenido lleva .refreshOrbitHost(): si no, la luna no se ve")
        // 15 dic 2026 (Fer: «pule ese ícono»): la marca sigue al dedo, la luna da vueltas con fondo (detrás del planeta, más
        // chica y tenue) y se asienta con el resorte de la entrada (EN-A); nunca una ruedita que gira ni valores a mano.
        let orbit = try XCTUnwrap(try sources().first { $0.path.hasSuffix("RefreshOrbit.swift") }).lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("///") }
        let code = orbit.joined(separator: "\n")
        for spinner in ["ProgressView", ".rotationEffect(", "repeatForever(autoreverses: false)"] {
            XCTAssertFalse(code.contains(spinner), "La marca de actualizar no es una ruedita (\(spinner))")
        }
        for piece in ["DS.Refresh.backScale", "DS.Refresh.sweep", "DS.Splash.moonSpring", "state.settledAt = .now", "TimelineView(.animation(paused:"] {
            XCTAssertTrue(code.contains(piece), "La marca de actualizar perdió una parte de su movimiento: \(piece)")
        }
        XCTAssertEqual(orbit.filter { $0.range(of: #"\b[0-9]+\.[0-9]+\b|duration: [0-9]"#, options: .regularExpression) != nil }, [],
                       "La marca de actualizar usa DS.Refresh, sin números a mano")
        // BM-2 (Fer, 15 dic 2026: «que salga el símbolo de Orbital… un espacio vacío donde salga y que luego la imagen
        // regrese»): una sola pieza para todas las pantallas. La marca va siempre al frente del contenido (detrás, el muro de
        // Explorar la tapaba) y lo que sube detrás de la barra se apaga al jalar (`pullClearsAbove`).
        let refresh = try XCTUnwrap(try sources().first { $0.path.hasSuffix("RefreshOrbit.swift") }).lines.joined(separator: "\n")
        let host = try XCTUnwrap(refresh.range(of: "private struct RefreshOrbitHost").map { String(refresh[$0.lowerBound...].prefix(1200)) })
        XCTAssertTrue(host.contains(".overlay(alignment: .top) { moon }") && !host.contains("var front"),
                      "la marca de actualizar va al frente en todas las pantallas, sin variantes por pantalla")
        let cover = try XCTUnwrap(try sources().first { $0.path.hasSuffix("ParaTiB.swift") }).lines.joined(separator: "\n")
        XCTAssertTrue(cover.contains(".pullClearsAbove(DS.ParaTiB.coverBleedUp)"), "el muro de Explorar deja el hueco de la luna al jalar")
    }

    /// Las pestañas llevan el mismo encabezado (HB1, Fernando, 23 nov 2026: «Explorar es diferente a Biblioteca y Buscar…
    /// que los tres sean iguales»): el título del sistema, grande arriba y chico al centro al deslizar, nunca uno hecho a mano.
    func testTabsShareTheSystemHeader() throws {
        let files = try sources()
        XCTAssertTrue(files.allSatisfy { !$0.lines.contains { $0.contains("struct ScreenMark") } }, "Sin título a mano en las pestañas")
        let explore = try XCTUnwrap(files.first { $0.path.hasSuffix("ParaTiView.swift") }).lines.joined(separator: "\n")
        XCTAssertTrue(explore.contains(".dsTabTitle(!TopRow.tabsInLogoRow && m.mode == .lists ? \"Explorar\""), "Explorar con su título del sistema")
        XCTAssertTrue(explore.contains("? .inlineLarge : .inline)"), "Explorar grande arriba y chico al deslizar, como Biblioteca")
        // Las demás pestañas, igual: el título grande va en el renglón de los botones (Juegos se quedaba un renglón abajo, con
        // uno vacío arriba, en el Duo cerrado: 30 nov 2026; Juegos lo arregla su sesión en `GamesHome`).
        for tab in ["DownloadsView.swift", "BrowseView.swift"] {
            let text = try XCTUnwrap(files.first { $0.path.hasSuffix("/" + tab) }, tab).lines.joined(separator: "\n")
            XCTAssertTrue(text.contains(".inlineLarge"), "\(tab): el título de la pestaña va grande en el renglón de los botones")
        }
    }
}

extension DesignRulesTests {
    /// TN1 (25 nov 2026): el título de arriba de una pantalla sigue al idioma de la app aunque cambie con la pantalla abierta.
    /// Un título fijo va por `.dsNavigationTitle("…")`; `navigationTitle("…")` o `navigationTitle(Text("…"))` se quedaban en
    /// el idioma de antes («Idiomas» con la app en inglés).
    func testNavigationTitlesFollowTheLanguage() throws {
        let found = hits(#"\.navigationTitle\((Text\()?"[^"\\]*"\)?\)"#, in: try sources(["Design", "Screens", "App"]))
        XCTAssertEqual(found, [], "usa .dsNavigationTitle(\"…\") para que el título cambie con el idioma")
    }
}

extension DesignRulesTests {
    /// P4 (25 nov 2026): un póster en un marco alto va centrado; correrlo a la derecha es solo del marco ancho (el destacado).
    func testTallPostersStayCentered() throws {
        let posters = try XCTUnwrap(try sources(["Design"]).first { $0.path.hasSuffix("Posters.swift") }).lines.joined(separator: "\n")
        XCTAssertTrue(posters.contains("bleed && box.size.width > box.size.height"), "a la derecha solo en un marco ancho")
    }

    /// DO1 (25 nov 2026): tocar una película en una hoja abre su ficha cuando la hoja ya se cerró, no a la vez (se perdía).
    func testSheetsOpenTitlesAfterClosing() throws {
        let found = hits(#"dismiss\(\);\s*(env\.)?open\("#, in: try sources(["Design", "Screens"]))
        XCTAssertEqual(found, [], "cierra la hoja y abre después (como `go` en DecideView)")
    }
}

extension DesignRulesTests {
    /// CT1 (25 nov 2026): lo que manda la TV (las teclas, la sección) pasa por el catálogo con `Text(tv:)`, no tal cual.
    func testRemoteTranslatesWhatTheTVSends() throws {
        let found = hits(#"(legend\[[^\]]*\]|selectLabel|named)\.map \{ Text\(verbatim"#, in: try sources(["Design", "Screens"]))
            + hits(#"Text\(verbatim: section\)"#, in: try sources(["Screens"]))
        XCTAssertEqual(found, [], "usa Text(tv:) para lo que llega de la TV")
    }
}
