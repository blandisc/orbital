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

        try Buzon.dejar(PedidoDeJuego(juego: "pikmin", abrir: "GPIE01", nombre: "Pikmin"), motor: "icube", raiz: raiz,
                        ahora: Date().addingTimeInterval(-600))
        XCTAssertNil(Buzon.tomar(motor: "icube", raiz: raiz), "un pedido de hace 10 min ya no es de ahora")
    }

    /// «Terminar y volver» y «abrir una vez» (15 dic 2026): la orden va en el buzón, se cumple una vez y solo si es de ahora;
    /// cerrar el telón quita el pedido para que la app que el motor abra de todos modos no arranque el juego.
    func testOrdersAreTakenOnceAndTheRequestCanBeWithdrawn() throws {
        try Buzon.ordenar(.terminar, motor: "dukex", raiz: raiz)
        XCTAssertNil(Buzon.tomarOrden(motor: "icube", raiz: raiz), "cada app lee solo la suya")
        XCTAssertNil(Buzon.tomar(motor: "dukex", raiz: raiz), "una orden no es un pedido de juego")
        XCTAssertEqual(Buzon.tomarOrden(motor: "dukex", raiz: raiz), .terminar)
        XCTAssertNil(Buzon.tomarOrden(motor: "dukex", raiz: raiz), "no se cumple dos veces")
        try Buzon.ordenar(.presentarse, motor: "dukex", raiz: raiz, ahora: Date().addingTimeInterval(-600))
        XCTAssertNil(Buzon.tomarOrden(motor: "dukex", raiz: raiz), "una orden de hace 10 min ya no es de ahora")

        try Buzon.dejar(PedidoDeJuego(juego: "halo", abrir: "4D530064", nombre: "Halo 2"), motor: "dukex", raiz: raiz)
        Buzon.quitar(motor: "dukex", raiz: raiz)
        XCTAssertNil(Buzon.tomar(motor: "dukex", raiz: raiz), "cerraste el telón: no queda nada que abrir")
        XCTAssertTrue(MotorInfo.conOrdenes.contains("terminar") && !MotorInfo.todo.contains("terminar"),
                      "solo la app que cumple las órdenes dice que puede terminar")
    }

    /// CL-C (15 dic 2026): el color del juego viaja en el pedido, ya resuelto por Orbital, y la pausa de la consola lo toma sola;
    /// un pedido de un Orbital de antes (sin color) sigue abriendo, con el vidrio de siempre.
    func testTheGameColorTravelsToThePause() throws {
        let tinte = [0.2, 0.4, 0.6, 0.85]
        try Buzon.dejar(PedidoDeJuego(juego: "pikmin", abrir: "GPIE01", nombre: "Pikmin", tinte: tinte), motor: "icube", raiz: raiz)
        XCTAssertEqual(Buzon.tomar(motor: "icube", raiz: raiz)?.tinte, tinte)
        Buzon.jugando("pikmin")
        XCTAssertEqual(Buzon.tinteEnCurso, tinte, "la pausa (`PausaOrbital.presentar`) lo usa sin que la app haga nada")
        Buzon.jugando("otro")
        XCTAssertNil(Buzon.tinteEnCurso, "abierto otro juego (desde la lista de la app), nunca el color de Pikmin")
        Buzon.jugando(nil); Buzon.jugando("pikmin")
        XCTAssertNil(Buzon.tinteEnCurso, "al cerrar el juego, su color se va con él")
        try Buzon.dejar(PedidoDeJuego(juego: "pikmin", abrir: "GPIE01", nombre: "Pikmin", tinte: tinte), motor: "icube", raiz: raiz)
        _ = Buzon.tomar(motor: "icube", raiz: raiz)
        XCTAssertEqual(Buzon.tinteEnCurso, tinte)
        XCTAssertNil(Buzon.tomar(motor: "icube", raiz: raiz))
        XCTAssertNil(Buzon.tinteEnCurso, "la app despierta sin pedido: el color de antes no se queda")
        try Buzon.dejar(PedidoDeJuego(juego: "pikmin", abrir: "GPIE01", nombre: "Pikmin", tinte: tinte), motor: "icube", raiz: raiz)
        _ = Buzon.tomar(motor: "icube", raiz: raiz)
        XCTAssertEqual(PedidoDeJuego(juego: "a", abrir: nil, nombre: "A", tinte: tinte).fechado(Date()).tinte, tinte, "el reintento no lo pierde")
        XCTAssertNil(PedidoDeJuego(juego: "a", abrir: nil, nombre: "A", tinte: [1, 0]).tinte, "un color a medias no tiñe")

        let viejo = #"{"juego":"pikmin","abrir":"GPIE01","nombre":"Pikmin","fecha":\#(Date().timeIntervalSince1970)}"#
        let url = raiz.deletingLastPathComponent().appendingPathComponent("Buzon/icube.json")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(viejo.utf8).write(to: url)
        XCTAssertEqual(Buzon.tomar(motor: "icube", raiz: raiz)?.abrir, "GPIE01", "un Orbital de antes sigue abriendo")
        XCTAssertNil(Buzon.tinteEnCurso, "y la pausa va con el vidrio de siempre")
        Buzon.jugando(nil)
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
        // Revisión del 14 dic: tu respuesta no se pierde; se trae la próxima vez que abras.
        XCTAssertEqual(sync.ultimo["mps"], OrbitalPartidas.tvLaProximaNota)
    }

    /// Revisión de 998859c69: cerrar el telón a media espera («No abrir» o ✕) corta `antesDeJugar` enseguida. Con `try?` el
    /// ciclo giraba sin pausa en el hilo principal hasta el final de la espera (8 s con la de la TV elegida).
    @MainActor func testCancellingTheWaitReturnsAtOnce() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cancela-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let partida = Partida(id: "kirby", root: root, folders: [.init(tv: "0", here: "save")])
        try partida.write(["0/kirby.sav": Data("de aqui".utf8)])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        let tv = PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
        TVFalsa.responder = { _ in Thread.sleep(forTimeInterval: 4); return (404, [:], Data()) }   // la TV tarda
        defer { TVFalsa.responder = { _ in (404, [:], Data()) } }
        let sync = OrbitalPartidas([partida], defaults: UserDefaults(suiteName: "cancela-\(UUID().uuidString)")!)
        sync.informa = false
        let antes = ContinuousClock.now
        let espera = Task { @MainActor in await sync.antesDeJugar(espera: .seconds(8), tv: tv) }
        try await Task.sleep(for: .milliseconds(200))
        espera.cancel()
        await espera.value
        XCTAssertLessThan(ContinuousClock.now - antes, .seconds(1), "cancelar la espera sale enseguida")
        sync.detener()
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

    /// La sesión vieja estaba ocupada (trayendo de la TV) cuando saliste; mientras esperaba para mandar, la reemplazó la
    /// nueva (`start` llama `detener()`). Igual manda lo que jugaste, y la nueva espera a que suba.
    @MainActor func testAStoppedSessionStillSendsWhatItWasWaitingToSend() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("vuelta-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let partida = Partida(id: "kirby", root: root, folders: [.init(tv: "0", here: "save")])
        try partida.write(["0/kirby.sav": Data("al abrir".utf8)])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVQueTardaEnSubir.self]
        let tv = PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
        TVQueTardaEnSubir.reiniciar(tardaEnContestar: 0.6)
        let defaults = UserDefaults(suiteName: "vuelta-\(UUID().uuidString)")!
        defaults.set("de antes", forKey: "OrbitalPartidas.kirby")
        let vieja = OrbitalPartidas([partida], defaults: defaults)
        vieja.informa = false
        let abrir = Task { await vieja.alAbrir(tv: tv) }   // ocupada: la TV tarda en contestar
        try await Task.sleep(for: .milliseconds(100))
        try partida.write(["0/kirby.sav": Data("jugada".utf8)])
        let salir = Task { await vieja.alSalir(tv: tv, espera: .seconds(5)) }
        try await Task.sleep(for: .milliseconds(200))   // a media espera
        vieja.detener()
        let nueva = OrbitalPartidas([partida], defaults: defaults)
        nueva.informa = false
        await nueva.antesDeJugar(espera: .seconds(5), tv: tv)
        await abrir.value
        await salir.value
        XCTAssertEqual(TVQueTardaEnSubir.subida, Data("jugada".utf8), "lo que jugaste no llegó a la TV")
        XCTAssertEqual(vieja.ultimo["kirby"], "mandada a la TV", "la vieja dejó de mandar al reemplazarla")
        XCTAssertEqual(nueva.ultimo["kirby"], "al día", "la nueva ya la encontró en la TV")
        XCTAssertFalse(TVQueTardaEnSubir.preguntoMientrasSubia, "la sesión nueva le preguntó a la TV mientras subía la anterior")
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
    nonisolated(unsafe) private static var tarda: Double = 0
    nonisolated(unsafe) private static var ultimaSubida: Data?
    /// Lo que la TV dice tener: «de antes» hasta que le suben algo.
    nonisolated(unsafe) private static var tiene = "de antes"
    nonisolated(unsafe) private static var subidas = 0
    static var preguntoMientrasSubia: Bool { lock.withLock { pregunto } }
    /// Lo último que recibió (la partida de dentro del cuerpo, si la trae).
    static var subida: Data? { lock.withLock { ultimaSubida } }
    static func reiniciar(tardaEnContestar: Double = 0) {
        lock.withLock { subiendo = false; pregunto = false; tarda = tardaEnContestar; ultimaSubida = nil; tiene = "de antes"; subidas = 0 }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let sube = request.httpMethod == "PUT" || request.httpMethod == "POST"
        let enviado = request.httpBody ?? request.httpBodyStream.map(Self.leer)
        let (espera, hash) = Self.lock.withLock { () -> (Double, String) in
            if sube {
                Self.subiendo = true
                let archivos = enviado.flatMap { try? StoredZip.read($0) }
                Self.ultimaSubida = archivos?.values.first
                Self.subidas += 1
                // La primera dice «nuevo» (como antes); las demás, la huella de verdad de lo que llegó.
                Self.tiene = Self.subidas == 1 ? "nuevo" : archivos.map(PartidaHash.of) ?? "nuevo"
            } else if Self.subiendo { Self.pregunto = true }
            return (Self.tarda, Self.tiene)
        }
        let cuerpo = Data(#"{"hash":"\#(hash)"}"# .utf8)
        DispatchQueue.global().asyncAfter(deadline: .now() + (sube ? 0.8 : espera)) { [self] in
            if sube { Self.lock.withLock { Self.subiendo = false } }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Type": "application/json", "Content-Length": "\(cuerpo.count)"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: cuerpo)
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() {}

    private static func leer(_ stream: InputStream) -> Data {
        var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
        stream.open()
        defer { stream.close() }
        while stream.hasBytesAvailable {
            let n = stream.read(&buffer, maxLength: buffer.count)
            guard n > 0 else { break }
            data.append(buffer, count: n)
        }
        return data
    }
}
