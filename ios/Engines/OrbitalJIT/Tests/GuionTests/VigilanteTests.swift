import Foundation
@testable import Guion
import os
import XCTest

/// Un juego nunca deja la pantalla negra esperando (3 dic 2026). La 3004 abrió DukeX en pausa para el modo rápido de Orbital,
/// iOS dejó a Orbital sin correr y DukeX se quedó al frente en negro: el iPhone de Fer no dejaba ni reiniciar. Estas pruebas
/// fallan si alguien quita el vigilante, si vuelve a abrir las apps en pausa o si Orbital vuelve a usar un motor sin vigilante.
final class VigilanteTests: XCTestCase {
    private static let raiz = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()   // ios/Engines/OrbitalJIT

    private static func fuente(_ ruta: String) throws -> String {
        try String(contentsOf: raiz.appendingPathComponent(ruta), encoding: .utf8)
    }

    // MARK: - El vigilante

    func testCierraLaAppSiElDepuradorDejaDeContestar() {
        let cerrada = expectation(description: "el vigilante cerró la app")
        let vigilante = Vigilante(espera: 0.3) { cerrada.fulfill() }
        vigilante.empezar()
        wait(for: [cerrada], timeout: 2)
        XCTAssertTrue(vigilante.cerro)
    }

    func testNoCierraMientrasElDepuradorContesta() {
        let veces = OSAllocatedUnfairLock(initialState: 0)
        let vigilante = Vigilante(espera: 0.3) { veces.withLock { $0 += 1 } }
        vigilante.empezar()
        for _ in 0..<10 { Thread.sleep(forTimeInterval: 0.1); vigilante.latido() }
        vigilante.parar()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(veces.withLock { $0 }, 0)
        XCTAssertFalse(vigilante.cerro)
    }

    func testTrasPararNuncaCierra() {
        let veces = OSAllocatedUnfairLock(initialState: 0)
        let vigilante = Vigilante(espera: 0.2) { veces.withLock { $0 += 1 } }
        vigilante.empezar()
        vigilante.parar()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(veces.withLock { $0 }, 0)
    }

    func testCortaUnaSolaVez() {
        let veces = OSAllocatedUnfairLock(initialState: 0)
        let vigilante = Vigilante(espera: 0.1) { veces.withLock { $0 += 1 } }
        vigilante.empezar()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertEqual(veces.withLock { $0 }, 1)
    }

    /// El tope que se promete: 5 s como mucho con la pantalla esperando.
    func testEsperaCincoSegundosComoMucho() {
        XCTAssertGreaterThan(Vigilante.espera, 0)
        XCTAssertLessThanOrEqual(Vigilante.espera, 5)
    }

    // MARK: - Forzar el fallo: el depurador se atora a media preparación

    /// Una app que se para un par de veces y a la tercera el depurador ya no contesta mientras la app espera detenida (la
    /// conexión se atoró). Cerrarla (lo que hace el vigilante) desatora la espera.
    final class AppQueSeAtora: CanalDepurador, @unchecked Sendable {
        private let cerrada = DispatchSemaphore(value: 0)
        private var contestadas = 0
        let pc: UInt64 = 0x1_0000_4000

        func cerrar() { cerrada.signal() }

        func enviar(_ comando: String) throws -> String {
            if comando.hasPrefix("vAttach;") { return "T11thread:1;" }
            if comando == "c" {
                return "T0bthread:1a;00:\(GuionTests.AppFalsa.le(0));01:\(GuionTests.AppFalsa.le(0));10:\(GuionTests.AppFalsa.le(0));20:\(GuionTests.AppFalsa.le(pc + 8));"
            }
            if comando.hasPrefix("m") {
                contestadas += 1
                if contestadas > 2 {
                    cerrada.wait()   // la app detenida, el depurador atorado, hasta que alguien la cierre
                    throw NSError(domain: "la app se cerró", code: 9)
                }
                return "1f2003d5"
            }
            return "OK"
        }

        func prepararMemoria(desde: UInt64, tamano: UInt64) throws {}
    }

    func testUnaAppAtoradaSeCierraSolaYElGuionTermina() throws {
        let guion = try Self.fuente("Recursos/universal.js")
        let app = AppQueSeAtora()
        let vigilante = Vigilante(espera: 0.3) { app.cerrar() }
        vigilante.empezar()
        let inicio = Date()
        let r = Guion.correr(guion, pid: 42, canal: app, tope: Date().addingTimeInterval(30), latido: vigilante.latido,
                             enMarcha: vigilante.enMarcha)
        vigilante.parar()
        XCTAssertTrue(vigilante.cerro, "el vigilante debió cerrar la app atorada")
        XCTAssertLessThan(Date().timeIntervalSince(inicio), 3, "la pantalla no se queda esperando")
        XCTAssertNotNil(r.error)
        XCTAssertFalse(r.suelta)
    }

    /// La app corriendo por su cuenta (el guion espera su siguiente pausa) no es una pantalla esperando: no se cierra.
    func testNoCierraMientrasLaAppCorrePorSuCuenta() {
        let veces = OSAllocatedUnfairLock(initialState: 0)
        let vigilante = Vigilante(espera: 0.2) { veces.withLock { $0 += 1 } }
        vigilante.empezar()
        vigilante.enMarcha()
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertEqual(veces.withLock { $0 }, 0)
        vigilante.latido()   // se volvió a parar y nadie la atiende
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertEqual(veces.withLock { $0 }, 1)
    }

    // MARK: - Nadie lo quita

    /// El motor abre la app en marcha (nunca en pausa) y la cuida el vigilante desde que abre; si no la suelta, la cierra.
    func testElMotorNuncaAbreEnPausaYSiempreVigila() throws {
        let dispositivo = try Self.fuente("Sources/Dispositivo.swift")
        XCTAssertFalse(dispositivo.contains("suspendida: true"), "una app abierta en pausa deja la pantalla negra si Orbital se detiene")
        XCTAssertTrue(dispositivo.contains("suspendida: false, cerrarOtra: true"))
        XCTAssertTrue(dispositivo.contains("Vigilante {"), "sin vigilante, nadie cierra una app detenida")
        XCTAssertTrue(dispositivo.contains("vigilante.empezar()"))
        XCTAssertTrue(dispositivo.contains("process_control_kill_app"), "el vigilante cierra la app desde su propio túnel")
        XCTAssertTrue(dispositivo.contains("if !soltada, !vigilante.cerro"), "sin soltarla bien, la app se cierra")

        let motor = try Self.fuente("Sources/OrbitalJIT.swift")
        XCTAssertEqual(motor.components(separatedBy: "latido: vigilante.latido").count - 1, 2,
                       "el guion y la memoria le avisan al vigilante que la app sigue atendida")
        XCTAssertTrue(motor.contains("enMarcha: vigilante.enMarcha"))
        XCTAssertTrue(motor.contains("var vigilante: TimeInterval { Vigilante.espera }"))
    }

    /// La app que abre el modo rápido (DukeX, con su parche) tampoco espera para siempre: 5 s y sigue con StikDebug.
    func testLaAppEsperaAlModoRapidoCincoSegundosComoMucho() throws {
        let parche = try Self.fuente("../../../docs/producto/emulacion-iphone/parches/dukex.patch")
        XCTAssertTrue(parche.contains("+    nonisolated static let esperaDelModoRapido: TimeInterval = 5"))
        XCTAssertTrue(parche.contains("if await !OrbitalJugar.esperarModoRapido()"), "sin depurador a tiempo, DukeX sigue con StikDebug")
        // Cuarta revisión de DukeX (cb0b10952): la decisión vive en `vaAStikDebug`, que además mira que el depurador siga pegado.
        XCTAssertTrue(parche.contains("modoRapidoLlego: OrbitalJugar.modoRapidoLlego, pegado: OrbitalReglas.depuradorPegado()")
                      && parche.contains("return !(modoRapidoLlego && hayJIT("), "solo se salta StikDebug si el modo rápido sí llegó")
    }

    /// Orbital no usa un motor sin vigilante, no espera al motor para siempre y, si algo falla, lo dice y abre como antes.
    func testOrbitalSoloUsaUnMotorConVigilanteYSiempreTieneSalida() throws {
        let rapido = try Self.fuente("../../App/Sources/Platform/RapidLaunch.swift")
        XCTAssertTrue(rapido.contains("watched(engine.vigilante)"), "un motor sin vigilante podría dejar la app detenida al frente")
        XCTAssertTrue(rapido.contains("static let longestWatch: TimeInterval = 5"))
        XCTAssertTrue(rapido.contains("finish(\"tiempo\")"), "Orbital no espera al motor para siempre")

        let telon = try Self.fuente("../../App/Sources/Screens/Games/GameLaunchView.swift")
        XCTAssertTrue(telon.contains("No se pudo activar el modo rápido; abriendo como antes"))
        // `case .failed?` es otra cosa: el paso en que tu Mac no pudo armar un juego de Switch (`game.prep?.step`), no el telón.
        XCTAssertNil(telon.range(of: #"case \.failed(?!\?)"#, options: .regularExpression),
                     "un fallo del modo rápido nunca termina sin abrir el juego como antes")
        XCTAssertTrue(telon.contains("do { try Buzon.dejar(request, motor: phone.engine.id) } catch { url = phone.launch }   // sin buzón"),
                      "al abrir como antes, el pedido vuelve al buzón")
        XCTAssertTrue(telon.contains("try? Buzon.dejar(request, motor: phone.engine.id)\n                outcome = await RapidLaunch.prepare("),
                      "y antes del reintento del modo rápido (la app pudo haberlo tomado)")
        XCTAssertTrue(rapido.contains("if paso == reopenStep, let request { try? Buzon.dejar(request, motor: motor) }"),
                      "y antes de que el motor reabra la app")
    }
}
