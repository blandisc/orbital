import XCTest

/// «La pista de un campo se lee» (docs/ios-interfaz.md): un campo sobre una tarjeta de Orbital (`dsCard`) lleva su pista en
/// `DS.textMuted` (`prompt:`). La del sistema es gris al 30 % y sobre el vidrio claro casi no se veía (30 nov 2026:
/// «Tu usuario» y «Tu contraseña» de Más subtítulos, la clave de Real-Debrid, «Escribir en la TV», las notas de un juego).
extension DesignRulesTests {
    func testFieldHintsOnCardsAreReadable() throws {
        for file in try sources() {
            for (i, line) in file.lines.enumerated()
            where line.range(of: #"(TextField|SecureField)\(""#, options: .regularExpression) != nil {
                let after = file.lines[i..<min(i + 16, file.lines.count)].joined(separator: "\n")
                XCTAssertFalse(after.contains(".dsCard("),
                               "\(file.name):\(i + 1): un campo sobre tarjeta lleva su pista con `prompt: Text(…).foregroundStyle(DS.textMuted)`")
            }
        }
    }
}
