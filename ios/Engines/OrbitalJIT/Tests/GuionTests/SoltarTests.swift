import Foundation
@testable import Guion
import XCTest

/// La app sigue de verdad tras «D» (Fer, 12 dic 2026: «tronó con el de lanzar»): DukeX quedó detenida en `jit26_detach`
/// aunque el guion ya había mandado «D», y iOS la mató. Se confirma preguntando al depurador.
final class SoltarTests: XCTestCase {
    /// Un depurador que contesta «?» con «T05…» mientras tenga la app; cada «D» que la suelta resta uno.
    final class Depurador: CanalDepurador {
        var detenidaPor: Int
        var comandos: [String] = []
        var cerrado = false
        init(detenidaPor: Int) { self.detenidaPor = detenidaPor }
        func enviar(_ comando: String) throws -> String {
            comandos.append(comando)
            if cerrado { throw NSError(domain: "cerrado", code: 1) }
            if comando == "?" { return detenidaPor > 0 ? "T05thread:1a;" : "E45" }
            if comando == "D" { detenidaPor = max(0, detenidaPor - 1); return "OK" }
            return ""
        }
        func prepararMemoria(desde: UInt64, tamano: UInt64) throws {}
    }

    func testASoltadaAppIsNotInterruptedAgain() {
        let d = Depurador(detenidaPor: 0)
        XCTAssertNil(Soltar.confirmar(d))
        XCTAssertEqual(d.comandos, ["?"], "si ya corre, no se le manda nada más (ni interrupción ni otro «D»)")
    }

    func testAClosedDebuggerMeansTheAppRuns() {
        let d = Depurador(detenidaPor: 1)
        d.cerrado = true
        XCTAssertNil(Soltar.confirmar(d))
    }

    func testAnAppStillStoppedIsLetGoAgain() {
        let d = Depurador(detenidaPor: 1)
        var latidos = 0
        XCTAssertNil(Soltar.confirmar(d) { latidos += 1 })
        XCTAssertEqual(d.comandos, ["?", "D", "?"])
        XCTAssertEqual(latidos, 2, "el vigilante sabe que el depurador contesta")
    }

    func testItGivesUpSoTheAppIsClosedAndOpenedAgain() {
        let d = Depurador(detenidaPor: 99)
        XCTAssertEqual(Soltar.confirmar(d), Soltar.problema)
        XCTAssertEqual(d.comandos.filter { $0 == "D" }.count, Soltar.intentos)
    }

    /// El motor confirma con `Soltar` y ya no manda una interrupción a ciegas después del guion.
    func testTheEngineConfirmsAndDoesNotInterruptBlindly() throws {
        let raiz = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let dispositivo = try String(contentsOf: raiz.appendingPathComponent("Sources/Dispositivo.swift"), encoding: .utf8)
        XCTAssertTrue(dispositivo.contains("Soltar.confirmar("), "tras el guion se confirma que la app corre")
        XCTAssertFalse(dispositivo.contains("0x03"), "sin interrupción a ciegas después de soltarla")
        let motor = try String(contentsOf: raiz.appendingPathComponent("Sources/OrbitalJIT.swift"), encoding: .utf8)
        XCTAssertTrue(motor.contains("Soltar.problema"), "si no se soltó, se abre otra vez una vez")
    }
}
