import XCTest

/// «Seguir jugando» en Inicio siempre al día (Fer, 11 dic 2026: «no salen los jugados últimamente… no se está actualizando esa
/// lista»): se vuelve a armar al abrir y al cerrar un juego (dentro de Orbital la app no pasa al fondo ni Inicio se recarga) y
/// también cuando la TV no contesta (con lo que este iPhone ya sabe), no solo cuando la TV responde.
extension DesignRulesTests {
    private func seguirFile(_ name: String, in files: [Source]) throws -> String {
        try XCTUnwrap(files.first { $0.name == name }, "falta \(name)").lines.joined(separator: "\n")
    }

    func testContinuePlayingFollowsWhatYouJustPlayed() throws {
        let files = try sources()
        let session = try seguirFile("GameSession.swift", in: files)
        XCTAssertGreaterThanOrEqual(session.components(separatedBy: "HomeGamesStore.shared.repick()").count - 1, 2,
                                    "Al abrir y al cerrar un juego, «Seguir jugando» se vuelve a armar")
        let store = try seguirFile("GamesView.swift", in: files)
        XCTAssertTrue(store.contains("repick()   // sin la TV"), "Sin la TV, la fila se arma con las fechas de este iPhone, no se queda como estaba")
    }
}
