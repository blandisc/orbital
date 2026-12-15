import Foundation
import XCTest
@testable import OrbitalPartidas

/// Ronda 8 de la revisión (14 dic 2026, sobre 2f5fa2093): lo leído para fijar una elección deja de valer si el disco cambia
/// mientras (`Lectura.vigente`), y ninguna subida acuerda si otra sesión olvidó mientras subía (`acordarSiNoSeOlvido`).
@MainActor
final class RevisionOctavaTests: XCTestCase {
    private var root: URL!
    private var partida: Partida!
    private let nombre = "Kirby & The Amazing Mirror (USA).sav"
    private let enBlanco = Data(repeating: 0xFF, count: 32 * 1024)
    private var a: Data { var d = Data(repeating: 0, count: 8 * 1024); d[3] = 0x4B; return d }
    private var t: Data { var d = Data(repeating: 0, count: 8 * 1024); d[5] = 0x21; return d }
    private var b: Data { var d = Data(repeating: 0, count: 8 * 1024); d[7] = 0x42; return d }
    private var contador = Contador()
    private var puts: Int { contador.valor }
    private var archivo: URL { root.appendingPathComponent(nombre) }
    private var raiz: URL { root.appendingPathComponent("Juegos", isDirectory: true) }
    private let vieja = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("octava-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        partida = Partida.junto(id: "gba-kirby-octava", guardado: archivo, enTV: nombre)
        contador = Contador()
    }

    override func tearDown() async throws {
        TVFalsa.responder = { _ in (404, [:], Data()) }
        TVFalsa.demora = { _ in 0 }
        try? FileManager.default.removeItem(at: root)
    }

    /// Una TV que tiene `tiene` y cuenta los PUT.
    private func tv(_ tiene: Data) -> PartidasTV {
        let files = [nombre: tiene]
        let contador = contador
        TVFalsa.responder = { req in
            if req.httpMethod == "PUT" { contador.sumar(); return (200, [:], Data(#"{"hash":"subida"}"#.utf8)) }
            if req.url?.path.hasSuffix("/bundle") == true { return (200, [:], StoredZip.make(files)) }
            return (200, [:], Data(#"{"hash":"\#(PartidaHash.of(files))","updated":1}"#.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        return PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
    }

    private func sync(acordada: Data?, defaults compartidos: UserDefaults? = nil) -> OrbitalPartidas {
        let defaults = compartidos ?? UserDefaults(suiteName: "octava-\(UUID().uuidString)")!
        if let acordada { defaults.set(PartidaHash.of([nombre: acordada]), forKey: "OrbitalPartidas.\(partida.id)") }
        let s = OrbitalPartidas([partida], defaults: defaults)
        s.informa = false
        s.avisar = { _, _ in }
        s.raizCompartida = raiz
        return s
    }

    private func conEleccion() throws {
        try Eleccion.dejar(Eleccion(cual: .tv, aqui: "otra", tv: "otra"), partida: partida.id, raiz: raiz)
    }

    private func aqui() throws -> Data { try Data(contentsOf: archivo) }

    /// 1. Al salir, mientras se lee la partida para fijar la elección, la vuelta de `alAbrir` trae la de la TV, la escribe y
    /// la acuerda (y la deja con la misma fecha). Antes `alSalir` decidía con lo leído (la de antes): `.mandar` la subía
    /// encima de la recién traída. Ahora la escritura deja vieja la lectura y se lee otra vez: ya son la misma.
    func testALeaveDoesNotUploadWhatWasReadBeforeTheTVOneLanded() async throws {
        try a.write(to: archivo); partida.fechar(vieja)
        try conEleccion()
        let s = sync(acordada: a)
        s.trasLeerParaElegir = { [partida, nombre, a, t, vieja] in
            try? s.traer(partida!, [nombre: t], respaldo: [nombre: a], fecha: nil)
            partida!.fechar(vieja)   // la misma fecha: solo la cuenta de escrituras lo nota
        }
        await s.alSalir(tv: tv(t))
        XCTAssertEqual(puts, 0, "la de antes no sube encima de la que se acaba de traer")
        XCTAssertEqual(s.ultimo[partida.id], "al día")
        XCTAssertEqual(try aqui(), t)
        s.detener()
    }

    /// 5. Al abrir, lo leído para fijar la elección se usa más tarde (otras partidas pueden preguntar hasta 120 s antes). Si
    /// el juego guardó mientras (otra fecha), se lee otra vez: antes se decidía con la de antes, `.traer` ponía la de la TV
    /// encima de lo jugado y el respaldo guardaba la lectura vieja.
    func testOpeningRereadsTheSaveIfTheGameSavedMeanwhile() async throws {
        try a.write(to: archivo); partida.fechar(vieja)
        try conEleccion()
        let s = sync(acordada: a)
        var preguntas = 0
        s.preguntar = { _, _, _ in preguntas += 1; return nil }
        s.trasLeerParaElegir = { [partida, archivo, b] in
            try? b.write(to: archivo)
            partida!.fechar(Date(timeIntervalSince1970: 1_800_000_000))
        }
        await s.alAbrir(tv: tv(t))
        XCTAssertEqual(try aqui(), b, "lo jugado se queda")
        XCTAssertEqual(preguntas, 1, "cambiaron las dos: se pregunta")
        s.detener()
    }

    /// 3. `.mandar` al salir: si mientras sube otra sesión abre con una en blanco aquí y olvida, lo subido no se acuerda
    /// (igual que la subida forzada de la ronda 7; las cuatro subidas pasan por `acordarSiNoSeOlvido`).
    func testAnUploadThatLandsAfterAForgetDoesNotAgree() async throws {
        try b.write(to: archivo)
        TVFalsa.demora = { $0.httpMethod == "PUT" ? 1.0 : 0 }
        let laTV = tv(a)
        let ajustes = UserDefaults(suiteName: "octava-\(UUID().uuidString)")!
        let s = sync(acordada: a, defaults: ajustes)
        let saliendo = Task { await s.alSalir(tv: laTV) }
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertTrue(s.trabajando, "subiendo")
        try enBlanco.write(to: archivo)   // el juego se abrió otra vez sin partida
        let otra = sync(acordada: nil, defaults: ajustes)
        await otra.alAbrir(tv: nil)
        XCTAssertNil(otra.acordada(partida.id), "la otra olvidó")
        await saliendo.value
        XCTAssertEqual(puts, 1)
        XCTAssertEqual(s.ultimo[partida.id], "mandada a la TV")
        XCTAssertNil(s.acordada(partida.id), "lo subido no se acuerda tras el olvido")
        s.detener(); otra.detener()
    }
}
