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
        // Un juego nunca deja la pantalla negra esperando (3 dic 2026, el iPhone de Fer se colgó con DukeX en la 3004):
        // ninguna app va por el modo rápido de Orbital hasta probarlo de punta a punta en un iPhone de prueba, con el
        // vigilante del motor y la app cerrándose sola cuando el modo rápido no llega (docs/ios-interfaz.md).
        XCTAssertEqual(GameEngine.all.compactMap(\.rapidBundleID), [],
                       "el modo rápido de Orbital sigue apagado: «Jugar» va por StikDebug hasta probarlo en un iPhone de prueba")
        for engine in GameEngine.all where engine.rapidBundleID != nil {
            XCTAssertTrue(engine.needsJIT && engine.ours, "\(engine.id): solo apps nuestras que necesitan el modo rápido")
        }
    }
}
