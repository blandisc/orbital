import XCTest
@testable import OrbitalCore

/// El modo rápido (JT-B): qué falta, en qué orden y que cada problema traiga su arreglo.
final class RapidModeTests: XCTestCase {
    private let all = RapidMode.Conditions(paired: true, vpn: true, wifi: true)

    func testOnlyUltraOnThePhone() {
        for edition in Edition.allCases where edition != .ultra {
            XCTAssertEqual(RapidMode.state(edition: edition, onMac: false, conditions: all), .notIncluded)
        }
        XCTAssertEqual(RapidMode.state(edition: .ultra, onMac: true, conditions: all), .notIncluded)
        XCTAssertEqual(RapidMode.state(edition: .ultra, onMac: false, conditions: all), .ready)
    }

    /// Se dice lo primero que hay que arreglar: emparejar, luego wifi, luego la VPN.
    func testFirstThingToFix() {
        let none = RapidMode.Conditions(paired: false, vpn: false, wifi: false)
        XCTAssertEqual(RapidMode.state(edition: .ultra, onMac: false, conditions: none), .problem(.notPaired))
        XCTAssertEqual(RapidMode.state(edition: .ultra, onMac: false, conditions: .init(paired: true, vpn: false, wifi: false)),
                       .problem(.noWiFi))
        XCTAssertEqual(RapidMode.state(edition: .ultra, onMac: false, conditions: .init(paired: true, vpn: false, wifi: true)),
                       .problem(.noVPN))
    }

    func testEveryProblemHasItsOwnFix() {
        let fixes = RapidMode.Problem.allCases.map(\.fix)
        XCTAssertEqual(Set(fixes).count, fixes.count)
    }

    /// SD-A: el arreglo de «falta emparejar» es el PIN dentro de Orbital; importar el archivo queda como segunda opción.
    func testNotPairedIsFixedWithPIN() {
        XCTAssertEqual(RapidMode.Problem.notPaired.fix, .pairWithPIN)
    }

    func testPairingFileShape() throws {
        let good = try PropertyListSerialization.data(fromPropertyList: ["HostID": "x", "HostPrivateKey": Data([1])],
                                                      format: .xml, options: 0)
        XCTAssertTrue(RapidMode.isPairingFile(good))
        XCTAssertFalse(RapidMode.isPairingFile(Data("hola".utf8)))
        let empty = try PropertyListSerialization.data(fromPropertyList: [String: String](), format: .xml, options: 0)
        XCTAssertFalse(RapidMode.isPairingFile(empty))
    }

    /// JT-B: Orbital abre con su modo rápido solo las apps que se le preparan (DukeX, con el parche JT-3); las demás van por
    /// StikDebug. Agregar una aquí sin su parche la dejaría esperando el modo rápido para siempre.
    func testOnlyPatchedAppsOpenWithRapidMode() {
        // Un juego nunca deja la pantalla negra esperando (3 dic 2026, el iPhone de Fer se colgó con DukeX en la 3004). El
        // motor 2 (con vigilante) y DukeX con 2 pedidos al depurador se probaron de punta a punta en el iPhone de Fer esa
        // misma noche (Battlefront II, ~5 s, sin StikDebug), y luego iCube (Pikmin): solo esas dos. Otra app entra hasta probarla igual en un iPhone.
        XCTAssertEqual(GameEngine.all.compactMap(\.rapidBundleID), ["mx.iracheta.orbital.xbox", "mx.iracheta.orbital.gamecube"],
                       "el modo rápido de Orbital, solo en apps probadas en un iPhone de punta a punta (hoy DukeX e iCube)")
        for engine in GameEngine.all where engine.rapidBundleID != nil {
            XCTAssertTrue(engine.needsJIT && engine.ours, "\(engine.id): solo apps nuestras que necesitan el modo rápido")
        }
    }

    /// 8 dic 2026: con todo apagado, una utun del sistema contaba como VPN y Orbital nunca prendía la suya.
    func testOnlyTheRapidTunnelCountsAsVPN() {
        XCTAssertTrue(RapidMode.isRapidTunnel(ipv4: 0x0A07_0000))   // 10.7.0.0
        XCTAssertTrue(RapidMode.isRapidTunnel(ipv4: 0x0A07_0001))   // 10.7.0.1
        XCTAssertFalse(RapidMode.isRapidTunnel(ipv4: 0x6440_0001))  // 100.64.0.1 (Tailscale)
        XCTAssertFalse(RapidMode.isRapidTunnel(ipv4: 0xC0A8_0001))  // 192.168.0.1
    }
}
