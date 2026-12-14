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

    /// E1 (juego de adentro): la TV tarda más que el plazo de «Jugar»; cuando por fin contesta, el emulador ya abrió el
    /// `.sav` y no se escribe nada encima.
    @MainActor func testASlowTVWritesNothingAfterTheLimit() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("lenta-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let partida = Partida(id: "mps", root: root, folders: [.init(tv: "0", here: "save")])
        try partida.write(["0/hs_save_data": Data("de aqui".utf8)])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        let tv = PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
        let deLaTV = ["0/hs_save_data": Data("de la tv".utf8)]
        TVFalsa.responder = { req in
            if req.url!.path.hasSuffix("/bundle") { Thread.sleep(forTimeInterval: 6); return (200, [:], StoredZip.make(deLaTV)) }
            return (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(PartidaHash.of(deLaTV))"}"#.utf8))
        }
        defer { TVFalsa.responder = { _ in (404, [:], Data()) } }
        let sync = OrbitalPartidas([partida], defaults: UserDefaults(suiteName: "lenta-\(UUID().uuidString)")!)
        sync.informa = false
        sync.preguntar = { _, _, _ in true }   // eliges la de la TV, pero llega tarde
        let antes = ContinuousClock.now
        await sync.antesDeJugar(espera: .milliseconds(500), tv: tv)
        XCTAssertLessThan(ContinuousClock.now - antes, .seconds(2))   // «Jugar» no esperó a la TV
        try await Task.sleep(for: .seconds(7))
        XCTAssertEqual(try partida.read()["0/hs_save_data"], Data("de aqui".utf8))
        XCTAssertEqual(sync.ultimo["mps"], "pendiente: se pregunta la próxima vez")
    }

    /// E2: si al salir todavía se estaba juntando, `alSalir` espera y sí manda (antes se iba sin mandar).
    @MainActor func testLeavingWaitsForTheWorkInProgressAndSends() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("salir-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let partida = Partida(id: "mps", root: root, folders: [.init(tv: "0", here: "save")])
        try partida.write(["0/hs_save_data": Data("igual".utf8)])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        let tv = PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
        let igual = PartidaHash.of(["0/hs_save_data": Data("igual".utf8)])
        TVFalsa.responder = { req in
            if req.httpMethod == "PUT" || req.httpMethod == "POST" { return (200, ["Content-Type": "application/json"], Data(#"{"hash":"nuevo"}"#.utf8)) }
            Thread.sleep(forTimeInterval: 0.8)
            return (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(igual)"}"#.utf8))
        }
        defer { TVFalsa.responder = { _ in (404, [:], Data()) } }
        let sync = OrbitalPartidas([partida], defaults: UserDefaults(suiteName: "salir-\(UUID().uuidString)")!)
        sync.informa = false
        let abrir = Task { await sync.alAbrir(tv: tv) }
        try await Task.sleep(for: .milliseconds(200))
        try partida.write(["0/hs_save_data": Data("jugada nueva".utf8)])   // jugaste mientras la TV contestaba
        await sync.alSalir(tv: tv, espera: .seconds(5))
        await abrir.value
        XCTAssertEqual(sync.ultimo["mps"], "mandada a la TV")
    }

    /// Revisión del 14 dic 2026: sales del juego y vuelves a entrar enseguida. La sesión nueva no le pregunta nada a la TV
    /// mientras la anterior todavía está mandando esa misma partida; espera a que termine.
    @MainActor func testANewSessionWaitsForTheSameGameStillGoingUp() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("vuelta-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let partida = Partida(id: "mps", root: root, folders: [.init(tv: "0", here: "save")])
        try partida.write(["0/hs_save_data": Data("jugada".utf8)])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVQueTardaEnSubir.self]
        let tv = PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
        TVQueTardaEnSubir.reiniciar()
        let defaults = UserDefaults(suiteName: "vuelta-\(UUID().uuidString)")!
        defaults.set("de antes", forKey: "OrbitalPartidas.mps")   // la TV tenía la de antes y aquí jugaste
        let vieja = OrbitalPartidas([partida], defaults: defaults)
        vieja.informa = false
        let salir = Task { await vieja.alSalir(tv: tv, espera: .seconds(5)) }
        try await Task.sleep(for: .milliseconds(300))   // ya va subiendo
        let nueva = OrbitalPartidas([partida], defaults: defaults)
        nueva.informa = false
        await nueva.antesDeJugar(espera: .seconds(3), tv: tv)
        await salir.value
        XCTAssertFalse(TVQueTardaEnSubir.preguntoMientrasSubia, "la sesión nueva le preguntó a la TV mientras subía la anterior")
        XCTAssertEqual(vieja.ultimo["mps"], "mandada a la TV")
    }

    /// L4: las copias de una partida no pasan del tope en bytes (la más nueva se queda siempre).
    @MainActor func testBackupsStayUnderTheSizeCap() throws {
        let raiz = FileManager.default.temporaryDirectory.appendingPathComponent("respaldos-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: raiz) }
        let partida = Partida(id: "grande", root: raiz, folders: [.init(tv: "0", here: "save")])
        for n in 0..<5 {
            OrbitalPartidas.respaldar(partida, ["0/s": Data(repeating: UInt8(n), count: 400_000)], raiz: raiz, tope: 1_000_000)
            Thread.sleep(forTimeInterval: 1.1)   // el nombre lleva la hora: una por segundo
        }
        let copias = try FileManager.default.contentsOfDirectory(at: raiz.appendingPathComponent("OrbitalPartidas/grande"),
                                                                 includingPropertiesForKeys: [.fileSizeKey])
        let total = try copias.reduce(0) { $0 + (try $1.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) }
        XCTAssertEqual(copias.count, 2)
        XCTAssertLessThanOrEqual(total, 1_000_000)
    }
}

/// Una TV que tarda en recibir una partida (contesta por detrás: no traba a las demás peticiones) y anota si alguien le
/// preguntó algo mientras la recibía.
final class TVQueTardaEnSubir: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var subiendo = false
    nonisolated(unsafe) private static var pregunto = false
    static var preguntoMientrasSubia: Bool { lock.withLock { pregunto } }
    static func reiniciar() { lock.withLock { subiendo = false; pregunto = false } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let sube = request.httpMethod == "PUT" || request.httpMethod == "POST"
        Self.lock.withLock { if sube { Self.subiendo = true } else if Self.subiendo { Self.pregunto = true } }
        let cuerpo = Data(sube ? #"{"hash":"nuevo"}"# .utf8 : #"{"hash":"de antes"}"# .utf8)
        DispatchQueue.global().asyncAfter(deadline: .now() + (sube ? 0.8 : 0)) { [self] in
            if sube { Self.lock.withLock { Self.subiendo = false } }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Type": "application/json", "Content-Length": "\(cuerpo.count)"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: cuerpo)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}
}
