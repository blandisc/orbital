import XCTest

/// UP-A (Fernando, 7 dic 2026: «que se sienta como una experiencia única»): un juego se abre y se cierra igual venga de donde
/// venga. Solo `GameSession` presenta `GameLaunchView`; las pantallas llaman `GameSession.shared.play(_:)`. Si una pantalla
/// vuelve a abrir el telón por su cuenta, desde ahí se pierden la guía de la primera vez, el aviso de tu partida y la hoja
/// de «se cerró».
extension DesignRulesTests {
    func testAGameOpensOnlyThroughGameSession() throws {
        let files = try sources(["Screens"])
        let presenters = files.filter { $0.lines.contains { $0.contains("GameLaunchView(game:") } }.map(\.name)
        XCTAssertEqual(presenters, ["GameSession.swift"], "un juego se abre con GameSession.shared.play(_:), no con su propio telón")
        let session = try XCTUnwrap(files.first { $0.name == "GameSession.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(session.contains("GameFirstTimeGuide") && session.contains("GameCrashPrompt"), "la guía y la hoja de «se cerró» viven en GameSession")
        let root = try XCTUnwrap(files.first { $0.name == "RootView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(root.contains(".gameSessionHost()"), "GameSession se monta una vez en la raíz")
    }
}
