import Foundation
import XCTest
@testable import OrbitalPartidas

/// Kirby (2–12 dic 2026, de los respaldos de la TV): una partida en blanco de 32 KB (todo 0x00/0xFF) pisó la de la TV. El
/// juego de adentro abrió sin esperar la de la TV, el núcleo creó una en blanco y al salir `.mandar` la subió. Regla: una
/// partida en blanco nunca viaja encima de una con datos, ni con `force`.
@MainActor
final class EnBlancoTests: XCTestCase {
    private var root: URL!
    private var partida: Partida!
    private let nombre = "Kirby & The Amazing Mirror (USA).sav"
    private let enBlanco = Data(repeating: 0xFF, count: 32 * 1024)
    private var conDatos: Data { var d = Data(repeating: 0, count: 8 * 1024); d[3] = 0x4B; return d }
    private var contador = Contador()
    private var puts: Int { contador.valor }

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("blanco-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        partida = Partida.junto(id: "gba-kirby", guardado: root.appendingPathComponent(nombre), enTV: nombre)
        contador = Contador()
    }

    override func tearDown() async throws {
        TVFalsa.responder = { _ in (404, [:], Data()) }
        try? FileManager.default.removeItem(at: root)
    }

    private func tv(_ tiene: Data, blank: Bool = false) -> PartidasTV {
        let files = [nombre: tiene]
        let contador = contador
        TVFalsa.responder = { req in
            if req.httpMethod == "PUT" { contador.sumar(); return (200, [:], Data(#"{"hash":"x"}"#.utf8)) }
            if req.url?.path.hasSuffix("/bundle") == true { return (200, [:], StoredZip.make(files)) }
            return (200, [:], Data(#"{"hash":"\#(PartidaHash.of(files))","updated":1,"blank":\#(blank)}"#.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        return PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
    }

    private func sync(acordada: Data) -> OrbitalPartidas {
        let defaults = UserDefaults(suiteName: "blanco-\(UUID().uuidString)")!
        defaults.set(PartidaHash.of([nombre: acordada]), forKey: "OrbitalPartidas.\(partida.id)")
        let s = OrbitalPartidas([partida], defaults: defaults)
        s.informa = false
        s.avisar = { _, _ in }
        return s
    }

    func testBlankIsBlank() {
        XCTAssertTrue(PartidaHash.enBlanco([nombre: enBlanco]))
        XCTAssertTrue(PartidaHash.enBlanco([nombre: Data(count: 512)]))
        XCTAssertFalse(PartidaHash.enBlanco([nombre: conDatos]))
        XCTAssertFalse(PartidaHash.enBlanco([:]), "sin archivos no es «en blanco»: no hay partida")
    }

    /// Como la TV (`orbital/saves.py › is_blank`, bc4a55c3): 0x00 y 0xFF mezclados también es en blanco, y el reloj del
    /// cartucho al final (16 bytes en GBA, 44 o 48 en GB/GBC) no cuenta. Con un byte de avance antes del reloj, ya no.
    func testAMixOfZerosAndFFsIsBlankLikeTheTV() {
        var mezcla = Data(repeating: 0xFF, count: 32 * 1024)
        mezcla.replaceSubrange(0..<4096, with: Data(count: 4096))
        XCTAssertTrue(PartidaHash.enBlanco([nombre: mezcla]), "la mezcla de 0x00 y 0xFF")
    }

    func testABlankSaveWithTheCartridgeClockIsStillBlank() {
        let reloj = Data((1...16).map { UInt8($0) })   // la hora de Pokémon en GBA
        XCTAssertTrue(PartidaHash.enBlanco([nombre: Data(repeating: 0xFF, count: 128 * 1024) + reloj]), "GBA con reloj")
        XCTAssertTrue(PartidaHash.enBlanco([nombre: Data(count: 32 * 1024) + Data(repeating: 7, count: 44)]), "GB/GBC, 44")
        XCTAssertTrue(PartidaHash.enBlanco([nombre: Data(count: 8 * 1024) + Data(repeating: 7, count: 48)]), "GB/GBC, 48")
        var conAvance = Data(repeating: 0xFF, count: 128 * 1024)
        conAvance[conAvance.count - 1] = 0x4B   // un byte de avance justo antes del reloj
        XCTAssertFalse(PartidaHash.enBlanco([nombre: conAvance + reloj]), "con un byte de avance antes del reloj no está en blanco")
        XCTAssertFalse(PartidaHash.enBlanco([nombre: Data(count: 1000) + reloj]), "un tamaño que no es de consola: el final cuenta")
    }

    /// Contrato con la TV: cada cola del reloj y cada tamaño de `orbital/saves.py › CLOCK_TAILS` (cola → tamaños) también es
    /// «en blanco» aquí. La TV se lee del repo, como la prueba de las leyendas: si cambia allá y no aquí, esta falla.
    func testTheClockSizesMatchTheTV() throws {
        var repo = URL(fileURLWithPath: #filePath)
        while !FileManager.default.fileExists(atPath: repo.appendingPathComponent("orbital/saves.py").path) {
            repo.deleteLastPathComponent()
            if repo.path == "/" { throw XCTSkip("sin el repo de la TV junto") }
        }
        let py = try String(contentsOf: repo.appendingPathComponent("orbital/saves.py"), encoding: .utf8)
        /// «512, 2 * _KB, …» → bytes.
        func tamanos(_ lista: Substring) -> [Int] {
            lista.split(separator: ",").compactMap { parte in
                let numeros = parte.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
                guard let n = numeros.first else { return nil }
                return parte.contains("_KB") ? n * 1024 : n
            }
        }
        func conjunto(_ nombre: String) throws -> [Int] {
            let inicio = try XCTUnwrap(py.range(of: nombre + " = frozenset({"), nombre)
            let fin = try XCTUnwrap(py.range(of: "})", range: inicio.upperBound..<py.endIndex))
            return tamanos(py[inicio.upperBound..<fin.lowerBound])
        }
        let gb = try conjunto("_GB_SIZES")
        let inicio = try XCTUnwrap(py.range(of: "CLOCK_TAILS: dict[int, frozenset[int]] = {"))
        let fin = try XCTUnwrap(py.range(of: "\n}", range: inicio.upperBound..<py.endIndex))
        let bloque = py[inicio.upperBound..<fin.lowerBound]
        let entrada = try NSRegularExpression(pattern: #"(\d+): (_GB_SIZES|frozenset\(\{([^}]*)\}\))"#)
        let texto = String(bloque)
        struct Par: Hashable { let tamano, cola: Int }
        var tv = Set<Par>()
        for m in entrada.matches(in: texto, range: NSRange(texto.startIndex..., in: texto)) {
            let cola = Int(texto[Range(m.range(at: 1), in: texto)!])!
            let medidas = m.range(at: 3).location == NSNotFound ? gb : tamanos(texto[Range(m.range(at: 3), in: texto)!])
            for tamano in medidas {
                tv.insert(Par(tamano: tamano, cola: cola))
                let datos = Data(count: tamano) + Data(repeating: 7, count: cola)
                XCTAssertTrue(PartidaHash.enBlanco([nombre: datos]), "\(tamano) + reloj de \(cola), como en la TV")
            }
        }
        // Todas las colas del bloque se leyeron, y los pares son exactamente los mismos en los dos sentidos (ronda 3).
        let colasEnLaTV = try NSRegularExpression(pattern: #"(\d+):"#).numberOfMatches(in: texto, range: NSRange(texto.startIndex..., in: texto))
        XCTAssertEqual(Set(tv.map(\.cola)).count, colasEnLaTV, "se leyó cada cola de la TV")
        let aqui = Set(PartidaHash.colasDelReloj.flatMap { cola, tamanos in tamanos.map { Par(tamano: $0, cola: cola) } })
        XCTAssertEqual(aqui, tv, "la tabla del iPhone es la de la TV, ni un par más ni uno menos")
    }

    /// Ronda 5: juego nuevo (las dos en blanco) abierto sin TV. Al jugar y salir se manda lo jugado, sin preguntar: lo de la
    /// TV en blanco no tiene nada que cuidar.
    func testANewGameOpenedWithoutTVIsSentWithoutAsking() async throws {
        let blancoTV = Data(repeating: 0xFF, count: 8 * 1024)
        try enBlanco.write(to: root.appendingPathComponent(nombre))
        let s = sync(acordada: blancoTV)
        var preguntas = 0
        s.preguntar = { _, _, _ in preguntas += 1; return nil }
        await s.alAbrir(tv: nil)
        try conDatos.write(to: root.appendingPathComponent(nombre))
        await s.alSalir(tv: tv(blancoTV, blank: true))
        XCTAssertEqual(puts, 1, "se manda")
        XCTAssertEqual(preguntas, 0)
    }

    /// Ronda 5: una partida que no se pudo leer (protegida, a medio escribir) no cuenta como vacía: lo acordado se queda.
    func testAnUnreadableSaveIsNotTakenAsEmpty() async throws {
        let archivo = root.appendingPathComponent(nombre)
        try conDatos.write(to: archivo)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: archivo.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: archivo.path) }
        let s = sync(acordada: conDatos)
        await s.alAbrir(tv: nil)
        XCTAssertEqual(s.acordada(partida.id), PartidaHash.of([nombre: conDatos]))
    }

    /// Ronda 5: abrir no lee la partida entera de más (las de Switch o GameCube pesan decenas de MB): con la TV, `juntar` ya
    /// la lee; sin nada acordado no hay qué olvidar.
    func testOpeningDoesNotReadTheSaveTwice() async throws {
        try conDatos.write(to: root.appendingPathComponent(nombre))
        let conTV = sync(acordada: conDatos)
        await conTV.alAbrir(tv: tv(conDatos))
        XCTAssertEqual(conTV.lecturasParaOlvidar, 0, "con la TV la lee solo `juntar`")
        let sinAcuerdo = OrbitalPartidas([partida], defaults: UserDefaults(suiteName: "blanco-\(UUID().uuidString)")!)
        sinAcuerdo.informa = false
        await sinAcuerdo.alAbrir(tv: nil)
        XCTAssertEqual(sinAcuerdo.lecturasParaOlvidar, 0, "sin nada acordado no se lee")
        conTV.detener(); sinAcuerdo.detener()
    }

    /// Ronda 5: las dos en blanco están juntas (Juegos decía «por traer»).
    func testTwoBlankSavesAreReportedTogether() async throws {
        try enBlanco.write(to: root.appendingPathComponent(nombre))
        let blancoTV = Data(repeating: 0x00, count: 8 * 1024)
        let s = sync(acordada: blancoTV)
        await s.alSalir(tv: tv(blancoTV, blank: true))
        XCTAssertEqual(s.informado[partida.id]?.aqui, PartidaHash.of([nombre: blancoTV]))
        XCTAssertEqual(s.informado[partida.id]?.tv, PartidaHash.of([nombre: blancoTV]))
    }

    /// Ronda 4: en blanco cuenta como sin partida en lo que ve Orbital (`aqui` vacío → «por traer»), no como otra partida
    /// distinta de la de la TV (que hacía preguntar cuál seguir, y elegir «la del iPhone» nunca se cumplía).
    func testABlankSaveIsReportedAsNone() async throws {
        try enBlanco.write(to: root.appendingPathComponent(nombre))
        let s = sync(acordada: conDatos)
        await s.alSalir(tv: tv(conDatos))
        XCTAssertEqual(s.informado[partida.id]?.aqui, "")
    }

    /// Al salir con la de aquí en blanco y la TV con datos (y sin cambios allá): antes `.mandar` la subía. Ya no sube nada.
    func testABlankSaveIsNeverSentOverTheTVsOnExit() async throws {
        try enBlanco.write(to: root.appendingPathComponent(nombre))
        let s = sync(acordada: conDatos)
        await s.alSalir(tv: tv(conDatos))
        XCTAssertEqual(puts, 0)
        XCTAssertEqual(s.ultimo[partida.id], OrbitalPartidas.enBlancoNota)
        s.detener()
    }

    /// Al abrir con la de aquí en blanco se trae la de la TV (aunque lo acordado diga que la TV no cambió).
    func testABlankSaveHereBringsTheTVsOnOpen() async throws {
        try enBlanco.write(to: root.appendingPathComponent(nombre))
        let s = sync(acordada: conDatos)
        await s.antesDeJugar(espera: .seconds(3), tv: tv(conDatos))
        XCTAssertEqual(try partida.read()[nombre], conDatos)
        XCTAssertEqual(puts, 0)
        s.detener()
    }

    /// Ni con `force` («Mandar este», elegir la de aquí): una en blanco no sale del iPhone.
    func testForceDoesNotSendABlankSave() async throws {
        do {
            _ = try await tv(conDatos).subir(partida.id, [nombre: enBlanco], base: nil, force: true)
            XCTFail("no debió mandarla")
        } catch { XCTAssertEqual(error as? TVFalla, .enBlanco) }
        XCTAssertEqual(puts, 0)
    }

    /// Y al revés: una en blanco de la TV no cae encima de la de aquí con datos.
    func testABlankTVSaveDoesNotOverwriteDataHere() async throws {
        try conDatos.write(to: root.appendingPathComponent(nombre))
        let s = sync(acordada: conDatos)   // solo cambió la TV: tocaría traer
        await s.antesDeJugar(espera: .seconds(3), tv: tv(enBlanco))
        XCTAssertEqual(try partida.read()[nombre], conDatos)
        XCTAssertEqual(s.ultimo[partida.id], OrbitalPartidas.enBlancoNota)
        s.detener()
    }
}
