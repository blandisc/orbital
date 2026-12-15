import Foundation
import XCTest
@testable import OrbitalPartidas

/// «Traer una partida de otra app» (14 dic 2026): la de fuera queda aquí y en la TV, y ninguna de antes se pierde.
@MainActor
final class ImportarTests: XCTestCase {
    private var root: URL!
    private var partida: Partida!
    private let nombre = "Kirby & The Amazing Mirror (USA).sav"
    private let deDelta = Data(repeating: 0x42, count: 8 * 1024)
    private let deAqui = Data(repeating: 0x11, count: 8 * 1024)
    private let deLaTV = Data(repeating: 0x22, count: 8 * 1024)
    private var subidas: [(force: Bool, datos: Data)] = []
    private let candado = NSLock()

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("importar-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("juego"), withIntermediateDirectories: true)
        partida = Partida.junto(id: "gba-kirby", guardado: root.appendingPathComponent("juego/\(nombre)"), enTV: nombre)
        subidas = []
    }

    override func tearDown() async throws {
        TVFalsa.responder = { _ in (404, [:], Data()) }
        try? FileManager.default.removeItem(at: root)
    }

    /// Una TV que tiene `actual` y anota cada subida (la última subida pasa a ser la de ahora).
    private func tv(actual: Data) -> PartidasTV {
        var ahora = [nombre: actual]
        TVFalsa.responder = { [self] req in
            if req.httpMethod == "PUT" {
                let cuerpo = req.httpBodyStream.map(Self.leer) ?? req.httpBody ?? Data()
                let archivos = (try? StoredZip.read(cuerpo)) ?? [:]
                candado.withLock {
                    subidas.append((req.url?.query?.contains("force=true") == true, archivos[nombre] ?? Data()))
                    ahora = archivos
                }
                return (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(PartidaHash.of(archivos))"}"#.utf8))
            }
            let hash = candado.withLock { PartidaHash.of(ahora) }
            return (200, ["Content-Type": "application/json"], Data(#"{"hash":"\#(hash)","updated":1}"#.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        return PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
    }

    private static func leer(_ stream: InputStream) -> Data {
        stream.open(); defer { stream.close() }
        var out = Data(), buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; out.append(buffer, count: n) }
        return out
    }

    private func importar(tv: PartidasTV?) async throws -> PartidaImportada {
        try await OrbitalPartidas.importar(deDelta, en: partida, fecha: Date(timeIntervalSince1970: 1_800_000_000), tv: tv,
                                           defaults: UserDefaults(suiteName: "importar-\(UUID().uuidString)")!,
                                           respaldos: root.appendingPathComponent("respaldos"), informa: false)
    }

    /// Queda aquí, con la fecha del archivo, y sube a la TV como la más reciente.
    func testTheImportedSaveIsPutHereAndGoesUpToTheTV() async throws {
        let resultado = try await importar(tv: tv(actual: deLaTV))
        XCTAssertEqual(resultado, .enLaTV)
        XCTAssertEqual(try partida.read()[nombre], deDelta)
        XCTAssertEqual(subidas.last?.datos, deDelta)
        XCTAssertEqual(subidas.last?.force, true)
        let fecha = try FileManager.default.attributesOfItem(atPath: root.appendingPathComponent("juego/\(nombre)").path)[.modificationDate] as? Date
        XCTAssertEqual(fecha?.timeIntervalSince1970 ?? 0, 1_800_000_000, accuracy: 1)
    }

    /// La de aquí de antes no se pierde: queda respaldada en el iPhone y, como la TV no la tenía, sube primero (así la TV la
    /// guarda entre sus anteriores y se puede regresar a ella).
    func testThePreviousSaveIsKept() async throws {
        try deAqui.write(to: root.appendingPathComponent("juego/\(nombre)"))
        _ = try await importar(tv: tv(actual: deLaTV))
        XCTAssertEqual(subidas.map(\.datos), [deAqui, deDelta], "primero la de antes, luego la nueva")
        let copias = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("respaldos/OrbitalPartidas/gba-kirby").path)
        XCTAssertEqual(copias.count, 1, "la de aquí de antes queda respaldada en el iPhone")
    }

    /// Si la de aquí ya era la de la TV, no sube dos veces.
    func testTheSameOldSaveIsNotSentTwice() async throws {
        try deAqui.write(to: root.appendingPathComponent("juego/\(nombre)"))
        _ = try await importar(tv: tv(actual: deAqui))
        XCTAssertEqual(subidas.map(\.datos), [deDelta])
    }

    /// Traer otra vez la que la TV ya tiene no sube nada (en el Duo, 14 dic 2026: quedaba repetida entre las anteriores).
    func testTheSaveTheTVAlreadyHasIsNotSentAgain() async throws {
        try deDelta.write(to: root.appendingPathComponent("juego/\(nombre)"))
        let resultado = try await importar(tv: tv(actual: deDelta))
        XCTAssertEqual(resultado, .enLaTV)
        XCTAssertTrue(subidas.isEmpty, "ni la de antes ni la nueva: ya están en la TV")
    }

    /// Ronda 3, M2: la TV ya tiene la que llega pero la del iPhone era otra: la del iPhone sube primero (queda entre las
    /// anteriores de la TV) y luego la que llega vuelve a ser la de ahora.
    func testAnOlderDifferentPhoneSaveIsKeptEvenIfTheTVHasTheNewOne() async throws {
        try deAqui.write(to: root.appendingPathComponent("juego/\(nombre)"))
        _ = try await importar(tv: tv(actual: deDelta))
        XCTAssertEqual(subidas.map(\.datos), [deAqui, deDelta], "la de antes no se pierde")
    }

    /// Ronda 4 (y 5 y 6, que pidieron que dijera lo que cuida y que fallara sin el arreglo): la del iPhone de antes en blanco
    /// (Kirby) nunca sube, aunque la TV tenga otra: no hay nada que cuidar. Solo sube la que llega. `subir` ya rechaza una
    /// en blanco sin llegar a la TV, así que mirar los PUT no basta: se cuentan los intentos (`PartidasTV.intentos`), y sin
    /// el arreglo de la ronda 4 (`!PartidaHash.enBlanco(antes)` en `importar`) aquí sale uno en blanco.
    func testABlankEarlierSaveIsNeverUploaded() async throws {
        for blanco in [Data(count: 8 * 1024), Data(repeating: 0xFF, count: 32 * 1024)] {
            PartidasTV.intentos.vaciar(); subidas = []
            try blanco.write(to: root.appendingPathComponent("juego/\(nombre)"))
            _ = try await importar(tv: tv(actual: deAqui))
            XCTAssertEqual(PartidasTV.intentos.de(partida.id), [false], "un solo intento, el de la que llega; ninguno en blanco")
            XCTAssertEqual(subidas.map(\.datos), [deDelta], "solo la que llega")
        }
        PartidasTV.intentos.vaciar()
    }

    /// Ronda 3, M2: si no hay nada que subir, se acuerda con la cuenta (como al mandarla), no escribiendo a un lado.
    func testAgreeingWithoutUploadingCounts() async throws {
        try deDelta.write(to: root.appendingPathComponent("juego/\(nombre)"))
        let antes = OrbitalPartidas.acuerdos[partida.id] ?? 0
        _ = try await importar(tv: tv(actual: deDelta))
        XCTAssertEqual(OrbitalPartidas.acuerdos[partida.id] ?? 0, antes + 1)
    }

    /// Sin TV queda aquí y sube sola la próxima vez.
    func testWithoutTVItStaysHere() async throws {
        let resultado = try await importar(tv: nil)
        XCTAssertEqual(resultado, .soloAqui)
        XCTAssertEqual(try partida.read()[nombre], deDelta)
    }
}
