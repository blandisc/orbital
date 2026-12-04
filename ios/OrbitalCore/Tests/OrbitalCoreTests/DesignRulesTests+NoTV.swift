import XCTest
import OrbitalCore

/// TV1-B (Fernando, 30 nov 2026: «ve con tu recomendación»): si ya conectaste tu TV y hoy no contesta, Inicio lo dice arriba con
/// el mismo aviso de «Sin internet» y «Reintentar». Quien nunca conectó una TV no ve nada (ni invitaciones a conectarla).
/// Regla en `docs/ios-interfaz.md` § «Sin TV».
extension DesignRulesTests {
    func testHomeSaysTheTVIsOffOnlyIfYouHadOne() throws {
        let all = try sources()
        let home = try XCTUnwrap(all.first { $0.path.hasSuffix("Screens/HomeView.swift") }).lines
        let at = try XCTUnwrap(home.firstIndex { $0.contains("DegradedNotice(state: .down(.orbital)") },
                               "Inicio no avisa cuando tu TV no contesta")
        XCTAssertTrue(home[at - 1].contains("tvSilent"), "el aviso de la TV no pasa por `tvSilent`")
        let flags = try XCTUnwrap(all.first { $0.path.hasSuffix("Screens/HomeView+Flags.swift") }).lines.joined(separator: "\n")
        let gate = try XCTUnwrap(flags.components(separatedBy: "var tvSilent").last)
        XCTAssertTrue(gate.contains("isConfigured"), "el aviso de la TV sale también a quien nunca conectó una")
        XCTAssertTrue(gate.contains("unreachable"), "el aviso de la TV no espera a que de verdad no conteste")
        XCTAssertTrue(gate.contains("isOnline"), "sin internet ya lo dice «Sin internet»: dos avisos para lo mismo")
        XCTAssertTrue((home[at] + home[at + 1]).contains("dismiss:"), "el aviso de la TV no deja descartarlo (Fernando, 4 dic 2026)")
        XCTAssertEqual(Degraded.down(.orbital).action, .retry)
        XCTAssertEqual(Degraded.down(.orbital).symbol, "tv.slash", "el ícono de la TV, como en el control")
    }
}
