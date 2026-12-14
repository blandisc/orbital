import Foundation
import XCTest
@testable import OrbitalPartidas

/// Lo que encontró la revisión del 13 dic 2026 en el botón de inicio, la pregunta de qué partida y los juegos de dentro.
final class RevisionTreceDicTests: XCTestCase {
    private func fuente(_ archivo: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/OrbitalPartidas/\(archivo)")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// La pregunta de qué partida nunca espera para siempre: sin respuesta, nil (pendiente) y la app sigue juntando.
    func testAQuestionWithoutAnswerEndsAsPending() async {
        let inicio = ContinuousClock.now
        let r: Bool? = await Respuesta.conTope(.milliseconds(100)) { _ in }   // nadie contesta (la alerta se fue con el telón)
        XCTAssertNil(r)
        XCTAssertLessThan(ContinuousClock.now - inicio, .seconds(2))
        let si: Bool? = await Respuesta.conTope(.seconds(5)) { done in done(true); done(false) }
        XCTAssertEqual(si, true, "la primera respuesta gana")
    }

    /// La pregunta va en su propia ventana encima del telón: quitar el telón no se la lleva.
    func testTheQuestionDoesNotLiveInsideTheCurtain() throws {
        let partidas = try fuente("OrbitalPartidas.swift")
        XCTAssertTrue(partidas.contains("UIWindow.Level.alert + 2"), "encima del telón (.alert + 1)")
        XCTAssertFalse(partidas.contains("TelonOrbital.encima"), "no dentro de la ventana del telón")
        XCTAssertTrue(partidas.contains("Respuesta.conTope(topeDePregunta)"))
    }

    /// El botón de inicio: un apretón cuenta una vez, venga del sondeo o del manejador; mantenerlo no repite.
    func testOnePressCountsOnce() {
        let a = ObjectIdentifier(NSObject.self), b = ObjectIdentifier(NSString.self)
        var f = Flancos()
        XCTAssertTrue(f.cambio(a, true), "un toque corto lo ve el manejador aunque el sondeo no alcance")
        XCTAssertFalse(f.vuelta([a: true]), "y el sondeo no lo cuenta otra vez")
        XCTAssertFalse(f.vuelta([a: true]), "mantenerlo no repite")
        XCTAssertFalse(f.cambio(a, false))
        XCTAssertTrue(f.vuelta([a: true, b: false]), "si el manejador se perdió (el emulador puso el suyo), el sondeo lo ve")
        XCTAssertFalse(f.cambio(a, true))
        XCTAssertTrue(f.vuelta([a: false, b: true]))
    }

    /// El vigía sigue en `.common` (también al arrastrar) y encadena el manejador que ya tenía el botón.
    func testTheWatcherRunsWhileScrollingAndKeepsTheOtherHandler() throws {
        let boton = try fuente("BotonDeInicio.swift")
        XCTAssertTrue(boton.contains("forMode: .common"))
        XCTAssertFalse(boton.contains("Timer.scheduledTimer"), "un reloj en .default se detiene al arrastrar")
        XCTAssertTrue(boton.contains("previo?(boton, valor, apretado)"), "no se le quita el botón a nadie")
    }

    /// Las apps de consola quitan el botoncito y sueltan el botón al terminar el juego.
    func testTheConsoleAppsCanLetGo() throws {
        let boton = try fuente("BotonDeInicio.swift")
        let terminar = try XCTUnwrap(boton.range(of: "public static func terminar()")).upperBound
        let cuerpo = String(boton[terminar...].prefix(400))
        XCTAssertTrue(cuerpo.contains("BotonOrbital.quitar()") && cuerpo.contains("vigia?.soltar()") && cuerpo.contains("vigia = nil"))
    }

    /// El DS de dentro: la partida de la TV (`<ROM>.sav`) cae en la de aquí (`.dsv`) y se lee con el nombre de la TV.
    func testTheDSSaveFromTheTVLandsInTheDSV() throws {
        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("ds-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let aqui = carpeta.appendingPathComponent("Mario & Luigi (USA).dsv")
        try Data("vieja".utf8).write(to: aqui)
        let partida = Partida.junto(id: "nds-mario", guardado: aqui, enTV: "Mario & Luigi (USA).sav")
        XCTAssertEqual(try partida.read(), ["Mario & Luigi (USA).sav": Data("vieja".utf8)], "la de aquí, con el nombre de la TV")
        try partida.write(["Mario & Luigi (USA).sav": Data("de la tv".utf8)])
        XCTAssertEqual(try Data(contentsOf: aqui), Data("de la tv".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: carpeta.appendingPathComponent("Mario & Luigi (USA).sav").path),
                       "no deja un .sav suelto que el DS no lee")
    }

    /// Un disco, un lugar: gana el que manda Orbital (antes Pikmin subía dos veces, como `gc-gpie01` y como `pikmin`).
    func testADiscHasOnePlace() {
        let antes = ["gc-gpie01": "GPIE01", "gc-gzle01": "GZLE01"]
        XCTAssertEqual(TarjetaGameCube.recordar("pikmin", disco: "gpie01", en: antes), ["pikmin": "GPIE01", "gc-gzle01": "GZLE01"])
        XCTAssertEqual(TarjetaGameCube.recordar("pikmin", disco: "GPIE01", en: ["pikmin": "GPIE01"]), ["pikmin": "GPIE01"])
    }

    /// El juego arrancó: la traída de la TV que iba en curso ya no escribe la tarjeta (Dolphin ya la está usando).
    @MainActor func testOnceTheGameStartsNothingFromTheTVLandsHere() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("plazo-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let partida = Partida(id: "pikmin", root: root, folders: [.init(tv: "", here: "Card A")])
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Card A"), withIntermediateDirectories: true)
        try Data("la de aquí".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
        TVDePartidas.reset()
        TVDePartidas.archivos = ["save.gci": Data("la de la tv".utf8)]
        let defaults = UserDefaults(suiteName: "cerrar-\(UUID().uuidString)")!
        defaults.set(PartidaHash.of(try partida.read()), forKey: "OrbitalPartidas.pikmin")
        let sync = OrbitalPartidas([partida], defaults: defaults)
        sync.informa = false
        sync.cerrarPlazo()
        await sync.alAbrir(tv: TVDePartidas.tv())
        XCTAssertEqual(try partida.read()["save.gci"], Data("la de aquí".utf8))
        XCTAssertEqual(sync.ultimo["pikmin"], "pendiente para la próxima vez que abras")
    }

    /// La que reemplazó otro `start` no escribe la partida de aquí aunque su traída ya iba en camino (y `cerrarPlazo` de la
    /// nueva no la alcanzaba): la de la TV no cae sobre un juego que ya corre.
    @MainActor func testAStoppedSyncNeverWritesHere() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("detenida-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let partida = Partida(id: "gc-gpie01", root: root, folders: [.init(tv: "", here: "Card A")])
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Card A"), withIntermediateDirectories: true)
        try Data("la de aquí".utf8).write(to: root.appendingPathComponent("Card A/save.gci"))
        TVDePartidas.reset()
        TVDePartidas.archivos = ["save.gci": Data("la de la tv".utf8)]
        let defaults = UserDefaults(suiteName: "detenida-\(UUID().uuidString)")!
        defaults.set("acordada-vieja", forKey: "OrbitalPartidas.gc-gpie01")
        let vieja = OrbitalPartidas([partida], defaults: defaults)
        vieja.informa = false
        // Mientras pregunta, otro `start` la reemplaza; luego dices «la de la TV».
        vieja.preguntar = { _, _, _ in vieja.detener(); return true }
        await vieja.alAbrir(tv: TVDePartidas.tv())
        XCTAssertEqual(try partida.read()["save.gci"], Data("la de aquí".utf8))
    }
}
