import XCTest

/// B6 (port de tests/smoke/overlaps.js): ninguna pieza que se toca queda encimada a medias con otra.
final class EncimadosUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    /// Defectos heredados (7 dic 2026), «pantalla · pieza»: no hacen fallar la prueba mientras se arreglan; la lista solo baja.
    /// Al arreglar uno, se quita de aquí. Nunca se agrega uno nuevo para callar la prueba.
    /// - Inicio: el botón del control (`home-remote`) pisa 2 pt la tarjeta de «Seguir viendo» de abajo.
    static let heredados: Set<String> = ["Inicio · «home-remote» y «Breaking Bad, T1 E3 · quedan 27 min»"]

    private func check(_ screen: String, _ args: [String]) throws {
        let app = DesignProbe.launch(args)
        app.waitForSettled()
        var found = Set(try DesignProbe.overlaps(app))
        app.swipeUp(velocity: .slow); app.waitForSettled(timeout: 5)
        found.formUnion(try DesignProbe.overlaps(app))
        app.terminate()
        found = found.filter { !Self.heredados.contains("\(screen) · \($0.components(separatedBy: " se enciman").first ?? $0)") }
        XCTAssertEqual(found.sorted(), [], "\(screen) (\(DesignProbe.variant)): piezas encimadas a medias; dales aire o súbela a una capa entera:\n" + found.sorted().joined(separator: "\n"))
    }

    func testInicio() throws { try check("Inicio", ["-demo-tab", "0"]) }
    func testParaTi() throws { try check("Para ti", ["-demo-tab", "1"]) }
    func testPestana2() throws { try check("Pestaña 2", ["-demo-tab", "2"]) }
    func testPestana3() throws { try check("Pestaña 3", ["-demo-tab", "3"]) }
    func testJuegos() throws { try check("Juegos", ["-demo-games", "-demo-tab", "4"]) }
    func testFicha() throws { try check("Ficha", ["-demo-title", "series:tt0386676"]) }
}
