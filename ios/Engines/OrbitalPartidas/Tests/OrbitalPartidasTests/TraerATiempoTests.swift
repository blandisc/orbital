import Foundation
import XCTest
@testable import OrbitalPartidas

/// Kirby y la Amazing Mirror (14 dic 2026): la TV tenía la partida más nueva y el juego de adentro abría con la vieja del
/// iPhone. La causa: abrir esperaba a la TV solo lo que quedaba del telón (JR, 462bc3040), y la ficha ya se había gastado
/// casi todo preguntándole a la TV; la partida no alcanzaba a bajar y nada lo decía. Regla: si la TV contesta a tiempo que
/// tiene una más nueva, se espera a traerla (hasta `traer`); si aun así llega tarde, se dice.
@MainActor
final class TraerATiempoTests: XCTestCase {
    private var root: URL!
    private var partida: Partida!
    private var avisos: [String] = []
    private let tvSave = "Kirby & The Amazing Mirror (USA).sav"
    private let deLaTV = Data("partida de la TV, la mas nueva".utf8)
    private let deAqui = Data("partida vieja del iPhone".utf8)

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("traer-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let guardado = root.appendingPathComponent("Kirby & The Amazing Mirror (USA).sav")
        partida = Partida.junto(id: "gba-kirby-the-amazing-mirror-usa", guardado: guardado, enTV: tvSave)
        try deAqui.write(to: guardado)
        avisos = []
    }

    override func tearDown() async throws {
        TVFalsa.responder = { _ in (404, [:], Data()) }
        try? FileManager.default.removeItem(at: root)
    }

    /// Una TV que contesta la huella en `info` s y la partida en `bundle` s; `updated`: su reloj (para el desfase).
    private func tv(_ files: [String: Data], info: TimeInterval, bundle: TimeInterval, updated: Double = Date().timeIntervalSince1970) -> PartidasTV {
        let hash = PartidaHash.of(files)
        let zip = StoredZip.make(files)
        TVFalsa.responder = { req in
            if req.url?.path.hasSuffix("/bundle") == true, req.httpMethod == "GET" {
                Thread.sleep(forTimeInterval: bundle); return (200, ["Content-Type": "application/zip"], zip)
            }
            if req.httpMethod == "PUT" { return (200, ["Content-Type": "application/json"], Data(#"{"hash":"subida"}"#.utf8)) }
            Thread.sleep(forTimeInterval: info)
            return (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(hash)","updated":\#(updated)}"#.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        return PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
    }

    /// Lo que ya estaba de acuerdo con la TV la última vez: la del iPhone (así, si solo cambió la TV, toca traer).
    /// `defaults`: las de una sesión anterior (lo acordado se queda como ella lo dejó).
    private func sync(acordada: Data? = nil, defaults anteriores: UserDefaults? = nil) -> OrbitalPartidas {
        let defaults = anteriores ?? UserDefaults(suiteName: "traer-\(UUID().uuidString)")!
        if anteriores == nil {
            defaults.set(PartidaHash.of([tvSave: acordada ?? deAqui]), forKey: "OrbitalPartidas.\(partida.id)")
        }
        let sync = OrbitalPartidas([partida], defaults: defaults)
        sync.informa = false
        sync.avisar = { [weak self] titulo, _ in self?.avisos.append(titulo) }
        return sync
    }

    private var aqui: Data? { try? partida.read()[tvSave] }

    /// La TV contesta dentro del telón pero la partida tarda más que él: se espera a bajarla y el juego abre con la nueva.
    func testTheTVSaveThatAnswersInTimeIsBroughtEvenIfItDownloadsLate() async throws {
        let tv = tv([tvSave: deLaTV], info: 0.1, bundle: 1.2)
        let sync = sync()
        let antes = ContinuousClock.now
        await sync.antesDeJugar(espera: .milliseconds(400), traer: .seconds(4), tv: tv)
        XCTAssertEqual(aqui, deLaTV, "abre con la de la TV aunque bajarla tardó más que el telón")
        XCTAssertLessThan(ContinuousClock.now - antes, .seconds(3), "no espera de más: sale en cuanto la trajo")
        XCTAssertEqual(sync.ultimo[partida.id], "traída de la TV")
        XCTAssertTrue(avisos.isEmpty)
        sync.detener()
    }

    /// Sin prórroga (como antes de este arreglo) la misma TV llegaba tarde: así era el fallo de Kirby. Ahora además se dice.
    func testWithoutExtraTimeTheLateTVSaveIsToldNotSilent() async throws {
        let tv = tv([tvSave: deLaTV], info: 0.1, bundle: 1.2)
        let sync = sync()
        await sync.antesDeJugar(espera: .milliseconds(400), tv: tv)
        XCTAssertEqual(aqui, deAqui, "pasado el plazo el juego ya pudo abrir: no se escribe encima")
        try await Task.sleep(for: .seconds(1.5))   // la bajada termina tarde
        XCTAssertEqual(aqui, deAqui)
        XCTAssertEqual(avisos, [Textos.tvTarde], "llegó tarde y se dice, no queda callado")
        sync.detener()
    }

    /// Más allá de la prórroga (la TV tarda más de 8 s en bajarla): se juega con la del iPhone, nada se pisa y se dice.
    func testPastTheExtraTimeItPlaysThePhoneOneAndSaysSo() async throws {
        let tv = tv([tvSave: deLaTV], info: 0.1, bundle: 1.5)
        let sync = sync()
        let antes = ContinuousClock.now
        await sync.antesDeJugar(espera: .milliseconds(300), traer: .milliseconds(800), tv: tv)
        XCTAssertLessThan(ContinuousClock.now - antes, .milliseconds(1400), "no espera más que la prórroga")
        XCTAssertEqual(aqui, deAqui)
        try await Task.sleep(for: .seconds(1.2))
        XCTAssertEqual(aqui, deAqui, "lo que bajó tarde no cae encima del juego abierto")
        XCTAssertEqual(avisos, [Textos.tvTarde])
        sync.detener()
    }

    /// Si la TV contesta después de la espera corta, no se alarga nada (con la TV lenta o fuera de casa se abre como JR).
    func testATVThatAnswersAfterTheWaitDoesNotHoldTheGame() async throws {
        let tv = tv([tvSave: deLaTV], info: 0.8, bundle: 0.1)
        let sync = sync()
        let antes = ContinuousClock.now
        await sync.antesDeJugar(espera: .milliseconds(300), traer: .seconds(4), tv: tv)
        XCTAssertLessThan(ContinuousClock.now - antes, .milliseconds(700))
        XCTAssertEqual(aqui, deAqui)
        sync.detener()
    }

    /// Cerrar el telón a media prórroga corta la espera y no avisa nada.
    func testClosingTheCurtainDuringTheExtraTimeStopsQuietly() async throws {
        let tv = tv([tvSave: deLaTV], info: 0.1, bundle: 1.0)
        let sync = sync()
        let espera = Task { @MainActor in await sync.antesDeJugar(espera: .milliseconds(300), traer: .seconds(4), tv: tv) }
        try await Task.sleep(for: .milliseconds(500))
        sync.detener()
        await espera.value
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(aqui, deAqui)
        XCTAssertTrue(avisos.isEmpty, "cerraste tú: no es «llegó tarde»")
    }

    /// Los relojes no deciden: con la TV 10 minutos adelante o atrás sale la misma (la que dicen las huellas).
    func testClockSkewDoesNotChangeWhichSaveWins() async throws {
        for desfase in [-600.0, 600.0] {
            try deAqui.write(to: root.appendingPathComponent("Kirby & The Amazing Mirror (USA).sav"))
            let tv = tv([tvSave: deLaTV], info: 0.05, bundle: 0.05, updated: Date().timeIntervalSince1970 + desfase)
            let sync = sync()
            await sync.antesDeJugar(espera: .seconds(2), traer: .seconds(4), tv: tv)
            XCTAssertEqual(aqui, deLaTV, "con la TV \(desfase) s desfasada")
            sync.detener()
        }
    }

    /// Revisión del 14 dic 2026 (el mismo camino que Kirby): sin partida aquí y lo acordado igual a lo de la TV (borraste el
    /// juego y lo volviste a bajar). La de la TV llega tarde, el juego abre en blanco, juegas y guardas: al salir no se manda
    /// callado encima de la buena; se pregunta al abrir y no hay ningún PUT.
    func testOpeningBlankWithALateTVSaveAsksInsteadOfSendingOnExit() async throws {
        try await abrirEnBlancoSinLaDeLaTV(bundle: 1.2, falla: false, aviso: Textos.tvTarde)
    }

    /// Igual, si bajarla falla después de `info` (se cortó la red): se dice y al salir tampoco se manda.
    func testOpeningBlankWhenTheDownloadFailsAsksInsteadOfSendingOnExit() async throws {
        try await abrirEnBlancoSinLaDeLaTV(bundle: 0.05, falla: true, aviso: Textos.tvNoLlego)
    }

    /// Revisión de ace35574f: cierras el telón y vuelves a entrar. La sesión nueva acuerda con la TV a tiempo; la bajada tardía
    /// de la vieja no borra lo que acordó la nueva (si no, al abrir se preguntaba aunque la del iPhone era la buena).
    func testALateOldSessionDoesNotForgetWhatTheNewOneAgreed() async throws {
        try FileManager.default.removeItem(at: root.appendingPathComponent("Kirby & The Amazing Mirror (USA).sav"))
        let files = [tvSave: deLaTV]
        let hash = PartidaHash.of(files), zip = StoredZip.make(files)
        let bajadas = Contador()
        TVFalsa.responder = { req in
            if req.url?.path.hasSuffix("/bundle") == true {
                return (200, ["Content-Type": "application/zip"], zip)
            }
            if req.httpMethod == "PUT" { return (200, [:], Data(#"{"hash":"subida"}"#.utf8)) }
            return (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(hash)","updated":1}"#.utf8))
        }
        TVFalsa.demora = { req in   // la bajada de la sesión vieja tarda
            guard req.url?.path.hasSuffix("/bundle") == true else { return 0 }
            bajadas.sumar()
            return bajadas.valor == 1 ? 1.5 : 0
        }
        defer { TVFalsa.demora = { _ in 0 } }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        // Cada sesión con su conexión: la bajada lenta de la vieja no detiene a la nueva.
        func tv() -> PartidasTV { PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config)) }
        let defaults = UserDefaults(suiteName: "traer-\(UUID().uuidString)")!
        defaults.set(hash, forKey: "OrbitalPartidas.\(partida.id)")
        let vieja = sync(defaults: defaults)
        let laVieja = Task { @MainActor in await vieja.antesDeJugar(espera: .milliseconds(200), traer: .milliseconds(400), tv: tv()) }
        try await Task.sleep(for: .milliseconds(500))   // el juego ya abrió; cierras y vuelves a entrar
        let nueva = sync(defaults: defaults)
        await nueva.antesDeJugar(espera: .seconds(2), traer: .seconds(4), tv: tv())
        XCTAssertEqual(aqui, deLaTV, "la nueva la trajo a tiempo")
        await laVieja.value
        try await Task.sleep(for: .seconds(1.3))   // la bajada de la vieja termina tarde
        XCTAssertNil(vieja.ultimo[partida.id], "la vieja llegó tarde pero no pisa la nota de la nueva (ronda 4)")
        XCTAssertNil(vieja.informado[partida.id], "ni su estado")
        XCTAssertFalse(avisos.contains(Textos.tvTarde), "pero no se dice «juegas la del iPhone»: la nueva ya la trajo (ronda 3)")
        XCTAssertEqual(defaults.string(forKey: "OrbitalPartidas.\(partida.id)"), hash, "lo que acordó la nueva sigue ahí")
        vieja.detener(); nueva.detener()
    }

    /// Ronda 3, H1: abre en blanco con la bajada lenta, juegas, sales (la pantalla detiene la sesión) y la bajada llega con
    /// la sesión ya detenida. Al abrir otra vez no se manda lo jugado desde cero encima de la buena: se pregunta.
    func testABlankOpenWhoseSessionWasStoppedStillAsks() async throws {
        let guardado = root.appendingPathComponent("Kirby & The Amazing Mirror (USA).sav")
        try FileManager.default.removeItem(at: guardado)
        let files = [tvSave: deLaTV]
        let hash = PartidaHash.of(files), zip = StoredZip.make(files)
        let puts = Contador()
        TVFalsa.responder = { req in
            if req.httpMethod == "PUT" { puts.sumar(); return (200, [:], Data(#"{"hash":"subida"}"#.utf8)) }
            if req.url?.path.hasSuffix("/bundle") == true { return (200, ["Content-Type": "application/zip"], zip) }
            return (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(hash)","updated":1}"#.utf8))
        }
        TVFalsa.demora = { req in req.url?.path.hasSuffix("/bundle") == true ? 1.0 : 0 }
        defer { TVFalsa.demora = { _ in 0 } }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        let tv = PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
        let defaults = UserDefaults(suiteName: "traer-\(UUID().uuidString)")!
        defaults.set(hash, forKey: "OrbitalPartidas.\(partida.id)")   // lo acordado es la de la TV
        let a = sync(defaults: defaults)
        await a.antesDeJugar(espera: .milliseconds(200), traer: .milliseconds(400), tv: tv)
        try Data("jugaste desde cero".utf8).write(to: guardado)
        await a.alSalir(tv: tv, espera: .milliseconds(100))
        a.detener()
        try await Task.sleep(for: .seconds(1))   // la bajada llega con la sesión detenida
        var preguntas = 0
        let b = sync(defaults: defaults)
        b.preguntar = { _, _, _ in preguntas += 1; return nil }
        await b.alAbrir(tv: tv)
        XCTAssertEqual(puts.valor, 0, "lo jugado desde cero no sube encima de la buena")
        XCTAssertEqual(preguntas, 1, "se pregunta cuál seguir")
        b.detener()
    }

    /// Ronda 4: abre en blanco sin TV (o con la TV ocupada): `alAbrir` sale antes de juntar. Juegas, la TV vuelve, y al salir
    /// lo jugado desde cero no sube encima de la buena.
    func testABlankOpenWithTheTVDisconnectedDoesNotSendOnExit() async throws {
        let guardado = root.appendingPathComponent("Kirby & The Amazing Mirror (USA).sav")
        try FileManager.default.removeItem(at: guardado)
        let hash = PartidaHash.of([tvSave: deLaTV])
        let puts = Contador()
        TVFalsa.responder = { req in
            if req.httpMethod == "PUT" { puts.sumar(); return (200, [:], Data(#"{"hash":"subida"}"#.utf8)) }
            return (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(hash)","updated":1}"#.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        let tv = PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
        let defaults = UserDefaults(suiteName: "traer-\(UUID().uuidString)")!
        defaults.set(hash, forKey: "OrbitalPartidas.\(partida.id)")
        let s = sync(defaults: defaults)
        await s.alAbrir(tv: nil)
        try Data("jugaste sin TV".utf8).write(to: guardado)
        await s.alSalir(tv: tv, espera: .seconds(2))
        XCTAssertEqual(puts.valor, 0, "no se manda encima de la de la TV")
        s.detener()
    }

    /// Ronda 3, M1: abre en blanco y la TV no contesta (`info` falla). Juegas; al salir, con la TV de vuelta, no se manda
    /// encima: se pregunta al abrir.
    func testABlankOpenWithoutTVDoesNotSendOnExit() async throws {
        let guardado = root.appendingPathComponent("Kirby & The Amazing Mirror (USA).sav")
        try FileManager.default.removeItem(at: guardado)
        let files = [tvSave: deLaTV]
        let hash = PartidaHash.of(files)
        let puts = Contador()
        var contesta = false
        TVFalsa.responder = { req in
            guard contesta else { return (-1004, [:], Data()) }   // la TV apagada
            if req.httpMethod == "PUT" { puts.sumar(); return (200, [:], Data(#"{"hash":"subida"}"#.utf8)) }
            return (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(hash)","updated":1}"#.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        let tv = PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
        let defaults = UserDefaults(suiteName: "traer-\(UUID().uuidString)")!
        defaults.set(hash, forKey: "OrbitalPartidas.\(partida.id)")
        let s = sync(defaults: defaults)
        await s.antesDeJugar(espera: .milliseconds(300), tv: tv)
        try Data("jugaste sin TV".utf8).write(to: guardado)
        contesta = true
        await s.alSalir(tv: tv, espera: .seconds(2))
        XCTAssertEqual(puts.valor, 0, "no se manda encima de la de la TV")
        s.detener()
    }

    private func abrirEnBlancoSinLaDeLaTV(bundle: TimeInterval, falla: Bool, aviso: String) async throws {
        let guardado = root.appendingPathComponent("Kirby & The Amazing Mirror (USA).sav")
        try FileManager.default.removeItem(at: guardado)   // borraste el juego: aquí no hay partida
        let files = [tvSave: deLaTV]
        let hash = PartidaHash.of(files), zip = StoredZip.make(files)
        let puts = Contador()
        TVFalsa.responder = { req in
            if req.httpMethod == "PUT" { puts.sumar(); return (200, [:], Data(#"{"hash":"subida"}"#.utf8)) }
            if req.url?.path.hasSuffix("/bundle") == true {
                Thread.sleep(forTimeInterval: bundle)
                return falla ? (500, [:], Data()) : (200, ["Content-Type": "application/zip"], zip)
            }
            return (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(hash)","updated":1}"#.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        let tv = PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
        let defaults = UserDefaults(suiteName: "traer-\(UUID().uuidString)")!
        defaults.set(hash, forKey: "OrbitalPartidas.\(partida.id)")   // lo acordado es la de la TV
        let sync = sync(defaults: defaults)
        var preguntas = 0
        sync.preguntar = { _, _, _ in preguntas += 1; return nil }
        await sync.antesDeJugar(espera: .milliseconds(300), traer: .milliseconds(600), tv: tv)
        try await Task.sleep(for: .seconds(1.2))   // la bajada termina (tarde o con error)
        XCTAssertNil(aqui, "abrió sin partida: la de la TV no llegó")
        XCTAssertEqual(avisos, [aviso], "se dice que no llegó")
        try Data("jugaste y guardaste en blanco".utf8).write(to: guardado)
        await sync.alSalir(tv: tv, espera: .seconds(2))
        XCTAssertEqual(puts.valor, 0, "al salir no se manda encima de la buena de la TV")
        XCTAssertEqual(preguntas, 0, "al salir no se pregunta (el juego pudo seguir abierto): queda para abrir")
        sync.detener()
        let otra = self.sync(defaults: defaults)   // la próxima vez que abres
        otra.preguntar = { _, _, _ in preguntas += 1; return nil }
        await otra.alAbrir(tv: tv)
        XCTAssertEqual(preguntas, 1, "al abrir otra vez se pregunta cuál seguir")
        XCTAssertEqual(puts.valor, 0)
        otra.detener()
    }

    /// El iPhone tiene una más nueva (solo cambió aquí): al abrir no se pisa con la de la TV; se manda.
    func testANewerPhoneSaveIsNotOverwritten() async throws {
        let nueva = Data("jugue en el iPhone".utf8)
        try nueva.write(to: root.appendingPathComponent("Kirby & The Amazing Mirror (USA).sav"))
        let tv = tv([tvSave: deAqui], info: 0.05, bundle: 0.05)   // la TV sigue en la que acordaron
        let sync = sync(acordada: deAqui)
        await sync.antesDeJugar(espera: .seconds(2), traer: .seconds(4), tv: tv)
        XCTAssertEqual(aqui, nueva)
        XCTAssertEqual(sync.ultimo[partida.id], "mandada a la TV")
        sync.detener()
    }
}
