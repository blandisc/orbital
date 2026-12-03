import XCTest

/// Toda pausa tiene la salida a la vista (docs/ios-interfaz.md, 2 dic 2026): Fer no encontraba cómo volver del menú de un
/// juego. Cada pantalla de Juegos que muestra «· en pausa» trae el ✕ «Cerrar y seguir jugando» y «Volver a Orbital».
extension DesignRulesTests {
    func testEveryPauseHasAVisibleWayBack() throws {
        let pauses = try sources(["Screens"]).filter { file in file.lines.contains { $0.contains(".title) · en pausa\")") } }
        XCTAssertFalse(pauses.isEmpty, "No encontré ninguna pausa de juego: ¿cambió el texto «· en pausa»?")
        for file in pauses {
            let text = file.lines.joined(separator: "\n")
            XCTAssertTrue(text.contains("\"Cerrar y seguir jugando\""), "\(file.name): la pausa no trae el ✕ que cierra y sigue")
            XCTAssertTrue(text.contains("\"Volver a Orbital\""), "\(file.name): la salida de la pausa se llama «Volver a Orbital»")
        }
    }

    /// Un juego que se juega dentro de Orbital es de Orbital (docs/ios-interfaz.md, 2 dic 2026): «con Delta» solo lo escribe
    /// `GameItem.playedWith`, que lo calla cuando se juega dentro. Fer vio «con Delta» en tres lugares a la vez.
    func testOnlyPlayedWithNamesTheConsoleApp() throws {
        let namesTheApp = try NSRegularExpression(pattern: #"(?<!Abrir )con \\\((phone\.)?engine"#)   // «Abrir con…» sí la nombra
        for file in try sources(["Screens"]) where file.name != "GameItem+Ficha.swift" {
            for line in file.lines where namesTheApp.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                XCTFail("\(file.name): «con <app>» se escribe con `playedWith`, que no nombra la app si se juega dentro: \(line)")
            }
        }
    }

    /// Todo juego que se abre dentro trae su partida de la TV antes y la manda al salir (2 dic 2026: Kirby se abrió sin su
    /// partida). `openInside` espera `antesDeJugar` antes de abrir el motor, y `leave` llama `alSalir`.
    func testInsideGamesBringTheirSaveFirst() throws {
        let launch = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "GameLaunchView.swift" }).lines.joined(separator: "\n")
        let fetch = try XCTUnwrap(launch.range(of: "partidas.antesDeJugar()"), "GameLaunchView ya no trae la partida antes de jugar")
        let open = try XCTUnwrap(launch.range(of: "InsideLaunch.open("), "¿cambió cómo se abre un juego dentro?")
        XCTAssertLessThan(fetch.lowerBound, open.lowerBound, "la partida de la TV se trae antes de abrir el motor")
        let inside = try XCTUnwrap(try sources(["Screens"]).first { $0.name == "GameInsideView.swift" }).lines.joined(separator: "\n")
        XCTAssertTrue(inside.contains("partidas.alSalir()"), "al salir del juego, la partida se manda a la TV")
    }
}
