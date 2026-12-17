import XCTest

/// Todas las pestañas llevan el mismo encabezado y los ajustes de cada sección viven en Ajustes (EJ-B · AJ-A, Fernando, 3 dic
/// 2026: «la parte de arriba debería ser la misma también en juegos… sus ajustes deberían estar dentro de los ajustes»).
/// Juegos era la única pestaña sin tu foto: traía descargas, «Elegir por mí» y un engrane con «Ajustes de juegos».
extension DesignRulesTests {
    func testEveryTabHasTheSameHeaderAndSettingsLiveInSettings() throws {
        let files = try sources(["Screens", "Design"])
        // La raíz de cada pestaña pone tu foto arriba a la derecha (abre Ajustes).
        let roots = ["HomeHeader.swift", "HomeView+BarHeader.swift", "BrowseView.swift", "ListsView.swift", "GamesHome.swift"]
        for name in roots {
            let text = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)").lines.joined(separator: "\n")
            XCTAssertTrue(text.contains("HeaderTrailing(") || text.contains("HeaderActionsToolbar("), "\(name): la pestaña lleva tu foto arriba a la derecha (`HeaderTrailing`, EN-B)")
            // Un engrane solo lleva a Ajustes mismos (un aviso vacío con «Abrir Ajustes»), nunca a ajustes propios de la pestaña.
            let gears = text.components(separatedBy: "\n").filter { $0.contains("systemImage: \"gearshape\")") && !$0.contains("SettingsRoute()") }
            XCTAssertEqual(gears, [], "\(name): sin engrane propio; sus ajustes van en Ajustes")
        }
        var offenders: [String] = []
        for source in files {
            for (i, line) in source.lines.enumerated() {
                let code = line.components(separatedBy: "//").first ?? line
                // Un camino propio a los ajustes de una sección («GamesSettingsRoute») en vez de una página de Ajustes.
                if code.range(ofRegex: #"\b[A-Z]\w*SettingsRoute\b"#) != nil {
                    offenders.append("\(source.name):\(i + 1) ajustes propios de una sección (van como página de `SettingsPage`)")
                }
            }
        }
        XCTAssertEqual(offenders, [], "Ajustes de cada sección dentro de Ajustes")
        // Ajustes › Juegos existe solo donde está la pestaña Juegos.
        let settings = try XCTUnwrap(files.first { $0.name == "SettingsView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(settings.contains("if GamesTab.isOn {\n                SettingsLink(.games)"), "el renglón «Juegos» solo con la pestaña Juegos")
    }

    func testExploreDirectoryAndHeaderShareOneSystem() throws {
        let files = try sources(["Screens", "Design"])
        func file(_ name: String) throws -> String {
            try XCTUnwrap(files.first { $0.name == name }, name).lines.joined(separator: "\n")
        }
        let groups = try file("CollectionsView.swift")
        let screen = try file("ListsView.swift")
        let cover = try file("ExploreDirectory.swift")
        XCTAssertTrue(groups.contains("platforms, genres, studios, awards, years, seasons, collections"))
        XCTAssertEqual(screen.components(separatedBy: "CollectionSection.directory.filter(isShown)").count, 3)
        XCTAssertTrue(screen.contains("CollectionSection.allCases.filter(isShown)"))
        XCTAssertTrue(screen.contains("onOpenDirectory(ExploreDestination(section: section))"))
        XCTAssertTrue(try file("RootView.swift").contains("ParaTiView(onOpenDirectory: { paths[1].append($0) })"))
        XCTAssertTrue(cover.contains("ForEach(entries.filter { $0 != .collections }, id:"))
        XCTAssertTrue(cover.contains("if entries.contains(.collections)") && cover.contains("horizontal: !type.isAccessibilitySize"))
        XCTAssertTrue(screen.contains("ShelfStack(lazy: Self.lazyShelves, spacing: DS.Layout.betweenSections)"))
        for root in ["HomeView.swift", "LibraryHome.swift", "PersonView.swift"] {
            XCTAssertTrue(try file(root).contains("spacing: DS.Layout.betweenSections"), root)
        }
        let chapter = try file("ExploreWeekly.swift")
        XCTAssertTrue(chapter.contains("DS.Layout.insideHeading"))
        let journey = try file("JourneyBand.swift")
        XCTAssertTrue(journey.contains("Seguir otra pista"))
        XCTAssertFalse(journey.contains("JourneyReason"))
    }

    /// Toda pestaña enseña su título grande en reposo, igual que las demás (Fernando, 4 dic 2026: «en Juegos no sale el título
    /// grande arriba como en Inicio, Explorar, Biblioteca y Buscar; solo aparece al deslizar»). La portada de Juegos subía hasta
    /// arriba y el título solo salía al bajar. El título de una pestaña no depende de lo desplazado ni de lo que haya debajo.
    func testEveryTabShowsItsBigTitleAtRest() throws {
        let files = try sources(["Screens"])
        var offenders: [String] = []
        for name in ["BrowseView.swift", "DownloadsView.swift", "ParaTiView.swift", "GamesHome.swift"] {
            let source = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)")
            let text = source.lines.joined(separator: "\n")
            XCTAssertTrue(text.contains(".dsTabTitle("), "\(name): la pestaña pone su título con `dsTabTitle`")
            XCTAssertFalse(text.contains("onScrollGeometryChange") && text.contains("scrolled"), "\(name): el título no espera a que deslices")
            for (i, line) in source.lines.enumerated() where line.contains(".dsTabTitle(") {
                for word in ["scrolled", "hero", "offset"] where line.contains(word) {
                    offenders.append("\(name):\(i + 1) (el título depende de «\(word)»)")
                }
            }
        }
        XCTAssertEqual(offenders, [], "el título grande de una pestaña se ve siempre en reposo")
        // La portada de Juegos va debajo del título: no sube detrás de la barra.
        let games = try XCTUnwrap(files.first { $0.name == "GamesHome.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(games.contains("ignoresSafeArea(edges: scheme == .dark"), "la portada de Juegos no tapa el título")
    }
}
