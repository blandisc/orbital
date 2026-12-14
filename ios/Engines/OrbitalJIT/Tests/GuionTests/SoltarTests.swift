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
        /// Como el debugserver de verdad: tras «D» cierra la conexión (y «?» ya no contesta nada).
        var cierraTrasSoltar = false
        init(detenidaPor: Int) { self.detenidaPor = detenidaPor }
        func enviar(_ comando: String) throws -> String {
            comandos.append(comando)
            if cerrado { throw NSError(domain: "cerrado", code: 1) }
            if comando == "?" { return detenidaPor > 0 ? "T05thread:1a;" : "E45" }
            if comando == "D" { detenidaPor = max(0, detenidaPor - 1); cerrado = cierraTrasSoltar; return "OK" }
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

    /// Revisión del 14 dic 2026: tras «D» el depurador cierra la conexión, así que «?» no dice si la app siguió. Se confirma
    /// con el latido de la app misma: si no late después de soltarla, no se soltó (y se abre otra vez).
    func testWithTheDebuggerGoneTheAppMustBeat() {
        var reloj = Date(timeIntervalSince1970: 1_000)
        let ahora = { reloj }, dormir = { (s: TimeInterval) in reloj.addTimeInterval(s) }
        // La app quedó trabada: su último latido es de antes de soltarla.
        let trabada = Depurador(detenidaPor: 0)
        trabada.cerrado = true   // el guion ya mandó «D» y la conexión se cerró
        XCTAssertEqual(Soltar.confirmar(trabada, deLaApp: { Date(timeIntervalSince1970: 990) }, ahora: ahora, dormir: dormir),
                       Soltar.problema, "sin latido después de soltarla: no se soltó")
        XCTAssertLessThanOrEqual(reloj.timeIntervalSince1970, 1_000 + Soltar.esperaDelLatido + 1, "espera poco")
        // La app sigue: late a los 0.6 s.
        reloj = Date(timeIntervalSince1970: 2_000)
        let suelta = Depurador(detenidaPor: 1)
        suelta.cierraTrasSoltar = true
        XCTAssertNil(Soltar.confirmar(suelta, deLaApp: { reloj.timeIntervalSince1970 >= 2_000.6 ? reloj : nil },
                                      ahora: ahora, dormir: dormir))
        XCTAssertEqual(suelta.comandos, ["?", "D", "?"], "el «?» tras «D» ya no contesta: decide el latido")
        // Una app de antes, que no late: como antes, se confía en el depurador.
        let vieja = Depurador(detenidaPor: 0)
        vieja.cerrado = true
        XCTAssertNil(Soltar.confirmar(vieja))
    }

    /// Tercera revisión del 14 dic 2026: sin latido a tiempo no se declara la falla sin algo más. Una app que no latió
    /// nunca esta vez (arrancando, o con un latido viejo de otra apertura) no se reabre; si el depurador todavía contesta,
    /// él decide.
    func testNoBeatIsNotEnoughToCallItStuck() {
        var reloj = Date(timeIntervalSince1970: 1_000)
        let ahora = { reloj }, dormir = { (s: TimeInterval) in reloj.addTimeInterval(s) }
        let arrancando = Depurador(detenidaPor: 0)
        arrancando.cerrado = true
        XCTAssertNil(Soltar.confirmar(arrancando, deLaApp: { nil }, ahora: ahora, dormir: dormir),
                     "nunca latió esta vez: no se sabe, no se reabre")
        reloj = Date(timeIntervalSince1970: 2_000)
        let deOtraVez = Depurador(detenidaPor: 0)
        deOtraVez.cerrado = true
        XCTAssertNil(Soltar.confirmar(deOtraVez, deLaApp: { Date(timeIntervalSince1970: 2_000 - 600) }, ahora: ahora, dormir: dormir),
                     "un latido de hace 10 min es de otra apertura")
        reloj = Date(timeIntervalSince1970: 3_000)
        let contesta = Depurador(detenidaPor: 0)   // la conexión sigue y dice que no la tiene detenida
        XCTAssertNil(Soltar.confirmar(contesta, deLaApp: { Date(timeIntervalSince1970: 2_990) }, ahora: ahora, dormir: dormir),
                     "el depurador dice que corre")
        XCTAssertEqual(contesta.comandos.last, "?", "se le preguntó otra vez antes de decidir")
    }

    /// Cuarta revisión: el latido «de antes» cuenta solo si es de después de lanzarla (uno de la apertura anterior, aunque
    /// sea de hace un minuto, no prueba que esta vez sepa latir), y cuando sigue sin latido previo, lo anota.
    func testOnlyABeatFromThisLaunchCounts() {
        var reloj = Date(timeIntervalSince1970: 1_000)
        let ahora = { reloj }, dormir = { (s: TimeInterval) in reloj.addTimeInterval(s) }
        var notas: [String] = []
        let antes = Soltar.anotar
        Soltar.anotar = { notas.append($0) }
        defer { Soltar.anotar = antes }
        let anterior = Depurador(detenidaPor: 0)
        anterior.cerrado = true
        XCTAssertNil(Soltar.confirmar(anterior, deLaApp: { Date(timeIntervalSince1970: 960) },
                                      lanzada: Date(timeIntervalSince1970: 980), ahora: ahora, dormir: dormir),
                     "latió a los 960 y se lanzó a los 980: ese latido era de la vez anterior")
        XCTAssertEqual(notas.count, 1, "y se anota que siguió sin latido previo")
        reloj = Date(timeIntervalSince1970: 2_000)
        let trabada = Depurador(detenidaPor: 0)
        trabada.cerrado = true
        XCTAssertEqual(Soltar.confirmar(trabada, deLaApp: { Date(timeIntervalSince1970: 1_990) },
                                        lanzada: Date(timeIntervalSince1970: 1_980), ahora: ahora, dormir: dormir),
                       Soltar.problema, "latió después de lanzarla y dejó de latir al soltarla: trabada")
    }

    /// Revisión del 14 dic 2026: al reabrir, antes se avisa (Orbital deja el pedido otra vez en el buzón) y solo una vez.
    func testReopeningLeavesTheRequestFirst() {
        var orden: [String] = []
        let limite = Date().addingTimeInterval(60)
        let r = Reabrir.correr(limite: limite, antes: { orden.append("pedido otra vez") }) { intento in
            orden.append("abrir \(intento)")
            return Soltar.problema
        }
        XCTAssertEqual(r, Soltar.problema)
        XCTAssertEqual(orden, ["abrir 0", "pedido otra vez", "abrir 1"], "el pedido vuelve antes de abrir; una sola vez")
        orden = []
        _ = Reabrir.correr(limite: Date().addingTimeInterval(5), antes: { orden.append("pedido otra vez") }) { _ in
            orden.append("abrir"); return Soltar.problema
        }
        XCTAssertEqual(orden, ["abrir"], "sin tiempo, no se reabre")
        orden = []
        _ = Reabrir.correr(limite: limite, antes: { orden.append("pedido otra vez") }) { _ in orden.append("abrir"); return "sin-vpn" }
        XCTAssertEqual(orden, ["abrir"], "otro problema no se arregla reabriendo")
    }

    /// Los pasos del telón nunca van hacia atrás, aunque se reabra.
    func testTheStepsOnlyGoForward() {
        var vistos: [String] = []
        let pasos = Pasos { vistos.append($0) }
        for p in ["imagen", "tunel", "abierta", "preparando", Pasos.reabrir, "imagen", "tunel", "abierta", "preparando", "suelta"] {
            pasos.paso(p)
        }
        XCTAssertEqual(vistos, ["imagen", "tunel", "abierta", "preparando", Pasos.reabrir, "suelta"])
    }

    /// El motor confirma con `Soltar` y ya no manda una interrupción a ciegas después del guion.
    func testTheEngineConfirmsAndDoesNotInterruptBlindly() throws {
        let raiz = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let dispositivo = try String(contentsOf: raiz.appendingPathComponent("Sources/Dispositivo.swift"), encoding: .utf8)
        XCTAssertTrue(dispositivo.contains("Soltar.confirmar("), "tras el guion se confirma que la app corre")
        XCTAssertFalse(dispositivo.contains("0x03"), "sin interrupción a ciegas después de soltarla")
        let motor = try String(contentsOf: raiz.appendingPathComponent("Sources/OrbitalJIT.swift"), encoding: .utf8)
        XCTAssertTrue(motor.contains("Reabrir.correr(") && motor.contains("pasos.paso(Pasos.reabrir)"),
                      "si no se soltó, se abre otra vez una vez, avisando antes (el pedido vuelve al buzón)")
        XCTAssertTrue(dispositivo.contains("deLaApp: deLaApp"), "y se confirma con el latido de la app")
    }
}
