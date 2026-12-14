import CryptoKit
import Foundation
import XCTest
@testable import OrbitalPartidas

final class JuegoBajadaTests: XCTestCase {
    func testOnlyPathsInsideTheGame() {
        XCTAssertTrue(JuegoBajada.segura("GOW3/PS3_GAME/EBOOT.BIN"))
        XCTAssertFalse(JuegoBajada.segura("../Orbital/algo"))
        XCTAssertFalse(JuegoBajada.segura("GOW3/../../x"))
        XCTAssertFalse(JuegoBajada.segura("/var/mobile/x"))
        XCTAssertFalse(JuegoBajada.segura(""))
    }

    func testWhatIsDoneCountsOnlyFinishedFiles() {
        var p = JuegoBajada.Pedido(juego: "gow3", tv: "emu:ps3:1", version: "v",
                                   archivos: [.init(path: "a", size: 10), .init(path: "b", size: 30)])
        XCTAssertEqual(p.total, 40)
        XCTAssertEqual(p.listos, 0)
        p.siguiente = 1
        XCTAssertEqual(p.listos, 10)
    }

    /// Contra la TV de verdad (orbital/server/public.py): solo con ORBITAL_JUEGOS_TV=<dirección>, ORBITAL_JUEGOS_KEY=<llave
    /// del aparato> y ORBITAL_JUEGOS_ID=<id en la TV> de un juego de PhoneGame.known; lo arma tests/serve_phone_game.py.
    func testDownloadsFromTheTVPauseAndContinue() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let base = env["ORBITAL_JUEGOS_TV"], let key = env["ORBITAL_JUEGOS_KEY"], let id = env["ORBITAL_JUEGOS_ID"]
        else { throw XCTSkip("sin TV de prueba") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("juegos-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let defaults = UserDefaults(suiteName: "juegos-\(UUID().uuidString)")!
        let bajada = JuegoBajada(carpeta: root, identificador: "", defaults: defaults)
        bajada.informa = false
        let notas = Notas()
        bajada.cambio = { estado, _ in notas.add(estado) }
        let link = TVLink(base: base, key: key)
        bajada.enlaceTV = { link }   // el archivo siguiente sigue con esta TV, no con la del llavero de la Mac

        do { try await bajada.bajar(juego: "emerald", tv: id, link: TVLink(base: base, key: "otra")); XCTFail("sin llave no baja") }
        catch { XCTAssertEqual(error as? JuegoBajada.Falla, .red(401)) }

        try await bajada.bajar(juego: "emerald", tv: id, link: link)
        await bajada.pausar("emerald")
        XCTAssertTrue(bajada.pedido("emerald")?.pausado ?? false)
        await bajada.seguir("emerald", link: link)
        let deadline = Date().addingTimeInterval(60)
        while notas.last?.nota != "listo", Date() < deadline { try await Task.sleep(for: .milliseconds(100)) }
        let pedido = try XCTUnwrap(bajada.pedido("emerald"))
        XCTAssertEqual(notas.last?.nota, "listo")
        XCTAssertEqual(notas.last?.bajado, pedido.total)
        for archivo in pedido.archivos.flatMap(\.piezas) {   // con paquetes (fase 4), lo que trae cada uno
            let got = root.appendingPathComponent("emerald").appendingPathComponent(archivo.path)
            XCTAssertEqual((try FileManager.default.attributesOfItem(atPath: got.path)[.size] as? NSNumber)?.int64Value, archivo.size)
        }
        await bajada.quitar("emerald")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("emerald").path))
        XCTAssertNil(bajada.pedido("emerald"))
    }
}

/// Fase 1: el iPhone no guarda a medias un archivo de un juego que cambió en la TV ni uno que llegó incompleto, y si el
/// juego cambia se queda con lo que sigue igual. Una TV de mentira dentro del proceso (`TVFalsa`).
final class JuegoBajadaHuellaTests: XCTestCase {
    var root: URL!
    var bajada: JuegoBajada!
    let notas = Notas()
    let link = TVLink(base: "https://tv.falsa", key: "llave")

    override func setUp() {
        JuegoBajada.protocolosDePrueba = [TVFalsa.self]
        URLProtocol.registerClass(TVFalsa.self)   // la lista se pide con la sesión compartida
        root = FileManager.default.temporaryDirectory.appendingPathComponent("juegos-\(UUID().uuidString)")
        bajada = JuegoBajada(carpeta: root, identificador: "", defaults: UserDefaults(suiteName: "juegos-\(UUID().uuidString)")!)
        bajada.informa = false
        let notas = self.notas
        let link = self.link
        bajada.enlaceTV = { link }   // nunca el llavero de verdad (en la Mac de pruebas daba «sin TV» o la TV de casa)
        bajada.cambio = { estado, _ in notas.add(estado) }
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        JuegoBajada.protocolosDePrueba = []
        URLProtocol.unregisterClass(TVFalsa.self)
        TVFalsa.responder = { _ in (404, [:], Data()) }
    }

    func lista(version: String, _ archivos: [(String, Int, String)]) -> Data {
        let files = archivos.map { #"{"path":"\#($0.0)","size":\#($0.1),"sha256":"\#($0.2)"}"# }.joined(separator: ",")
        return Data(#"{"id":"emu:gba:1","version":"\#(version)","files":[\#(files)]}"#.utf8)
    }

    func esperar(_ nota: String) async throws {
        let hasta = Date().addingTimeInterval(10)
        while notas.last?.nota != nota, Date() < hasta { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(notas.last?.nota, nota)
    }

    func testAFileOfAnotherVersionIsNotKept() async throws {
        TVFalsa.responder = { [self] req in
            req.url!.path.hasSuffix("/files") ? (200, [:], lista(version: "v1", [("e.gba", 4, "aa")]))
                                              : (200, ["X-Game-Version": "v2"], Data("abcd".utf8))
        }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: link)
        try await esperar("cambió")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("emerald/e.gba").path))
        XCTAssertEqual(bajada.pedido("emerald")?.siguiente, 0)
    }

    /// Fase 4 (IN5-A): Orbital baja a la carpeta compartida, cada juego dentro de la de su app de consola (iCube no ve los
    /// ISO de Xbox), y «Quitar» la borra de verdad.
    func testEachGameLandsInItsConsoleFolderAndRemoveDeletesIt() async throws {
        TVFalsa.responder = { [self] req in
            req.url!.path.hasSuffix("/files") ? (200, [:], lista(version: "v1", [("Pikmin.rvz", 4, "aa")]))
                                              : (200, ["X-Game-Version": "v1"], Data("abcd".utf8))
        }
        try await bajada.bajar(juego: "pikmin", tv: "emu:gc:1", motor: "icube", link: link)
        try await esperar("listo")
        let aqui = root.appendingPathComponent("icube/pikmin/Pikmin.rvz")
        XCTAssertTrue(FileManager.default.fileExists(atPath: aqui.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("pikmin").path))
        XCTAssertEqual(bajada.pedido("pikmin")?.motor, "icube")
        await bajada.quitar("pikmin")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("icube/pikmin").path))
        XCTAssertNil(bajada.pedido("pikmin"))
    }

    /// Fase 4: con datos, «Bajar con wifi» no gasta tu plan (cada petición sin datos) y dice que espera la wifi;
    /// «Bajar con datos» la empieza ya.
    func testWifiOnlyWaitsWithoutCellularAndCanSwitchToCellular() async throws {
        TVFalsa.responder = { [self] req in
            req.url!.path.hasSuffix("/files") ? (200, [:], lista(version: "v1", [("Pikmin.rvz", 4, "aa")]))
                                                     : (200, ["X-Game-Version": "v1"], Data("abcd".utf8))
        }
        bajada.enDatos = { true }
        try await bajada.bajar(juego: "pikmin", tv: "emu:gc:1", motor: "icube", soloWifi: true, link: link)
        XCTAssertTrue(notas.all.contains("espera wifi"))
        XCTAssertEqual(bajada.pedido("pikmin")?.soloWifi, true)
        var req = URLRequest(url: URL(string: "https://tv.falsa")!)
        JuegoBajada.red(&req, try XCTUnwrap(bajada.pedido("pikmin")))
        XCTAssertFalse(req.allowsCellularAccess)
        XCTAssertFalse(req.allowsExpensiveNetworkAccess)
        await bajada.conDatos("pikmin", link: link)
        XCTAssertEqual(bajada.pedido("pikmin")?.soloWifi, false)
        try await esperar("listo")
    }

    func testAShortFileIsNotKept() async throws {
        TVFalsa.responder = { [self] req in
            req.url!.path.hasSuffix("/files") ? (200, [:], lista(version: "v1", [("e.gba", 10, "aa")]))
                                              : (200, ["X-Game-Version": "v1"], Data("abcd".utf8))
        }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: link)
        try await esperar("incompleto")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("emerald/e.gba").path))
    }

    /// Revisión de las fases 1 y 3: tocar «Bajar» nunca queda mudo. Una llave revocada (401) deja su nota.
    func testEveryFailureLeavesItsNote() async throws {
        TVFalsa.responder = { _ in (401, [:], Data()) }
        do { try await bajada.bajar(juego: "emerald", tv: "x", link: link); XCTFail() }
        catch { XCTAssertEqual(error as? JuegoBajada.Falla, .red(401)) }
        XCTAssertEqual(notas.last?.nota, "falló 401")
    }

    /// Si la TV ya no tiene la huella de un archivo a media bajada (503), es que cambió: «Bajar la versión nueva».
    func testATVThatLostTheFingerprintMeansItChanged() async throws {
        TVFalsa.responder = { [self] req in
            req.url!.path.hasSuffix("/files") ? (200, [:], lista(version: "v1", [("e.gba", 4, "aa")])) : (503, [:], Data())
        }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: link)
        try await esperar("cambió")
        XCTAssertEqual(bajada.pedido("emerald")?.pausado, true)
    }

    func testWhileTheTVPreparesItSaysSo() async throws {
        TVFalsa.responder = { _ in (202, [:], Data(#"{"code":"huella","done":10,"total":40}"#.utf8)) }
        do { try await bajada.bajar(juego: "gow3", tv: "x", link: link); XCTFail() }
        catch { XCTAssertEqual(error as? JuegoBajada.Falla, .preparando(listo: 10, total: 40)) }
        XCTAssertEqual(notas.last?.nota, "preparando")
        TVFalsa.responder = { _ in (409, [:], Data(#"{"code":"demasiados","detail":"x"}"#.utf8)) }
        do { try await bajada.bajar(juego: "gow3", tv: "x", link: link); XCTFail() }
        catch { XCTAssertEqual(error as? JuegoBajada.Falla, .demasiados) }
    }

    /// El juego cambió en la TV: lo que sigue igual (mismo sha256) se queda y solo se baja lo nuevo.
    func testAChangedGameKeepsWhatDidNotChange() async throws {
        TVFalsa.responder = { [self] req in
            if req.url!.path.hasSuffix("/files") { return (200, [:], lista(version: "v1", [("a.bin", 2, "s1"), ("b.bin", 2, "s2")])) }
            return (200, ["X-Game-Version": "v1"], Data("ok".utf8))
        }
        try await bajada.bajar(juego: "gow3", tv: "x", link: link)
        try await esperar("listo")
        TVFalsa.responder = { [self] req in
            if req.url!.path.hasSuffix("/files") { return (200, [:], lista(version: "v2", [("a.bin", 2, "s1"), ("b.bin", 3, "s3")])) }
            return (200, ["X-Game-Version": "v2"], Data("new".utf8))
        }
        try await bajada.bajar(juego: "gow3", tv: "x", link: link)
        let pedido = try XCTUnwrap(bajada.pedido("gow3"))
        XCTAssertEqual(pedido.version, "v2")
        XCTAssertGreaterThanOrEqual(pedido.siguiente, 1, "a.bin no se vuelve a bajar")
        XCTAssertEqual(pedido.archivos.first?.path, "a.bin")
        try await esperar("listo")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("gow3/b.bin"), encoding: .utf8), "new")
    }

    /// Revisión de la fase 8: reintentar la misma versión no cambia el orden (lo que ya estaba va primero) ni se salta un
    /// archivo.
    func testRetryingKeepsTheOrderAndSkipsNothing() async throws {
        TVFalsa.responder = { [self] req in
            if req.url!.path.hasSuffix("/files") { return (200, [:], lista(version: "v1", [("a.bin", 2, "s1"), ("b.bin", 2, "s2")])) }
            return (200, ["X-Game-Version": "v1"], Data("ok".utf8))
        }
        try await bajada.bajar(juego: "gow3", tv: "x", link: link)
        try await esperar("listo")
        // v2: la TV la manda en otro orden; b cambió. La primera vez b falla.
        TVFalsa.responder = { [self] req in
            if req.url!.path.hasSuffix("/files") { return (200, [:], lista(version: "v2", [("b.bin", 3, "s3"), ("a.bin", 2, "s1")])) }
            return (500, [:], Data())
        }
        try await bajada.bajar(juego: "gow3", tv: "x", link: link)
        try await esperar("falló 500")
        TVFalsa.responder = { [self] req in
            if req.url!.path.hasSuffix("/files") { return (200, [:], lista(version: "v2", [("b.bin", 3, "s3"), ("a.bin", 2, "s1")])) }
            return (200, ["X-Game-Version": "v2"], Data("new".utf8))
        }
        try await bajada.bajar(juego: "gow3", tv: "x", link: link)
        try await esperar("listo")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("gow3/b.bin"), encoding: .utf8), "new")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("gow3/a.bin"), encoding: .utf8), "ok")
    }

    /// Con «Abrir con…» se cuenta lugar para dos copias.
    func testOpenWithCountsTwoCopies() async throws {
        let mucho = Int64.max / 4
        TVFalsa.responder = { [self] _ in (200, [:], lista(version: "v1", [("e.iso", Int(mucho), "aa")])) }
        do { try await bajada.bajar(juego: "bo2", tv: "x", link: link, copias: 2); XCTFail() }
        catch { if case .sinEspacio = error as? JuegoBajada.Falla {} else { XCTFail("\(error)") } }
        XCTAssertEqual(notas.last?.nota, "sin espacio")
    }
}

/// Una TV de mentira: contesta lo que diga `responder` a cada petición.
final class TVFalsa: URLProtocol {
    nonisolated(unsafe) static var responder: (URLRequest) -> (Int, [String: String], Data) = { _ in (404, [:], Data()) }
    /// Cuánto tarda en contestar sin detener a las demás (`Thread.sleep` en `responder` las detiene a todas: comparten hilo).
    nonisolated(unsafe) static var demora: (URLRequest) -> TimeInterval = { _ in 0 }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let espera = Self.demora(request)
        guard espera <= 0 else {
            DispatchQueue.global().asyncAfter(deadline: .now() + espera) { [self] in contestar() }
            return
        }
        contestar()
    }
    private func contestar() {
        let (status, headers, data) = Self.responder(request)
        if status < 0 {   // la TV no contesta: el error de red que iOS da con la TV apagada o fuera de su red
            client?.urlProtocol(self, didFailWithError: URLError(URLError.Code(rawValue: status)))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: headers.merging(["Content-Length": "\(data.count)"]) { a, _ in a })!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class Notas: @unchecked Sendable {
    private let lock = NSLock()
    private var todas: [BajadaEstado] = []
    private var porJuego: [String: String] = [:]
    func add(_ e: BajadaEstado, de juego: String = "") { lock.withLock { todas.append(e); porJuego[juego] = e.nota } }
    /// La última nota de cada juego (con dos a la vez, `last` es de cualquiera).
    var ultimas: [String: String] { lock.withLock { porJuego } }
    var last: BajadaEstado? { lock.withLock { todas.last } }
    var all: [String] { lock.withLock { todas.map(\.nota) } }
}

/// Fase 8: con la TV apagada, lo que llevas contigo se baja de tu OneDrive. Un OneDrive de mentira (`TVFalsa` también).
final class JuegoBajadaNubeTests: XCTestCase {
    var root: URL!
    var bajada: JuegoBajada!
    let notas = Notas()
    let enlaces = Contador()
    let link = TVLink(base: "https://tv.falsa", key: "llave")

    override func setUp() {
        JuegoBajada.protocolosDePrueba = [TVFalsa.self]
        URLProtocol.registerClass(TVFalsa.self)
        root = FileManager.default.temporaryDirectory.appendingPathComponent("nube-\(UUID().uuidString)")
        bajada = JuegoBajada(carpeta: root, identificador: "", defaults: UserDefaults(suiteName: "nube-\(UUID().uuidString)")!)
        bajada.informa = false
        let link = self.link
        bajada.enlaceTV = { link }
        bajada.tvContesta = { _ in true }
        let notas = self.notas, enlaces = self.enlaces
        bajada.cambio = { estado, _ in notas.add(estado) }
        bajada.enlaceNube = { _, archivo in
            enlaces.sumar()
            return URL(string: "https://nube.falsa/\(archivo.onedrive!)?vez=\(enlaces.valor)")!
        }
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        JuegoBajada.protocolosDePrueba = []
        URLProtocol.unregisterClass(TVFalsa.self)
        TVFalsa.responder = { _ in (404, [:], Data()) }
    }

    func esperar(_ nota: String) async throws {
        let hasta = Date().addingTimeInterval(10)
        while notas.last?.nota != nota, Date() < hasta { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(notas.last?.nota, nota)
    }

    var guardada: JuegoBajada.Pedido {
        .init(juego: "emerald", tv: "emu:gba:1", version: "v1",
              archivos: [.init(path: "e.gba", size: 4, sha256: huella("abcd"), onedrive: "ID1"),
                         .init(path: "e.sav", size: 2, sha256: huella("ok"), onedrive: "ID2")])
    }

    /// La TV no contesta, pero la lista quedó guardada cuando estaba prendida: se baja todo de OneDrive, sin la llave de la TV.
    func testWithTheTVOffItDownloadsFromYourOneDrive() async throws {
        bajada.guardarLista(guardada)
        TVFalsa.responder = { req in
            guard req.url!.host == "nube.falsa" else { return (500, [:], Data()) }   // la TV: no contesta
            XCTAssertNil(req.value(forHTTPHeaderField: "Authorization"), "a OneDrive no va la llave de la TV")
            return req.url!.path == "/ID1" ? (200, [:], Data("abcd".utf8)) : (200, [:], Data("ok".utf8))
        }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: nil)
        try await esperar("listo")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("emerald/e.gba"), encoding: .utf8), "abcd")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("emerald/e.sav"), encoding: .utf8), "ok")
        XCTAssertEqual(bajada.pedido("emerald")?.deLaNube, true)
    }

    /// Revisión de la fase 8: OneDrive guarda el mismo id aunque la TV vuelva a subir el archivo; si la huella no es la de la
    /// lista, no se guarda (el juego cambió) en vez de mezclar dos versiones.
    func testAFileWithAnotherFingerprintIsNotKept() async throws {
        bajada.guardarLista(guardada)
        TVFalsa.responder = { req in req.url!.host == "nube.falsa" ? (200, [:], Data("zzzz".utf8)) : (500, [:], Data()) }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: nil)
        try await esperar("cambió")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("emerald/e.gba").path))
    }

    /// Lo quitado de «Llevar conmigo» ya no se baja de la nube.
    func testListsOfGamesYouStoppedCarryingAreDropped() {
        bajada.guardarLista(guardada)
        bajada.podarListas(dejar: ["otro"])
        XCTAssertNil(bajada.listaGuardada("emerald"))
    }

    /// Sin lista guardada ni nada en OneDrive, con la TV apagada se dice «sin TV» (como antes).
    func testWithoutASavedListItStillSaysTheTVIsOff() async throws {
        do { try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: nil); XCTFail() }
        catch { XCTAssertEqual(error as? JuegoBajada.Falla, .sinTV) }
        XCTAssertEqual(notas.last?.nota, "sin TV")
    }

    /// El enlace caducó (403): se pide uno nuevo y sigue. Si caduca más de tres veces seguidas, falla con su nota.
    func testAnExpiredLinkIsRenewed() async throws {
        bajada.guardarLista(guardada)
        TVFalsa.responder = { [enlaces] req in
            guard req.url!.host == "nube.falsa" else { return (500, [:], Data()) }
            if enlaces.valor == 1 { return (403, [:], Data()) }   // el primero ya caducó
            return req.url!.path == "/ID1" ? (200, [:], Data("abcd".utf8)) : (200, [:], Data("ok".utf8))
        }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: nil)
        try await esperar("listo")
        XCTAssertGreaterThanOrEqual(enlaces.valor, 3, "uno caducado, uno por archivo")
    }

    func testALinkThatNeverWorksStops() async throws {
        bajada.guardarLista(guardada)
        TVFalsa.responder = { req in req.url!.host == "nube.falsa" ? (410, [:], Data()) : (500, [:], Data()) }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: nil)
        try await esperar("falló 410")
        XCTAssertEqual(enlaces.valor, 4, "el primero y tres renovados")
    }

    /// Sin OneDrive en el iPhone y sin TV: «sin nube» (la ficha: «No llego a tu OneDrive»).
    func testWithoutAnyWayToOneDriveItSaysSo() async throws {
        bajada.guardarLista(guardada)
        bajada.enlaceNube = { _, _ in throw JuegoBajada.Falla.sinTV }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: nil)
        try await esperar("sin nube")
    }

    /// Con la TV prendida, manda la TV aunque el juego esté en OneDrive (hasta saber si estás en casa).
    func testWithTheTVOnTheTVStillSends() async throws {
        TVFalsa.responder = { req in
            if req.url!.host == "nube.falsa" { XCTFail("no debió ir a OneDrive"); return (500, [:], Data()) }
            if req.url!.path.hasSuffix("/files") {
                return (200, [:], Data(#"{"id":"emu:gba:1","version":"v1","cloud":true,"files":[{"path":"e.gba","size":4,"sha256":"aa","onedrive":"ID1"}]}"#.utf8))
            }
            return (200, ["X-Game-Version": "v1"], Data("abcd".utf8))
        }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: link)
        try await esperar("listo")
        XCTAssertEqual(bajada.pedido("emerald")?.deLaNube, false)
        XCTAssertEqual(bajada.listaGuardada("emerald")?.archivos.first?.onedrive, "ID1", "la lista queda para cuando la TV esté apagada")
    }

    /// Revisión de la fase 8 (#8): la TV deja de contestar a media bajada y el juego está en tu OneDrive: sigue sola de
    /// ahí, sin tocar «Reintentar».
    func testWhenTheTVStopsMidwayItContinuesFromYourOneDrive() async throws {
        TVFalsa.responder = { req in
            if req.url!.host == "nube.falsa" { return req.url!.path == "/ID1" ? (200, [:], Data("abcd".utf8)) : (200, [:], Data("ok".utf8)) }
            if req.url!.path.hasSuffix("/files") {
                return (200, [:], Data(#"{"id":"emu:gba:1","version":"v1","cloud":true,"files":[{"path":"e.gba","size":4,"sha256":"\#(huella("abcd"))","onedrive":"ID1"},{"path":"e.sav","size":2,"sha256":"\#(huella("ok"))","onedrive":"ID2"}]}"#.utf8))
            }
            return (URLError.cannotConnectToHost.rawValue, [:], Data())   // la TV se apagó justo al empezar el archivo
        }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: link)
        try await esperar("listo")
        XCTAssertEqual(bajada.pedido("emerald")?.deLaNube, true)
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("emerald/e.gba"), encoding: .utf8), "abcd")
    }

    /// Un corte de wifi en casa: el archivo que iba sigue de la nube, pero el siguiente vuelve a la TV.
    func testAfterAHiccupTheNextFileComesFromTheTVAgain() async throws {
        let cortes = Contador()
        TVFalsa.responder = { req in
            if req.url!.host == "nube.falsa" { return (200, [:], Data("abcd".utf8)) }
            if req.url!.path.hasSuffix("/files") {
                return (200, [:], Data(#"{"id":"emu:gba:1","version":"v1","cloud":true,"files":[{"path":"e.gba","size":4,"sha256":"\#(huella("abcd"))","onedrive":"ID1"},{"path":"e.sav","size":2,"sha256":"\#(huella("ok"))","onedrive":"ID2"}]}"#.utf8))
            }
            if cortes.valor == 0 { cortes.sumar(); return (URLError.networkConnectionLost.rawValue, [:], Data()) }
            return (200, ["X-Game-Version": "v1"], Data("ok".utf8))   // la TV volvió: el segundo archivo es de ella
        }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: link)
        try await esperar("listo")
        XCTAssertEqual(bajada.pedido("emerald")?.deLaNube, false, "el último archivo vino de la TV")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("emerald/e.sav"), encoding: .utf8), "ok")
    }

    /// Fuera de casa: la TV no contesta a la pregunta corta, así que el siguiente archivo sigue de la nube (sin esperar un
    /// minuto por archivo a que la TV falle).
    func testAwayFromHomeTheNextFileStaysInTheCloud() async throws {
        bajada.tvContesta = { _ in false }
        TVFalsa.responder = { req in
            if req.url!.host == "nube.falsa" { return req.url!.path == "/ID1" ? (200, [:], Data("abcd".utf8)) : (200, [:], Data("ok".utf8)) }
            if req.url!.path.hasSuffix("/files") {
                return (200, [:], Data(#"{"id":"emu:gba:1","version":"v1","cloud":true,"files":[{"path":"e.gba","size":4,"sha256":"\#(huella("abcd"))","onedrive":"ID1"},{"path":"e.sav","size":2,"sha256":"\#(huella("ok"))","onedrive":"ID2"}]}"#.utf8))
            }
            return (URLError.timedOut.rawValue, [:], Data())
        }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: link)
        try await esperar("listo")
        XCTAssertEqual(bajada.pedido("emerald")?.deLaNube, true, "el último archivo vino de la nube")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("emerald/e.sav"), encoding: .utf8), "ok")
    }

    /// Quitado de tu OneDrive: su lista se olvida en ese momento.
    func testForgettingAListDropsOnlyThatGame() {
        bajada.guardarLista(guardada)
        bajada.olvidarLista("otro")
        XCTAssertNotNil(bajada.listaGuardada("emerald"))
        bajada.olvidarLista("emerald")
        XCTAssertNil(bajada.listaGuardada("emerald"))
    }

    /// Sin internet no hay a dónde cambiarse: «sin red», como antes.
    func testWithoutInternetItDoesNotJumpToTheCloud() async throws {
        TVFalsa.responder = { req in
            if req.url!.host == "nube.falsa" { XCTFail("sin internet no se intenta la nube"); return (500, [:], Data()) }
            if req.url!.path.hasSuffix("/files") {
                return (200, [:], Data(#"{"id":"emu:gba:1","version":"v1","cloud":true,"files":[{"path":"e.gba","size":4,"sha256":"aa","onedrive":"ID1"}]}"#.utf8))
            }
            return (URLError.notConnectedToInternet.rawValue, [:], Data())
        }
        try await bajada.bajar(juego: "emerald", tv: "emu:gba:1", link: link)
        try await esperar("sin red")
        XCTAssertEqual(bajada.pedido("emerald")?.deLaNube, false)
    }

    /// Los datos para reanudar llevan la dirección vieja: se cambia por la del enlace nuevo y lo demás se queda.
    func testResumeDataPointsToTheNewLink() throws {
        let vieja = URL(string: "https://nube.falsa/ID1?vez=1")!, nueva = URL(string: "https://nube.falsa/ID1?vez=2")!
        let conLlave = NSMutableURLRequest(url: vieja)
        conLlave.setValue("Bearer llave-de-la-tv", forHTTPHeaderField: "Authorization")
        let pedida = try NSKeyedArchiver.archivedData(withRootObject: conLlave, requiringSecureCoding: false)
        let datos = try PropertyListSerialization.data(fromPropertyList: [
            "NSURLSessionDownloadURL": vieja.absoluteString, "NSURLSessionResumeBytesReceived": 1024,
            "NSURLSessionResumeCurrentRequest": pedida,
        ] as [String: Any], format: .binary, options: 0)
        let cambiados = try XCTUnwrap(JuegoBajada.cambiarEnlace(datos, a: nueva))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: cambiados, format: nil) as? [String: Any])
        XCTAssertEqual(plist["NSURLSessionDownloadURL"] as? String, nueva.absoluteString)
        XCTAssertEqual(plist["NSURLSessionResumeBytesReceived"] as? Int, 1024)
        let actual = try XCTUnwrap(JuegoBajada.leerPeticion(plist["NSURLSessionResumeCurrentRequest"] as! Data))
        XCTAssertEqual(actual.url, nueva)
        XCTAssertNil(actual.value(forHTTPHeaderField: "Authorization"), "la llave de la TV nunca va a Microsoft")
        XCTAssertNil(JuegoBajada.cambiarEnlace(Data("no es plist".utf8), a: nueva))
    }
}

final class Contador: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func sumar() { lock.withLock { n += 1 } }
    var valor: Int { lock.withLock { n } }
}

func huella(_ texto: String) -> String {
    SHA256.hash(data: Data(texto.utf8)).map { String(format: "%02x", $0) }.joined()
}
