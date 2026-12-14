import Foundation
import XCTest
#if canImport(GameController)
import GameController
#endif
@testable import OrbitalPartidas

/// Lo que encontró la tercera revisión (14 dic 2026) de 3e118185b: el pedido que vencía, la pausa de qué juego, leer la
/// partida en el hilo principal, el latido, «llega la próxima vez», quién manda al salir y las fechas de la tarjeta.
@MainActor final class RevisionTerceraTests: XCTestCase {
    var raiz: URL!
    var root: URL!

    override func setUp() {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("tercera-\(UUID().uuidString)", isDirectory: true)
        raiz = base.appendingPathComponent("grupo/Juegos", isDirectory: true)
        root = base.appendingPathComponent("app", isDirectory: true)
        try? FileManager.default.createDirectory(at: root.appendingPathComponent("Card A"), withIntermediateDirectories: true)
        TVDePartidas.reset()
        Buzon.jugando(nil)
    }
    override func tearDown() {
        LatidoDeApp.parar()
        Buzon.jugando(nil)
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent())
        TVDePartidas.reset()
    }

    private func esperar(_ hasta: Duration = .seconds(3), _ listo: () -> Bool) async {
        let fin = ContinuousClock.now + hasta
        while !listo(), ContinuousClock.now < fin { try? await Task.sleep(for: .milliseconds(20)) }
    }

    private func sync(_ partidas: [Partida], acordadas: [String: String]) -> OrbitalPartidas {
        let defaults = UserDefaults(suiteName: "tercera-\(UUID().uuidString)")!
        for (id, hash) in acordadas { defaults.set(hash, forKey: "OrbitalPartidas.\(id)") }
        let sync = OrbitalPartidas(partidas, defaults: defaults)
        sync.informa = false
        sync.raizCompartida = raiz
        sync.avisar = { _, _ in }
        return sync
    }

    private func gci(_ id: String, _ texto: String) throws -> Partida {
        try Data(texto.utf8).write(to: root.appendingPathComponent("Card A/\(id).gci"))
        return Partida(id: id, root: root, folders: [.init(tv: "", here: "Card A")]) { $0.hasPrefix(id) }
    }

    /// Punto 2: el pedido de «Jugar» se vuelve a dejar en el reintento y en la reapertura del modo rápido, a veces más de
    /// 120 s después. Dejarlo otra vez lo hace de ahora: la app lo abre (antes lo tiraba por viejo y abría su lista).
    func testARequestLeftAgainLaterIsStillOpened() throws {
        let deJugar = PedidoDeJuego(juego: "halo2", abrir: "4D530064", nombre: "Halo 2", fecha: Date().addingTimeInterval(-150))
        try Buzon.dejar(deJugar, motor: "dukex", raiz: raiz)
        let tomado = Buzon.tomar(motor: "dukex", raiz: raiz)
        XCTAssertEqual(tomado?.juego, "halo2", "vuelto a dejar a los 150 s, todavía se abre")
        XCTAssertEqual(tomado?.abrir, "4D530064")
        // Cuarta revisión: tomarlo no es abrirlo. La app lo dice donde de verdad arranca el juego (`Buzon.jugando`).
        XCTAssertNil(Buzon.enCurso, "tomar el pedido no dice que el juego abrió")
        Buzon.jugando("halo2")
        XCTAssertEqual(DireccionDePausa.para(juego: Buzon.enCurso), "orbital-ios://pausa?juego=halo2")
        Buzon.jugando(nil)
        XCTAssertEqual(DireccionDePausa.para(juego: Buzon.enCurso), "orbital-ios://pausa", "cerrado el juego, la dirección sola")
    }

    /// Punto 5: la pausa dice de qué juego es; sin pedido, la dirección de siempre.
    func testThePauseAddressSaysWhichGame() throws {
        let con = try XCTUnwrap(URL(string: DireccionDePausa.para(juego: "halo2")))
        XCTAssertEqual(con.absoluteString, "orbital-ios://pausa?juego=halo2")
        XCTAssertEqual(DireccionDePausa.juego(de: con), "halo2")
        XCTAssertEqual(DireccionDePausa.para(juego: nil), "orbital-ios://pausa")
        XCTAssertNil(DireccionDePausa.juego(de: URL(string: "orbital-ios://pausa")!), "una app de antes: Orbital usa lo que recuerda")
        XCTAssertNil(DireccionDePausa.juego(de: URL(string: "orbital-ios://jugar?juego=x")!), "solo la dirección de la pausa")
    }

    /// Punto 3: sin elección esperando (casi siempre) no se lee la partida al abrir ni al salir; con una, sí.
    func testWithoutAChoiceThePartidaIsNotRead() async throws {
        final class Cuenta: @unchecked Sendable { private let l = NSLock(); private var n = 0
            func uno() { l.lock(); n += 1; l.unlock() }; var total: Int { l.lock(); defer { l.unlock() }; return n } }
        let lecturas = Cuenta()
        try Data("pesada".utf8).write(to: root.appendingPathComponent("Card A/pikmin.gci"))
        let partida = Partida(id: "pikmin", root: root, folders: [.init(tv: "", here: "Card A")]) { lecturas.uno(); return $0.hasPrefix("pikmin") }
        let sync = sync([partida], acordadas: [:])
        await sync.fijarElecciones(alAbrir: true)
        await sync.fijarElecciones(alAbrir: false)
        XCTAssertEqual(lecturas.total, 0, "sin elección, no se lee nada")
        try Eleccion.dejar(Eleccion(cual: .tv, aqui: "otra", tv: "x"), partida: "pikmin", raiz: raiz)
        await sync.fijarElecciones(alAbrir: false)
        XCTAssertGreaterThan(lecturas.total, 0, "con elección, sí")
        XCTAssertNil(Eleccion.pendiente(partida: "pikmin", raiz: raiz), "y la que ya no vale se borra")
    }

    /// Puntos 4 y 9: el latido de verdad, con su reloj y su paro: late aunque el hilo principal esté ocupado (arrancando el
    /// juego no es estar trabada) y deja de latir al pasar su tiempo.
    func testTheBeatRunsOnItsOwnAndStops() async throws {
        // Primero, sin que Orbital lo pida y antes de cualquier otro latido: no late ni escribe nada.
        LatidoDeApp.empezar(motor: "dukex", raiz: raiz, entorno: [:], cadaCuanto: 0.05, dura: 1.2)
        XCTAssertFalse(LatidoDeApp.latiendo, "sin que Orbital lo pida, no late")
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertNil(LatidoDeApp.ultimo(motor: "dukex", raiz: raiz), "ni escribe su archivo")
        LatidoDeApp.empezar(motor: "dukex", raiz: raiz, entorno: [LatidoDeApp.variable: "1"], cadaCuanto: 0.05, dura: 1.2)
        XCTAssertTrue(LatidoDeApp.latiendo)
        await esperar { LatidoDeApp.ultimo(motor: "dukex", raiz: raiz) != nil }
        let antes = try XCTUnwrap(LatidoDeApp.ultimo(motor: "dukex", raiz: raiz))
        Thread.sleep(forTimeInterval: 0.4)   // el hilo principal ocupado
        let durante = try XCTUnwrap(LatidoDeApp.ultimo(motor: "dukex", raiz: raiz))
        XCTAssertGreaterThan(durante.timeIntervalSince(antes), 0.2, "latió mientras el hilo principal estaba ocupado")
        await esperar(.seconds(3)) { !LatidoDeApp.latiendo }
        XCTAssertFalse(LatidoDeApp.latiendo, "se para solo al pasar `dura`")
        let ultimo = LatidoDeApp.ultimo(motor: "dukex", raiz: raiz)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(LatidoDeApp.ultimo(motor: "dukex", raiz: raiz), ultimo, "parado, ya no escribe")
    }

    /// Punto 9: `soltar` con un bloque de verdad, como lo guarda GameController (un bloque de Objective-C: el mismo objeto
    /// cada vez que se lee). Con un cierre de Swift guardado tal cual, cada lectura da otro objeto: por eso el botón falso
    /// guarda un bloque.
    func testLettingGoWithRealBlocks() {
        final class Boton: NSObject { @objc var pressedChangedHandler: (@convention(block) (AnyObject, Float, Bool) -> Void)? }
        let solo = Boton(), tapado = Boton()
        var llamados: [String] = []
        let previo: @convention(block) (AnyObject, Float, Bool) -> Void = { _, _, _ in llamados.append("el de antes") }
        var relevos = Relevos<Boton, @convention(block) (AnyObject, Float, Bool) -> Void>()
        for boton in [solo, tapado] {
            boton.pressedChangedHandler = previo
            let antes = boton.pressedChangedHandler
            boton.pressedChangedHandler = { b, v, a in antes?(b, v, a); llamados.append("el nuestro") }
            relevos.tomar(ObjectIdentifier(boton), boton: boton, previo: antes, nuestro: ManejadorDeBoton.actual(boton))
        }
        XCTAssertTrue(ManejadorDeBoton.actual(solo) === ManejadorDeBoton.actual(solo), "el mismo bloque en cada lectura")
        tapado.pressedChangedHandler = { _, _, _ in llamados.append("el del emulador") }   // llegó después del nuestro
        for (boton, devuelto) in relevos.soltar(actual: ManejadorDeBoton.actual) { boton.pressedChangedHandler = devuelto }
        solo.pressedChangedHandler?(solo, 1, true)
        tapado.pressedChangedHandler?(tapado, 1, true)
        XCTAssertEqual(llamados, ["el de antes", "el del emulador"], "al primero le vuelve el suyo; al otro no se le quita el del emulador")
    }

    #if canImport(GameController)
    /// Lo mismo con un botón de GameController de verdad (`GCController.withExtendedGamepad()`, también en la Mac): el
    /// manejador que se lee es el mismo objeto cada vez, y otro distinto en cuanto alguien pone el suyo. Sin un mando
    /// conectado: que con uno real (o `GCVirtualController`, solo en iPhone) se guarde igual es un supuesto.
    func testLettingGoWithAGameControllerButton() throws {
        let mando = GCController.withExtendedGamepad()
        let boton = try XCTUnwrap(mando.extendedGamepad?.buttonA)
        var llamados: [String] = []
        boton.pressedChangedHandler = { _, _, _ in llamados.append("el de antes") }
        let antes = boton.pressedChangedHandler
        boton.pressedChangedHandler = { b, v, a in antes?(b, v, a); llamados.append("el nuestro") }
        let nuestro = ManejadorDeBoton.actual(boton)
        XCTAssertNotNil(nuestro)
        XCTAssertTrue(ManejadorDeBoton.actual(boton) === nuestro, "el mismo objeto en cada lectura")
        var relevos = Relevos<GCControllerButtonInput, GCControllerButtonValueChangedHandler>()
        relevos.tomar(ObjectIdentifier(boton), boton: boton, previo: antes, nuestro: nuestro)
        let suelta = relevos.soltar(actual: ManejadorDeBoton.actual)
        XCTAssertEqual(suelta.count, 1, "sigue siendo el nuestro: se le regresa el de antes")
        for (b, previo) in suelta { b.pressedChangedHandler = previo }
        boton.pressedChangedHandler?(boton, 1, true)
        XCTAssertEqual(llamados, ["el de antes"])
        relevos.tomar(ObjectIdentifier(boton), boton: boton, previo: antes, nuestro: ManejadorDeBoton.actual(boton))
        boton.pressedChangedHandler = { _, _, _ in llamados.append("el del emulador") }
        XCTAssertTrue(relevos.soltar(actual: ManejadorDeBoton.actual).isEmpty, "uno que llegó después no se toca")
    }
    #endif

    /// Punto 6: «la de la TV» llegó tarde y luego jugaste: lo jugado no se pisa, al salir no se manda encima de la TV y al
    /// abrir se pregunta otra vez. Lo que se dice en pantalla es eso, no «llega la próxima vez».
    func testALateTVAnswerAndThenYouPlay() async throws {
        let partida = try gci("pikmin", "la de aquí")
        TVDePartidas.archivos = ["pikmin.gci": Data("la de la tv".utf8)]
        let sync = sync([partida], acordadas: ["pikmin": "acordada-vieja"])
        var detalle = ""
        sync.avisar = { _, d in detalle = d }
        sync.preguntar = { _, _, _ in sync.cerrarPlazo(); return true }
        await sync.alAbrir(tv: TVDePartidas.tv())
        XCTAssertEqual(detalle, Textos.tvLaProximaDetalle)
        XCTAssertTrue(detalle.contains("si juegas, se te pregunta otra vez") || detalle.contains("if you play, you'll be asked again"),
                      "dice lo que pasa si juegas")
        try Data("jugué aquí".utf8).write(to: root.appendingPathComponent("Card A/pikmin.gci"))   // jugaste
        await sync.alSalir(tv: TVDePartidas.tv(), espera: .seconds(1))
        XCTAssertNil(Eleccion.pendiente(partida: "pikmin", raiz: raiz), "lo jugado anula la elección")
        XCTAssertEqual(TVDePartidas.archivos["pikmin.gci"], Data("la de la tv".utf8), "no se manda encima de la TV")
        var preguntas = 0
        sync.plazo = nil
        sync.preguntar = { _, _, _ in preguntas += 1; return nil }
        await sync.alAbrir(tv: TVDePartidas.tv())
        XCTAssertEqual(preguntas, 1, "al abrir, se pregunta otra vez")
        XCTAssertEqual(try partida.read()["pikmin.gci"], Data("jugué aquí".utf8))
    }

    /// Cuarta revisión, punto 4: lo primero de `alSalir` es pedirle tiempo a iOS (antes de leer la partida y fijar la
    /// elección), y se suelta al final.
    func testLeavingAsksForTimeFirst() async throws {
        final class Bitacora: @unchecked Sendable { private let l = NSLock(); private var e: [String] = []
            func anota(_ x: String) { l.lock(); e.append(x); l.unlock() }; var todo: [String] { l.lock(); defer { l.unlock() }; return e } }
        let bitacora = Bitacora()
        try Data("de aquí".utf8).write(to: root.appendingPathComponent("Card A/pikmin.gci"))
        let partida = Partida(id: "pikmin", root: root, folders: [.init(tv: "", here: "Card A")]) { bitacora.anota("lee"); return $0.hasPrefix("pikmin") }
        let sync = sync([partida], acordadas: [:])
        try Eleccion.dejar(Eleccion(cual: .tv, aqui: "otra", tv: "x"), partida: "pikmin", raiz: raiz)   // así sí lee
        sync.pedirTiempo = { _ in bitacora.anota("pide"); return { bitacora.anota("suelta") } }
        TVDePartidas.apagada = true
        await sync.alSalir(tv: TVDePartidas.tv(), espera: .milliseconds(200))
        let e = bitacora.todo
        XCTAssertEqual(e.first, "pide", "el tiempo se pide antes de leer nada: \(e)")
        XCTAssertEqual(e.last, "suelta")
        XCTAssertTrue(e.contains("lee"))
    }

    /// Punto 7: al salir con la pregunta abierta, la vuelta de `alAbrir` se corta: no sigue con la siguiente partida (ni
    /// pregunta otra vez) y lo pendiente lo manda `alSalir`.
    func testLeavingCutsTheOpeningRound() async throws {
        let pikmin = try gci("pikmin", "la de aquí"), zelda = try gci("zelda", "avancé aquí"), mario = try gci("mario", "la de aquí")
        TVDePartidas.archivos = ["pikmin.gci": Data("la de la tv".utf8)]
        TVDePartidas.otras["zelda"] = ["zelda.gci": Data("la vieja".utf8)]
        TVDePartidas.otras["mario"] = ["mario.gci": Data("la de la tv".utf8)]
        let sync = sync([pikmin, zelda, mario], acordadas: ["pikmin": "vieja", "mario": "vieja",
                                                            "zelda": PartidaHash.of(["zelda.gci": Data("la vieja".utf8)])])
        var preguntas = 0
        sync.preguntar = { _, _, _ in preguntas += 1; return await Respuesta.conTope(.seconds(60)) { (_: UnaVez<Bool?>) in } }
        let abrir = Task { await sync.alAbrir(tv: TVDePartidas.tv()) }
        await esperar { sync.preguntando }
        await sync.alSalir(tv: TVDePartidas.tv(), espera: .seconds(3))
        await abrir.value
        XCTAssertEqual(preguntas, 1, "no se pregunta por Mario después de quitar la de Pikmin")
        XCTAssertEqual(TVDePartidas.otras["zelda"]?["zelda.gci"], Data("avancé aquí".utf8), "Zelda sí llegó a la TV")
        XCTAssertEqual(sync.quienMando["zelda"], false, "y la mandó `alSalir`, no la vuelta de abrir")
        XCTAssertFalse(sync.preguntando)
    }

    /// Punto 8: traer la de la TV fecha solo los archivos de esta partida: ni la carpeta de la tarjeta ni el juego de al
    /// lado. Y «cuándo jugaste» tampoco mira lo de otros juegos.
    func testOnlyThisGamesFilesGetTheTVDate() throws {
        let partida = try gci("pikmin", "de pikmin")
        let tarjeta = root.appendingPathComponent("Card A"), otro = tarjeta.appendingPathComponent("zelda.gci")
        try Data("de zelda".utf8).write(to: otro)
        let ayer = Date(timeIntervalSince1970: 1_800_000_000), deLaTV = Date(timeIntervalSince1970: 1_700_000_000)
        let fm = FileManager.default
        try fm.setAttributes([.modificationDate: ayer], ofItemAtPath: otro.path)
        try fm.setAttributes([.modificationDate: ayer], ofItemAtPath: tarjeta.path)
        partida.fechar(deLaTV)
        func fecha(_ url: URL) throws -> Date? { try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        XCTAssertEqual(try fecha(tarjeta.appendingPathComponent("pikmin.gci")), deLaTV)
        XCTAssertEqual(try fecha(otro), ayer, "el juego de al lado no cambia")
        XCTAssertEqual(try fecha(tarjeta), ayer, "la carpeta de la tarjeta no cambia")
        XCTAssertEqual(OrbitalPartidas.fecha(partida), deLaTV, "«cuándo jugaste» no mira la tarjeta ni a Zelda")
    }
}
