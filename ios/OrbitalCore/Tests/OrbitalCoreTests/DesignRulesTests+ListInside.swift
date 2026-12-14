import XCTest

/// LI-A «Las listas por dentro» (Fer, 11 dic 2026; como la TV, `list-screen.css` § LI-A): toda lista abierta lleva la misma
/// receta (`listInside` y `ListInsideHeader`, `Design/ListInside.swift`): detrás, su arte borroso y teñido con su color; su
/// emblema grande; el nombre en letra de título; y bajo cada póster el pie en letra de dato, sin partirse y con el año en su
/// renglón aunque falte. Regla en `docs/ios-interfaz.md` § «Una lista por dentro».
extension DesignRulesTests {
    /// Las pantallas de una lista abierta: premios, temporadas, géneros, estudios y años; «Descubre»; los estantes; tus listas;
    /// y los resultados del filtro, «Con tu filtro» (RS-B, Fer, 14 dic 2026: como la TV).
    static let listInsideScreens = ["Screens/CollectionsView.swift", "Screens/WeeklyListView.swift", "Screens/ListGridView.swift",
                                    "Screens/SavedListScreen.swift", "Screens/AdvancedFilterResults.swift"]

    func testEveryOpenListUsesTheListInsideRecipe() throws {
        var problems: [String] = []
        for name in Self.listInsideScreens {
            let code = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/" + name), encoding: .utf8)
            if !code.contains(".listInside(") { problems.append("\(name): sin `.listInside(title:art:tint:)`") }
            if !code.contains("DSPageHeader(style: .inside") { problems.append("\(name): sin `DSPageHeader(style: .inside…)` (emblema grande y nombre en letra de título)") }
            if code.contains(".background(Backdrop())") {
                problems.append("\(name): `.background(Backdrop())` suelto tapa el arte de la lista")
            }
        }
        XCTAssertEqual(problems, [], "Una lista abierta sin la receta LI-A")
    }

    func testListInsideRecipeKeepsItsParts() throws {
        let code = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Design/ListInside.swift"), encoding: .utf8)
        XCTAssertTrue(code.contains(".blur(radius: DS.ListInside.artBlur)"), "el arte de fondo va borroso")
        XCTAssertTrue(code.contains("tint.mix(with: DS.bg"), "el velo de arriba lleva el color de la lista")
        XCTAssertTrue(code.contains(".environment(\\.posterCaptionData, true)"), "el pie de los pósters en letra de dato")
        XCTAssertTrue(code.contains("dsInlineTitle(title, shown: scrolled)"), "el nombre pasa a la barra solo cuando el grande ya salió")
    }

    func testListInsideHeaderIsBigAndTitled() throws {
        let code = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Design/PageHeader.swift"), encoding: .utf8)
        guard let start = code.range(of: "case .inside(let long):"), let end = code.range(of: "case .showcase", range: start.upperBound..<code.endIndex) else {
            return XCTFail("DSPageHeader no tiene el estilo de una lista por dentro")
        }
        let inside = String(code[start.upperBound..<end.lowerBound])
        XCTAssertTrue(inside.contains("DS.ListInside.emblem"), "el emblema va grande")
        XCTAssertTrue(inside.contains(".recipe(long ? .title : .display)"), "el nombre va en letra de título")
        XCTAssertTrue(inside.contains("detail.recipe(.secondary, color: DS.text)"), "el dato se lee (blanco, no gris)")
    }

    func testPosterCaptionInAListIsDataThatDoesNotBreak() throws {
        let code = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Design/Rail.swift"), encoding: .utf8)
        guard let start = code.range(of: "if captionData {"), let end = code.range(of: "} else {", range: start.upperBound..<code.endIndex) else {
            return XCTFail("TitleLink no tiene el pie de dato de LI-A")
        }
        let caption = String(code[start.upperBound..<end.lowerBound])
        XCTAssertEqual(caption.components(separatedBy: ".recipe(.data").count - 1, 2, "el nombre y el año en letra de dato")
        XCTAssertTrue(caption.contains("minimumScaleFactor"), "el año no se parte: se achica")
        XCTAssertTrue(caption.contains("detail ?? Text(verbatim: \" \")"), "sin año, su renglón se guarda: los años de la fila quedan alineados")
        XCTAssertFalse(caption.contains("detailLines"), "el dato bajo el póster va en un renglón")
    }

    /// Los resultados de la búsqueda avanzada llevan el mismo pie que una lista (Fer, 14 dic 2026: «pule la pantalla de
    /// resultados»): antes el nombre iba en nota y el año en leyenda, más chicos que en las listas.
    func testFilterResultsCaptionIsTheListCaption() throws {
        let code = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Screens/AdvancedFilterResults.swift"), encoding: .utf8)
        guard let start = code.range(of: "private func cell("), let end = code.range(of: "private struct SearchKey", range: start.upperBound..<code.endIndex) else {
            return XCTFail("no se encontró la celda de los resultados")
        }
        let cell = String(code[start.upperBound..<end.lowerBound])
        XCTAssertEqual(cell.components(separatedBy: ".recipe(.data").count - 1, 2, "el nombre y el año en letra de dato")
        XCTAssertTrue(cell.contains("minimumScaleFactor"), "el año no se parte: se achica")
        XCTAssertTrue(cell.contains("parts.isEmpty ? \" \""), "sin año, su renglón se guarda")
    }
}
