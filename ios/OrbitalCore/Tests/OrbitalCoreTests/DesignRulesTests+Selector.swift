import XCTest

/// Un solo selector en toda la app (SL1, Fernando, 13 nov 2026: «vamos con el selector unificado»; KT1: «que muestre que estás
/// filtrando películas o series, con letras»). Para elegir qué ves, `DSSelector` (o su tamaño compacto `DSKindFilter` para el
/// tipo); las pestañas subrayadas (`DSTextTabs`) solo para moverte entre partes de una pantalla. Antes eran cinco caras.
/// Regla en `docs/ios-interfaz.md` § «Un solo selector».
extension DesignRulesTests {
    func testOneSelectorEverywhere() throws {
        let files = try sources(["Design", "Screens"])
        check(hits(#"\bDSCountTabs\b|\bDSSegmented\b|\.pickerStyle\(\.segmented\)"#, in: files),
              "Selector de antes: usa `DSSelector` (o `DSKindFilter` para el tipo)")
        // Las pestañas subrayadas solo donde mueven entre partes: la Biblioteca, la ficha y el reproductor.
        let navigation: Set<String> = ["DownloadsView.swift", "TitleView.swift", "PlayerScreen+DockData.swift", "MacTabStrip.swift"]   // la Mac: las pestañas de la app
        var stray: [String] = []
        for file in files where !file.name.hasPrefix("Filters") && !navigation.contains(file.name) {
            for (i, line) in file.lines.enumerated() where line.contains("DSTextTabs(") && !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                stray.append("\(file.name):\(i + 1)")
            }
        }
        XCTAssertEqual(stray, [], "Pestañas subrayadas para elegir qué ves: eso es `DSSelector` (las pestañas son para moverte entre partes)")
        // KT1: la pastilla de tipo dice el nombre de lo elegido donde vive abierta.
        let filters = try XCTUnwrap(files.first { $0.name == "Filters.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(filters.contains("private func nameSlot(") && !filters.contains("Text($0.1).hidden()"),
                      "La pastilla de tipo dice «Todo», «Películas» o «Series» adentro, a la izquierda de los íconos, y mide justo lo que el nombre: sin lugar apartado para el más largo, que dejaba un hueco con «Todo» (KT2, 14 nov)")
        XCTAssertFalse(filters.contains("chosenName"), "El nombre de lo elegido ya no va afuera de la pastilla (KT2)")
        // Una opción del selector no se corta con «…»: se achica tantito (Duo cerrado, «Rendimien…» en la consola, 27 nov 2026).
        let selector = try XCTUnwrap(files.first { $0.name == "Selector.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(selector.contains(".lineLimit(1)\n") && selector.contains(".minimumScaleFactor(DS.Size.statScale)"),
                      "Los nombres del selector se achican en vez de cortarse")
        XCTAssertTrue(selector.contains(".font(DS.TextRecipe.cardTitle.font)\n                .lineLimit(1)"),
                      "La cifra del selector (Mi lista · 11) va en un renglón: con letra grande se partía en «1» sobre «1»")
        XCTAssertTrue(filters.contains(".frame(minWidth: max(0, left - KindRule.width))"),
                      "En Inicio, el nombre ocupa lo que había a la izquierda de lo elegido: centrado en ese lugar; con Series el círculo no brinca a la orilla (KT2)")
    }

    /// KT-B (Fernando, 15 dic 2026: «la pastilla cámbiala en todos lados que se vea así»): entre el nombre de lo elegido y el
    /// primer ícono va una rayita delgada y gris, para que «Series» no se lea como el nombre de la película. Vive en la pieza
    /// (`KindPill`), así sale igual en Inicio, Explorar, el Top 10, Guardado, Buscar y el mazo; ninguna pantalla arma su propia
    /// pastilla de tipo. Regla en `docs/ios-interfaz.md` § «Un solo selector».
    func testKindPillSeparatesNameFromIcons() throws {
        let files = try sources(["Design", "Screens"])
        let filters = try XCTUnwrap(files.first { $0.name == "Filters.swift" }).lines.joined(separator: "\n")
        let slot = try XCTUnwrap(filters.range(of: "private func nameSlot(")).upperBound
        let slotEnd = try XCTUnwrap(filters.range(of: "private static let names", range: slot..<filters.endIndex)).lowerBound
        let nameSlot = filters[slot..<slotEnd]
        XCTAssertEqual(nameSlot.components(separatedBy: "KindRule()").count - 1, 2,
                       "La rayita va después del nombre en la pastilla abierta y en el momento de Inicio (KT-B)")
        XCTAssertTrue(nameSlot.contains("if let chosen {\n                HStack(spacing: 0) {"), "Sin nombre no hay raya suelta (KT-B)")
        let rule = try XCTUnwrap(filters.range(of: "private struct KindRule: View {")).upperBound
        let ruleBody = filters[rule...].prefix(600)
        for piece in ["DS.KindPill.rule,", "height: DS.KindPill.ruleHeight", ".padding(.horizontal, DS.KindPill.ruleInset)",
                      ".accessibilityHidden(true)", "DS.textFaint"] {
            XCTAssertTrue(ruleBody.contains(piece), "La rayita usa sus tokens y VoiceOver no la lee: falta \(piece)")
        }
        // Una sola pastilla de tipo: `KindPill` solo se arma desde `DSKindFilter`, y ninguna pantalla junta a mano los íconos
        // de película y serie en botones (los menús de ⊜ en `ListControls` dicen su nombre y no son pastilla).
        var stray: [String] = []
        for file in files where file.name != "Filters.swift" {
            for (i, line) in file.lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                if line.contains("KindPill(") { stray.append("\(file.name):\(i + 1)") }
                if file.name != "ListControls.swift", line.contains("KindGlyph.movie") || line.contains("KindGlyph.series") || line.contains("KindGlyph.all") {
                    stray.append("\(file.name):\(i + 1)")
                }
            }
        }
        XCTAssertEqual(stray, [], "Pastilla de tipo hecha a mano: usa `DSKindFilter`")
    }

    /// El renglón de controles de una lista decide con el ancho que le dan (con «Series» en la pastilla, un `HStack` a mano se
    /// salía de la pantalla y arrastraba los pósters, 13 nov 2026). Regla en `docs/ios-interfaz.md`.
    func testListControlsUseTheMeasuredRow() throws {
        let files = try sources(["Screens"])
        for name in ["SavedPileContent.swift", "SavedListScreen.swift"] {
            let text = try XCTUnwrap(files.first { $0.name == name }).lines.joined(separator: "\n")
            XCTAssertTrue(text.contains("ListControlsRow(") || text.contains("ListControlsRow {"), "\(name): el renglón de controles va en `ListControlsRow`")
            // Las pestañas de Guardado apartan el mismo lugar a la derecha: la pastilla no brinca al cambiar de pestaña.
            XCTAssertTrue(text.contains("ListControlsRow(reservedIcons: header == nil ? 0 : 3)"), "\(name): en Guardado, el renglón aparta sus íconos")
            XCTAssertTrue(text.contains("dense: true"), "\(name): la pastilla del renglón, compacta")
        }
    }

    /// Cambiar de pestaña en Guardado no regresa Todo · Películas · Series a «Todo» (Fernando, 13 nov 2026): el tipo vive en
    /// `LibrarySavedView` y cada pestaña con pastilla recibe el mismo.
    func testSavedTabsShareTheKindFilter() throws {
        let files = try sources(["Screens"])
        let saved = try XCTUnwrap(files.first { $0.name == "LibrarySavedView.swift" }).lines.joined(separator: "\n")
        let tabs = saved.components(separatedBy: "SavedListContent(").count - 1 + saved.components(separatedBy: "SavedPileContent(").count - 1
        XCTAssertGreaterThan(tabs, 0)
        XCTAssertEqual(saved.components(separatedBy: "sharedKind: $kind").count - 1, tabs, "cada pestaña de Guardado recibe el mismo tipo")
        for name in ["SavedPileContent.swift", "SavedListScreen.swift"] {
            let text = try XCTUnwrap(files.first { $0.name == name }).lines.joined(separator: "\n")
            XCTAssertFalse(text.contains("@State private var kind"), "\(name): el tipo de Guardado no vive en cada pestaña")
        }
    }

    /// Con un tipo en la barra de Inicio (Series o Películas), «Por lo que viste» arma el mazo solo con títulos de ese tipo:
    /// Trakt relaciona películas con películas y series con series, y con una película de base y «Series» elegido salía
    /// «Trakt aún no relaciona nada» (Fernando, 14 nov 2026). Regla en `docs/ios-interfaz.md`.
    func testBecauseDeckFollowsTheKind() throws {
        let home = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "HomeBecause.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(home.contains("model.seeds.filter(fits)"), "HomeBecause: el mazo se filtra por el tipo elegido")
        XCTAssertTrue(home.contains("await model.choose(first)"), "HomeBecause: si el de arriba no es del tipo, pasa al primero que sí")
    }
}
