import XCTest

/// La página de cada consola y Switch sin emulador (Fernando, 3 dic 2026: «Vamos con PCA. Vamos con PPA. Vamos con PBA. Vamos
/// con PEA»; Switch con ES-A · AV-A y «2 progress bars de manera horizontal»).
extension DesignRulesTests {
    /// PP-A: un encabezado de colección es una sola pieza (`DSPageHeader`): consola, premio, temporada o género, repisa y
    /// rankings. Una página que arma el suyo (emblema + título a mano) vuelve a separar la familia.
    func testCollectionPagesShareOneHeader() throws {
        let files = try sources(["Screens", "Design"])
        for name in ["GamesView.swift", "CollectionsView.swift", "RepisaView.swift", "ListGridView.swift"] {
            let text = try XCTUnwrap(files.first { $0.name == name }, "falta \(name)").lines.joined(separator: "\n")
            XCTAssertTrue(text.contains("DSPageHeader("), "\(name): su encabezado es `DSPageHeader`")
        }
        let collections = try XCTUnwrap(files.first { $0.name == "CollectionsView.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(collections.contains("AwardNames.title(award.id).recipe("), "el premio no arma su propio encabezado")
    }

    /// PC-A y PB-A: la consola trae su vitrina con tus datos; con 1 a 3 juegos no hay orden ni filtros y van en 2 columnas.
    func testAConsolePageShowsTheConsoleAndHidesSortingWhenFew() throws {
        let text = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "GamesView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(text.contains(".showcase(DS.Games.ConsoleTint.color(console.id))"), "la vitrina va sobre el color de la consola (un token)")
        XCTAssertTrue(text.contains("if !few {\n                    ListControlsRow"), "el orden y los filtros se esconden con pocos juegos")
        XCTAssertTrue(text.contains("count <= DS.Games.fewGames"), "«pocos» es un token")
        XCTAssertTrue(text.contains("shown: console == nil || scrolled"), "con la vitrina a la vista, el nombre no se repite en la barra")
    }

    /// PE-A con CI-B (Fer, 15 dic 2026): el estado de una caja se lee igual siempre, en el disco de la esquina; nada de ⊘
    /// arriba. Lo único sin disco es lo que solo se juega en la TV: va sin marca y un poco apagado, así la flecha ↓ es la
    /// única señal de «lo puedes bajar».
    func testEveryGameBoxSaysItsStateInTheSameDisc() throws {
        let files = try sources(["Screens"])
        let view = try XCTUnwrap(files.first { $0.name == "GamesView.swift" }).lines.joined(separator: "\n")
        let box = view.components(separatedBy: "struct GameBox: View").last?.components(separatedBy: "extension GameBox").first ?? ""
        XCTAssertFalse(box.contains("\"nosign\""), "sin ⊘ suelto en la caja")
        XCTAssertFalse(box.contains(".opacity(game.playable"), "la caja no se apaga por no correr aquí")
        XCTAssertTrue(box.contains(".opacity(game.shelf.onlyOnTV ? DS.Opacity.dimmed : 1)"), "CI-B: solo en la TV, un poco apagada")
        XCTAssertTrue(box.contains("if !game.shelf.onlyOnTV { GamePlaceGlyph(game: game)"), "CI-B: solo en la TV, sin marca")
        let home = try XCTUnwrap(files.first { $0.name == "GamesHome.swift" }).lines.joined(separator: "\n")
        XCTAssertFalse(home.contains("if state != .notYet"), "el disco sale en todos los estados")
    }

    /// Switch sin emulador: nada le dice al usuario «MeloNX» ni «emulador»; lo que tu Mac prepara usa la misma barra que las
    /// demás descargas, en dos tramos (`DSStepsProgress`).
    func testSwitchNeverMentionsAnEmulator() throws {
        let data = try Data(contentsOf: repo.appendingPathComponent("ios/App/Resources/Localizable.xcstrings"))
        let strings = try XCTUnwrap((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["strings"] as? [String: Any])
        let said = strings.keys.filter { $0.localizedCaseInsensitiveContains("MeloNX") }
        XCTAssertEqual(said, [], "ningún texto nombra MeloNX")
        let files = try sources(["Screens", "Design"])
        let prep = try XCTUnwrap(files.first { $0.name == "SwitchPrepViews.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(prep.contains("DSStepsProgress(fractions:"), "los dos tramos son la pieza de avance de siempre")
        XCTAssertFalse(prep.contains("Capsule().fill"), "sin barras hechas a mano")
    }
}
