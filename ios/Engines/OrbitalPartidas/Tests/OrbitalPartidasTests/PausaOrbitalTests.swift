import Foundation
@testable import OrbitalPartidas
import XCTest

/// IJ-A, UJ-2 y UJ-3: lo que las apps de consola comparten con Orbital para sentirse Orbital.
final class PausaOrbitalTests: XCTestCase {
    private func carpeta() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("Juegos")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        return url
    }

    func testLosAjustesViajanYUnoQueFaltaTomaElDeSiempre() throws {
        let raiz = try carpeta()
        XCTAssertEqual(AjustesDeJuego.leer(raiz: raiz), .deSiempre, "sin archivo: los de siempre")
        let mios = AjustesDeJuego(botones: false, opacidad: 0.4, vibracion: false, sonido: true, idioma: "en")
        try mios.guardar(raiz: raiz)
        XCTAssertEqual(AjustesDeJuego.leer(raiz: raiz), mios)
        // Un Orbital de antes que solo sabía de botones: lo demás, de siempre.
        try Data(#"{"botones":false}"#.utf8).write(to: raiz.appendingPathComponent("Ajustes.json"))
        let leidos = AjustesDeJuego.leer(raiz: raiz)
        XCTAssertFalse(leidos.botones)
        XCTAssertEqual(leidos.vibracion, AjustesDeJuego.deSiempre.vibracion)
        // Valores fuera de lugar no rompen la app.
        XCTAssertEqual(AjustesDeJuego(botones: true, opacidad: 9, vibracion: true, sonido: true, idioma: "fr").opacidad, 1)
        XCTAssertEqual(AjustesDeJuego(botones: true, opacidad: 0, vibracion: true, sonido: true, idioma: "fr").idioma, "es")
    }

    func testElArteDelTelonVaJuntoAlPedido() throws {
        let raiz = try carpeta()
        XCTAssertNil(Buzon.arte(motor: "icube", raiz: raiz))
        Buzon.dejarArte(Data([0xFF, 0xD8, 0xFF]), motor: "icube", raiz: raiz)
        XCTAssertEqual(Buzon.arte(motor: "icube", raiz: raiz), Data([0xFF, 0xD8, 0xFF]))
        XCTAssertNil(Buzon.arte(motor: "dukex", raiz: raiz), "cada app ve solo el suyo")
        Buzon.dejarArte(nil, motor: "icube", raiz: raiz)
        XCTAssertNil(Buzon.arte(motor: "icube", raiz: raiz), "un juego sin arte no hereda el del anterior")
    }

    /// La pausa y el telón de las apps se ven como Orbital: sus colores son los tokens de Orbital, no unos parecidos.
    func testLosColoresSonLosDeOrbital() throws {
        let tokens = try String(contentsOf: repo.appendingPathComponent("ios/OrbitalCore/Sources/OrbitalCore/DesignTokens.swift"), encoding: .utf8)
        func hex(_ c: (r: Double, g: Double, b: Double)) -> String {
            String(format: "#%02x%02x%02x", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
        }
        for (nombre, color) in [("ink-900", MarcaOrbital.fondo), ("ink-1000", MarcaOrbital.fondoProfundo), ("ink-700", MarcaOrbital.tecla), ("paper", MarcaOrbital.papel), ("teal-300", MarcaOrbital.luna)] {
            XCTAssertTrue(tokens.contains("\"\(nombre)\": \"\(hex(color))\""), "\(nombre) no es \(hex(color)) en DesignTokens.swift")
        }
    }

    /// TR-A en las apps de consola: la órbita del telón gira, se inclina y brilla como la de Orbital (`DS.Games.launch*`).
    func testLaOrbitaDelTelonEsLaDeOrbital() throws {
        let tokens = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Design/Tokens+Games.swift"), encoding: .utf8)
        func vale(_ nombre: String) -> String? {
            guard let r = tokens.range(of: #"\b"# + nombre + #"(: [A-Za-z]+)? = ([-0-9.]+)"#, options: .regularExpression) else { return nil }
            return tokens[r].components(separatedBy: "= ").last
        }
        for (nombre, valor) in [("launchOrbitPeriod", OrbitaOrbital.periodo), ("launchOrbitTilt", OrbitaOrbital.inclinacion),
                                ("launchOrbitExtra", OrbitaOrbital.extra), ("launchOrbitSquash", OrbitaOrbital.achatado),
                                ("launchTail", OrbitaOrbital.estela), ("launchSatellite", OrbitaOrbital.satelite),
                                ("launchSatelliteGlow", OrbitaOrbital.brilloSatelite), ("launchFloat", OrbitaOrbital.flotar),
                                ("launchSweep", OrbitaOrbital.barrido), ("curtainCover", OrbitaOrbital.caja)] {
            let texto = try XCTUnwrap(vale(nombre), "\(nombre) ya no está en Tokens+Games.swift")
            XCTAssertEqual(Double(texto), valor, "\(nombre): Orbital usa \(texto), el telón de las apps \(valor)")
        }
    }

    /// Lo que se agrega al paquete para las apps llega a las apps: `copiar-a-motor.sh` junta cada archivo salvo los que
    /// solo usa Orbital (JuegoBajada) y los que van aparte (Partida, StoredZip).
    func testCopiarAMotorLlevaCadaPieza() throws {
        let raiz = repo.appendingPathComponent("ios/Engines/OrbitalPartidas")
        let guion = try String(contentsOf: raiz.appendingPathComponent("copiar-a-motor.sh"), encoding: .utf8)
        let piezas = try FileManager.default.contentsOfDirectory(atPath: raiz.appendingPathComponent("Sources/OrbitalPartidas").path)
            .filter { $0.hasSuffix(".swift") && !["JuegoBajada.swift"].contains($0) }
        for pieza in piezas { XCTAssertTrue(guion.contains("$src/\(pieza)"), "copiar-a-motor.sh no lleva \(pieza)") }
    }

    private var repo: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { url.deleteLastPathComponent() }
        return url
    }
}
