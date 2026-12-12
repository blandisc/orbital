import XCTest

/// CT-B (Fernando, 4 dic 2026: «que tengan un look liquid glass… chécate las áreas de toque»): los controles de los juegos
/// (GBA, GB/GBC y DS dentro de Orbital; Xbox y GameCube en sus apps) se dibujan con un solo vidrio, `vidrio.swift`. Regla:
/// todo lo que se ve de un control se puede tocar y se enciende al tocarlo. Estas pruebas fallan si una piel vuelve a
/// dibujar sus propios botones, si un degradado se pinta directo en el PDF (pierde la transparencia y sale opaco), si la
/// piel deja de tener su versión apretada o si el armador deja de negarse a una piel con botones que no se pueden tocar.
final class ControlDeVidrioTests: XCTestCase {
    private var piel: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("Engines/OrbitalDeltaMotor/Piel")
    }

    private func leer(_ nombre: String) throws -> String {
        try String(contentsOf: piel.appendingPathComponent(nombre), encoding: .utf8)
    }

    func testLasDosPielesUsanElMismoVidrio() throws {
        // piel-dibujo.swift: el dibujo de la piel de los juegos de dentro, compartido con el editor del iPhone (JC2-A, 11 dic 2026).
        for nombre in ["hacer-piel.swift", "piel-dibujo.swift", "piel-transparente.swift"] {
            let texto = try leer(nombre)
            for pieza in ["func vidrio(", "func disco(", "func cruz(", "func hombro(", "func marca(", "func pastilla("] {
                XCTAssertFalse(texto.contains(pieza), "\(nombre) dibuja su propio \(pieza): va en vidrio.swift")
            }
        }
        let motor = try String(contentsOf: piel.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("scripts/motor-delta.sh"), encoding: .utf8)
        XCTAssertTrue(motor.contains("cat \"$PIEL/vidrio.swift\" \"$PIEL/piel-dibujo.swift\" \"$PIEL/hacer-piel.swift\""),
                      "motor-delta.sh arma la piel con el vidrio y el dibujo compartido")
    }

    func testLosDegradadosPasanPorLaMascara() throws {
        let texto = try leer("vidrio.swift")
        for linea in texto.split(separator: "\n") where linea.contains("drawLinearGradient") || linea.contains("drawRadialGradient") {
            XCTAssertTrue(linea.trimmingCharacters(in: .whitespaces).hasPrefix("g."),
                          "un degradado directo en el PDF sale opaco; píntalo en la máscara de pintarPapel: \(linea)")
        }
    }

    func testCadaPielTraeSuVersionApretada() throws {
        for nombre in ["hacer-piel.swift", "piel-transparente.swift"] {
            XCTAssertTrue(try leer(nombre).contains("_pressed.pdf"), "\(nombre) arma la versión apretada")
        }
    }

    func testLaPielSeNiegaABotonesQueNoSePuedenTocar() throws {
        let texto = try leer("piel-dibujo.swift")   // la revisión vive en el dibujo compartido desde JC2-A
        XCTAssertTrue(texto.contains("se ve más grande que su toque"), "el armador revisa que lo que se ve se pueda tocar")
        XCTAssertTrue(texto.contains("se mete en el de «Orbital»"), "el armador revisa que ningún toque se meta en «Orbital»")
    }
}
