import Foundation
import XCTest
@testable import OrbitalPartidas

/// Lo que encontró la ronda 6 de la revisión (14 dic 2026) de f1ffb1c09 en `juntar` y `informar`: la salida temprana que no
/// olvidaba la en blanco, la partida leída dos veces, la lectura fallida que se decía «sin TV» y la TV en blanco con la de
/// aquí sin cambios.
@MainActor
final class RevisionSextaTests: XCTestCase {
    private var root: URL!
    private var partida: Partida!
    private let nombre = "Kirby & The Amazing Mirror (USA).sav"
    private let enBlanco = Data(repeating: 0xFF, count: 32 * 1024)
    private var conDatos: Data { var d = Data(repeating: 0, count: 8 * 1024); d[3] = 0x4B; return d }
    private var otraConDatos: Data { var d = Data(repeating: 0, count: 8 * 1024); d[5] = 0x21; return d }
    private var contador = Contador()
    private var puts: Int { contador.valor }
    private var archivo: URL { root.appendingPathComponent(nombre) }

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("sexta-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        partida = Partida.junto(id: "gba-kirby-sexta", guardado: archivo, enTV: nombre)
        contador = Contador()
    }

    override func tearDown() async throws {
        TVFalsa.responder = { _ in (404, [:], Data()) }
        TVFalsa.demora = { _ in 0 }
        try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: archivo.path)
        try? FileManager.default.removeItem(at: root)
    }

    /// Una TV que tiene `tiene` (en blanco si `blank`) y cuenta los PUT.
    private func tv(_ tiene: Data, blank: Bool = false) -> PartidasTV {
        let files = [nombre: tiene]
        let contador = contador
        TVFalsa.responder = { req in
            if req.httpMethod == "PUT" { contador.sumar(); return (200, [:], Data(#"{"hash":"subida"}"#.utf8)) }
            if req.url?.path.hasSuffix("/bundle") == true { return (200, [:], StoredZip.make(files)) }
            return (200, [:], Data(#"{"hash":"\#(PartidaHash.of(files))","updated":1,"blank":\#(blank)}"#.utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TVFalsa.self]
        return PartidasTV(link: TVLink(base: "https://tv.falsa", key: "llave"), session: URLSession(configuration: config))
    }

    private func sync(acordada: Data?, defaults compartidos: UserDefaults? = nil) -> OrbitalPartidas {
        let defaults = compartidos ?? UserDefaults(suiteName: "sexta-\(UUID().uuidString)")!
        if let acordada { defaults.set(PartidaHash.of([nombre: acordada]), forKey: "OrbitalPartidas.\(partida.id)") }
        let s = OrbitalPartidas([partida], defaults: defaults)
        s.informa = false
        s.avisar = { _, _ in }
        return s
    }

    private var lecturas: Int { Partida.lecturas.cuantas(partida) }

    /// 1. `juntar` sale temprano si una subida forzada («Mandar este») sigue en camino al vencer el plazo. Esa salida también
    /// olvida lo acordado si aquí está en blanco: si no, lo jugado sobre la en blanco subía callado encima de la de la TV.
    /// Ronda 7: y cuando la forzada aterriza después (en el iPhone, las dos sesiones comparten los mismos ajustes), no vuelve
    /// a acordar: antes lo acordado quedaba en «subida» y jugar desde cero sobre la en blanco salía como «.mandar».
    func testTheEarlyExitForAForcedUploadAlsoForgetsABlankSave() async throws {
        try conDatos.write(to: archivo)
        TVFalsa.demora = { $0.httpMethod == "PUT" ? 1.5 : 0 }
        let laTV = tv(otraConDatos)
        let ajustes = UserDefaults(suiteName: "sexta-\(UUID().uuidString)")!
        let otra = sync(acordada: conDatos, defaults: ajustes)
        let forzada = Task { await otra.forzar(partida, .aqui, tv: laTV) }
        while OrbitalPartidas.forzando[partida.id] == nil { try await Task.sleep(for: .milliseconds(20)) }
        try enBlanco.write(to: archivo)   // el núcleo creó una en blanco mientras tanto
        let s = sync(acordada: conDatos, defaults: ajustes)
        await s.alAbrir(tv: laTV, hasta: .now + .milliseconds(300))
        XCTAssertNotNil(OrbitalPartidas.forzando[partida.id], "salió por la subida forzada en camino")
        XCTAssertEqual(s.ultimo[partida.id], "pendiente para la próxima vez que abras")
        XCTAssertNil(s.acordada(partida.id), "en blanco: lo acordado se olvida también por esta salida")
        let subio = await forzada.value
        XCTAssertTrue(subio, "la forzada sí llegó a la TV")
        XCTAssertEqual(puts, 1)
        XCTAssertNil(s.acordada(partida.id), "la forzada que aterriza después no vuelve a acordar")
        XCTAssertNil(otra.acordada(partida.id))
        // Ronda 8: tampoco informa ni cumple la elección con lo subido (decía «al día» encima del «pendiente» de la otra).
        XCTAssertNil(otra.informado[partida.id], "la forzada que aterriza tras el olvido no informa lo que ya no está aquí")
        otra.detener(); s.detener()
    }

    /// 2. Abrir o salir lee la partida entera una sola vez (las de Switch o GameCube pesan decenas de MB): `informar` usa lo
    /// que `juntar` ya leyó, y poner la de la TV no la vuelve a leer para saber qué archivos había. Se cuentan todas las
    /// lecturas, de cualquier camino.
    func testOpeningAndLeavingReadTheSaveOnce() async throws {
        // Al día.
        try conDatos.write(to: archivo)
        var antes = lecturas
        let alDia = sync(acordada: conDatos)
        await alDia.alAbrir(tv: tv(conDatos))
        XCTAssertEqual(alDia.ultimo[partida.id], "al día")
        XCTAssertEqual(lecturas - antes, 1, "al día: una lectura")
        XCTAssertEqual(alDia.informado[partida.id]?.aqui, PartidaHash.of([nombre: conDatos]))
        // Se manda al salir.
        try otraConDatos.write(to: archivo)
        antes = lecturas
        await alDia.alSalir(tv: tv(conDatos))
        XCTAssertEqual(alDia.ultimo[partida.id], "mandada a la TV")
        XCTAssertEqual(lecturas - antes, 1, "mandar: una lectura")
        XCTAssertEqual(alDia.informado[partida.id]?.aqui, PartidaHash.of([nombre: otraConDatos]))
        // Se trae al abrir: lo que se informa es lo que llegó, sin leerlo otra vez.
        try conDatos.write(to: archivo)
        antes = lecturas
        let traer = sync(acordada: conDatos)
        await traer.alAbrir(tv: tv(otraConDatos))
        XCTAssertEqual(traer.ultimo[partida.id], "traída de la TV")
        XCTAssertEqual(try Data(contentsOf: archivo), otraConDatos)
        XCTAssertEqual(lecturas - antes, 1, "traer: una lectura")
        XCTAssertEqual(traer.informado[partida.id]?.aqui, PartidaHash.of([nombre: otraConDatos]), "lo que quedó aquí")
        // Ronda 7: con una elección de Orbital esperando, `fijarElecciones` lee y `juntar` usa esa misma lectura, al abrir y
        // al salir.
        let raiz = root.appendingPathComponent("Juegos", isDirectory: true)
        for alAbrir in [true, false] {
            try conDatos.write(to: archivo)
            let conEleccion = sync(acordada: conDatos)
            conEleccion.raizCompartida = raiz
            try Eleccion.dejar(Eleccion(cual: .tv, aqui: "otra", tv: "otra"), partida: partida.id, raiz: raiz)
            XCTAssertNotNil(Eleccion.pendiente(partida: partida.id, raiz: raiz))
            antes = lecturas
            if alAbrir { await conEleccion.alAbrir(tv: tv(conDatos)) } else { await conEleccion.alSalir(tv: tv(conDatos)) }
            XCTAssertEqual(conEleccion.ultimo[partida.id], "al día")
            XCTAssertEqual(lecturas - antes, 1, "con elección esperando: una lectura (alAbrir: \(alAbrir))")
            conEleccion.detener()
        }
        alDia.detener(); traer.detener()
    }

    /// 3. Si la partida no se pudo leer (protegida o a medio escribir): una nota propia, no «sin TV», nada se manda ni se
    /// olvida, y Orbital sigue viendo la huella que se informó antes (no «sin partida»).
    func testAnUnreadableSaveHasItsOwnNoteAndKeepsWhatWasReported() async throws {
        try conDatos.write(to: archivo)
        let s = sync(acordada: conDatos)
        await s.alAbrir(tv: tv(conDatos))
        let informada = try XCTUnwrap(s.informado[partida.id]?.aqui)
        XCTAssertEqual(informada, PartidaHash.of([nombre: conDatos]))
        try otraConDatos.write(to: archivo)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: archivo.path)
        await s.alSalir(tv: tv(conDatos))
        XCTAssertEqual(s.ultimo[partida.id], OrbitalPartidas.sinLeerNota)
        XCTAssertNotEqual(OrbitalPartidas.sinLeerNota, "sin TV: se intenta la próxima vez")
        XCTAssertEqual(s.informado[partida.id]?.aqui, informada, "se queda la de antes")
        XCTAssertEqual(s.informado[partida.id]?.tv, PartidaHash.of([nombre: conDatos]), "y lo de la TV que se supo")
        XCTAssertEqual(s.acordada(partida.id), PartidaHash.of([nombre: conDatos]), "lo acordado se queda")
        XCTAssertEqual(puts, 0)
        s.detener()
    }

    /// 4. La TV volvió a una en blanco y la de aquí, con avance, no cambió desde lo acordado (`PartidaPaso` diría «traer»): se
    /// manda la de aquí, al abrir y al salir, sin preguntar (decisión de la ronda 6). Antes quedaba atorada: traer la en
    /// blanco nunca cae encima de una con datos, y no se mandaba.
    func testABlankTVWithProgressHereUnchangedSendsIt() async throws {
        for alAbrir in [true, false] {
            contador = Contador()
            try conDatos.write(to: archivo)
            let s = sync(acordada: conDatos)
            var preguntas = 0
            s.preguntar = { _, _, _ in preguntas += 1; return nil }
            let laTV = tv(Data(count: 8 * 1024), blank: true)
            if alAbrir { await s.alAbrir(tv: laTV) } else { await s.alSalir(tv: laTV) }
            XCTAssertEqual(puts, 1, "se manda (alAbrir: \(alAbrir))")
            XCTAssertEqual(s.ultimo[partida.id], "mandada a la TV")
            XCTAssertEqual(preguntas, 0)
            XCTAssertEqual(try Data(contentsOf: archivo), conDatos, "la de aquí no se toca")
            s.detener()
        }
    }

    /// Ronda 7: los intentos de subir que se anotan para las pruebas no crecen sin fin en el iPhone.
    func testUploadAttemptsAreCapped() {
        let intentos = IntentosDeSubida()
        for i in 0..<(IntentosDeSubida.tope * 3) { intentos.anotar("p", enBlanco: i.isMultiple(of: 2)) }
        XCTAssertEqual(intentos.cuantos, IntentosDeSubida.tope)
    }
}
