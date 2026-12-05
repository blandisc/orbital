import XCTest

extension DesignRulesTests {
    /// Los episodios de una serie van de arriba abajo en el iPhone, también con el Duo abierto (ancho). Solo el iPad y la Mac
    /// los ponen en tarjetas que salen de lado (Fernando, 4 dic 2026: «regreses a los episodios como estaban antes»).
    func testSeriesEpisodesAreAListOnIPhone() throws {
        let files = try sources(["Screens"])
        let view = try XCTUnwrap(files.first { $0.path == "Screens/TitleView.swift" })
        let text = view.lines.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
        XCTAssertTrue(text.contains("var episodesAsCards: Bool { sizeClass == .regular && (ThisDevice.titleTabs || ThisDevice.isMac) }"),
                      "las tarjetas de lado de los episodios son solo del iPad y la Mac")
        let start = try XCTUnwrap(text.range(of: "private func episodes("), "falta episodes(")
        let episodes = String(text[start.lowerBound...].prefix(2500))
        XCTAssertTrue(episodes.contains("if episodesAsCards {"), "los episodios de lado dependen de `episodesAsCards`, no solo del ancho")
        XCTAssertNil(episodes.range(of: #"if sizeClass == \.regular"#, options: .regularExpression),
                     "un iPhone ancho (Duo abierto) no pone los episodios de lado")
    }
}

extension DesignRulesTests {
    /// Tocar un título relacionado (saga, «Más como esto», filmografía) abre su ficha: el póster es un enlace a `TmdbRoute`, toda
    /// pantalla que abre fichas registra ese destino, y el destino muestra la `TitleView` del título tocado (Fernando, 4 dic 2026:
    /// en Pluribus tocó una serie sugerida y volvió a la misma página).
    func testRelatedTitlesOpenTheirOwnFicha() throws {
        let files = try sources(["Design", "Screens"])
        func text(_ name: String) throws -> String {
            try XCTUnwrap(files.first { $0.name == name }, name).lines.joined(separator: "\n")
        }
        XCTAssertTrue(try text("RichTitle.swift").contains("NavigationLink(value: TmdbRoute(title: title))"), "el póster relacionado enlaza a su título")
        XCTAssertTrue(try text("Projection.swift").contains(".navigationDestination(for: TmdbRoute.self) { TmdbTitleView(title: $0.title) }"),
                      "las pantallas que abren fichas registran el destino de un título relacionado")
        let view = try text("PersonView.swift")
        XCTAssertTrue(view.contains("if let route { TitleView(route: route) }"), "el destino muestra la ficha del título tocado")
        XCTAssertTrue(view.contains("TitleRoute(kind: title.kind, metaID: imdb, title: title.title, poster: title.poster)"),
                      "la ficha que abre es la del IMDb del título tocado, no la de la pantalla de donde se vino")
    }
}
