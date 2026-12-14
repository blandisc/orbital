import Foundation
import XCTest
@testable import OrbitalPartidas

/// Lo que encontró la segunda revisión (14 dic 2026) en la pregunta de qué partida, el botón de inicio y las fechas.
@MainActor final class RevisionCatorceDicTests: XCTestCase {
    var raiz: URL!
    var root: URL!

    override func setUp() {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("catorce-\(UUID().uuidString)", isDirectory: true)
        raiz = base.appendingPathComponent("grupo/Juegos", isDirectory: true)
        root = base.appendingPathComponent("app", isDirectory: true)
        TVDePartidas.reset()
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()); TVDePartidas.reset() }

    /// Una partida en la tarjeta A, con la de aquí y la de la TV distintas y la última acordada vieja (se pregunta).
    private func cambiaronLasDos(_ id: String = "pikmin") throws -> (Partida, OrbitalPartidas) {
        let partida = Partida(id: id, root: root, folders: [.init(tv: "", here: "Card A")]) { $0.hasPrefix(id) }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Card A"), withIntermediateDirectories: true)
        try Data("la de aquí".utf8).write(to: root.appendingPathComponent("Card A/\(id).gci"))
        TVDePartidas.archivos = ["\(id).gci": Data("la de la tv".utf8)]
        let defaults = UserDefaults(suiteName: "catorce-\(UUID().uuidString)")!
        defaults.set("acordada-vieja", forKey: "OrbitalPartidas.\(id)")
        let sync = OrbitalPartidas([partida], defaults: defaults)
        sync.informa = false
        sync.raizCompartida = raiz
        sync.avisar = { _, _ in }
        return (partida, sync)
    }

    private func esperar(_ hasta: Duration = .seconds(3), _ listo: () -> Bool) async {
        let fin = ContinuousClock.now + hasta
        while !listo(), ContinuousClock.now < fin { try? await Task.sleep(for: .milliseconds(20)) }
    }

    /// Punto 3: la pregunta que se vence no se queda en pantalla: se quita (y contestarla ya no haría nada).
    func testAQuestionThatExpiresLeavesTheScreen() async {
        var quitada = false
        let r: Bool? = await Respuesta.conTope(.milliseconds(100)) { caja in caja.alCortar = { quitada = true } }
        XCTAssertNil(r, "sin respuesta: pendiente")
        await esperar { quitada }
        XCTAssertTrue(quitada, "la alerta y su ventana se quitan al vencerse")
        var quitadaContestando = false
        let si: Bool? = await Respuesta.conTope(.milliseconds(200)) { caja in
            caja.alCortar = { quitadaContestando = true }
            caja.dar(true)
        }
        XCTAssertEqual(si, true)
        try? await Task.sleep(for: .milliseconds(400))
        XCTAssertFalse(quitadaContestando, "contestada, el tope ya no toca nada")
    }

    /// Punto 4: «la de la TV» que llega cuando el juego ya arrancó con la de aquí no se pierde ni se vuelve a preguntar: se
    /// guarda, se dice en pantalla y se trae la próxima vez que abres.
    func testALateTVAnswerIsKeptForNextTime() async throws {
        let (partida, sync) = try cambiaronLasDos()
        var avisos: [String] = []
        sync.avisar = { titulo, _ in avisos.append(titulo) }
        sync.preguntar = { _, _, _ in sync.cerrarPlazo(); return true }   // contestas con el juego ya corriendo
        await sync.alAbrir(tv: TVDePartidas.tv())
        XCTAssertEqual(try partida.read()["pikmin.gci"], Data("la de aquí".utf8), "no cae sobre el juego que ya corre")
        XCTAssertEqual(Eleccion.pendiente(partida: "pikmin", raiz: raiz)?.cual, .tv, "tu respuesta se guarda")
        XCTAssertEqual(sync.ultimo["pikmin"], OrbitalPartidas.tvLaProximaNota)
        XCTAssertEqual(avisos.count, 1, "y se dice en pantalla")
        // La próxima vez que abres (sin jugar entre medio): se trae sin preguntar.
        sync.plazo = nil
        var otraVez = false
        sync.preguntar = { _, _, _ in otraVez = true; return nil }
        await sync.alAbrir(tv: TVDePartidas.tv())
        XCTAssertFalse(otraVez, "no se vuelve a preguntar")
        XCTAssertEqual(try partida.read()["pikmin.gci"], Data("la de la tv".utf8))
    }

    /// Punto 5: cuando otro `start` la reemplaza, su pregunta se quita (antes salían dos, una encima de la otra).
    func testStoppingClosesTheQuestion() async throws {
        let (partida, sync) = try cambiaronLasDos()
        var quitada = false
        sync.preguntar = { _, _, _ in
            await Respuesta.conTope(.seconds(60)) { (caja: UnaVez<Bool?>) in caja.alCortar = { quitada = true } }
        }
        let inicio = ContinuousClock.now
        let abrir = Task { await sync.alAbrir(tv: TVDePartidas.tv()) }
        await esperar { sync.preguntando }
        XCTAssertTrue(sync.preguntando)
        sync.detener()
        await abrir.value
        XCTAssertLessThan(ContinuousClock.now - inicio, .seconds(5), "no se queda esperando la respuesta")
        await esperar { quitada }
        XCTAssertTrue(quitada, "la pregunta se fue de la pantalla")
        XCTAssertEqual(try partida.read()["pikmin.gci"], Data("la de aquí".utf8))
    }

    /// Punto 13: con la pregunta abierta, al salir se quita y lo demás sí se manda (antes se esperaba 8 s y no subía nada).
    func testLeavingWithTheQuestionOpenStillSends() async throws {
        let (pikmin, _) = try cambiaronLasDos("pikmin")
        let zelda = Partida(id: "zelda", root: root, folders: [.init(tv: "", here: "Card A")]) { $0.hasPrefix("zelda") }
        try Data("avancé aquí".utf8).write(to: root.appendingPathComponent("Card A/zelda.gci"))
        TVDePartidas.otras["zelda"] = ["zelda.gci": Data("la vieja".utf8)]
        let defaults = UserDefaults(suiteName: "salir-\(UUID().uuidString)")!
        defaults.set("acordada-vieja", forKey: "OrbitalPartidas.pikmin")
        defaults.set(PartidaHash.of(["zelda.gci": Data("la vieja".utf8)]), forKey: "OrbitalPartidas.zelda")
        let sync = OrbitalPartidas([pikmin, zelda], defaults: defaults)
        sync.informa = false
        sync.raizCompartida = raiz
        sync.preguntar = { _, _, _ in await Respuesta.conTope(.seconds(60)) { (_: UnaVez<Bool?>) in } }
        let abrir = Task { await sync.alAbrir(tv: TVDePartidas.tv()) }
        await esperar { sync.preguntando }
        await sync.alSalir(tv: TVDePartidas.tv(), espera: .seconds(2))
        XCTAssertEqual(TVDePartidas.otras["zelda"]?["zelda.gci"], Data("avancé aquí".utf8), "la otra partida sí llegó a la TV")
        XCTAssertFalse(sync.preguntando)
        XCTAssertEqual(try pikmin.read()["pikmin.gci"], Data("la de aquí".utf8))
        await abrir.value
    }

    /// Punto 15: traer la de la TV no cuenta como «jugaste ahora»: los archivos quedan con la fecha de la TV.
    func testTheTVSaveKeepsTheTVDate() async throws {
        let (partida, sync) = try cambiaronLasDos()
        sync.defaults.set(PartidaHash.of(try partida.read()), forKey: "OrbitalPartidas.pikmin")   // solo cambió la TV
        await sync.alAbrir(tv: TVDePartidas.tv())
        XCTAssertEqual(sync.ultimo["pikmin"], "traída de la TV")
        XCTAssertEqual(try partida.read()["pikmin.gci"], Data("la de la tv".utf8))
        XCTAssertEqual(OrbitalPartidas.fecha(partida), Date(timeIntervalSince1970: 1), "la fecha que da la TV (`updated`)")
    }

    /// Punto 16: si ya son la misma, o solo cambió la TV y se trajo, la elección de Orbital ya no dice nada y se borra.
    func testAChoiceIsDoneWhenThereIsNothingToChoose() async throws {
        let (partida, sync) = try cambiaronLasDos()
        let tv = PartidaHash.of(TVDePartidas.archivos), aqui = PartidaHash.of(try partida.read())
        sync.defaults.set(aqui, forKey: "OrbitalPartidas.pikmin")   // .traer
        try Eleccion.dejar(Eleccion(cual: .aqui, aqui: aqui, tv: tv), partida: "pikmin", raiz: raiz)
        await sync.alAbrir(tv: TVDePartidas.tv())
        XCTAssertEqual(sync.ultimo["pikmin"], "traída de la TV")
        XCTAssertNil(Eleccion.pendiente(partida: "pikmin", raiz: raiz), "traída: la elección se cumplió")
        try Eleccion.dejar(Eleccion(cual: .aqui, aqui: tv, tv: tv), partida: "pikmin", raiz: raiz)
        await sync.alAbrir(tv: TVDePartidas.tv())
        XCTAssertEqual(sync.ultimo["pikmin"], "al día")
        XCTAssertNil(Eleccion.pendiente(partida: "pikmin", raiz: raiz), "ya son la misma: se borra")
    }

    /// Puntos 6 y 17: un mando que a veces es de Xbox (el emulador pausa con su botón de inicio) y a veces MFi (es nuestro),
    /// abriendo y cerrando el juego dos veces, y uno de cada tipo a la vez: cada mando por su lado, en cada vuelta.
    func testTheWatcherTakesOnlyThePadsThatAreOurs() {
        let soloMFi: (String) -> Bool = { $0 == "MFi" }   // como `!InsideGame.deltaUsesHome` de Orbital
        let mando = ObjectIdentifier(NSObject.self), otro = ObjectIdentifier(NSString.self)
        for (vez, categoria) in ["Xbox One", "MFi", "Xbox One", "MFi"].enumerated() {
            var regla = ReglaDeInicio(toma: soloMFi)   // abrir el juego
            XCTAssertFalse(regla.vuelta([MandoVisto(id: mando, categoria: categoria, apretado: false)]))
            let cuenta = regla.vuelta([MandoVisto(id: mando, categoria: categoria, apretado: true)])
            XCTAssertEqual(cuenta, categoria == "MFi", "vez \(vez): \(categoria)")
            XCTAssertEqual(regla.cambio(mando, categoria: categoria, apretado: true), false, "un apretón cuenta una vez")
        }
        var mixtos = ReglaDeInicio(toma: soloMFi)
        let xbox = MandoVisto(id: mando, categoria: "Xbox One", apretado: true)
        XCTAssertFalse(mixtos.vuelta([xbox, MandoVisto(id: otro, categoria: "MFi", apretado: false)]),
                       "el de Xbox pausa en el emulador, no sale a Orbital")
        XCTAssertFalse(mixtos.cambio(mando, categoria: "Xbox One", apretado: true), "ni por su manejador")
        XCTAssertTrue(mixtos.vuelta([xbox, MandoVisto(id: otro, categoria: "MFi", apretado: true)]), "el MFi sí")
    }

    /// Punto 14: al soltar, a cada botón se le regresa su manejador solo si el de ahora sigue siendo el nuestro.
    func testLettingGoKeepsTheHandlerSomeoneElsePutLater() {
        final class Boton { var manejador: AnyObject? }
        let a = Boton(), b = Boton()
        let nuestroA = NSObject(), nuestroB = NSObject(), delEmulador = NSObject()
        var relevos = Relevos<Boton, String>()
        relevos.tomar(ObjectIdentifier(a), boton: a, previo: "el de antes de A", nuestro: nuestroA)
        relevos.tomar(ObjectIdentifier(b), boton: b, previo: "el de antes de B", nuestro: nuestroB)
        a.manejador = nuestroA
        b.manejador = delEmulador   // DeltaCore puso el suyo después del nuestro
        let regresar = relevos.soltar { $0.manejador }
        XCTAssertEqual(regresar.count, 1)
        XCTAssertTrue(regresar.first?.0 === a)
        XCTAssertEqual(regresar.first?.1, "el de antes de A")
        XCTAssertTrue(relevos.soltar { $0.manejador }.isEmpty, "una vez")
    }

    /// Punto 12: la ventana de la app que está al frente; nunca la de una pantalla externa.
    func testTheSceneIsTheAppOneInFront() {
        typealias E = (nombre: String, app: Bool, frente: Bool)
        let escenas: [E] = [("monitor", false, true), ("ventana de atrás", true, false), ("la de enfrente", true, true)]
        XCTAssertEqual(Escena.mejor(escenas, deLaApp: \.app, alFrente: \.frente)?.nombre, "la de enfrente")
        XCTAssertEqual(Escena.mejor(Array(escenas.prefix(2)), deLaApp: \.app, alFrente: \.frente)?.nombre, "ventana de atrás",
                       "al arrancar, ninguna al frente todavía: la de la app")
        XCTAssertNil(Escena.mejor([escenas[0]], deLaApp: \.app, alFrente: \.frente))
    }

    /// Punto 8: la app late solo si Orbital se lo pidió, y el motor lee lo que escribe (segundos desde 1970).
    func testTheAppBeatsOnlyWhenAsked() throws {
        XCTAssertFalse(LatidoDeApp.pedido([:]), "abierta a mano: no late")
        XCTAssertTrue(LatidoDeApp.pedido([LatidoDeApp.variable: "/x"]))
        let cuando = Date(timeIntervalSince1970: 1_800_000_000.25)
        LatidoDeApp.latir(motor: "dukex", raiz: raiz, ahora: cuando)
        let ruta = try XCTUnwrap(LatidoDeApp.ruta(motor: "dukex", raiz: raiz))
        let texto = try String(contentsOfFile: ruta, encoding: .utf8)
        XCTAssertEqual(Double(texto), cuando.timeIntervalSince1970, "lo que `Soltar.leerLatido` del motor entiende")
        XCTAssertEqual(LatidoDeApp.ultimo(motor: "dukex", raiz: raiz), cuando)
        XCTAssertTrue(MotorInfo.todo.contains("latido"), "Orbital solo lo pide a una app que sabe latir")
    }

    /// Lo mismo en todo el paquete (regla del repo): nadie elige la ventana con `connectedScenes…first`.
    func testNobodyPicksTheFirstSceneAnymore() throws {
        let fuentes = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/OrbitalPartidas")
        for archivo in try FileManager.default.contentsOfDirectory(atPath: fuentes.path) where archivo != "Escena.swift" {
            let texto = try String(contentsOf: fuentes.appendingPathComponent(archivo), encoding: .utf8)
            XCTAssertFalse(texto.contains("connectedScenes"), "\(archivo): usa `Escena.actual`")
        }
    }
}
