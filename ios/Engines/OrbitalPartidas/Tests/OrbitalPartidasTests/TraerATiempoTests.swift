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
    private func sync(acordada: Data? = nil) -> OrbitalPartidas {
        let defaults = UserDefaults(suiteName: "traer-\(UUID().uuidString)")!
        defaults.set(PartidaHash.of([tvSave: acordada ?? deAqui]), forKey: "OrbitalPartidas.\(partida.id)")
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
