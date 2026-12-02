import Foundation
import XCTest
@testable import OrbitalPartidas

/// LN1-A: en casa, los juegos bajan por la red de casa con un pase por archivo (nunca la llave del aparato); si la red de
/// casa no contesta, por Funnel como siempre, y a media bajada se pasa de una a otra sin empezar de cero.
final class JuegoBajadaCasaTests: XCTestCase {
    var root: URL!
    var bajada: JuegoBajada!
    let notas = Notas()
    let link = TVLink(base: "https://tv.falsa", key: "llave")
    let casa = "http://192.168.1.9:8712"
    let a = Data(repeating: 1, count: 5000), b = Data(repeating: 2, count: 7000)

    override func setUp() {
        JuegoBajada.protocolosDePrueba = [TVPaquetes.self]
        URLProtocol.registerClass(TVPaquetes.self)
        root = FileManager.default.temporaryDirectory.appendingPathComponent("casa-\(UUID().uuidString)")
        bajada = JuegoBajada(carpeta: root, identificador: "", defaults: UserDefaults(suiteName: "casa-\(UUID().uuidString)")!)
        bajada.informa = false
        bajada.redDeCasa = true
        let link = self.link
        bajada.enlaceTV = { link }
        let notas = self.notas
        bajada.cambio = { estado, _ in notas.add(estado) }
        TVPaquetes.reset()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        JuegoBajada.protocolosDePrueba = []
        URLProtocol.unregisterClass(TVPaquetes.self)
        TVPaquetes.reset()
    }

    /// La TV de casa y la de Funnel. `hola`: lo que contesta el saludo (nil: no contesta). `cortarCasa`: la red de casa se
    /// va a la mitad del primer archivo. `cortarFunnel`: igual, por Funnel.
    func tv(hola: String? = "tv1", holaUnaVez: Bool = false, cortarCasa: Bool = false, cortarFunnel: Bool = false, paseMalo: Bool = false) {
        let a = self.a, b = self.b, casa = self.casa
        let lista = Data(#"{"id":"emu:x:1","version":"v1","files":[{"path":"a.bin","size":5000,"sha256":"s1"},{"path":"b.bin","size":7000,"sha256":"s2"}],"packs":[]}"#.utf8)
        let lan = Data(#"{"base":"\#(casa)","orbital":"tv1","version":"v1","expires":\#(Date().timeIntervalSince1970 + 3600),"passes":{"a.bin":"1.pa","b.bin":"1.pb"}}"#.utf8)
        let headers = ["X-Game-Version": "v1", "ETag": "\"e1\"", "Accept-Ranges": "bytes", "Last-Modified": "Thu, 01 Jan 2026 00:00:00 GMT"]
        TVPaquetes.responder = { req, vez in
            let url = req.url!
            let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let ruta = q.first { $0.name == "path" }?.value
            if url.path.hasSuffix("/files") { return .completa(200, [:], lista) }
            if url.path.hasSuffix("/games/lan") { return .completa(200, [:], lan) }
            if url.path == "/hola" {
                // `holaUnaVez`: saliste de casa: la TV contestó al empezar y ya no.
                guard let hola, !(holaUnaVez && vez > 1) else { return .completa(-1004, [:], Data()) }
                return .completa(200, [:], Data(#"{"orbital":"\#(hola)"}"#.utf8))
            }
            let datos = ruta == "a.bin" ? a : b
            let esCasa = url.absoluteString.hasPrefix(casa)
            if esCasa && paseMalo { return .completa(403, [:], Data()) }
            if let rango = req.value(forHTTPHeaderField: "Range"), let desde = Int(rango.dropFirst(6).dropLast()) {
                return .completa(206, headers.merging(["Content-Range": "bytes \(desde)-\(datos.count - 1)/\(datos.count)"]) { x, _ in x },
                                 datos.subdata(in: desde..<datos.count))
            }
            if ruta == "a.bin", vez == 1, (esCasa && cortarCasa) || (!esCasa && cortarFunnel) { return .cortada(headers, datos, 2000) }
            return .completa(200, headers, datos)
        }
    }

    func esperar(_ nota: String) async throws {
        let hasta = Date().addingTimeInterval(10)
        while notas.last?.nota != nota, Date() < hasta { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(notas.last?.nota, nota)
    }

    /// Las bajadas (sin la prueba de un byte de `paseSirve`).
    var archivos: [URLRequest] {
        TVPaquetes.peticiones.filter { ($0.url!.path.hasSuffix("/file") || $0.url!.path == "/archivo") && !esPrueba($0) }
    }
    func esPrueba(_ req: URLRequest) -> Bool { req.value(forHTTPHeaderField: "Range") == "bytes=0-0" }

    func revisarArchivos() throws {
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("x/a.bin")), a)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("x/b.bin")), b)
    }

    func testAtHomeItGoesThroughTheHomeNetworkWithAPassAndNeverTheKey() async throws {
        tv()
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        try await esperar("listo")
        try revisarArchivos()
        XCTAssertEqual(archivos.count, 2)
        for req in archivos {
            XCTAssertTrue(req.url!.absoluteString.hasPrefix(casa + "/archivo?"), "\(req.url!)")
            XCTAssertNil(req.value(forHTTPHeaderField: "Authorization"), "la llave nunca va por la red de casa")
            XCTAssertTrue(req.url!.query!.contains("pase=1.p"))
        }
        let pidio = TVPaquetes.peticiones.first { $0.url!.path.hasSuffix("/games/lan") }
        XCTAssertEqual(pidio?.value(forHTTPHeaderField: "Authorization"), "Bearer llave", "los pases se piden por Funnel con la llave")
    }

    func testWhenHomeDoesNotAnswerItGoesThroughFunnelAsToday() async throws {
        tv(hola: nil)
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        try await esperar("listo")
        try revisarArchivos()
        XCTAssertTrue(archivos.allSatisfy { $0.url!.host == "tv.falsa" && $0.value(forHTTPHeaderField: "Authorization") == "Bearer llave" })
        XCTAssertNil(bajada.pedido("x")?.casa)
    }

    func testAnotherNetworkWithTheSameAddressIsNotHome() async throws {
        tv(hola: "otra-tv")
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        try await esperar("listo")
        XCTAssertTrue(archivos.allSatisfy { $0.url!.host == "tv.falsa" })
    }

    /// Saliste de casa a media bajada: sigue por Funnel donde iba, ahora con la llave del aparato en los datos de reanudar.
    func testLeavingHomeMidwayContinuesThroughFunnelWithTheKey() async throws {
        tv(holaUnaVez: true, cortarCasa: true)
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        try await esperar("listo")
        try revisarArchivos()
        let porFunnel = archivos.filter { $0.url!.host == "tv.falsa" }
        let siguio = try XCTUnwrap(porFunnel.first, "el resto va por Funnel")
        XCTAssertEqual(siguio.value(forHTTPHeaderField: "Authorization"), "Bearer llave")
        XCTAssertEqual(siguio.value(forHTTPHeaderField: "Range"), "bytes=2000-", "siguió donde iba, no desde cero")
        XCTAssertNil(bajada.pedido("x")?.casa, "volvió a probar la red de casa y ya no contestó")
    }

    /// La TV se reinició a media bajada (sus pases se vencen) y la red de casa sigue ahí: pide pases nuevos y sigue en casa
    /// donde iba, sin la llave y sin mandar el resto por Funnel, que va por internet y es mucho más lento (1 dic 2026).
    func testWhenTheTVRestartsMidwayItStaysAtHome() async throws {
        tv(cortarCasa: true)
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        try await esperar("listo")
        try revisarArchivos()
        XCTAssertFalse(archivos.contains { $0.url!.host == "tv.falsa" }, "nada por Funnel: la red de casa seguía ahí")
        let siguio = try XCTUnwrap(archivos.dropFirst().first)
        XCTAssertTrue(siguio.url!.absoluteString.hasPrefix(casa + "/archivo?"))
        XCTAssertNil(siguio.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(siguio.value(forHTTPHeaderField: "Range"), "bytes=2000-", "siguió donde iba, no desde cero")
        XCTAssertEqual(TVPaquetes.peticiones.filter { $0.url!.path.hasSuffix("/games/lan") }.count, 2, "pidió pases nuevos")
        XCTAssertNotEqual(bajada.pedido("x")?.casaFallo, true)
    }

    /// Llegaste a casa con un archivo a medias por Funnel: «Seguir» lo termina por la red de casa, sin la llave.
    func testArrivingHomeContinuesAtHomeWithoutTheKey() async throws {
        bajada.redDeCasa = false
        tv(cortarFunnel: true)
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        try await esperar("sin red")
        XCTAssertNotNil(bajada.pedido("x")?.reanudar)
        bajada.redDeCasa = true
        await bajada.seguir("x", link: link)
        try await esperar("listo")
        try revisarArchivos()
        let siguio = try XCTUnwrap(archivos.first { $0.url!.absoluteString.hasPrefix(casa) })
        XCTAssertNil(siguio.value(forHTTPHeaderField: "Authorization"), "la llave se quitó de los datos de reanudar")
        XCTAssertEqual(siguio.value(forHTTPHeaderField: "Range"), "bytes=2000-")
    }

    func testAPassThatNoLongerWorksGoesThroughFunnel() async throws {
        tv(paseMalo: true)
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        try await esperar("listo")
        try revisarArchivos()
        XCTAssertEqual(archivos.filter { $0.url!.host == "tv.falsa" }.count, 2)
    }

    /// Un archivo a medias que sigue en casa con un pase que ya no sirve (la TV se reinició): la red de casa dice 403 y
    /// el resto va por Funnel desde donde iba, no desde cero (revisión del 1 dic).
    func testARefusedPassAtHomeKeepsWhatWasDownloaded() async throws {
        bajada.redDeCasa = false
        tv(cortarFunnel: true, paseMalo: true)
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        try await esperar("sin red")
        bajada.redDeCasa = true
        await bajada.seguir("x", link: link)
        try await esperar("listo")
        try revisarArchivos()
        let prueba = TVPaquetes.peticiones.first { $0.url!.absoluteString.hasPrefix(casa) && esPrueba($0) }
        XCTAssertNotNil(prueba, "antes de seguir por casa, prueba el pase con un byte")
        XCTAssertFalse(archivos.contains { $0.url!.absoluteString.hasPrefix(casa) }, "con el pase malo no se gasta lo bajado en casa")
        let siguio = try XCTUnwrap(archivos.last { $0.url!.path.hasSuffix("/file") && $0.url!.query!.contains("a.bin") })
        XCTAssertEqual(siguio.url!.host, "tv.falsa")
        XCTAssertEqual(siguio.value(forHTTPHeaderField: "Authorization"), "Bearer llave")
        XCTAssertEqual(siguio.value(forHTTPHeaderField: "Range"), "bytes=2000-", "siguió donde iba, no desde cero")
    }

    func testOnlyAHomeAddressCounts() {
        for si in ["192.168.1.9", "10.0.0.2", "172.16.0.1", "172.31.9.9"] { XCTAssertTrue(JuegoBajada.esDeCasa(si), si) }
        for no in ["100.64.1.1", "8.8.8.8", "172.32.0.1", "legion.ts.net", "127.0.0.1", "192.168.1",
                   "10.evil.1.1.1", "10.0.0.1.5", "10..0.1", "192.168.1.+1", "10.0.0.0001"] { XCTAssertFalse(JuegoBajada.esDeCasa(no), no) }
    }
}

/// Los datos para reanudar de iOS de verdad (no armados a mano): al cambiar de camino, la dirección cambia, lo bajado se
/// conserva y la llave del aparato se pone (Funnel) o se quita (red de casa, OneDrive). Antes del 1 dic la conversión
/// fallaba en silencio con el formato de iOS nuevos y el archivo volvía a empezar de cero.
final class DatosDeReanudarTests: XCTestCase {
    /// Si la petición guardada no se puede cambiar, no se cambia nada: quedaría la vieja, con la llave del aparato.
    func testWhatCannotBeRewrittenIsNotHalfRewritten() throws {
        let plist: [String: Any] = ["NSURLSessionDownloadURL": "https://tv.falsa/api/companion/games/file?path=a.bin",
                                    "NSURLSessionResumeCurrentRequest": Data("no es una petición".utf8),
                                    "NSURLSessionResumeBytesReceived": 2000]
        let datos = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        XCTAssertNil(JuegoBajada.cambiarEnlace(datos, a: URL(string: "http://192.168.1.9:8712/archivo?path=a.bin")!))
    }

    func testTheKeyGoesOnlyToFunnelAndWhatWasDownloadedStays() async throws {
        JuegoBajada.protocolosDePrueba = [TVPaquetes.self]
        defer { JuegoBajada.protocolosDePrueba = []; TVPaquetes.reset() }
        let datos = Data(repeating: 1, count: 5000)
        TVPaquetes.responder = { _, _ in
            .cortada(["ETag": "\"e1\"", "Accept-Ranges": "bytes", "Last-Modified": "Thu, 01 Jan 2026 00:00:00 GMT"], datos, 2000)
        }
        let config = URLSessionConfiguration.default
        config.protocolClasses = [TVPaquetes.self]
        let sesion = URLSession(configuration: config)
        defer { sesion.invalidateAndCancel() }
        var pedida = URLRequest(url: URL(string: "http://192.168.1.9:8712/archivo?pase=1")!)
        pedida.setValue("Bearer vieja", forHTTPHeaderField: "Authorization")
        var reanudar: Data?
        do { _ = try await sesion.download(for: pedida) } catch {
            reanudar = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data
        }
        let original = try XCTUnwrap(reanudar)
        let llegan = Llegadas()
        TVPaquetes.responder = { req, _ in llegan.add(req); return .completa(206, [:], Data()) }
        let funnel = try XCTUnwrap(JuegoBajada.cambiarEnlace(original, a: URL(string: "https://tv.falsa/file?x=1")!, autorizacion: "Bearer llave"))
        _ = try? await sesion.download(resumeFrom: funnel)
        let casa = try XCTUnwrap(JuegoBajada.cambiarEnlace(original, a: URL(string: "http://192.168.1.9:8712/archivo?pase=2")!))
        _ = try? await sesion.download(resumeFrom: casa)
        let (aFunnel, aCasa) = (try XCTUnwrap(llegan.all.first), try XCTUnwrap(llegan.all.last))
        XCTAssertEqual(aFunnel.url?.host, "tv.falsa")
        XCTAssertEqual(aFunnel.value(forHTTPHeaderField: "Authorization"), "Bearer llave")
        XCTAssertEqual(aFunnel.value(forHTTPHeaderField: "Range"), "bytes=2000-")
        XCTAssertEqual(aCasa.url?.query, "pase=2")
        XCTAssertNil(aCasa.value(forHTTPHeaderField: "Authorization"), "la llave no va por la red de casa")
        XCTAssertEqual(aCasa.value(forHTTPHeaderField: "Range"), "bytes=2000-")
    }
}

final class Llegadas: @unchecked Sendable {
    private let lock = NSLock()
    private var lista: [URLRequest] = []
    func add(_ r: URLRequest) { lock.withLock { lista.append(r) } }
    var all: [URLRequest] { lock.withLock { lista } }
}
