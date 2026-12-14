import XCTest
@testable import OrbitalCore

/// Switch sin emulador (ES-A, 3 dic 2026): lo que tu Mac prepara se lee en dos tramos, «en tu Mac» y «en este iPhone».
final class SwitchPrepTests: XCTestCase {
    func testTheMacFillsFirstThenThePhone() {
        func seg(_ state: String, _ p: Double?) -> (Double, Double) { let s = SwitchPrep(id: "x", title: "", state: state, progress: p).segments; return (s.mac, s.phone) }
        XCTAssertEqual(seg("pedido", nil).0, 0)
        XCTAssertEqual(seg("bajando", 0.5).0, 1.0 / 6, accuracy: 0.001)
        XCTAssertEqual(seg("convirtiendo", 0).0, 1.0 / 3, accuracy: 0.001)
        XCTAssertEqual(seg("compilando", 1).0, 1, accuracy: 0.001)
        XCTAssertEqual(seg("compilando", 1).1, 0, "el iPhone empieza cuando la Mac termina")
        XCTAssertEqual(seg("instalando", 0.6).0, 1)
        XCTAssertEqual(seg("instalando", 0.6).1, 0.6, accuracy: 0.001)
        XCTAssertEqual(seg("lista", nil).1, 1)
        XCTAssertEqual(seg("bajando", 7).0, 1.0 / 3, accuracy: 0.001, "un avance fuera de 0–1 no se pasa de su paso")
    }

    func testStepsAndWhatStaysActive() {
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "pedido").step, .waitsMac)
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "compilando").step, .mac)
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "instalando").step, .phone)
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "lista").step, .ready)
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "error").step, .failed)
        XCTAssertTrue(SwitchPrep(id: "x", title: "", state: "pedido").active, "ES-A: el pedido se queda anotado")
        XCTAssertFalse(SwitchPrep(id: "x", title: "", state: "lista").active)
    }

    func testItReadsWhatTheTVSends() {
        let json = JSON.object(["games": .array([
            .object(["id": .string("sw1"), "title": .string("Smash"), "phone": .null, "state": .string("bajando"), "progress": .double(0.25)]),
            .object(["id": .string(""), "state": .string("pedido")]),
        ])])
        XCTAssertEqual(SwitchPrep.parse(json), [SwitchPrep(id: "sw1", title: "Smash", state: "bajando", progress: 0.25)])
    }

    /// Switch ya no pasa por un emulador: su motor es su propia app, que arma la Mac (nada se baja de la TV).
    func testSwitchIsItsOwnAppFromTheMac() throws {
        let engine = try XCTUnwrap(GameEngine.forSystem("switch"))
        XCTAssertTrue(engine.fromMac)
        XCTAssertFalse(engine.needsJIT)
        XCTAssertNil(GameEngine.of("melonx"), "sin emulador de Switch")
    }

    /// Cada juego de Switch abre la app que le armó tu Mac (11 dic 2026: Super Mario Party Jamboree armado igual «no estaba»,
    /// porque Orbital abría `mx.iracheta.orbital.nx`). Mismos casos que `tests/test_switch_prep.py`.
    func testEachSwitchGameOpensTheAppYourMacBuilt() {
        let cases = [("Super Mario Party Jamboree", "mx.iracheta.orbital.super-mario-party-jamboree"),
                     ("Pokémon Escarlata (USA) [v0]", "mx.iracheta.orbital.pokemon-escarlata"),
                     ("Luigi's Mansion 3", "mx.iracheta.orbital.luigi-s-mansion-3"),
                     ("The Legend of Zelda: Tears of the Kingdom", "mx.iracheta.orbital.the-legend-of-zelda-tears-of-t")]
        for (title, scheme) in cases { XCTAssertEqual(GameEngine.switchScheme(title: title, phone: nil), scheme, title) }
        XCTAssertEqual(GameEngine.switchScheme(title: "Mario Party Superstars", phone: "mps"), "mx.iracheta.orbital.mps")
        let jamboree = PhoneGame.forTV(id: "emu:switch:bc5653b41981", title: "Super Mario Party Jamboree", system: "switch", engine: "nx")
        XCTAssertEqual(jamboree?.launch.absoluteString, "mx.iracheta.orbital.super-mario-party-jamboree://")
        let superstars = PhoneGame.forTV(id: "emu:switch:390167ffdf18", title: "Mario Party Superstars", system: "switch", engine: "nx-mps")
        XCTAssertEqual(superstars?.engine.id, "nx-mps", "Superstars es un Switch más: lo arma tu Mac")
        XCTAssertEqual(superstars?.launch.absoluteString, "mx.iracheta.orbital.mps://")
        XCTAssertTrue(superstars?.engine.isSwitchApp ?? false)
    }

    /// A1 (Fer, 14 dic 2026: «ver que funciona todo»): un Switch que tu Mac dejó «lista» está en este iPhone, como lm3, mk8 y
    /// mps. Antes seguía «solo en la TV» con «Bajar al iPhone» (que lo rearmaba desde cero) y no salía en «Seguir jugando».
    func testASwitchYourMacLeftReadyIsOnThisPhone() throws {
        let tvID = "emu:switch:bc5653b41981"
        let jamboree = try XCTUnwrap(PhoneGame.forTV(id: tvID, title: "Super Mario Party Jamboree", system: "switch", engine: "nx"))
        XCTAssertFalse(jamboree.assumedCopiedByHand)
        XCTAssertEqual(PhoneGame.placement(file: true, state: nil, byHand: jamboree.assumedCopiedByHand), .tv(downloadable: true),
                       "sin tu Mac, sigue en la TV")
        let preps = [SwitchPrep(id: tvID, title: "Super Mario Party Jamboree", state: "lista")]
        let byMac = SwitchPrep.readyIDs(preps)
        XCTAssertEqual(PhoneGame.placement(file: false, state: nil, byHand: jamboree.assumedCopiedByHand, byMac: byMac.contains(tvID)),
                       .phone, "lista: Jugar, no «Bajar al iPhone»")

        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let library = [OrbitalRemote.LibraryGame(id: tvID, title: "Super Mario Party Jamboree", system: "switch",
                                                 lastPlayed: now.addingTimeInterval(-3600), playtimeSeconds: 0, favorite: false)]
        func pick(_ byMac: Set<String>) -> [String] {
            ContinuePlaying.pick(library, states: [:], downloads: [:], playedHere: { _ in nil }, now: now, withinDays: 14,
                                 byMac: byMac).map(\.game.id)
        }
        XCTAssertEqual(pick([]), [], "solo en la TV: no sale en «Seguir jugando»")
        XCTAssertEqual(pick(byMac), [tvID], "lo que tu Mac dejó listo sí")

        // Se recuerda aunque la TV limpie su lista; volver a pedirlo o que falle lo quita.
        XCTAssertEqual(SwitchPrep.remember(byMac, []), byMac)
        XCTAssertEqual(SwitchPrep.remember(byMac, [SwitchPrep(id: tvID, title: "", state: "pedido")]), [])
    }

    /// 6b: lo que nxnative no convierte no ofrece «Pedirlo otra vez» (volvería a fallar 8–21 min después). Con la TV de hoy
    /// (que no guarda el motivo) se reconoce por el texto de la Mac.
    func testWhatCannotBeConvertedIsNotOfferedAgain() {
        XCTAssertTrue(SwitchPrep(id: "x", title: "", state: "error", detail: "Este juego no se puede convertir").unsupported)
        XCTAssertTrue(SwitchPrep(id: "x", title: "", state: "error", motivo: "no-convertible").unsupported)
        // Con la TV de hoy (capacidad switch_no_convertible) es su propio estado final, no un fallo de esta vez.
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "no-convertible", detail: "Usa algo que tu Mac aún no sabe convertir").step,
                       .unconvertible)
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "error", motivo: "no-convertible").step, .unconvertible)
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "error", motivo: "sin-espacio").step, .failed)
        XCTAssertFalse(SwitchPrep(id: "x", title: "", state: "error", detail: "Tu Mac no tiene espacio: libera 4 GB",
                                  motivo: "sin-espacio").unsupported, "lo que se arregla sí se vuelve a pedir")
        XCTAssertEqual(SwitchPrep(id: "x", title: "", state: "error", detail: "Algo falló.").detailSentence, "Algo falló",
                       "sin «..» al seguir con otra frase")
    }

    /// 2a: tu Mac armándolo y callada más de 10 minutos dice «Tu Mac no contesta», no «Preparando · 40 %» para siempre.
    func testASilentMacIsSaidSo() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        func prep(_ state: String, ago: TimeInterval?) -> SwitchPrep {
            SwitchPrep(id: "x", title: "", state: state, progress: 0.4, changed: ago.map { now.addingTimeInterval(-$0) },
                       clockFromTV: true)   // con la hora de la TV; sin ella, testASilentMacIsMeasuredWithTheTVClock
        }
        XCTAssertFalse(prep("convirtiendo", ago: 60).macSilent(now: now))
        XCTAssertTrue(prep("convirtiendo", ago: 11 * 60).macSilent(now: now))
        XCTAssertTrue(prep("instalando", ago: 3600).macSilent(now: now))
        XCTAssertFalse(prep("pedido", ago: 3600).macSilent(now: now), "pedido: ya dice «Esperando a tu Mac»")
        XCTAssertFalse(prep("lista", ago: 3600).macSilent(now: now))
        XCTAssertFalse(prep("convirtiendo", ago: nil).macSilent(now: now), "una TV de antes no manda la hora")
        let json = JSON.object(["games": .array([.object(["id": .string("sw"), "state": .string("error"),
                                                          "motivo": .string("no-convertible"), "changed": .double(1_999_999_000)])])])
        XCTAssertEqual(SwitchPrep.parse(json).first?.motivo, "no-convertible")
        XCTAssertEqual(SwitchPrep.parse(json).first?.changed, Date(timeIntervalSince1970: 1_999_999_000))
    }

    /// 6 (revisión del 14 dic 2026): tu Mac instala en tu iPhone; en el iPad y la Mac, «lista» no lo pone en ese aparato.
    func testOnlyTheIPhoneHasWhatYourMacInstalled() {
        XCTAssertTrue(SwitchPrep.installsHere(platform: "iphone"))
        XCTAssertFalse(SwitchPrep.installsHere(platform: "ipad"))
        XCTAssertFalse(SwitchPrep.installsHere(platform: "mac"))
    }

    /// 4: «Tu Mac no contesta» no sale porque el reloj del iPhone vaya adelantado: con la hora de la TV se cuenta cuánto
    /// hace; sin ella, se espera más (30 min).
    func testASilentMacIsMeasuredWithTheTVClock() {
        let phoneNow = Date(timeIntervalSince1970: 2_000_000_000)
        // La TV va 20 min atrasada: su `changed` de hace 1 min parece de hace 21 con el reloj del iPhone.
        let tvNow = phoneNow.timeIntervalSince1970 - 20 * 60
        func list(withNow: Bool) -> JSON {
            var top: [String: JSON] = ["games": .array([.object(["id": .string("sw"), "state": .string("convirtiendo"),
                                                                  "changed": .double(tvNow - 60)])])]
            if withNow { top["now"] = .double(tvNow) }
            return .object(top)
        }
        let withClock = SwitchPrep.parse(list(withNow: true), now: phoneNow).first
        XCTAssertEqual(withClock?.clockFromTV, true)
        XCTAssertEqual(withClock?.macSilent(now: phoneNow), false, "hace 1 min, en la hora de la TV")
        XCTAssertEqual(withClock?.macSilent(now: phoneNow.addingTimeInterval(11 * 60)), true)
        let withoutClock = SwitchPrep.parse(list(withNow: false), now: phoneNow).first
        XCTAssertEqual(withoutClock?.macSilent(now: phoneNow), false, "sin la hora de la TV, 30 min de margen")
        XCTAssertEqual(withoutClock?.macSilent(now: phoneNow.addingTimeInterval(10 * 60)), true)
    }

    /// 2: con tu iPhone lleno la fila dice el porqué de tu Mac, no «desbloquéalo».
    func testAFullIPhoneIsSaidSo() {
        XCTAssertTrue(SwitchPrep(id: "x", title: "", state: "instalando",
                                 detail: "Tu iPhone no tiene espacio: libera espacio en él y se instala solo").waitsPhoneSpace)
        XCTAssertFalse(SwitchPrep(id: "x", title: "", state: "instalando", detail: "Esperando a tu iPhone").waitsPhoneSpace)
    }
}
