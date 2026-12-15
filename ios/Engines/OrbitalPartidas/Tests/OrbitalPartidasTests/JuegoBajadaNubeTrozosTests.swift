import CryptoKit
import Foundation
import XCTest
@testable import OrbitalPartidas

/// D4 y D6 (6 dic 2026): de tu OneDrive el juego también baja en trozos (4 a la vez), con el enlace renovado si caduca a
/// mitad y de un tirón si OneDrive no acepta rangos; la huella se lleva mientras llegan los trozos. Un OneDrive de mentira
/// (`TVPaquetes`), sin tocar el de verdad. Trozos de 1000 bytes; un archivo es grande desde 3000.
final class JuegoBajadaNubeTrozosTests: XCTestCase {
    var root: URL!
    var bajada: JuegoBajada!
    let notas = Notas()
    let enlaces = Contador()
    let grande = Data((0..<5500).map { UInt8($0 % 251) })

    override func setUp() {
        JuegoBajada.tamTrozo = 1000
        JuegoBajada.minimoParaTrozos = 3000
        JuegoBajada.protocolosDePrueba = [TVPaquetes.self]
        URLProtocol.registerClass(TVPaquetes.self)
        TVPaquetes.reset()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("nube-trozos-\(UUID().uuidString)")
        bajada = JuegoBajada(carpeta: root, identificador: "", defaults: UserDefaults(suiteName: "nube-trozos-\(UUID().uuidString)")!)
        bajada.informa = false
        bajada.enlaceTV = { nil }
        let notas = self.notas, enlaces = self.enlaces
        bajada.cambio = { estado, juego in notas.add(estado, de: juego) }
        bajada.enlaceNube = { _, archivo in
            enlaces.sumar()
            return URL(string: "https://nube.falsa/\(archivo.onedrive!)?vez=\(enlaces.valor)")!
        }
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        JuegoBajada.tamTrozo = 128 << 20
        JuegoBajada.minimoParaTrozos = 256 << 20
        JuegoBajada.protocolosDePrueba = []
        URLProtocol.unregisterClass(TVPaquetes.self)
        TVPaquetes.reset()
    }

    func lista(sha: String? = nil) -> JuegoBajada.Pedido {
        .init(juego: "g", tv: "emu:x:1", version: "v1",
              archivos: [.init(path: "g.bin", size: Int64(grande.count),
                               sha256: sha ?? SHA256.hash(data: grande).map { String(format: "%02x", $0) }.joined(), onedrive: "ID1")])
    }

    /// OneDrive de mentira. `sinRangos`: contesta todo entero (200). `caducaEn`: el primer enlace deja de servir para los
    /// trozos desde ese byte. `tarda`: cada trozo tarda.
    /// `siempre403`: ningún enlace sirve nunca (como un archivo que borraron de OneDrive).
    func nube(sinRangos: Bool = false, caducaEn: Int? = nil, tarda: TimeInterval? = nil, siempre403: Bool = false) {
        let grande = self.grande
        TVPaquetes.responder = { req, _ in
            let url = req.url!
            guard url.host == "nube.falsa" else { return .completa(500, [:], Data()) }
            XCTAssertNil(req.value(forHTTPHeaderField: "Authorization"), "a OneDrive no va la llave de la TV")
            guard !sinRangos, let rango = req.value(forHTTPHeaderField: "Range") else { return .completa(200, [:], grande) }
            let partes = rango.dropFirst(6).split(separator: "-")
            let desde = Int(partes[0])!, hasta = Int(partes[1])!
            if let caducaEn, desde >= caducaEn, url.query == "vez=1" { return .completa(403, [:], Data()) }
            if siempre403 { return tarda.map { .tarde(.completa(403, [:], Data()), $0) } ?? .completa(403, [:], Data()) }
            let h = ["Content-Range": "bytes \(desde)-\(hasta)/\(grande.count)"]
            let r = TVPaquetes.Respuesta.completa(206, h, grande.subdata(in: desde..<(hasta + 1)))
            return tarda.map { .tarde(r, $0) } ?? r
        }
    }

    func esperar(_ nota: String) async throws {
        let hasta = Date().addingTimeInterval(10)
        while notas.last?.nota != nota, Date() < hasta { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(notas.last?.nota, nota, "\(notas.all.suffix(6))")
    }

    var rangos: [String] { TVPaquetes.peticiones.compactMap { $0.value(forHTTPHeaderField: "Range") } }

    func testFromOneDriveABigFileComesInSlicesFourAtATime() async throws {
        nube(tarda: 0.5)
        bajada.guardarLista(lista())
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)
        let corriendo = await bajada.todasLasTareas().filter { JuegoBajada.trozoDe($0) != nil && $0.state == .running }.count
        XCTAssertEqual(corriendo, 4, "de la nube empieza con cuatro conexiones")
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("g/g.bin")), grande)
        XCTAssertEqual(Set(rangos), ["bytes=0-999", "bytes=1000-1999", "bytes=2000-2999", "bytes=3000-3999",
                                     "bytes=4000-4999", "bytes=5000-5499"])
        XCTAssertEqual(enlaces.valor, 1, "todos los trozos comparten el mismo enlace")
        XCTAssertEqual(bajada.pedido("g")?.deLaNube, true)
    }

    func testAnExpiredLinkMidwayIsRenewedAndTheFileArrives() async throws {
        nube(caducaEn: 2000)
        bajada.guardarLista(lista())
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("g/g.bin")), grande)
        XCTAssertEqual(enlaces.valor, 2, "un solo enlace nuevo aunque varios trozos tropezaran con el viejo")
    }

    /// Un enlace que no sirve nunca (403 siempre) con cuatro trozos a la vez: tres enlaces nuevos y «falló 403», sin volver
    /// a arrancar (14 dic 2026, revisión 13: los trozos que tropezaban con el mismo enlace reiniciaban sin contar, y la ficha
    /// saltaba entre «falló» y «bajando» pidiendo unos 100 enlaces en 6 s).
    func testALinkThatNeverWorksFailsWithAFixedNumberOfLinks() async throws {
        nube(siempre403: true)
        bajada.guardarLista(lista())
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)
        try await esperar("falló 403")
        try await Task.sleep(for: .seconds(1.5))   // por si algo volviera a arrancar
        XCTAssertEqual(notas.last?.nota, "falló 403", "\(notas.all.suffix(6))")
        XCTAssertEqual(enlaces.valor, 4, "el primero y tres nuevos, nada más")
        await bajada.seguirLasQueIban()
        XCTAssertEqual(enlaces.valor, 4, "al abrir la app no vuelve a arrancar sola: queda en pausa con «falló»")
        // Volvió a servir (lo subiste otra vez): «Seguir» baja, con las renovaciones desde cero.
        nube()
        await bajada.seguir("g", link: nil)
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("g/g.bin")), grande)
    }

    /// «Reintentar» después de «falló 403» llama a `bajar`, no a `seguir`: la cuenta vuelve a empezar (14 dic 2026, revisión
    /// 14: seguía en 4 y con un solo enlace nuevo volvía a fallar).
    func testRetryAfterGivingUpCountsTheLinksFromZero() async throws {
        nube(siempre403: true)
        bajada.guardarLista(lista())
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)
        try await esperar("falló 403")
        XCTAssertEqual(enlaces.valor, 4)
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)   // «Reintentar», con el 403 todavía
        try await Task.sleep(for: .milliseconds(300))
        try await esperar("falló 403")
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(enlaces.valor, 8, "otra vez el primero y tres nuevos")
        nube()   // volvió a servir
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("g/g.bin")), grande)
    }

    /// «Pausar» a media cuenta (2 o 3 enlaces) y luego «Seguir»: la cuenta empieza de cero, tres enlaces nuevos antes de
    /// «falló» (revisión 15 del 14 dic 2026: arrastraba la cuenta y se rendía con uno solo).
    func testPausingMidCountAndResumingCountsFromZero() async throws {
        nube(tarda: 0.3, siempre403: true)
        bajada.guardarLista(lista())
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)
        let hasta = Date().addingTimeInterval(10)
        while enlaces.valor < 2, Date() < hasta { try await Task.sleep(for: .milliseconds(10)) }
        await bajada.pausar("g")
        try await Task.sleep(for: .milliseconds(500))   // lo que iba en camino termina
        let alPausar = enlaces.valor
        XCTAssert((2...3).contains(alPausar), "se pausó con \(alPausar) enlaces")
        await bajada.seguir("g", link: nil)
        try await esperar("falló 403")
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(enlaces.valor, alPausar + 3, "tres enlaces nuevos después de «Seguir»")
    }

    /// Un trozo que termina con 403 cuando la bajada ya está en pausa (llegó entre «Pausar» y la cancelación) no cuenta otra
    /// renovación ni borra el enlace: «Seguir» sigue con el mismo y no pide uno de más (14 dic 2026: la prueba de arriba
    /// fallaba a veces con 6 en vez de 5). La pausa se pone a mano, con los trozos todavía en camino, para que sea determinista.
    func testASliceFailingAfterPausingNeitherCountsNorDropsTheLink() async throws {
        nube(tarda: 0.5, siempre403: true)
        bajada.guardarLista(lista())
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)
        let hasta = Date().addingTimeInterval(5)
        while rangos.isEmpty, Date() < hasta { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(rangos.isEmpty, "los trozos van en camino")
        bajada.lock.withLock { bajada.pedidos["g"]?.pausado = true }   // «Pausar» ya marcó; aún no cancela
        try await Task.sleep(for: .milliseconds(900))   // los trozos terminan con 403, ya en pausa
        XCTAssertEqual(enlaces.valor, 1)
        XCTAssertNil(bajada.lock.withLock { bajada.renovados["g"] }, "no cuenta otra renovación")
        XCTAssertNotNil(bajada.lock.withLock { bajada.enlacesNube["g"] }, "no borra el enlace")
        await bajada.pausar("g")
        nube()   // el enlace sirve otra vez
        await bajada.seguir("g", link: nil)
        try await esperar("listo")
        XCTAssertEqual(enlaces.valor, 1, "«Seguir» sigue con el mismo enlace: ninguno de más")
    }

    /// Dos trozos piden el enlace a la vez (los dos tropezaron con el caducado): un solo pedido a OneDrive, el mismo enlace
    /// para los dos (14 dic 2026: se pedían dos y la prueba de arriba fallaba a veces con 3 enlaces).
    func testTwoSlicesAskingAtOnceShareOneNewLink() async throws {
        let pedidos = Contador()
        let pedir: @Sendable (String, JuegoBajada.Pedido.Archivo) async throws -> URL = { _, _ in
            pedidos.sumar()
            try await Task.sleep(for: .milliseconds(200))
            return URL(string: "https://nube.falsa/ID1?vez=\(pedidos.valor)")!
        }
        let pedido = lista()
        async let uno = bajada.enlaceVigente(pedido, pedir)
        async let dos = bajada.enlaceVigente(pedido, pedir)
        let (a, b) = try await (uno, dos)
        XCTAssertEqual(pedidos.valor, 1, "un solo enlace nuevo")
        XCTAssertEqual(a, b)
        let tres = try await bajada.enlaceVigente(pedido, pedir)
        XCTAssertEqual(tres, a, "y después se reusa")
        XCTAssertEqual(pedidos.valor, 1)
    }

    func testWithoutRangesOneDriveFallsBackToOneConnection() async throws {
        nube(sinRangos: true)
        bajada.guardarLista(lista())
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("g/g.bin")), grande)
        XCTAssertEqual(bajada.pedido("g")?.nubeSinRangos, true)
        XCTAssertNil(bajada.pedido("g")?.trozos)
    }

    func testSlicesWithAnotherFingerprintAreNotKept() async throws {
        nube()
        bajada.guardarLista(lista(sha: huella("otro")))
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)
        try await esperar("cambió")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("g/g.bin").path))
        XCTAssertEqual(bajada.pedido("g")?.siguiente, 0)
    }

    /// D6: la huella avanza con los trozos que van en orden; uno que llega antes espera a los de antes, y al final la huella
    /// ya está sin releer el archivo.
    func testTheFingerprintAdvancesWithTheSlicesInOrder() throws {
        let parte = root.appendingPathComponent("p.part")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try grande.write(to: parte)
        let size = Int64(grande.count)
        bajada.avanzarHuella("g", archivo: 0, size: size, tam: 1000, hechos: [2], parte: parte)
        XCTAssertNil(bajada.huellas["g"], "sin el primero no empieza")
        bajada.avanzarHuella("g", archivo: 0, size: size, tam: 1000, hechos: [0, 2], parte: parte)
        XCTAssertEqual(bajada.huellas["g"]?.hasta, 1000, "el tercero espera al segundo")
        bajada.avanzarHuella("g", archivo: 0, size: size, tam: 1000, hechos: [0, 1, 2], parte: parte)
        XCTAssertEqual(bajada.huellas["g"]?.hasta, 3000)
        XCTAssertNil(bajada.huellaTerminada("g", archivo: 0, size: size), "a medias no hay huella (y se revisa aparte)")
        bajada.avanzarHuella("g", archivo: 0, size: size, tam: 1000, hechos: Set(0..<6), parte: parte)
        XCTAssertEqual(bajada.huellaTerminada("g", archivo: 0, size: size),
                       SHA256.hash(data: grande).map { String(format: "%02x", $0) }.joined())
    }

    /// D6: de un tirón, la huella se revisa ya guardado el archivo; el juego no dice «listo» hasta que termine.
    func testOneShotFingerprintIsCheckedAsideAndHoldsListo() async throws {
        JuegoBajada.minimoParaTrozos = 1 << 40   // todo de un tirón
        nube()
        bajada.guardarLista(lista())
        try await bajada.bajar(juego: "g", tv: "emu:x:1", link: nil)
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("g/g.bin")), grande)
        XCTAssertTrue(bajada.lock.withLock { bajada.verificando.isEmpty })
    }
}
