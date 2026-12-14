import XCTest
@testable import OrbitalCore

/// 2e (auditoría de Switch sin emulador, 14 dic 2026): las apps de Switch que arma tu Mac dejan de abrir cuando vence su firma.
final class SwitchSigningTests: XCTestCase {
    /// 2e: el certificado vence el 13 jun 2027; Orbital avisa desde un mes antes y, ya vencido, lo dice.
    func testTheSigningWarnsAMonthBefore() {
        let day: TimeInterval = 86_400
        let expires = SwitchSigning.expires
        XCTAssertNil(SwitchSigning.notice(now: expires.addingTimeInterval(-31 * day)))
        XCTAssertEqual(SwitchSigning.notice(now: expires.addingTimeInterval(-29 * day)), .soon)
        XCTAssertEqual(SwitchSigning.notice(now: expires.addingTimeInterval(day)), .expired)
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: expires)
        XCTAssertEqual([parts.year, parts.month, parts.day], [2027, 6, 13])
    }

    /// 7: sin juegos que tu Mac te armó no hay nada que avisar; uno armado después de vencer ya va firmado de nuevo.
    func testOnlyWhenYourMacBuiltSomethingAndNotForever() {
        let e = SwitchSigning.expires
        XCTAssertNil(SwitchSigning.notice(now: e.addingTimeInterval(-86_400), builtByMac: false))
        XCTAssertEqual(SwitchSigning.notice(now: e.addingTimeInterval(86_400), builtByMac: true, lastBuilt: e.addingTimeInterval(-90 * 86_400)), .expired)
        XCTAssertNil(SwitchSigning.notice(now: e.addingTimeInterval(9 * 86_400), builtByMac: true, lastBuilt: e.addingTimeInterval(86_400)))
    }
}
