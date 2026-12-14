import CryptoKit
import Foundation
import XCTest
@testable import OrbitalPartidas

/// Fase 4: los archivos chicos de un juego con miles (God of War III, carpetas de PS3 o Xbox 360) llegan en paquetes sin
/// comprimir. El iPhone baja cada paquete por partes, lo abre en la carpeta del juego y revisa el sha256 de cada archivo.
final class JuegoBajadaPaquetesTests: XCTestCase {
    var root: URL!
    var bajada: JuegoBajada!
    let notas = Notas()
    let link = TVLink(base: "https://tv.falsa", key: "llave")

    override func setUp() {
        JuegoBajada.protocolosDePrueba = [TVPaquetes.self]
        URLProtocol.registerClass(TVPaquetes.self)
        root = FileManager.default.temporaryDirectory.appendingPathComponent("paquetes-\(UUID().uuidString)")
        bajada = JuegoBajada(carpeta: root, identificador: "", defaults: UserDefaults(suiteName: "paquetes-\(UUID().uuidString)")!)
        bajada.informa = false
        let link = self.link
        bajada.enlaceTV = { link }   // nunca el llavero de verdad (en la Mac de pruebas daba «sin TV» o la TV de casa)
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

    // MARK: un juego de mentira

    /// 40 archivos chicos en un paquete y uno grande que va solo.
    let chicos: [(String, Data)] = (0..<40).map { i in ("PS3_GAME/USRDIR/pieza\(i).bin", Data(repeating: UInt8(i), count: i * 97 + 1)) }
    let grande = ("PS3_GAME/EBOOT.BIN", Data(repeating: 7, count: 3000))

    static func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    /// El mismo tar que arma la TV (`phone_games.tar_header`): ustar, sin fecha ni dueño.
    static func tar(_ archivos: [(String, Data)]) -> Data {
        var out = Data()
        for (ruta, datos) in archivos {
            var head = [UInt8](repeating: 0, count: 512)
            func put(_ at: Int, _ s: String) { for (i, c) in s.utf8.enumerated() { head[at + i] = c } }
            put(0, ruta)
            put(100, "0000644"); put(108, "0000000"); put(116, "0000000")
            put(124, String(format: "%011o", datos.count)); put(136, "00000000000")
            put(148, "        "); head[156] = UInt8(ascii: "0"); put(257, "ustar"); put(263, "00")
            put(148, String(format: "%06o", head.reduce(0) { $0 + Int($1) })); head[154] = 0; head[155] = 32
            out.append(contentsOf: head)
            out.append(datos)
            out.append(Data(count: (512 - datos.count % 512) % 512))
        }
        out.append(Data(count: 1024))
        return out
    }

    func lista(version: String = "v1", malo: Bool = false) -> Data {
        let files = (chicos + [grande]).map { ruta, datos in
            #"{"path":"\#(ruta)","size":\#(datos.count),"sha256":"\#(malo && ruta.hasSuffix("pieza3.bin") ? "otro" : Self.sha(datos))"}"#
        }.joined(separator: ",")
        let paquete = Self.tar(chicos)
        let miembros = chicos.map { #""\#($0.0)""# }.joined(separator: ",")
        let packs = #"[{"path":"orbital-paquetes/001.tar","size":\#(paquete.count),"sha256":"p1","files":[\#(miembros)]}]"#
        return Data(#"{"id":"emu:ps3:1","version":"\#(version)","files":[\#(files)],"packs":\#(packs)}"#.utf8)
    }

    /// La TV: la lista, el paquete y el archivo grande. Con `cortar`, el paquete se corta a la mitad la primera vez.
    func tvNormal(cortar: Bool = false) {
        let paquete = Self.tar(chicos), lista = lista(), grande = grande.1
        TVPaquetes.responder = { req, vez in
            let url = req.url!
            if url.path.hasSuffix("/files") { return .completa(200, [:], lista) }
            let ruta = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "path" }?.value
            let headers = ["X-Game-Version": "v1", "ETag": "\"p1\"", "Accept-Ranges": "bytes",
                           "Last-Modified": "Thu, 01 Jan 2026 00:00:00 GMT"]
            guard ruta == "orbital-paquetes/001.tar" else { return .completa(200, headers, grande) }
            if let rango = req.value(forHTTPHeaderField: "Range"), let desde = Int(rango.dropFirst(6).dropLast()) {
                return .completa(206, headers.merging(["Content-Range": "bytes \(desde)-\(paquete.count - 1)/\(paquete.count)"]) { a, _ in a },
                                 paquete.subdata(in: desde..<paquete.count))
            }
            if cortar && vez == 1 { return .cortada(headers, paquete, paquete.count / 2) }
            return .completa(200, headers, paquete)
        }
    }

    func esperar(_ nota: String) async throws {
        let hasta = Date().addingTimeInterval(10)
        while notas.last?.nota != nota, Date() < hasta { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(notas.last?.nota, nota)
    }

    func carpeta(_ ruta: String) -> URL { root.appendingPathComponent("olympus/gow3").appendingPathComponent(ruta) }

    // MARK: pruebas

    func testAPackOpensIntoTheGameFolderAndChecksEachFile() async throws {
        tvNormal()
        try await bajada.bajar(juego: "gow3", tv: "emu:ps3:1", motor: "olympus", link: link)
        try await esperar("listo")
        for (ruta, datos) in chicos + [grande] { XCTAssertEqual(try Data(contentsOf: carpeta(ruta)), datos, ruta) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: carpeta("orbital-paquetes").path), "el paquete no se guarda")
        let pedido = try XCTUnwrap(bajada.pedido("gow3"))
        XCTAssertEqual(pedido.archivos.count, 2, "un paquete y el grande: dos peticiones en vez de 41")
        XCTAssertEqual(pedido.archivos.first?.paquete?.count, 40)
        XCTAssertTrue(TVPaquetes.peticiones.allSatisfy { $0.url!.query!.contains("packs=1") }, "el iPhone pide paquetes")
        let sobras = try FileManager.default.subpathsOfDirectory(atPath: carpeta("").path).filter { $0.hasSuffix(".bajando") }
        XCTAssertEqual(sobras, [])
    }

    /// Se va la red a media bajada del paquete: nada de adentro se da por bueno; al seguir, llega el resto y se abre entero.
    func testAPackCutMidwayIsNotOpenedAndThenFinishes() async throws {
        tvNormal(cortar: true)
        try await bajada.bajar(juego: "gow3", tv: "emu:ps3:1", motor: "olympus", link: link)
        try await esperar("sin red")
        XCTAssertFalse(FileManager.default.fileExists(atPath: carpeta(chicos[0].0).path), "un paquete a medias no se abre")
        XCTAssertEqual(bajada.pedido("gow3")?.siguiente, 0)
        XCTAssertNotNil(bajada.pedido("gow3")?.reanudar, "iOS guardó cómo seguir")
        await bajada.seguir("gow3", link: link)
        try await esperar("listo")
        for (ruta, datos) in chicos + [grande] { XCTAssertEqual(try Data(contentsOf: carpeta(ruta)), datos, ruta) }
        let mitad = Self.tar(chicos).count / 2
        XCTAssertTrue(TVPaquetes.peticiones.contains { $0.value(forHTTPHeaderField: "Range") == "bytes=\(mitad)-" },
                      "siguió donde iba (Range), no desde cero")
    }

    func testAFileInsideThatIsNotWhatTheTVSaidIsNotKept() async throws {
        tvNormal()
        let malo = lista(malo: true)
        let normal = TVPaquetes.responder
        TVPaquetes.responder = { req, vez in req.url!.path.hasSuffix("/files") ? .completa(200, [:], malo) : normal(req, vez) }
        try await bajada.bajar(juego: "gow3", tv: "emu:ps3:1", motor: "olympus", link: link)
        try await esperar("cambió")
        XCTAssertFalse(FileManager.default.fileExists(atPath: carpeta("PS3_GAME/USRDIR/pieza3.bin").path))
        XCTAssertEqual(bajada.pedido("gow3")?.siguiente, 0)
        XCTAssertEqual(bajada.pedido("gow3")?.pausado, true)
    }

    func testAShortPackSaysIncomplete() async throws {
        let corto = Self.tar(chicos).prefix(3000)
        let lista = lista()
        TVPaquetes.responder = { req, _ in
            req.url!.path.hasSuffix("/files") ? .completa(200, [:], lista) : .completa(200, ["X-Game-Version": "v1"], Data(corto))
        }
        try await bajada.bajar(juego: "gow3", tv: "emu:ps3:1", motor: "olympus", link: link)
        try await esperar("incompleto")
        XCTAssertFalse(FileManager.default.fileExists(atPath: carpeta(chicos[0].0).path))
    }

    /// Un juego que bajó archivo por archivo con una TV de antes no se vuelve a bajar cuando llegan los paquetes.
    func testFilesAlreadyHereCountForThePackThatBringsThem() async throws {
        var pedido = JuegoBajada.Pedido(juego: "gow3", tv: "emu:ps3:1", version: "viejo",
                                        archivos: (chicos + [grande]).map { .init(path: $0.0, size: Int64($0.1.count), sha256: Self.sha($0.1)) })
        pedido.motor = "olympus"
        pedido.siguiente = pedido.archivos.count
        for (ruta, datos) in chicos + [grande] {
            try FileManager.default.createDirectory(at: carpeta(ruta).deletingLastPathComponent(), withIntermediateDirectories: true)
            try datos.write(to: carpeta(ruta))
        }
        bajada.guardar(pedido)
        tvNormal()
        try await bajada.bajar(juego: "gow3", tv: "emu:ps3:1", motor: "olympus", link: link)
        try await esperar("listo")
        XCTAssertEqual(bajada.pedido("gow3")?.version, "v1")
        XCTAssertFalse(TVPaquetes.peticiones.contains { $0.url!.path.hasSuffix("/file") }, "nada se volvió a bajar")
    }

    func testAPackThatNamesAFileNotInTheListIsABrokenList() {
        let files = [JuegoBajada.Pedido.Archivo(path: "a.bin", size: 1, sha256: "x")]
        XCTAssertThrowsError(try JuegoBajada.conPaquetes(files, [("orbital-paquetes/001.tar", 1536, "p", nil, ["a.bin", "b.bin"])]))
        XCTAssertThrowsError(try JuegoBajada.conPaquetes(files, [("p1", 1536, "p", nil, ["a.bin"]), ("p2", 1536, "p", nil, ["a.bin"])]),
                             "un archivo no viene en dos paquetes")
        XCTAssertEqual(try JuegoBajada.conPaquetes(files, []).count, 1)
    }
}

/// Una TV de mentira que sabe cortar una respuesta a la mitad (como una wifi que se va) y contestar `Range`.
final class TVPaquetes: URLProtocol {
    /// `tarde`: contesta después, sin detener a las demás (varias a la vez, como una TV de verdad).
    indirect enum Respuesta { case completa(Int, [String: String], Data), cortada([String: String], Data, Int), tarde(Respuesta, TimeInterval) }
    nonisolated(unsafe) static var responder: (URLRequest, Int) -> Respuesta = { _, _ in .completa(404, [:], Data()) }
    nonisolated(unsafe) static var peticiones: [URLRequest] = []
    nonisolated(unsafe) static var veces: [String: Int] = [:]
    static let lock = NSLock()
    static func reset() {
        lock.withLock { peticiones = []; veces = [:] }
        responder = { _, _ in .completa(404, [:], Data()) }
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let clave = request.url!.absoluteString
        let vez = Self.lock.withLock { () -> Int in
            Self.peticiones.append(request)
            Self.veces[clave, default: 0] += 1
            return Self.veces[clave]!
        }
        contestar(Self.responder(request, vez))
    }

    private func contestar(_ respuesta: Respuesta) {
        switch respuesta {
        case .tarde(let r, let segundos):
            DispatchQueue.global().asyncAfter(deadline: .now() + segundos) { [self] in contestar(r) }
        case .completa(let status, let headers, let data):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                           headerFields: headers.merging(["Content-Length": "\(data.count)"]) { a, _ in a })!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        case .cortada(let headers, let data, let hasta):
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                                           headerFields: headers.merging(["Content-Length": "\(data.count)"]) { a, _ in a })!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data.prefix(hasta))
            // Un respiro: que iOS escriba lo que llegó antes de que se vaya la red (si no, los datos de reanudar dicen 0).
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { [self] in
                client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            }
        }
    }
    override func stopLoading() {}
}
