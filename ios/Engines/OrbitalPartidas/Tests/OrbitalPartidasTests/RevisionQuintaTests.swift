import Foundation
import XCTest
@testable import OrbitalPartidas

/// Lo que encontró la quinta revisión (14 dic 2026) de 76f02dde6 en la salida: el tiempo de segundo plano que iOS quita, y
/// pedirlo dentro del aviso de salida, antes de leer la llave de la TV.
@MainActor final class RevisionQuintaTests: XCTestCase {
    var root: URL!

    /// Quién pidió, soltó o leyó qué, en orden (desde cualquier hilo).
    final class Bitacora: @unchecked Sendable {
        private let l = NSLock(); private var e: [String] = []
        func anota(_ x: String) { l.lock(); e.append(x); l.unlock() }
        var todo: [String] { l.lock(); defer { l.unlock() }; return e }
        func cuantas(_ x: String) -> Int { todo.filter { $0 == x }.count }
    }

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("quinta-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root.appendingPathComponent("Card A"), withIntermediateDirectories: true)
        TVDePartidas.reset()
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root); TVDePartidas.reset() }

    private func esperar(_ hasta: Duration = .seconds(3), _ listo: () -> Bool) async {
        let fin = ContinuousClock.now + hasta
        while !listo(), ContinuousClock.now < fin { try? await Task.sleep(for: .milliseconds(20)) }
    }

    /// Zelda avanzó aquí y la TV tiene la vieja (la acordada): al salir, se manda.
    private func zeldaPorMandar() throws -> OrbitalPartidas {
        try Data("avancé aquí".utf8).write(to: root.appendingPathComponent("Card A/zelda.gci"))
        TVDePartidas.otras["zelda"] = ["zelda.gci": Data("la vieja".utf8)]
        let defaults = UserDefaults(suiteName: "quinta-\(UUID().uuidString)")!
        defaults.set(PartidaHash.of(["zelda.gci": Data("la vieja".utf8)]), forKey: "OrbitalPartidas.zelda")
        let sync = OrbitalPartidas([Partida(id: "zelda", root: root, folders: [.init(tv: "", here: "Card A")]) { $0.hasPrefix("zelda") }],
                                   defaults: defaults)
        sync.informa = false
        sync.raizCompartida = root.appendingPathComponent("grupo")
        sync.avisar = { _, _ in }
        return sync
    }

    /// Punto 1: si iOS quita el tiempo a media salida, se suelta en ese momento (no al final) y una sola vez aunque el
    /// final también lo suelte, y lo que falta ya no se manda (la app se va a suspender a media escritura).
    func testWhenIOSTakesTheTimeBackItIsReleasedOnceAndTheRestStops() async throws {
        let sync = try zeldaPorMandar()
        let bitacora = Bitacora()
        var vencer: (@Sendable () -> Void)?
        sync.pedirTiempo = { alVencer in vencer = alVencer; bitacora.anota("pide"); return { bitacora.anota("suelta") } }
        sync.trabajando = true   // otra vuelta de juntar va en curso: la salida espera
        let salir = Task { await sync.alSalir(tv: TVDePartidas.tv(), espera: .seconds(5)) }
        await esperar { bitacora.cuantas("pide") == 1 }
        vencer?()
        XCTAssertEqual(bitacora.cuantas("suelta"), 1, "se suelta en cuanto iOS lo quita, no al terminar")
        sync.trabajando = false   // la otra vuelta acabó: sin el corte, esta salida mandaría
        let inicio = ContinuousClock.now
        await salir.value
        XCTAssertEqual(bitacora.cuantas("suelta"), 1, "el final no lo suelta otra vez: \(bitacora.todo)")
        XCTAssertEqual(TVDePartidas.otras["zelda"]?["zelda.gci"], Data("la vieja".utf8), "sin tiempo, no se manda nada")
        XCTAssertLessThan(ContinuousClock.now - inicio, .seconds(2), "ni se queda esperando")
        vencer?()   // iOS avisa dos veces: sigue en una
        XCTAssertEqual(bitacora.cuantas("suelta"), 1)
    }

    /// Punto 1, el caso de al lado: si iOS lo quita en el mismo instante en que se pide (antes de saber con qué soltarlo),
    /// se suelta igual, una vez.
    func testTimeTakenBackRightAwayIsStillReleasedOnce() async throws {
        let sync = try zeldaPorMandar()
        let bitacora = Bitacora()
        sync.pedirTiempo = { alVencer in alVencer(); return { bitacora.anota("suelta") } }
        await sync.alSalir(tv: TVDePartidas.tv(), espera: .seconds(1))
        XCTAssertEqual(bitacora.cuantas("suelta"), 1)
        XCTAssertEqual(TVDePartidas.otras["zelda"]?["zelda.gci"], Data("la vieja".utf8))
    }

    /// Y sin que iOS lo quite, la salida manda como siempre y suelta una vez.
    func testWithTimeLeftItStillSends() async throws {
        let sync = try zeldaPorMandar()
        let bitacora = Bitacora()
        sync.pedirTiempo = { _ in { bitacora.anota("suelta") } }
        await sync.alSalir(tv: TVDePartidas.tv(), espera: .seconds(1))
        XCTAssertEqual(bitacora.cuantas("suelta"), 1)
        XCTAssertEqual(TVDePartidas.otras["zelda"]?["zelda.gci"], Data("avancé aquí".utf8))
    }

    /// Punto 4: el tiempo se pide dentro del aviso de ir a segundo plano, sin esperar a otra tarea, y la llave de la TV
    /// se lee ya con el tiempo pedido.
    func testGoingToTheBackgroundAsksForTimeBeforeAnythingElse() async throws {
        let sync = try zeldaPorMandar()
        let bitacora = Bitacora()
        sync.pedirTiempo = { _ in bitacora.anota("pide"); return { bitacora.anota("suelta") } }
        let tarea = sync.alIrAFondo(tv: { bitacora.anota("tv"); return TVDePartidas.tv() }, espera: .seconds(1))
        XCTAssertEqual(bitacora.todo, ["pide"], "al volver del aviso ya se pidió, y la llave todavía no se lee")
        await tarea.value
        XCTAssertEqual(bitacora.todo, ["pide", "tv", "suelta"])
        XCTAssertEqual(TVDePartidas.otras["zelda"]?["zelda.gci"], Data("avancé aquí".utf8))
    }

    /// Sexta revisión, punto 1: el corte es de esa salida. Después de que iOS quitó el tiempo, la siguiente salida, con
    /// tiempo, sí manda (antes la sesión quedaba sin mandar nunca más, hasta reabrir el juego).
    func testAfterTheTimeRanOutTheNextExitStillSends() async throws {
        let sync = try zeldaPorMandar()
        sync.pedirTiempo = { alVencer in alVencer(); return {} }
        await sync.alSalir(tv: TVDePartidas.tv(), espera: .seconds(1))
        XCTAssertEqual(TVDePartidas.otras["zelda"]?["zelda.gci"], Data("la vieja".utf8), "la primera, sin tiempo, no manda")
        sync.pedirTiempo = { _ in {} }
        await sync.alSalir(tv: TVDePartidas.tv(), espera: .seconds(1))
        XCTAssertEqual(TVDePartidas.otras["zelda"]?["zelda.gci"], Data("avancé aquí".utf8), "la segunda, con tiempo, sí")
    }

    /// Sexta revisión, punto 2: en `alSalir` también se pide el tiempo antes de leer la llave de la TV.
    func testLeavingAsksForTimeBeforeReadingTheTVKey() async throws {
        let sync = try zeldaPorMandar()
        let bitacora = Bitacora()
        sync.pedirTiempo = { _ in bitacora.anota("pide"); return { bitacora.anota("suelta") } }
        await sync.alSalir(tv: { bitacora.anota("tv"); return TVDePartidas.tv() }(), espera: .seconds(1))
        XCTAssertEqual(bitacora.todo, ["pide", "tv", "suelta"])
    }
}
