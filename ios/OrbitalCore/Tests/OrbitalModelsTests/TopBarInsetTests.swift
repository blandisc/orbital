import XCTest
@testable import OrbitalModels

/// Los botones de arriba nunca quedan pegados a la orilla (Fer, 14 dic 2026, en el Duo abierto de pie: «muy poco espacio hacia
/// arriba»). Sin barra de estado, el área segura del Duo y del SE empieza en la orilla: el aire se cuenta desde la pantalla.
final class TopBarInsetTests: XCTestCase {
    let edge: CGFloat = 24, minimum: CGFloat = 8

    func testSinIslaElAireSeCuentaDesdeLaOrilla() {
        // El Duo (abierto o cerrado) y el SE sin barra de estado: antes 8 pt; ahora 24 desde la orilla.
        XCTAssertEqual(TopBarInset.padding(safeTop: 0, edge: edge, minimum: minimum), 24)
        XCTAssertGreaterThanOrEqual(10 + TopBarInset.padding(safeTop: 10, edge: edge, minimum: minimum), edge)
    }

    func testConLaIslaNoCambia() {
        // El 17 Pro de pie: la isla ya deja 62 pt; la barra sigue a 8 del área segura, como siempre.
        XCTAssertEqual(TopBarInset.padding(safeTop: 62, edge: edge, minimum: minimum), minimum)
    }

    func testNuncaMenosQueElMinimo() {
        for safe in stride(from: 0, through: 80, by: 4) {
            let pad = TopBarInset.padding(safeTop: CGFloat(safe), edge: edge, minimum: minimum)
            XCTAssertGreaterThanOrEqual(pad, minimum)
            XCTAssertGreaterThanOrEqual(CGFloat(safe) + pad, edge, "a \(safe) pt de área segura queda pegado a la orilla")
        }
    }
}
