import XCTest

/// Espacio, no aparato (docs/producto/espacio-no-aparato/plan.md): las pantallas preguntan por el espacio (ancho, alto y el
/// pliegue que da el sistema), no por «soy un Duo» ni «soy un iPhone». Las banderas de postura o de aparato que quedan fuera
/// de `Platform/` son pendientes: el número solo puede bajar. Juegos hace su propia pasada.
extension DesignRulesTests {
    static let deviceLayoutFlags = #"WindowMetrics\.(duoInner|duoBook|duoOuter|shortPhone|foldWidth|duoHalf|duoFoldTop)\b|ThisDevice\.(isPhone|isPad)\b"#
    /// Cuántos usos quedan (renglones; 1 dic 2026: 40 → 32 tras las fases 1–2). Al quitar uno, baja este número.
    static let deviceLayoutFlagsLeft = 29

    func testExploreBannerKeepsContentBetweenFloatingControls() throws {
        let cover = try XCTUnwrap(sources().first { $0.name == "ExploreCover.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(cover.contains("if !horizontal { Spacer(minLength: 0) }"), "El emblema y la flecha quedan junto al título")
        XCTAssertTrue(cover.contains(".padding(.horizontal, horizontal ? DS.ExploreCover.height : 0)"), "Deja libres los dos extremos al deslizar")
    }

    func testLayoutFlagsByDeviceOnlyShrink() throws {
        let files = try sources().filter { !$0.path.hasPrefix("Screens/Games/") }
        let found = hits(Self.deviceLayoutFlags, in: files)
        XCTAssertLessThanOrEqual(found.count, Self.deviceLayoutFlagsLeft,
            "Hay banderas nuevas de aparato o postura fuera de Platform/. Pregunta por el espacio (WindowMetrics.column, fold, halves):\n" + found.joined(separator: "\n"))
        if found.count < Self.deviceLayoutFlagsLeft {
            XCTFail("¡Bien! Quedan \(found.count); baja `deviceLayoutFlagsLeft` a \(found.count)")
        }
    }
}

extension DesignRulesTests {
    /// Abierto del todo, el pliegue no estorba: nada se aparta de él (Fernando, 1 dic 2026: «no metas el espacio del pliegue»).
    /// El aire para el pliegue solo se deja a medio abrir, cuando el sistema lo da activo (`foldActive`, `foldAcross`,
    /// `foldSideways`). Juegos incluido desde el 1 dic.
    func testTheFoldOnlyGetsRoomWhenHalfOpen() throws {
        let files = try sources()
        check(hits(#"duoInner\s*&&\s*!WindowMetrics\.duoBook"#, in: files),
              "Para dejar aire al pliegue pregunta `WindowMetrics.foldAcross` (a medio abrir), no «Duo abierto de pie»")
        check(hits(#"if WindowMetrics\.duoInner \{ return"#, in: files.filter { $0.path.hasPrefix("Screens/Games/") }),
              "Juegos: el alto de la portada no se corta antes del pliegue con el Duo abierto del todo")
        // Juegos como el resto (Fernando, 4 dic 2026: «una sola columna que se hace ancha y no dos»): los dos lados de la
        // portada y la ficha acostadas son del iPhone; en la pantalla de adentro del Duo, una columna como Inicio y las películas.
        for name in ["Games/GamesHome.swift", "Games/GameDetailView.swift"] {
            let file = try XCTUnwrap(files.first { $0.path.hasSuffix(name) }, name)
            let line = try XCTUnwrap(file.lines.first { $0.contains("var twoSides: Bool") }, "\(name): sin `twoSides`")
            XCTAssertTrue(line.contains("!WindowMetrics.duoInner"), "\(name): acostado en el Duo abierto se parte en dos lados")
        }
        // Una sola ficha (Fernando, 4 dic 2026: «más similar la ficha de los juegos a las películas para que se sienta la
        // misma aplicación»): el arte en tarjeta que se hace ancho en oscuro y la fila de mosaicos bajo el botón principal,
        // las mismas piezas en la de películas y la de juegos; nada de botones redondos sueltos junto a «Jugar».
        for name in ["Screens/TitleView.swift", "Games/GameDetailView.swift"] {
            let text = try XCTUnwrap(files.first { $0.path.hasSuffix(name) }, name).lines.joined(separator: "\n")
            XCTAssertTrue(text.contains("BleedArt(") && text.contains("ActionTileRow"), "\(name): la ficha usa BleedArt y ActionTileRow")
        }
        let game = try XCTUnwrap(files.first { $0.path.hasSuffix("Games/GameDetailView.swift") }).lines.joined(separator: "\n")
        XCTAssertFalse(game.contains("DSIconButton("), "La ficha de un juego no trae botones redondos: van en la fila de mosaicos")
        let imagery = try XCTUnwrap(files.first { $0.name == "Tokens+Imagery.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(imagery.contains("static var splits: Bool { WindowMetrics.foldSideways &&"),
                      "Partir en dos mitades solo a medio abrir (`foldSideways`), no con el Duo abierto del todo")
        let metrics = try SourceCache.text(repo.appendingPathComponent("ios/App/Sources/Platform/WindowMetrics.swift"))
        XCTAssertFalse(metrics.contains("includeInactive"), "El pliegue inactivo (abierto del todo) no cuenta")
    }
}
