import XCTest

/// Regla (Fer, 14 dic 2026, en el Duo abierto de pie: «los botones que están arriba tienen muy poco espacio hacia arriba»):
/// los botones de arriba nunca quedan pegados a la orilla. En las pantallas completas sin barra de estado (el reproductor, el
/// juego) el aire de arriba se cuenta desde la orilla de la pantalla (`TopBarInset` con `DS.PlayerPanel.topEdge`), no solo
/// desde el área segura, que en el Duo y el SE empieza en la orilla.
extension DesignRulesTests {
    func testLosBotonesDeArribaNuncaQuedanPegadosALaOrilla() throws {
        let files = try sources()
        let tokens = try XCTUnwrap(files.first { $0.name == "Tokens+Player.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(tokens.contains("static let topEdge: CGFloat = DS.Space.s6"), "el aire desde la orilla es un token: DS.PlayerPanel.topEdge (s6, como acostado)")

        let controls = try XCTUnwrap(files.first { $0.name == "PlayerScreen+Controles.swift" }).lines
        let row = controls.filter { $0.contains("topBar(model).padding(.horizontal, DS.Space.gutter)") }
        XCTAssertFalse(row.isEmpty, "falta la barra de arriba de pie")
        XCTAssertTrue(row.allSatisfy { $0.contains(".padding(.top, Self.topBarPadding(safeTop: geo.frame(in: .global).minY))") },
                      "de pie, la barra de arriba se cuenta desde la orilla de la pantalla (no desde la ventana, que en el Duo dice 82)")
        let joined = controls.joined(separator: "\n")
        XCTAssertTrue(joined.contains("TopBarInset.padding(safeTop: safeTop, edge: DS.PlayerPanel.topEdge"), "el aire de la barra sale de `TopBarInset`")
        // El video abre justo debajo de la barra, no debajo de una barra de antes.
        XCTAssertTrue(joined.contains("topBarPadding(safeTop: stageSafeTop ?? windowSafeArea.top) + DS.PlayerPanel.circle + DS.Space.s2"),
                      "el video abre debajo de la barra ya bajada")

        let game = try XCTUnwrap(files.first { $0.name == "GamePlayView.swift" }).lines.joined(separator: "\n")
        let orbital = game.components(separatedBy: "GameOrbitalButton { paused = true }").dropFirst().first?.prefix(300) ?? ""
        XCTAssertTrue(orbital.contains(".padding(.vertical, DS.PlayerPanel.topEdge)"), "el botón de Orbital del juego tampoco va pegado arriba")
    }
}
