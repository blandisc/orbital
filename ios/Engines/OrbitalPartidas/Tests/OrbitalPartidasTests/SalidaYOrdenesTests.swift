import Foundation
import XCTest
@testable import OrbitalPartidas

/// Revisión del 15 dic 2026 («a prueba de todo»): lo más nuevo manda en el buzón, la app de consola sabe qué hacer al
/// despertar, deja dicho cómo quedó el juego (`SalidaDeJuego`) y su gancho de salida corre una sola vez, después de mandar.
final class SalidaYOrdenesTests: XCTestCase {
    var raiz: URL!
    private let halo = PedidoDeJuego(juego: "halo", abrir: "4D530064", nombre: "Halo 2")

    override func setUp() {
        raiz = FileManager.default.temporaryDirectory.appendingPathComponent("grupo-\(UUID().uuidString)/Juegos", isDirectory: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: raiz.deletingLastPathComponent()) }

    /// Una orden vieja («Terminar y volver» que nadie cumplió) no le gana a un juego pedido después, ni al revés.
    func testTheNewestWins() throws {
        let antes = Date().addingTimeInterval(-30)
        try Buzon.ordenar(.terminar, motor: "dukex", raiz: raiz, ahora: antes)
        try Buzon.dejar(halo, motor: "dukex", raiz: raiz)
        XCTAssertNil(Buzon.tomarOrden(motor: "dukex", raiz: raiz), "pediste un juego después: la orden ya no va")
        XCTAssertEqual(Buzon.tomar(motor: "dukex", raiz: raiz)?.juego, "halo")

        try Buzon.dejar(halo, motor: "dukex", raiz: raiz, ahora: antes)
        try Buzon.ordenar(.terminar, motor: "dukex", raiz: raiz)
        XCTAssertNil(Buzon.tomar(motor: "dukex", raiz: raiz), "«Terminar y volver» después: el juego de antes ya no se abre")

        try Buzon.ordenar(.presentarse, motor: "dukex", raiz: raiz)
        Buzon.quitar(motor: "dukex", raiz: raiz)
        XCTAssertNil(Buzon.tomarOrden(motor: "dukex", raiz: raiz), "cerrar el telón quita también la orden")
    }

    /// Aunque el archivo de la orden siguiera ahí (otro Orbital, una carrera), un pedido más nuevo le gana.
    func testAnOlderOrderIsIgnoredIfARequestIsNewer() throws {
        try Buzon.ordenar(.terminar, motor: "dukex", raiz: raiz, ahora: Date().addingTimeInterval(-30))
        let pedido = try XCTUnwrap(Buzon.lugar("dukex", raiz: raiz))
        try JSONEncoder().encode(halo.fechado(Date())).write(to: pedido)
        XCTAssertNil(Buzon.tomarOrden(motor: "dukex", raiz: raiz))
    }

    func testWhatTheAppDoesWhenItWakesUp() throws {
        try Buzon.ordenar(.terminar, motor: "dukex", raiz: raiz)
        XCTAssertEqual(Buzon.queHacer(motor: "dukex", volverSiNoHay: false, raiz: raiz), .terminar)
        try Buzon.ordenar(.presentarse, motor: "dukex", raiz: raiz)
        XCTAssertEqual(Buzon.queHacer(motor: "dukex", volverSiNoHay: true, raiz: raiz), .presentarse)
        try Buzon.dejar(halo, motor: "dukex", raiz: raiz)
        guard case .abrir(let pedido) = Buzon.queHacer(motor: "dukex", volverSiNoHay: true, raiz: raiz) else {
            return XCTFail("un juego pedido se abre")
        }
        XCTAssertEqual(pedido.juego, "halo")
        XCTAssertEqual(Buzon.queHacer(motor: "dukex", volverSiNoHay: true, raiz: raiz), .volverAOrbital,
                       "abierta por Orbital sin nada que hacer (cerraste el telón): de vuelta a Orbital")
        XCTAssertEqual(Buzon.queHacer(motor: "dukex", volverSiNoHay: false, raiz: raiz), .nada, "abierta a mano: se queda")
    }

    func testTheAppSaysHowTheGameEnded() {
        XCTAssertNil(SalidaDeJuego.leer(motor: "dukex", raiz: raiz), "una app de antes no dice nada")
        SalidaDeJuego.dejar(.jugando, juego: "halo", motor: "dukex", raiz: raiz)
        XCTAssertEqual(SalidaDeJuego.leer(motor: "dukex", raiz: raiz)?.como, .jugando)
        SalidaDeJuego.dejar(.sucia, juego: "halo", motor: "dukex", raiz: raiz)
        XCTAssertEqual(SalidaDeJuego.leer(motor: "dukex", raiz: raiz)?.como, .sucia)
        XCTAssertNil(SalidaDeJuego.leer(motor: "icube", raiz: raiz), "cada app dice lo suyo")
    }
}

/// El gancho de salida (`alTerminarDeSalir`): después de mandar, una sola vez y diciendo si todo quedó igual que en la TV.
@MainActor
final class GanchoDeSalidaTests: XCTestCase {
    private var root: URL!
    private var partida: Partida!
    private let nombre = "partida.sav"
    private var conDatos: Data { var d = Data(repeating: 0, count: 8 * 1024); d[3] = 0x4B; return d }

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("gancho-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        partida = Partida.junto(id: "xbox-disco", guardado: root.appendingPathComponent(nombre), enTV: nombre)
    }

    override func tearDown() async throws {
        TVFalsa.responder = { _ in (404, [:], Data()) }
        try? FileManager.default.removeItem(at: root)
    }

    private func tv(_ tiene: Data) -> PartidasTV {
        let files = [nombre: tiene]
        let mandada = PartidaHash.of([nombre: conDatos])   // la TV contesta con la huella de lo que recibió
        TVFalsa.responder = { req in
            if req.httpMethod == "PUT" { return (200, [:], Data(#"{"hash":"\#(mandada)"}"#.utf8)) }
            if req.url?.path.hasSuffix("/bundle") == true { return (200, [:], StoredZip.make(files)) }
            return (200, [:], Data(#"{"hash":"\#(PartidaHash.of(files))","updated":1,"blank":false}"#.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        return PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
    }

    private func sync() -> OrbitalPartidas {
        let defaults = UserDefaults(suiteName: "gancho-\(UUID().uuidString)")!
        let s = OrbitalPartidas([partida], defaults: defaults)
        s.informa = false
        s.avisar = { _, _ in }
        return s
    }

    func testTheExitHookRunsOnceAfterSending() async throws {
        let s = sync()
        let viejo = Data(repeating: 1, count: 8 * 1024)
        try viejo.write(to: root.appendingPathComponent(nombre))
        await s.alAbrir(tv: tv(viejo))
        try conDatos.write(to: root.appendingPathComponent(nombre))
        var llamadas: [Bool] = []
        s.alTerminarDeSalir = { llamadas.append($0) }
        await s.alSalir(tv: tv(viejo))
        XCTAssertEqual(llamadas, [true], "corre al terminar de mandar, y todo quedó igual que en la TV")
        XCTAssertNil(s.alTerminarDeSalir, "se quita al correr: otra salida no cierra la app")
        await s.alSalir(tv: tv(conDatos))
        XCTAssertEqual(llamadas.count, 1)
    }

    func testWithoutTheTVTheHookSaysItIsPending() async throws {
        let s = sync()
        var llamadas: [Bool] = []
        s.alTerminarDeSalir = { llamadas.append($0) }
        await s.alSalir(tv: nil)
        XCTAssertEqual(llamadas, [false], "sin TV no se mandó: se dice pendiente, y el gancho corre igual")
    }
}
