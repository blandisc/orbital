import Foundation
@testable import Guion
import XCTest

/// `universal.js` (el guion de StikDebug que trae el motor) contra un depurador falso: una app que pide memoria de modo
/// rápido varias veces, recibe una señal cualquiera y se suelta. Si alguien actualiza el guion y cambia cómo habla con el
/// depurador, estas pruebas lo dicen antes de llegar al iPhone.
final class GuionTests: XCTestCase {
    private static let guion: String = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Recursos/universal.js")
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }()

    /// Una pausa de la app: el comando que pide (x16) y sus argumentos (x0, x1), o una señal que no es del guion.
    enum Pausa { case pedir(comando: UInt64, x0: UInt64, x1: UInt64), senal }

    final class AppFalsa: CanalDepurador {
        var pausas: [Pausa]
        var siguiente = 0
        var regiones: [(UInt64, UInt64)] = []
        var x0Devueltos: [String] = []
        var comandos: [String] = []
        var falla: String?
        let pc: UInt64 = 0x1_0000_4000
        let reservada: UInt64 = 0xabc000

        init(_ pausas: [Pausa]) { self.pausas = pausas }

        static func le(_ n: UInt64) -> String {
            (0..<8).map { String(format: "%02x", (n >> (UInt64($0) * 8)) & 0xff) }.joined()
        }

        func enviar(_ comando: String) throws -> String {
            comandos.append(comando)
            if let falla { throw NSError(domain: falla, code: 1) }
            if comando.hasPrefix("vAttach;") { return "T11thread:1;" }
            // Tras una señal ajena, el guion sigue con vCont e ignora la respuesta; la falsa la contesta sin gastar pausa.
            if comando.hasPrefix("vCont") { return "OK" }
            if comando == "c" {
                guard siguiente < pausas.count else { return "W00" }
                defer { siguiente += 1 }
                switch pausas[siguiente] {
                case let .pedir(cmd, x0, x1):
                    return "T05thread:1a;00:\(Self.le(x0));01:\(Self.le(x1));10:\(Self.le(cmd));20:\(Self.le(pc));"
                case .senal:
                    return "T0bthread:1a;00:\(Self.le(0));01:\(Self.le(0));10:\(Self.le(0));20:\(Self.le(pc + 8));"
                }
            }
            if comando.hasPrefix("m") {
                // brk #0xf00d en la dirección del pc; un nop en cualquier otra (la señal).
                return comando.hasPrefix("m\(String(pc, radix: 16)),") ? "a0013ed4" : "1f2003d5"
            }
            if comando.hasPrefix("_M") { return String(reservada, radix: 16) }
            if comando.hasPrefix("P0=") { x0Devueltos.append(String(comando.dropFirst(3).prefix(16))) }
            return "OK"
        }

        func prepararMemoria(desde: UInt64, tamano: UInt64) throws { regiones.append((desde, tamano)) }
    }

    private func correr(_ app: AppFalsa, tope: Date = .distantFuture) -> Guion.Resultado {
        XCTAssertFalse(Self.guion.isEmpty, "Falta Recursos/universal.js")
        return Guion.correr(Self.guion, pid: 0x2a, canal: app, tope: tope)
    }

    func testAtiendeLosPedidosDeMemoriaYSuelta() {
        let app = AppFalsa([
            .pedir(comando: 1, x0: 0, x1: 0x10000),          // reserva y prepara 64 KB
            .senal,                                          // una señal de la app, no del guion
            .pedir(comando: 1, x0: 0x2000_0000, x1: 0x4000), // prepara una región que ya tiene
            .pedir(comando: 0, x0: 0, x1: 0),                // se suelta
        ])
        let r = correr(app)
        XCTAssertNil(r.error, r.ultimas.joined(separator: "\n"))
        XCTAssertTrue(r.suelta)
        XCTAssertEqual(r.pausas, 4, "una «c» por pausa, la señal incluida")
        XCTAssertEqual(app.comandos.first, "vAttach;2a")
        XCTAssertTrue(app.comandos.contains("_M10000,rx"))
        XCTAssertTrue(app.comandos.contains("vCont;S0b:1a"))
        XCTAssertEqual(app.regiones.map(\.0), [0xabc000, 0x2000_0000])
        XCTAssertEqual(app.regiones.map(\.1), [0x10000, 0x4000])
        XCTAssertEqual(app.x0Devueltos, [AppFalsa.le(0xabc000), AppFalsa.le(0x2000_0000)])
        XCTAssertEqual(app.comandos.last, "D")
    }

    func testMuchasPausasComoDukeX() {
        let pedidos = (0..<640).map { i in Pausa.pedir(comando: 1, x0: 0x3000_0000 + UInt64(i) * 0x4000, x1: 0x4000) }
        let app = AppFalsa(pedidos + [.pedir(comando: 0, x0: 0, x1: 0)])
        let r = correr(app)
        XCTAssertNil(r.error)
        XCTAssertTrue(r.suelta)
        XCTAssertEqual(app.regiones.count, 640)
        XCTAssertLessThanOrEqual(r.ultimas.count, 40, "la bitácora no crece sin fin")
    }

    func testLaAppSeCierraAMedias() {
        let r = correr(AppFalsa([.pedir(comando: 1, x0: 0, x1: 0x4000)]))
        XCTAssertEqual(r.error, "salio")
        XCTAssertFalse(r.suelta)
    }

    func testSeAcabaElTiempo() {
        let r = correr(AppFalsa([.pedir(comando: 0, x0: 0, x1: 0)]), tope: .distantPast)
        XCTAssertEqual(r.error, "tiempo")
    }

    func testSeCaeLaConexion() {
        let app = AppFalsa([.pedir(comando: 0, x0: 0, x1: 0)])
        app.falla = "sin conexión"
        let r = correr(app)
        XCTAssertEqual(r.error?.hasPrefix("fallo:"), true)
        XCTAssertFalse(r.suelta)
    }

    func testNumerosGrandesDelGuion() throws {
        let contexto = try XCTUnwrap(JSContextFabrica.nuevo())
        XCTAssertEqual(Guion.numero(contexto.evaluateScript("0xabc000n")), 0xabc000)
        XCTAssertEqual(Guion.numero(contexto.evaluateScript("16384")), 16384)
    }
}

import JavaScriptCore
enum JSContextFabrica { static func nuevo() -> JSContext? { JSContext() } }

final class MemoriaTests: XCTestCase {
    func testUnComandoPorPaginaConSuSuma() {
        let bytes = Memoria.escrituras(desde: 0xabc000, paginas: 2)
        XCTAssertEqual(bytes.count, 2 * Memoria.largo)
        let texto = String(decoding: bytes, as: UTF8.self)
        func suma(_ s: String) -> String { String(format: "%02x", s.utf8.reduce(UInt8(0)) { $0 &+ $1 }) }
        XCTAssertEqual(texto, "$M000abc000,1:69#\(suma("M000abc000,1:69"))$M000ac0000,1:69#\(suma("M000ac0000,1:69"))")
    }
}
