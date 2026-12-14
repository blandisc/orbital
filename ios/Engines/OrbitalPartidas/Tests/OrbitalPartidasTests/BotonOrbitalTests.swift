import Foundation
import XCTest
@testable import OrbitalPartidas

/// El botón de Orbital en los juegos (Fer, 14 dic 2026: «que siempre aparezca … un botón muy pequeño, elegante, minimalista,
/// transparente»): sale siempre que la piel no enseña su «Orbital», se ve chico, se toca en 44 pt y lleva la marca de Orbital.
final class BotonOrbitalTests: XCTestCase {
    /// Antes solo salía con mando: con «Botones» apagado en Ajustes para jugar no quedaba ningún camino a la vista.
    func testSaleSiempreQueLaPielNoEnseñaSuOrbital() {
        XCTAssertTrue(ReglaDelBotonOrbital.seVe(mando: true, botonesEnPantalla: true), "con mando la piel se esconde")
        XCTAssertTrue(ReglaDelBotonOrbital.seVe(mando: false, botonesEnPantalla: false), "sin botones en la pantalla, tampoco hay piel")
        XCTAssertTrue(ReglaDelBotonOrbital.seVe(mando: true, botonesEnPantalla: false))
        XCTAssertFalse(ReglaDelBotonOrbital.seVe(mando: false, botonesEnPantalla: true), "con la piel, su «Orbital» es el botón")
    }

    /// Chico a la vista, 44 pt al tocar, transparente pero legible.
    func testSeVeChicoYSeTocaEn44() {
        XCTAssertEqual(BotonOrbitalMedida.toque, 44)
        XCTAssertLessThanOrEqual(BotonOrbitalMedida.circulo, 32, "muy pequeño")
        XCTAssertLessThan(BotonOrbitalMedida.marca, BotonOrbitalMedida.circulo)
        XCTAssertGreaterThanOrEqual(BotonOrbitalMedida.reposo, 0.5, "transparente, pero que se vea (0.28 casi no se veía)")
        XCTAssertLessThan(BotonOrbitalMedida.reposo, 1)
    }

    /// La marca es la de Orbital (planeta con anillo y luna) y cabe en su caja.
    func testLaMarcaCabeEnSuCaja() {
        let caja = CGRect(x: 0, y: 0, width: 16, height: 16)
        let marca = FormaMarcaOrbital().path(in: caja).boundingRect
        XCTAssertFalse(marca.isEmpty)
        XCTAssertTrue(caja.insetBy(dx: -0.5, dy: -0.5).contains(marca), "la marca no se sale de su caja: \(marca)")
        XCTAssertGreaterThan(marca.width, 12, "y la llena")
    }

    /// Las mismas medidas que la marca de la piel (`vidrio.swift`), para que sea la misma marca en el juego y en la piel.
    func testEsLaMismaMarcaQueLaDeLaPiel() throws {
        var ios = URL(fileURLWithPath: #filePath)
        while ios.lastPathComponent != "ios" { ios.deleteLastPathComponent() }
        let piel = try String(contentsOf: ios.appendingPathComponent("Engines/OrbitalDeltaMotor/Piel/vidrio.swift"), encoding: .utf8)
        let boton = try String(contentsOf: ios.appendingPathComponent("Engines/OrbitalPartidas/Sources/OrbitalPartidas/BotonOrbitalVista.swift"), encoding: .utf8)
        for medida in ["center = 16.0, planetR = 7.2, ringR = 14.51, tilt = -18.8 * Double.pi / 180",
                       "(outer, inner, gap, moonR, planetW) = (4.96, 2.34, 1.8, 1.98, 2.8)",
                       "let k = planetR / 160, t = -49 * Double.pi / 180"] {
            XCTAssertTrue(piel.contains(medida) && boton.contains(medida), medida)
        }
    }

    /// Lo que el paquete dice al jugador viene de `Textos`, en los dos idiomas: ninguna alerta ni botón con español fijo
    /// (revisión del 14 dic 2026: «Tu partida cambió en la TV y aquí» salía en español con el iPhone en inglés).
    func testLasAlertasHablanLosDosIdiomas() throws {
        var carpeta = URL(fileURLWithPath: #filePath)
        while carpeta.lastPathComponent != "OrbitalPartidas" || !FileManager.default.fileExists(atPath: carpeta.appendingPathComponent("Sources").path) {
            carpeta.deleteLastPathComponent()
        }
        let fuentes = carpeta.appendingPathComponent("Sources/OrbitalPartidas")
        for nombre in try FileManager.default.contentsOfDirectory(atPath: fuentes.path) where nombre.hasSuffix(".swift") {
            let codigo = try String(contentsOf: fuentes.appendingPathComponent(nombre), encoding: .utf8)
            for fijo in ["UIAlertAction(title: \"", "UIAlertController(\n                title: \"", "title: \"Tu partida"] {
                XCTAssertFalse(codigo.contains(fijo), "\(nombre): un texto de alerta va en `Textos` (\(fijo))")
            }
        }
        XCTAssertNotEqual(Textos.partidaCambio, "")
        XCTAssertTrue(Textos.partidaCambioDetalle(tv: "A", aqui: "B").contains("A"))
    }
}
