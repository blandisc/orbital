import XCTest

/// Un widget se vuelve a publicar cuando cambia lo que muestra, no solo cuántos (30 nov 2026: el mosaico de una lista seguía
/// con el título que quitaste y con el nombre en español con la app en inglés; «En la TV» no se iba al apagar tu Orbital).
extension DesignRulesTests {
    func testWidgetsRepublishWhenWhatTheyShowChanges() throws {
        let files = try sources()
        let paraTi = try XCTUnwrap(files.first { $0.name == "ParaTiView.swift" }).lines.joined(separator: "\n")
        let task = try XCTUnwrap(paraTi.range(of: "WidgetListsPublisher.lists").map { String(paraTi[..<$0.lowerBound].suffix(400)) })
        XCTAssertTrue(task.contains("uiLanguage") && task.contains("imdb"), "la clave del mosaico lleva el idioma y los títulos")
        let root = try XCTUnwrap(files.first { $0.name == "RootView.swift" }).lines.joined(separator: "\n")
        let onChange = try XCTUnwrap(root.range(of: ".onChange(of: env.services.orbitalOn)").map { String(root[$0.lowerBound...].prefix(250)) })
        XCTAssertTrue(onChange.contains("publishWidget()"), "al conectar o apagar tu Orbital, el widget se vuelve a publicar")
        let publisher = try XCTUnwrap(try sources(["Platform"]).first { $0.name == "WidgetPublisher.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(publisher.contains("previous.tv == result.tv"), "«nada cambió» también compara si ofrece la TV")
    }
}

extension DesignRulesTests {
    /// Siri reconoce «pon Los Simpson» aunque tengas 60 títulos o más (el tope cortaba lo de siempre, que iba al final).
    func testSiriAlwaysKnowsTheSimpsons() throws {
        let intents = try XCTUnwrap(try sources(["Platform"]).first { $0.name == "OrbitalIntents.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(intents.contains("(always + titles)"), "lo de siempre va antes del tope de títulos")
    }
}
