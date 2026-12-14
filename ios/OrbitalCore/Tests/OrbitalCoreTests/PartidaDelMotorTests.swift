import Foundation
import XCTest
@testable import OrbitalCore

/// La partida del juego de adentro (GBA, GB/GBC y DS con el motor de Delta) y los momentos que se escriben por detrás
/// (revisión del 14 dic 2026). El motor compila este mismo código (`PartidaDelMotor.swift`).
final class PartidaDelMotorTests: XCTestCase {
    private var carpeta: URL!

    override func setUpWithError() throws {
        carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("partida-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: carpeta) }

    private func bytes(_ n: Int, _ valor: UInt8) -> Data { Data(repeating: valor, count: n) }

    /// Kirby: VBA-M escribe 512 B de una EEPROM de 8 KB; se completa con lo que venía de la TV.
    func testUnaEepromDe512SeCompletaHasta8KB() throws {
        let url = carpeta.appendingPathComponent("kirby.sav")
        let antes = bytes(8 * 1024, 0xAA)
        try bytes(512, 0x11).write(to: url)
        let quedo = try XCTUnwrap(PartidaDelMotor.cuidarTamano(url, antes: antes, gba: true))
        XCTAssertEqual(quedo.count, 8 * 1024)
        XCTAssertEqual(quedo.prefix(512), bytes(512, 0x11))
        XCTAssertEqual(quedo.suffix(8 * 1024 - 512), bytes(8 * 1024 - 512, 0xAA))
        XCTAssertEqual(try Data(contentsOf: url), quedo, "se escribió completa")
    }

    /// El `.sav` de mGBA con reloj (128 KB + 16) no lo lee VBA-M: lo que escribe el núcleo (128 KB) se deja pasar, sin pegarle
    /// el reloj otra vez encima.
    func testUnaPartidaConRelojDeMGBANoSeCompleta() throws {
        let url = carpeta.appendingPathComponent("pokemon.sav")
        try bytes(128 * 1024, 0x22).write(to: url)
        let quedo = try XCTUnwrap(PartidaDelMotor.cuidarTamano(url, antes: bytes(128 * 1024 + 16, 0xBB), gba: true))
        XCTAssertEqual(quedo.count, 128 * 1024)
        XCTAssertEqual(try Data(contentsOf: url).count, 128 * 1024)
    }

    /// GB/GBC con reloj MBC3: Gambatte guarda el reloj en su `.rtc`; el `.sav` de la TV con el reloj al final se encoge a la
    /// RAM y se deja pasar.
    func testEnGameBoyNadaSeCompleta() throws {
        let url = carpeta.appendingPathComponent("oro.sav")
        try bytes(32 * 1024, 0x33).write(to: url)
        XCTAssertEqual(PartidaDelMotor.cuidarTamano(url, antes: bytes(32 * 1024 + 48, 0xCC), gba: false)?.count, 32 * 1024)
        XCTAssertNil(PartidaDelMotor.completar(ahora: bytes(512, 1), antes: bytes(8 * 1024, 2), gba: false))
    }

    /// Cualquier otro encogimiento (de 32 KB a 8 KB, de 64 a 32) también pasa.
    func testOtrosEncogimientosPasan() {
        XCTAssertNil(PartidaDelMotor.completar(ahora: bytes(8 * 1024, 1), antes: bytes(32 * 1024, 2), gba: true))
        XCTAssertNil(PartidaDelMotor.completar(ahora: bytes(512, 1), antes: bytes(32 * 1024, 2), gba: true))
        XCTAssertNil(PartidaDelMotor.completar(ahora: bytes(512, 1), antes: nil, gba: true))
    }

    /// Si no se pudo escribir la completa, no se da por buena la chica: lo que se conocía no baja.
    func testSiNoSePuedeEscribirNoBaja() throws {
        struct SinLugar: Error {}
        let url = carpeta.appendingPathComponent("kirby.sav")
        try bytes(512, 0x11).write(to: url)
        XCTAssertNil(PartidaDelMotor.cuidarTamano(url, antes: bytes(8 * 1024, 0xAA), gba: true) { _, _ in throw SinLugar() })
    }

    /// «Partida guardada» solo si cambió lo que hay adentro.
    func testSoloAvisaSiCambioElContenido() {
        let a = bytes(8 * 1024, 1), b = bytes(8 * 1024, 2)
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: a, nueva: a), "lo mismo otra vez no es guardar")
        XCTAssertTrue(PartidaDelMotor.huboCambio(antes: a, nueva: b))
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: a, nueva: nil))
    }

    /// Un juego nuevo: el núcleo crea la partida vacía (no avisa) y luego guardas de verdad (sí avisa).
    func testElPrimerGuardadoDeUnJuegoNuevoAvisaSiTraeAlgo() {
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: nil, nueva: bytes(32 * 1024, 0xFF)), "la memoria recién nacida")
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: nil, nueva: bytes(8 * 1024, 0x00)))
        XCTAssertFalse(PartidaDelMotor.huboCambio(antes: nil, nueva: Data()))
        var jugada = bytes(32 * 1024, 0xFF)
        jugada[100] = 0x42
        XCTAssertTrue(PartidaDelMotor.huboCambio(antes: nil, nueva: jugada), "tu primer guardado")
        XCTAssertTrue(PartidaDelMotor.huboCambio(antes: bytes(32 * 1024, 0xFF), nueva: jugada))
    }

    /// DeltaCore no reanuda solo con la pausa de Orbital puesta ni con un momento escribiéndose; arrancar sí.
    func testDeltaNoReanudaDebajoDeLaPausa() {
        XCTAssertFalse(ReanudarDelta.puede(pausado: true, pausaDeOrbital: true, escribiendo: false))
        XCTAssertFalse(ReanudarDelta.puede(pausado: true, pausaDeOrbital: false, escribiendo: true))
        XCTAssertTrue(ReanudarDelta.puede(pausado: true, pausaDeOrbital: false, escribiendo: false), "seguir de Orbital")
        XCTAssertTrue(ReanudarDelta.puede(pausado: false, pausaDeOrbital: true, escribiendo: false), "arrancar el núcleo")
    }

    /// Esperar tiene tope: si el momento no termina, no se toca el núcleo y quien llama decide.
    func testEsperarTieneTope() {
        let fila = FilaDeMomentos()
        fila.porDetras({ Thread.sleep(forTimeInterval: 1); return true }, alTerminar: { _ in })
        let antes = Date()
        let hizo = fila.despues(tope: .milliseconds(200)) { true }
        XCTAssertNil(hizo, "no tocó el núcleo con el momento a medias")
        XCTAssertLessThan(Date().timeIntervalSince(antes), 0.8)
        fila.esperar()
    }

    /// Seguir y salir esperan al momento que se escribe por detrás (el núcleo no se lee y se mueve a la vez).
    func testSeguirYSalirEsperanAlMomentoPendiente() {
        let fila = FilaDeMomentos()
        let listo = Bandera()
        fila.porDetras({ Thread.sleep(forTimeInterval: 0.3); listo.poner(); return true }, alTerminar: { _ in })
        XCTAssertTrue(fila.escribiendo)
        let vioTerminado = fila.despues { listo.puesta }   // lo que hacen seguir, terminar, cargar y guardar
        XCTAssertEqual(vioTerminado, true, "siguió antes de que terminara de escribirse el momento")
        XCTAssertFalse(fila.escribiendo)
    }

    /// Dos momentos seguidos se escriben uno tras otro, nunca a la vez.
    func testLosMomentosVanUnoTrasOtro() {
        let fila = FilaDeMomentos()
        let cuenta = Bandera()
        let termino = expectation(description: "los dos")
        termino.expectedFulfillmentCount = 2
        for _ in 0..<2 {
            fila.porDetras({
                XCTAssertFalse(cuenta.puesta, "dos a la vez")
                cuenta.poner(); Thread.sleep(forTimeInterval: 0.1); cuenta.quitar()
                return true
            }, alTerminar: { _ in termino.fulfill() })
        }
        wait(for: [termino], timeout: 3)
    }
}

private final class Bandera: @unchecked Sendable {
    private let candado = NSLock()
    private var valor = false
    var puesta: Bool { candado.withLock { valor } }
    func poner() { candado.withLock { valor = true } }
    func quitar() { candado.withLock { valor = false } }
}

/// «Tu partida se guardó hace…»: la hora del último cambio de verdad, no la fecha del archivo.
final class UltimoGuardadoTests: XCTestCase {
    func testLaHoraValeSoloMientrasLaPartidaSeaEsa() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ultimo-\(UUID().uuidString)"))
        let jugada = Data("jugada".utf8), deLaTV = Data("de la tv".utf8)
        let hora = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(UltimoGuardado.leer("kirby", ahora: jugada, defaults: defaults), "sin guardar nada no hay hora")
        UltimoGuardado.anotar("kirby", datos: jugada, fecha: hora, defaults: defaults)
        XCTAssertEqual(UltimoGuardado.leer("kirby", ahora: jugada, defaults: defaults), hora)
        XCTAssertNil(UltimoGuardado.leer("kirby", ahora: deLaTV, defaults: defaults), "llegó otra de la TV: esa hora ya no es de esta partida")
        XCTAssertNil(UltimoGuardado.leer("otro", ahora: jugada, defaults: defaults))
    }
}
