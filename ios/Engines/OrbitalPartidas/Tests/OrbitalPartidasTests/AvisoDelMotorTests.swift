import Foundation
import XCTest
@testable import OrbitalPartidas

/// Regla 16 de Juegos (15 dic 2026): todo aviso de una app de consola trae primero «Volver a Orbital» y habla con palabras
/// de persona. «Juego no encontrado… ponlo en ROMs» y «Falta el JIT» dejaban a Fer dentro de la app, sin salida.
final class AvisoDelMotorTests: XCTestCase {
    private var todos: [AvisoDelMotor] {
        [.faltaModoRapido, .noEsta("Halo 2"), .noArranco("Halo 2"), .cerrarLaApp("Orbital Xbox"), .sinStikDebug]
    }

    func testEveryEngineNoticeLeadsBackToOrbital() {
        for aviso in todos {
            XCTAssertEqual(aviso.botones.first, Textos.volver, "«\(aviso.titulo)»: el primer botón regresa a Orbital")
            XCTAssertEqual(aviso.botones.count, 2, "«\(aviso.titulo)»: volver y quedarse, nada más")
        }
    }

    func testEngineNoticesSpeakPlainly() {
        for aviso in todos {
            let todo = (aviso.titulo + " " + aviso.texto).lowercased()
            for jerga in ["rom", "jit", "title id", "titleid", "debug", "dukex"] where !(jerga == "debug" && aviso == .sinStikDebug) {
                XCTAssertFalse(todo.range(of: "\\b\(jerga)\\b", options: .regularExpression) != nil, "«\(aviso.titulo)» dice «\(jerga)»")
            }
        }
    }

    /// Las apps de consola, en vez de una alerta suelta, usan estos avisos: una alerta de un solo botón no tiene salida.
    func testAppsUseTheNoticesWithAWayBack() throws {
        let fuente = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/OrbitalPartidas/AvisoDelMotor.swift").standardized, encoding: .utf8)
        XCTAssertTrue(fuente.contains("botones[0]") && fuente.contains("preferredAction = regreso"),
                      "el aviso pone «Volver a Orbital» como el botón principal")
    }
}
