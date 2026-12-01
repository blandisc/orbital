import Foundation
import XCTest
@testable import OrbitalPartidas

/// Fase 2: el pedido de Orbital llega una vez, solo si es de ahora, y cada app dice cuándo vence su permiso.
final class BuzonTests: XCTestCase {
    var raiz: URL!

    override func setUp() {
        raiz = FileManager.default.temporaryDirectory.appendingPathComponent("grupo-\(UUID().uuidString)/Juegos", isDirectory: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: raiz.deletingLastPathComponent()) }

    func testTheRequestIsTakenOnceAndOnlyIfFresh() throws {
        try Buzon.dejar(PedidoDeJuego(juego: "pikmin", abrir: "GPIE01", nombre: "Pikmin"), motor: "icube", raiz: raiz)
        XCTAssertNil(Buzon.tomar(motor: "dukex", raiz: raiz), "cada app lee solo el suyo")
        XCTAssertEqual(Buzon.tomar(motor: "icube", raiz: raiz)?.abrir, "GPIE01")
        XCTAssertNil(Buzon.tomar(motor: "icube", raiz: raiz), "no se abre dos veces")

        try Buzon.dejar(PedidoDeJuego(juego: "pikmin", abrir: "GPIE01", nombre: "Pikmin", fecha: Date().addingTimeInterval(-600)),
                        motor: "icube", raiz: raiz)
        XCTAssertNil(Buzon.tomar(motor: "icube", raiz: raiz), "un pedido de hace 10 min ya no es de ahora")
    }

    func testEachAppSaysWhenItsPermissionEnds() throws {
        let vence = Date(timeIntervalSince1970: 1_800_000_000)
        let fecha = ISO8601DateFormatter().string(from: vence)
        let perfil = Data("firma\u{0}<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>ExpirationDate</key><date>\(fecha)</date></dict></plist>firma".utf8)
        XCTAssertEqual(MotorInfo.vencimiento(perfil: perfil), vence)
        XCTAssertNil(MotorInfo.vencimiento(perfil: Data("sin perfil".utf8)))
        let info = MotorInfo(version: "1.0.0", compilacion: "14", vence: vence)
        XCTAssertEqual(info.diasQueQuedan(ahora: vence.addingTimeInterval(-3 * 86_400 + 60)), 3)
        XCTAssertEqual(info.diasQueQuedan(ahora: vence.addingTimeInterval(-2.5 * 86_400)), 3)   // a 2 días y medio: 3, no 2
        XCTAssertEqual(info.diasQueQuedan(ahora: vence.addingTimeInterval(60)), 0)
        MotorInfo.anunciar(motor: "icube", raiz: raiz)
        XCTAssertNotNil(MotorInfo.leer(motor: "icube", raiz: raiz))
        XCTAssertNil(MotorInfo.leer(motor: "dukex", raiz: raiz))
    }

    /// Fase 5: lo que anota la app al arrancar un juego sobrevive a la siguiente vez que abre, y solo cuenta si es reciente.
    func testFastModeNoteSurvivesAndExpires() {
        let ahora = Date()
        MotorInfo.anotarRapido(false, motor: "icube", ahora: ahora, raiz: raiz)
        MotorInfo.anunciar(motor: "icube", raiz: raiz)
        let info = MotorInfo.leer(motor: "icube", raiz: raiz)
        XCTAssertEqual(info?.rapido, false)
        XCTAssertTrue(info?.sinRapidoHace(ahora: ahora.addingTimeInterval(60)) ?? false)
        XCTAssertFalse(info?.sinRapidoHace(ahora: ahora.addingTimeInterval(13 * 3600)) ?? true, "lo de ayer ya no avisa")
        MotorInfo.anotarRapido(true, motor: "icube", ahora: ahora, raiz: raiz)
        XCTAssertFalse(MotorInfo.leer(motor: "icube", raiz: raiz)?.sinRapidoHace(ahora: ahora) ?? true)
    }

    /// Si la TV no contesta, «Jugar» no se queda esperando más de lo dicho.
    @MainActor func testWaitingForTheSaveHasALimit() async {
        let partidas = OrbitalPartidas([], defaults: UserDefaults(suiteName: "buzon-\(UUID().uuidString)")!)
        let antes = ContinuousClock.now
        await partidas.antesDeJugar(espera: .milliseconds(300), tv: nil)
        XCTAssertLessThan(ContinuousClock.now - antes, .seconds(2))
    }

    /// Si la partida de la TV llega cuando el juego ya empezó, no se cambia la de aquí (se trae la próxima vez).
    @MainActor func testALateSaveDoesNotReplaceTheOneInPlay() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tarde-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let partida = Partida(id: "mps", root: root, folders: [.init(tv: "0", here: "save")])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        let tv = PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
        let deLaTV = ["0/hs_save_data": Data("de la tv".utf8)]
        TVFalsa.responder = { req in
            req.url!.path.hasSuffix("/bundle") ? (200, [:], StoredZip.make(deLaTV))
                : (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(PartidaHash.of(deLaTV))"}"#.utf8))
        }
        defer { TVFalsa.responder = { _ in (404, [:], Data()) } }
        let sync = OrbitalPartidas([partida], defaults: UserDefaults(suiteName: "tarde-\(UUID().uuidString)")!)
        sync.informa = false
        await sync.alAbrir(tv: tv, hasta: .now - .seconds(1))
        XCTAssertEqual(sync.ultimo["mps"], "pendiente para la próxima vez que abras")
        XCTAssertNil(try partida.read()["0/hs_save_data"])
        await sync.alAbrir(tv: tv)
        XCTAssertEqual(try partida.read()["0/hs_save_data"], Data("de la tv".utf8))
    }
}
