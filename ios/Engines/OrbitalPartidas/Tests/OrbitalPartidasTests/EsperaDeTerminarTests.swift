import Foundation
import XCTest
@testable import OrbitalPartidas

/// «Terminar y volver» con una app que no contesta (15 dic 2026): Orbital tiene un tope, lo dice y no lo repite en círculo.
final class EsperaDeTerminarTests: XCTestCase {
    var raiz: URL!
    private let desde = Date(timeIntervalSince1970: 1_000_000)

    override func setUp() {
        raiz = FileManager.default.temporaryDirectory.appendingPathComponent("grupo-\(UUID().uuidString)/Juegos", isDirectory: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: raiz.deletingLastPathComponent()) }

    private func info(_ puede: [String]?, fecha: Date, compilacion: String = "7") -> MotorInfo {
        var info = MotorInfo(version: "1.0", compilacion: compilacion, vence: nil, fecha: fecha)
        info.puede = puede
        return info
    }

    /// Una app de antes nunca toma la orden: pasado el plazo, Orbital deja de esperar (antes esperaba para siempre).
    func testAnAppThatNeverTakesTheOrderTimesOut() {
        let espera = EsperaDeTerminar(motor: "dukex", juego: "halo2", desde: desde)
        let vieja = info(MotorInfo.conOrdenes, fecha: desde.addingTimeInterval(-3600))
        XCTAssertEqual(espera.estado(ordenPendiente: true, salida: nil, info: vieja, ahora: desde.addingTimeInterval(1)),
                       .esperando(quedan: EsperaDeTerminar.plazo - 1))
        XCTAssertEqual(espera.estado(ordenPendiente: true, salida: nil, info: vieja,
                                     ahora: desde.addingTimeInterval(EsperaDeTerminar.plazo)), .sinRespuesta(deAntes: false))
        XCTAssertLessThanOrEqual(EsperaDeTerminar.plazo, 5, "un plazo corto: la app nueva la toma en menos de un segundo")
    }

    /// La app abrió después de la orden y dijo que no sabe terminar: se dice ya, sin esperar el plazo.
    func testAnOldAppThatAnnouncedItselfIsToldAtOnce() {
        let espera = EsperaDeTerminar(motor: "dukex", juego: "halo2", desde: desde)
        let deAntes = info(MotorInfo.todo, fecha: desde.addingTimeInterval(1))
        XCTAssertEqual(espera.estado(ordenPendiente: true, salida: nil, info: deAntes, ahora: desde.addingTimeInterval(1.5)),
                       .sinRespuesta(deAntes: true))
        XCTAssertEqual(espera.estado(ordenPendiente: true, salida: nil, info: info(nil, fecha: desde.addingTimeInterval(1)),
                                     ahora: desde.addingTimeInterval(1.5)), .sinRespuesta(deAntes: true), "ni siquiera dice qué puede")
    }

    /// La tomó: se espera a que cierre el juego, pero no para siempre; y en cuanto dice cómo quedó, cumplida.
    func testATakenOrderWaitsForTheGameToCloseWithACeiling() {
        let espera = EsperaDeTerminar(motor: "dukex", juego: "halo2", desde: desde)
        let nueva = info(MotorInfo.conOrdenes, fecha: desde.addingTimeInterval(1))
        let jugando = SalidaDeJuego(como: .jugando, juego: "halo2", fecha: desde.addingTimeInterval(-600))
        XCTAssertEqual(espera.estado(ordenPendiente: false, salida: jugando, info: nueva, ahora: desde.addingTimeInterval(10)),
                       .esperando(quedan: EsperaDeTerminar.plazoParaCerrar - 10))
        XCTAssertEqual(espera.estado(ordenPendiente: false, salida: jugando, info: nueva,
                                     ahora: desde.addingTimeInterval(EsperaDeTerminar.plazoParaCerrar + 1)), .sinRespuesta(deAntes: false))
        let mandando = SalidaDeJuego(como: .mandando, juego: nil, fecha: desde.addingTimeInterval(3))
        XCTAssertEqual(espera.estado(ordenPendiente: false, salida: mandando, info: nueva, ahora: desde.addingTimeInterval(4)),
                       .cumplida(.mandando))
        let deAntesDeLaOrden = SalidaDeJuego(como: .mandada, juego: nil, fecha: desde.addingTimeInterval(-5))
        XCTAssertEqual(espera.estado(ordenPendiente: true, salida: deAntesDeLaOrden, info: nil, ahora: desde.addingTimeInterval(9)),
                       .sinRespuesta(deAntes: false), "lo que dijo antes de la orden no es su respuesta")
    }

    /// La compilación que no contestó ya no recibe «Terminar y volver» (no en círculo); otra compilación, o mañana, sí.
    func testTheSilentBuildIsNotOfferedFinishAgain() {
        let ahora = desde.addingTimeInterval(60)
        let callada = info(MotorInfo.conOrdenes, fecha: desde)
        let silencio = EsperaDeTerminar.Silencio(de: callada, fecha: desde)
        XCTAssertTrue(EsperaDeTerminar.ofrecer(info: callada, silencio: nil, ahora: ahora))
        XCTAssertFalse(EsperaDeTerminar.ofrecer(info: callada, silencio: silencio, ahora: ahora))
        XCTAssertTrue(EsperaDeTerminar.ofrecer(info: info(MotorInfo.conOrdenes, fecha: ahora, compilacion: "8"), silencio: silencio, ahora: ahora),
                      "se instaló otra: se vuelve a ofrecer")
        XCTAssertTrue(EsperaDeTerminar.ofrecer(info: callada, silencio: silencio,
                                               ahora: desde.addingTimeInterval(EsperaDeTerminar.Silencio.dura + 1)))
        XCTAssertFalse(EsperaDeTerminar.ofrecer(info: info(MotorInfo.todo, fecha: ahora), silencio: nil, ahora: ahora),
                       "una app que no dice saber terminar nunca la recibe")
    }

    /// El acuse es que la orden desaparece del buzón; si no contestó, Orbital la quita (que una versión nueva no cierre el
    /// juego por sorpresa después).
    func testTheMailboxSaysWhetherTheOrderWasTaken() throws {
        XCTAssertFalse(Buzon.hayOrden(motor: "dukex", raiz: raiz))
        try Buzon.ordenar(.terminar, motor: "dukex", raiz: raiz)
        XCTAssertTrue(Buzon.hayOrden(motor: "dukex", raiz: raiz))
        XCTAssertEqual(Buzon.tomarOrden(motor: "dukex", raiz: raiz), .terminar)
        XCTAssertFalse(Buzon.hayOrden(motor: "dukex", raiz: raiz), "la tomó")
        try Buzon.ordenar(.terminar, motor: "dukex", raiz: raiz)
        Buzon.quitarOrden(motor: "dukex", raiz: raiz)
        XCTAssertFalse(Buzon.hayOrden(motor: "dukex", raiz: raiz))
        XCTAssertNil(Buzon.tomarOrden(motor: "dukex", raiz: raiz))
    }
}
