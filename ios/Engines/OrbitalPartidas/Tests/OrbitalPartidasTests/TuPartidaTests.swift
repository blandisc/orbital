import CoreGraphics
import Foundation
import XCTest
@testable import OrbitalPartidas

/// Fase 6, «Tu partida te sigue»: la foto de dónde te quedaste, y lo que eliges en Orbital cuando jugaste en los dos lados.
final class TuPartidaTests: XCTestCase {
    var raiz: URL!

    override func setUp() {
        raiz = FileManager.default.temporaryDirectory.appendingPathComponent("grupo-\(UUID().uuidString)/Juegos", isDirectory: true)
        TVDePartidas.reset()
    }
    override func tearDown() { try? FileManager.default.removeItem(at: raiz.deletingLastPathComponent()) }

    static func imagen(w: Int, h: Int, gris: CGFloat) -> CGImage {
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(red: gris, green: gris * 0.8, blue: gris * 0.5, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()!
    }

    func testThePhotoIsSmallAndReadByOrbital() throws {
        let cuando = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(FotoDePartida.leer(partida: "pikmin", raiz: raiz), "sin foto todavía")
        XCTAssertTrue(FotoDePartida.guardar(Self.imagen(w: 2556, h: 1179, gris: 0.7), partida: "pikmin", motor: "icube", fecha: cuando, raiz: raiz))
        XCTAssertEqual(FotoDePartida.leer(partida: "pikmin", raiz: raiz), FotoDePartida(fecha: cuando, motor: "icube"))
        let url = try XCTUnwrap(FotoDePartida.imagen(partida: "pikmin", raiz: raiz))
        let fuente = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let guardada = try XCTUnwrap(CGImageSourceCreateImageAtIndex(fuente, 0, nil))
        XCTAssertEqual(guardada.width, FotoDePartida.ancho, "se achica: la ficha no necesita más")
        XCTAssertLessThan(try Data(contentsOf: url).count, 200_000)
    }

    func testABlackFrameIsNotAPhoto() {
        XCTAssertFalse(FotoDePartida.guardar(Self.imagen(w: 800, h: 400, gris: 0), partida: "gow3", motor: "olympus", raiz: raiz),
                       "Metal que no se dejó copiar da negro: mejor ninguna foto")
        XCTAssertNil(FotoDePartida.leer(partida: "gow3", raiz: raiz))
    }

    func testAChoiceCountsOnlyForThoseTwoVersions() throws {
        try Eleccion.dejar(Eleccion(cual: .tv, aqui: "a1", tv: "t1"), partida: "pikmin", raiz: raiz)
        XCTAssertEqual(Eleccion.pendiente(partida: "pikmin", raiz: raiz)?.cual, .tv)
        XCTAssertNil(Eleccion.para(partida: "pikmin", aqui: "a2", tv: "t1", raiz: raiz), "jugaste otra vez después: se vuelve a preguntar")
        XCTAssertNil(Eleccion.pendiente(partida: "pikmin", raiz: raiz), "la vieja ya no dice nada")
        try Eleccion.dejar(Eleccion(cual: .aqui, aqui: "a1", tv: "t1"), partida: "pikmin", raiz: raiz)
        XCTAssertEqual(Eleccion.para(partida: "pikmin", aqui: "a1", tv: "t1", raiz: raiz)?.cual, .aqui)
        Eleccion.cumplida(partida: "pikmin", raiz: raiz)
        XCTAssertNil(Eleccion.pendiente(partida: "pikmin", raiz: raiz))
    }

    /// Fer, 13 dic 2026 (Xbox): «pregunta dos veces qué partida quieres, si la del teléfono o la de la tele». Orbital conoce la
    /// de aquí por lo último que dejó la app; DukeX cambia el disco después. Recién elegido, la app lo cumple sin volver a
    /// preguntar; con otra TV, nunca.
    func testAChoiceJustMadeInOrbitalIsNotAskedAgain() throws {
        try Eleccion.dejar(Eleccion(cual: .tv, aqui: "disco-que-vio-orbital", tv: "t1"), partida: "xbox-disco", raiz: raiz)
        XCTAssertEqual(Eleccion.para(partida: "xbox-disco", aqui: "disco-de-ahora", tv: "t1", alAbrir: true, raiz: raiz)?.cual, .tv,
                       "recién elegido en Orbital: la app no pregunta otra vez")
        XCTAssertNil(Eleccion.para(partida: "xbox-disco", aqui: "disco-de-ahora", tv: "t2", alAbrir: true, raiz: raiz),
                     "si la TV cambió después, sí se vuelve a preguntar")
        let hace20min = Date().addingTimeInterval(-20 * 60), en20min = Date().addingTimeInterval(20 * 60)
        for fecha in [hace20min, en20min] {
            try Eleccion.dejar(Eleccion(cual: .tv, aqui: "a1", tv: "t1", fecha: fecha), partida: "xbox-disco", raiz: raiz)
            XCTAssertNil(Eleccion.para(partida: "xbox-disco", aqui: "a2", tv: "t1", alAbrir: true, raiz: raiz),
                         "una elección vieja (o con la hora del iPhone movida) no tapa lo que cambió aquí")
        }
    }

    /// Revisión del 13 dic: elegiste la de la TV, no llegó a tiempo, jugaste 6 min con la de aquí y saliste. Lo jugado no se
    /// pisa: al salir la elección ya no vale (cambió la de aquí) y al abrir otra vez, antes de 10 min, se pregunta.
    @MainActor func testAChoiceThatDidNotArriveNeverEatsWhatYouPlayedHere() async throws {
        let root = raiz.deletingLastPathComponent().appendingPathComponent("app")
        let partida = Partida(id: "pikmin", root: root, folders: [.init(tv: "", here: "Card A")])
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Card A"), withIntermediateDirectories: true)
        try Data("la de aquí".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
        TVDePartidas.archivos = ["save.gci": Data("la de la tv".utf8)]
        let defaults = UserDefaults(suiteName: "vieja-\(UUID().uuidString)")!
        defaults.set("acordada-vieja", forKey: "OrbitalPartidas.pikmin")
        let sync = OrbitalPartidas([partida], defaults: defaults)
        sync.informa = false
        sync.raizCompartida = raiz
        var preguntas = 0
        sync.preguntar = { _, _, _ in preguntas += 1; return nil }
        // Orbital vio una de aquí un poco distinta (la app la cambió después): recién elegido, vale al abrir…
        try Eleccion.dejar(Eleccion(cual: .tv, aqui: "la-que-vio-orbital", tv: PartidaHash.of(TVDePartidas.archivos)),
                           partida: "pikmin", raiz: raiz)
        await sync.antesDeJugar(espera: .zero, tv: nil)   // …pero no llegó a tiempo: el juego arranca con la de aquí
        await sync.alAbrir(tv: TVDePartidas.tv())
        XCTAssertEqual(try partida.read()["save.gci"], Data("la de aquí".utf8))
        try Data("jugué 6 min aquí".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
        await sync.alSalir(tv: TVDePartidas.tv())
        XCTAssertNil(Eleccion.pendiente(partida: "pikmin", raiz: raiz), "lo jugado aquí anula la elección vieja")
        sync.plazo = nil
        await sync.alAbrir(tv: TVDePartidas.tv())
        XCTAssertEqual(try partida.read()["save.gci"], Data("jugué 6 min aquí".utf8), "la de la TV no pisa lo jugado")
        XCTAssertEqual(preguntas, 1, "se pregunta, como cuando cambiaron las dos")
    }

    /// Revisión del 14 dic: elegiste la de la TV en Orbital, la app abrió sin alcanzar a la TV y jugaste. Al volver a abrir
    /// antes de 10 min, la de la TV no pisa lo jugado, hayas salido bien (con `alSalir`) o te haya cerrado iOS (sin él).
    @MainActor func testOpeningWithoutTVAndAgainSoonNeverEatsWhatYouPlayed() async throws {
        for saleBien in [true, false] {
            TVDePartidas.reset()
            let root = raiz.deletingLastPathComponent().appendingPathComponent("app-\(saleBien)")
            let partida = Partida(id: "pikmin", root: root, folders: [.init(tv: "", here: "Card A")])
            try FileManager.default.createDirectory(at: root.appendingPathComponent("Card A"), withIntermediateDirectories: true)
            try Data("la de aquí".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
            TVDePartidas.archivos = ["save.gci": Data("la de la tv".utf8)]
            let defaults = UserDefaults(suiteName: "sin-tv-\(UUID().uuidString)")!
            defaults.set("acordada-vieja", forKey: "OrbitalPartidas.pikmin")
            let sync = OrbitalPartidas([partida], defaults: defaults)
            sync.informa = false
            sync.raizCompartida = raiz
            var preguntas = 0
            sync.preguntar = { _, _, _ in preguntas += 1; return nil }
            // Orbital vio una de aquí un poco distinta (la app la cambió después de avisar): recién elegido.
            try Eleccion.dejar(Eleccion(cual: .tv, aqui: "la-que-vio-orbital", tv: PartidaHash.of(TVDePartidas.archivos)),
                               partida: "pikmin", raiz: raiz)
            TVDePartidas.apagada = true
            await sync.alAbrir(tv: TVDePartidas.tv())   // abre, la TV no contesta, se juega con la de aquí
            try Data("jugué aquí sin TV".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
            if saleBien { await sync.alSalir(tv: TVDePartidas.tv()) }
            TVDePartidas.apagada = false
            await sync.alAbrir(tv: TVDePartidas.tv())   // otra vez, a los 3 min
            XCTAssertEqual(try partida.read()["save.gci"], Data("jugué aquí sin TV".utf8),
                           "la de la TV no pisa lo jugado (saliendo bien: \(saleBien))")
            XCTAssertEqual(preguntas, 1, "cambiaron las dos: se pregunta")
        }
    }

    func testOrbitalKnowsWhenToAsk() {
        XCTAssertEqual(PartidaJunta.de(aqui: "a", acordada: "a", tv: "a"), .juntas)
        XCTAssertEqual(PartidaJunta.de(aqui: "b", acordada: "a", tv: "a"), .porMandar)
        XCTAssertEqual(PartidaJunta.de(aqui: "a", acordada: "a", tv: "c"), .porTraer)
        XCTAssertEqual(PartidaJunta.de(aqui: "b", acordada: "a", tv: "c"), .elegir, "las dos avanzaron sin juntarse")
        XCTAssertEqual(PartidaJunta.de(aqui: "", acordada: "", tv: "c"), .porTraer)
        XCTAssertEqual(PartidaJunta.de(aqui: "", acordada: "", tv: ""), .sinDatos)
    }

    func testOnlyWhatTheAppCanDoIsOffered() {
        var vieja = MotorInfo(version: "1", compilacion: "14", vence: nil)
        XCTAssertTrue(vieja.sabe("buzon"))
        XCTAssertFalse(vieja.sabe("eleccion"), "una app de antes no cumple lo que elijas en Orbital")
        MotorInfo.anunciar(motor: "dukex", raiz: raiz)
        XCTAssertTrue(MotorInfo.leer(motor: "dukex", raiz: raiz)?.sabe("eleccion") ?? false)
        vieja.puede = ["buzon"]
        XCTAssertFalse(vieja.sabe("carpeta"))
    }

    /// Elegiste en Orbital: la app lo hace al abrir sin volver a preguntar, y la otra queda guardada aparte.
    @MainActor func testTheAppDoesWhatYouChoseWithoutAsking() async throws {
        let root = raiz.deletingLastPathComponent().appendingPathComponent("app")
        let partida = Partida(id: "pikmin", root: root, folders: [.init(tv: "", here: "Card A")])
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Card A"), withIntermediateDirectories: true)
        try Data("avancé aquí".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
        TVDePartidas.archivos = ["save.gci": Data("avancé en la tv".utf8)]
        let defaults = UserDefaults(suiteName: "eleccion-\(UUID().uuidString)")!
        defaults.set("acordada-vieja", forKey: "OrbitalPartidas.pikmin")
        let sync = OrbitalPartidas([partida], defaults: defaults)
        sync.informa = false
        sync.raizCompartida = raiz
        var preguntado = false
        sync.preguntar = { _, _, _ in preguntado = true; return nil }
        let tv = TVDePartidas.tv()

        try Eleccion.dejar(Eleccion(cual: .tv, aqui: PartidaHash.of(try partida.read()), tv: PartidaHash.of(TVDePartidas.archivos)),
                           partida: "pikmin", raiz: raiz)
        await sync.alSalir(tv: tv)
        XCTAssertEqual(try partida.read()["save.gci"], Data("avancé aquí".utf8), "al salir no se pisa: el juego podría seguir abierto")
        XCTAssertNotNil(Eleccion.pendiente(partida: "pikmin", raiz: raiz))
        await sync.alAbrir(tv: tv)
        XCTAssertFalse(preguntado, "ya elegiste en Orbital")
        XCTAssertEqual(sync.ultimo["pikmin"], "elegiste la de la TV")
        XCTAssertEqual(try partida.read()["save.gci"], Data("avancé en la tv".utf8))
        XCTAssertNil(Eleccion.pendiente(partida: "pikmin", raiz: raiz), "se cumple una vez")

        // Ahora al revés: la de aquí va a la TV aunque la TV haya cambiado (la de la TV queda en sus anteriores).
        try Data("otra vez aquí".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
        TVDePartidas.archivos = ["save.gci": Data("otra vez en la tv".utf8)]
        try Eleccion.dejar(Eleccion(cual: .aqui, aqui: PartidaHash.of(try partida.read()), tv: PartidaHash.of(TVDePartidas.archivos)),
                           partida: "pikmin", raiz: raiz)
        await sync.alAbrir(tv: tv)
        XCTAssertEqual(sync.ultimo["pikmin"], "elegiste la de aquí")
        XCTAssertEqual(TVDePartidas.archivos["save.gci"], Data("otra vez aquí".utf8))
        XCTAssertTrue(TVDePartidas.forzada)
        XCTAssertFalse(preguntado)
    }

    /// Revisión del 1 dic: tras mandar la de aquí, Orbital debe saber que la TV ya la tiene. Si guardaba la huella de la
    /// TV de antes de mandar, al jugar otra vez sin TV pedía elegir entre dos partidas que no existían.
    @MainActor func testAfterSendingOrbitalKnowsTheTVHasIt() async throws {
        let root = raiz.deletingLastPathComponent().appendingPathComponent("app")
        let partida = Partida(id: "pikmin", root: root, folders: [.init(tv: "", here: "Card A")])
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Card A"), withIntermediateDirectories: true)
        TVDePartidas.archivos = ["save.gci": Data("juntas".utf8)]
        let defaults = UserDefaults(suiteName: "mandar-\(UUID().uuidString)")!
        defaults.set(PartidaHash.of(TVDePartidas.archivos), forKey: "OrbitalPartidas.pikmin")
        try Data("avancé aquí".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
        let sync = OrbitalPartidas([partida], defaults: defaults)
        sync.informa = false
        sync.raizCompartida = raiz
        await sync.alSalir(tv: TVDePartidas.tv())
        XCTAssertEqual(sync.ultimo["pikmin"], "mandada a la TV")
        let estado = try XCTUnwrap(sync.informado["pikmin"])
        XCTAssertEqual(estado.tv, estado.aqui, "la TV ya tiene la de aquí")
        // Luego juegas sin TV: solo cambió aquí, nada que elegir.
        try Data("más aquí, sin TV".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
        let despues = PartidaHash.of(try partida.read())
        XCTAssertEqual(PartidaJunta.de(aqui: despues, acordada: estado.acordada, tv: estado.tv ?? ""), .porMandar)
    }

    /// Revisión del 1 dic: la corrida de al abrir la app no escribe la partida de la TV encima de un juego que ya arrancó
    /// (`antesDeJugar` se rindió y el juego empezó con la de aquí).
    @MainActor func testTheTVSaveNeverLandsOnARunningGame() async throws {
        let root = raiz.deletingLastPathComponent().appendingPathComponent("app")
        let partida = Partida(id: "pikmin", root: root, folders: [.init(tv: "", here: "Card A")])
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Card A"), withIntermediateDirectories: true)
        try Data("la de aquí".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
        let defaults = UserDefaults(suiteName: "plazo-\(UUID().uuidString)")!
        defaults.set(PartidaHash.of(try partida.read()), forKey: "OrbitalPartidas.pikmin")
        TVDePartidas.archivos = ["save.gci": Data("la de la tv".utf8)]
        let sync = OrbitalPartidas([partida], defaults: defaults)
        sync.informa = false
        await sync.antesDeJugar(espera: .zero, tv: nil)   // se rindió: el juego arranca con la de aquí
        await sync.alAbrir(tv: TVDePartidas.tv())        // la corrida de `start`, que llega tarde
        XCTAssertEqual(try partida.read()["save.gci"], Data("la de aquí".utf8))
        XCTAssertEqual(sync.ultimo["pikmin"], "pendiente para la próxima vez que abras")
    }

    func testAPhotoSaysWhichGameItIsFrom() throws {
        XCTAssertTrue(FotoDePartida.guardar(Self.imagen(w: 64, h: 36, gris: 0.7), partida: "xbox-disco", motor: "dukex",
                                            juego: "battlefront2", raiz: raiz))
        let foto = try XCTUnwrap(FotoDePartida.leer(partida: "xbox-disco", raiz: raiz))
        XCTAssertTrue(foto.es(de: "battlefront2"))
        XCTAssertFalse(foto.es(de: "halo2"), "la del disco de Xbox no sale en la ficha de otro juego")
        XCTAssertTrue(FotoDePartida(motor: "icube").es(de: "pikmin"), "una partida de un solo juego")
    }

    func testTheTVHistoryIsRead() throws {
        let json = #"{"id":"pikmin","hash":"h","updated":1.5,"history":[{"name":"20261130-1-abc.zip","hash":"abc","saved":2.5}]}"#
        let info = try JSONDecoder().decode(TVPartida.self, from: Data(json.utf8))
        XCTAssertEqual(info.history, [TVPartida.Anterior(name: "20261130-1-abc.zip", hash: "abc", saved: 2.5)])
        XCTAssertNil(try JSONDecoder().decode(TVPartida.self, from: Data(#"{"hash":"h","updated":null}"#.utf8)).history, "una TV de antes")
    }

    /// Rondas 5 y 6: la TV aparta la de ahora al recibir otra; si luego vuelve a recibirla, la misma queda como «de ahora» y
    /// también entre las anteriores, en cualquier lugar de la lista (y más de una vez). Partidas (y «-demo-game-restore») usa
    /// `anteriores`: todas las demás, en el orden de la TV, sin la de ahora. Tomar «la primera» o quitar solo la primera no
    /// basta: la de ahora va en medio y la primera no es ella.
    func testTheEarlierSavesLeaveOutTheCurrentOne() throws {
        func anteriores(_ hash: String, _ historia: [String]) throws -> [String] {
            let lista = historia.enumerated().map { #"{"name":"\#($0.offset).zip","hash":"\#($0.element)","saved":\#(10 - $0.offset)}"# }
            let json = #"{"hash":"\#(hash)","updated":1,"history":[\#(lista.joined(separator: ","))]}"#
            return try JSONDecoder().decode(TVPartida.self, from: Data(json.utf8)).anteriores.map(\.hash)
        }
        XCTAssertEqual(try anteriores("ahora", ["c", "ahora", "b", "ahora", "a"]), ["c", "b", "a"], "en medio y repetida")
        XCTAssertEqual(try anteriores("ahora", ["ahora", "b"]), ["b"], "la primera es la de ahora")
        XCTAssertEqual(try anteriores("ahora", ["b", "a"]), ["b", "a"], "sin la de ahora, todas: no se quita la primera")
        XCTAssertEqual(try anteriores("ahora", ["ahora"]), [], "solo la de ahora: no hay anteriores")
        XCTAssertEqual(try JSONDecoder().decode(TVPartida.self, from: Data(#"{"hash":"h","updated":1}"#.utf8)).anteriores, [],
                       "una TV de antes, sin historia")
    }
}

/// Una TV de partidas en memoria (lo justo de orbital/api/saves.py).
final class TVDePartidas: URLProtocol {
    nonisolated(unsafe) static var archivos: [String: Data] = [:]
    nonisolated(unsafe) static var forzada = false
    /// La TV no contesta (apagada, fuera de casa).
    nonisolated(unsafe) static var apagada = false
    /// Las partidas de otros ids (las demás van en `archivos`).
    nonisolated(unsafe) static var otras: [String: [String: Data]] = [:]
    static func reset() { archivos = [:]; forzada = false; apagada = false; otras = [:] }

    static func tv() -> PartidasTV {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVDePartidas.self]
        return PartidasTV(link: TVLink(base: "http://tv.falsa", key: "k"), session: URLSession(configuration: config))
    }

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "tv.falsa" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        if Self.apagada { client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost)); return }
        let partes = url.path.split(separator: "/").map(String.init)   // api, saves, <id>[, bundle]
        let id = partes.count > 2 ? partes[2] : ""
        let deOtra = Self.otras[id] != nil
        var archivos: [String: Data] { deOtra ? Self.otras[id]! : Self.archivos }
        var status = 200, body = Data()
        if url.path.hasSuffix("/bundle"), request.httpMethod == "PUT" {
            let datos = request.httpBody ?? request.httpBodyStream.map(Self.leer) ?? Data()
            let nuevos = (try? StoredZip.read(datos)) ?? [:]
            if deOtra { Self.otras[id] = nuevos } else { Self.archivos = nuevos }
            Self.forzada = url.query?.contains("force=true") ?? false
            body = try! JSONSerialization.data(withJSONObject: ["hash": PartidaHash.of(nuevos)])
        } else if url.path.hasSuffix("/bundle") {
            body = StoredZip.make(archivos)
        } else {
            body = try! JSONSerialization.data(withJSONObject: ["hash": PartidaHash.of(archivos), "updated": 1.0])
        }
        if body.isEmpty { status = 500 }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!,
                            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    static func leer(_ stream: InputStream) -> Data {
        stream.open(); defer { stream.close() }
        var out = Data(), buf = [UInt8](repeating: 0, count: 65_536)
        while stream.hasBytesAvailable { let n = stream.read(&buf, maxLength: buf.count); if n <= 0 { break }; out.append(buf, count: n) }
        return out
    }
}
