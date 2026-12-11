import XCTest

/// Un ícono chico que se toca crece su zona con `dsGrowTouch()`, no a mano (11 dic 2026: tres pantallas copiaban el mismo
/// truco, cada una con su excepción al sistema).
extension DesignRulesTests {
    func testSmallIconsGrowTheirTouchWithTheRecipe() throws {
        let offenders = try sources(["Screens"]).filter { f in f.lines.contains { $0.contains(".contentShape(Rectangle()).padding(-") } }.map(\.name)
        XCTAssertEqual(offenders, [], "crece el toque con `dsGrowTouch()`")
    }
}

extension DesignRulesTests {
    /// «Desde el principio» se lee como volver a empezar, no como «atrás» (11 dic 2026, auditoría de la ficha).
    func testRestartLooksLikeStartingOver() throws {
        let icons = try XCTUnwrap(try sources(["Design"]).first { $0.name == "Icons.swift" })
        XCTAssertTrue(icons.lines.contains { $0.contains("static let restart = \"backward.end\"") })
    }
}

extension DesignRulesTests {
    /// UX1-B y UX3-B (Fer, 11 dic 2026): el título de Explorar se lee sobre pósters claros y la ficha no se asoma cortada tras
    /// la barra de pestañas.
    func testExploreTopAndTitleFootStayReadable() throws {
        let screens = try sources(["Screens"])
        let lists = try XCTUnwrap(screens.first { $0.name == "ListsView.swift" }).lines.joined(separator: "\n")
        let title = try XCTUnwrap(screens.first { $0.name == "TitleView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(lists.contains(".frame(height: DS.ParaTiB.topScrim)"), "la sombra arriba del muro de Explorar")
        XCTAssertTrue(title.contains(".frame(height: DS.TitleFade.tabBar)"), "el desvanecido de la ficha sobre la barra")
    }
}

extension DesignRulesTests {
    /// El nombre de la temporada de ahora se achica antes de cortarse («Navid…», 11 dic 2026).
    func testSeasonNameShrinksBeforeItCuts() throws {
        let c = try XCTUnwrap(try sources(["Design"]).first { $0.name == "Collections.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(c.contains(".minimumScaleFactor(DS.ParaTiB.seasonNameShrink)"))
    }
}

extension DesignRulesTests {
    /// D2-B y D5-B (Fer, 11 dic 2026): las filas de episodio del mismo alto (título en un renglón; idioma y lo que falta en una
    /// línea) y «Próximas temporadas» como subsección con su porqué.
    func testEpisodeRowsKeepOneHeightAndUpcomingSeasonsIsASubsection() throws {
        let screens = try sources(["Screens"])
        let rows = try XCTUnwrap(screens.first { $0.name == "EpisodeRows.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(rows.contains("if row.foreignLanguage != nil, hasStatus { Text(verbatim: \"·\")"), "idioma · lo que falta, en una línea")
        let lists = try XCTUnwrap(screens.first { $0.name == "ListsView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(lists.contains("DSSectionHead(title: Text(\"Próximas temporadas\"), eyebrow: Text(\"Lo que viene\"))"))
    }
}
