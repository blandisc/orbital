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
        for archivo in pedido.archivos {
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
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, headers, data) = Self.responder(request)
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
    func add(_ e: BajadaEstado) { lock.withLock { todas.append(e) } }
    var last: BajadaEstado? { lock.withLock { todas.last } }
}
