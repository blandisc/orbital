import Foundation
import XCTest
@testable import OrbitalPartidas

/// Un archivo grande baja en trozos a la vez (por la wifi una sola conexión no pasaba de ~5,7 MB/s aunque la wifi daba
/// ~30, 1 dic 2026). Aquí los trozos son de 1000 bytes y un archivo es grande desde 3000.
final class JuegoBajadaTrozosTests: XCTestCase {
    var root: URL!
    var bajada: JuegoBajada!
    let notas = Notas()
    let link = TVLink(base: "https://tv.falsa", key: "llave")
    let grande = Data((0..<5500).map { UInt8($0 % 251) })
    let chico = Data(repeating: 7, count: 900)

    override func setUp() {
        JuegoBajada.tamTrozo = 1000
        JuegoBajada.minimoParaTrozos = 3000
        JuegoBajada.protocolosDePrueba = [TVPaquetes.self]
        URLProtocol.registerClass(TVPaquetes.self)
        root = FileManager.default.temporaryDirectory.appendingPathComponent("trozos-\(UUID().uuidString)")
        bajada = JuegoBajada(carpeta: root, identificador: "", defaults: UserDefaults(suiteName: "trozos-\(UUID().uuidString)")!)
        bajada.informa = false
        let link = self.link
        bajada.enlaceTV = { link }
        let notas = self.notas
        bajada.cambio = { estado, juego in notas.add(estado, de: juego) }
        TVPaquetes.reset()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        JuegoBajada.tamTrozo = 128 << 20
        JuegoBajada.minimoParaTrozos = 256 << 20
        JuegoBajada.protocolosDePrueba = []
        URLProtocol.unregisterClass(TVPaquetes.self)
        TVPaquetes.reset()
    }

    /// `cortar`: el trozo que empieza en ese byte se corta la primera vez. `pausarEn`: espera ahí para pausar.
    func tv(cortar: Int? = nil, lento: Bool = false, tarda: TimeInterval? = nil) {
        let grande = self.grande, chico = self.chico
        let lista = Data(#"{"id":"emu:x:1","version":"v1","files":[{"path":"g.bin","size":5500,"sha256":"s1"},{"path":"c.bin","size":900,"sha256":"s2"}],"packs":[]}"#.utf8)
        let headers = ["X-Game-Version": "v1", "ETag": "\"e1\"", "Accept-Ranges": "bytes"]
        let cortados = Cortados()
        TVPaquetes.responder = { req, _ in
            let url = req.url!
            if url.path.hasSuffix("/files") { return .completa(200, [:], lista) }
            let ruta = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "path" }?.value
            let datos = ruta == "g.bin" ? grande : chico
            guard let rango = req.value(forHTTPHeaderField: "Range") else { return .completa(200, headers, datos) }
            if lento { Thread.sleep(forTimeInterval: 0.3) }
            let partes = rango.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false)
            let desde = Int(partes[0])!, hasta = partes.count > 1 && !partes[1].isEmpty ? Int(partes[1])! : datos.count - 1
            let trozo = datos.subdata(in: desde..<(hasta + 1))
            let h = headers.merging(["Content-Range": "bytes \(desde)-\(hasta)/\(datos.count)"]) { a, _ in a }
            if desde == cortar, cortados.primeraVez(desde) { return .cortada(h, trozo, trozo.count / 2) }
            if let tarda { return .tarde(.completa(206, h, trozo), tarda) }
            return .completa(206, h, trozo)
        }
    }

    /// Lo que tarda cada trozo en las pruebas que esperan dos trozos para pausar (14 dic 2026: sin espera, los seis trozos
    /// llegaban antes de que la prueba viera dos, el archivo terminaba, sus trozos se soltaban y la prueba veía cero; fallaba
    /// en 5 de 8 corridas).
    static let pasoDeTrozo: TimeInterval = 0.2

    func esperar(_ nota: String) async throws {
        let hasta = Date().addingTimeInterval(10)
        while notas.last?.nota != nota, Date() < hasta { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(notas.last?.nota, nota)
    }

    var rangos: [String] {
        TVPaquetes.peticiones.filter { $0.url!.path.hasSuffix("/file") }.compactMap { $0.value(forHTTPHeaderField: "Range") }
    }

    func testABigFileComesInSlicesAndArrivesWhole() async throws {
        tv()
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("x/g.bin")), grande)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("x/c.bin")), chico)
        XCTAssertEqual(Set(rangos), ["bytes=0-999", "bytes=1000-1999", "bytes=2000-2999", "bytes=3000-3999",
                                     "bytes=4000-4999", "bytes=5000-5499"], "seis trozos, el último más corto")
        let chicoSinRango = TVPaquetes.peticiones.contains { $0.url!.query!.contains("c.bin") && $0.value(forHTTPHeaderField: "Range") == nil }
        XCTAssertTrue(chicoSinRango, "un archivo chico va de un tirón")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent(".trozos/x").path), "no queda lo de en medio")
        XCTAssertNil(bajada.pedido("x")?.trozos)
    }

    func testACutSliceIsAskedAgainAndTheRestStays() async throws {
        tv(cortar: 2000)
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        let hasta = Date().addingTimeInterval(10)
        while notas.last?.nota != "listo", Date() < hasta {
            // El trozo cortado dice «sin red»; «Seguir» (o volver a abrir) lo pide otra vez.
            if notas.last?.nota == "sin red" { await bajada.seguir("x", link: link) }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(notas.last?.nota, "listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("x/g.bin")), grande)
        XCTAssertEqual(rangos.filter { $0 == "bytes=2000-2999" }.count, 2, "solo el cortado se pidió dos veces")
        XCTAssertEqual(rangos.filter { $0 == "bytes=0-999" }.count, 1)
        XCTAssertNil(bajada.pedido("x")?.reanudar, "lo a medias de un trozo no se guarda para reanudar el archivo")
    }

    /// Con la app en segundo plano iOS tarda en arrancar tareas nuevas: se forman todos los trozos de una vez.
    func testInTheBackgroundAllTheSlicesAreQueuedAtOnce() async throws {
        tv(lento: true)
        JuegoBajada.trozosALaVez = 1
        defer { JuegoBajada.trozosALaVez = 6 }
        bajada.aLaVista = { false }
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        let formados = await bajada.sesion.allTasks.filter { JuegoBajada.trozoDe($0) != nil }.count
        XCTAssertEqual(formados, 6, "los seis trozos se formaron antes de que llegara cualquiera")
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("x/g.bin")), grande)
    }

    /// Una versión nueva de la app con otro tamaño de trozo: lo de antes no se mezcla, el archivo llega entero.
    func testAnotherSliceSizeDoesNotMixWithTheOldSlices() async throws {
        tv(tarda: Self.pasoDeTrozo)   // ver `pasoDeTrozo`
        JuegoBajada.trozosALaVez = 1
        defer { JuegoBajada.trozosALaVez = 6 }
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        let hasta = Date().addingTimeInterval(10)
        while (bajada.pedido("x")?.trozos?.count ?? 0) < 2, Date() < hasta { try await Task.sleep(for: .milliseconds(5)) }
        await bajada.pausar("x")
        JuegoBajada.tamTrozo = 1500
        await bajada.seguir("x", link: link)
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("x/g.bin")), grande)
    }

    /// Pediste otro juego mientras uno baja: no espera a que acabe el primero, se reparten las conexiones (1 dic 2026: Luigi's
    /// Mansion se quedaba en 0 detrás de Mario Kart).
    func testASecondGameDoesNotWaitBehindTheFirst() async throws {
        tv(tarda: 1)
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        let corriendo = { (juego: String) async -> Int in
            await self.bajada.todasLasTareas().filter { JuegoBajada.juegoDe($0) == juego && JuegoBajada.trozoDe($0) != nil && $0.state == .running }.count
        }
        let primero = await corriendo("x")
        XCTAssertEqual(primero, 6, "solo, el primero usa las seis")
        try await bajada.bajar(juego: "y", tv: "emu:x:1", link: link)
        let segundo = await corriendo("y")
        XCTAssertEqual(segundo, 3, "el segundo arranca ya, con su parte")
        let hasta = Date().addingTimeInterval(2)
        while await corriendo("x") > 3, Date() < hasta { try await Task.sleep(for: .milliseconds(10)) }
        let quedan = await corriendo("x")
        XCTAssertLessThanOrEqual(quedan, 3, "el primero soltó lo que ni empezaba")
        let fin = Date().addingTimeInterval(15)
        while !(notas.ultimas["x"] == "listo" && notas.ultimas["y"] == "listo"), Date() < fin { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("x/g.bin")), grande)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("y/g.bin")), grande)
    }

    /// Una copia de antes de esperar a la red no regresa lo que llegó mientras tanto (1 dic 2026: el archivo empezaba de cero).
    func testAnOldCopyDoesNotUndoWhatArrived() async throws {
        tv(tarda: Self.pasoDeTrozo)   // ver `pasoDeTrozo`
        JuegoBajada.trozosALaVez = 1
        defer { JuegoBajada.trozosALaVez = 6 }
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        let hasta = Date().addingTimeInterval(10)
        while (bajada.pedido("x")?.trozos?.count ?? 0) < 2, Date() < hasta { try await Task.sleep(for: .milliseconds(5)) }
        await bajada.pausar("x")
        var vieja = try XCTUnwrap(bajada.pedido("x"))
        vieja.trozos = []
        bajada.guardar(vieja)
        XCTAssertGreaterThanOrEqual(bajada.pedido("x")?.trozos?.count ?? 0, 2, "lo que llegó se queda")
        vieja.siguiente = 0; vieja.trozos = nil
        bajada.guardar(vieja, olvidando: true)
        XCTAssertNil(bajada.pedido("x")?.trozos, "olvidar a propósito sí suelta los trozos")
    }

    /// Al abrir la app, una bajada sin pausar y sin nada en camino (iOS canceló sus tareas) sigue sola.
    func testOpeningTheAppResumesADownloadWithNothingRunning() async throws {
        tv(tarda: Self.pasoDeTrozo)   // ver `pasoDeTrozo`
        JuegoBajada.trozosALaVez = 1
        defer { JuegoBajada.trozosALaVez = 6 }
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        let hasta = Date().addingTimeInterval(10)
        while (bajada.pedido("x")?.trozos?.count ?? 0) < 2, Date() < hasta { try await Task.sleep(for: .milliseconds(5)) }
        await bajada.pausar("x")
        // Como si iOS hubiera cerrado la app: sin pausa guardada y sin tareas.
        var p = try XCTUnwrap(bajada.pedido("x")); p.pausado = false
        bajada.guardar(p)
        await bajada.seguirLasQueIban()
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("x/g.bin")), grande)
    }

    func testPausingKeepsTheSlicesThatArrived() async throws {
        tv(tarda: Self.pasoDeTrozo)   // ver `pasoDeTrozo`
        JuegoBajada.trozosALaVez = 1
        defer { JuegoBajada.trozosALaVez = 6 }
        try await bajada.bajar(juego: "x", tv: "emu:x:1", link: link)
        let hasta = Date().addingTimeInterval(10)
        while (bajada.pedido("x")?.trozos?.count ?? 0) < 2, Date() < hasta { try await Task.sleep(for: .milliseconds(5)) }
        await bajada.pausar("x")
        let llegaron = Set(bajada.pedido("x")?.trozos ?? [])
        XCTAssertGreaterThanOrEqual(llegaron.count, 2)
        // La barra se queda con lo que llegó (1 dic 2026: al pausar se iba a cero).
        XCTAssertEqual(notas.last?.nota, "pausa", "\(notas.all.suffix(6))")
        XCTAssertGreaterThanOrEqual(notas.last?.bajado ?? 0, 2000, "en pausa no se pierde lo bajado (al menos los dos que se esperaron)")
        let antes = rangos.count
        await bajada.seguir("x", link: link)
        try await esperar("listo")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("x/g.bin")), grande)
        let despues = rangos.dropFirst(antes)
        for k in llegaron { XCTAssertFalse(despues.contains("bytes=\(k * 1000)-\(min(k * 1000 + 999, 5499))"), "el trozo \(k) no se volvió a pedir") }
    }
}

/// Qué trozos ya se cortaron una vez (la TV de mentira cuenta por dirección, y todos los trozos de un archivo la comparten).
final class Cortados: @unchecked Sendable {
    private let lock = NSLock()
    private var vistos: Set<Int> = []
    func primeraVez(_ desde: Int) -> Bool { lock.withLock { vistos.insert(desde).inserted } }
}
