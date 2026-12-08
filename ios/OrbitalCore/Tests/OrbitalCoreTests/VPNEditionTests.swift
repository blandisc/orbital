import XCTest

/// VP-1 (7 dic 2026): la VPN local del modo rápido (`OrbitalVPN.appex`) solo se queda en Orbital Ultra en el iPhone. Un paso
/// de `ios/App/project.yml` la quita en Plus, la App Store y la Mac; esta prueba falla si deja de exigir las tres cosas, y si
/// la extensión empieza a mandar algo fuera del propio iPhone (otra ruta que no sea 10.7.0.1).
final class VPNEditionTests: XCTestCase {
    private var app: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("App")
    }

    func testStepKeepsTheVPNOnlyInUltraOnIPhone() throws {
        let yml = try String(contentsOf: app.appendingPathComponent("project.yml"), encoding: .utf8)
        let start = try XCTUnwrap(yml.range(of: "- name: \"VPN local"), "falta el paso de la VPN en project.yml")
        let rest = yml[start.upperBound...]
        let s = String(rest[..<(rest.range(of: "\n      - name: ")?.lowerBound ?? rest.endIndex)])
        XCTAssertTrue(s.contains("[ \"${ORBITAL_EDITION}\" = \"ultra\" ] || keep=no"), "la VPN solo va en Ultra")
        XCTAssertTrue(s.contains("[ \"${IS_MACCATALYST}\" = \"YES\" ] && keep=no"), "la VPN nunca va en la Mac")
        XCTAssertTrue(s.contains("iphoneos|iphonesimulator) ;; *) keep=no"), "solo iPhone y su simulador")
        XCTAssertTrue(s.contains("rm -rf \"$APPEX\""), "fuera de Ultra en el iPhone, se quita")
    }

    func testTheTunnelOnlyRoutesToThisIPhone() throws {
        let provider = try String(contentsOf: app.appendingPathComponent("VPN/PacketTunnelProvider.swift"), encoding: .utf8)
        XCTAssertTrue(provider.contains("includedRoutes = [NEIPv4Route(destinationAddress: Self.deviceAddress, subnetMask: \"255.255.255.255\")]"),
                      "la única ruta es la del propio iPhone")
        XCTAssertFalse(provider.contains("NEIPv4Route.default()"), "la VPN de Orbital nunca toma todo el tráfico")
    }
}
