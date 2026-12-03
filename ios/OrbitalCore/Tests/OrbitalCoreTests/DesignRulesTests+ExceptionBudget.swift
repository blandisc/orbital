import XCTest

/// Las excepciones al sistema son contadas y solo bajan (3 dic 2026, auditoría de toda la app: 252 líneas con `ds-exception`
/// y ningún tope; cualquiera podía sumar otra). Una pieza nueva usa una receta o un token; si de verdad no cabe, primero se
/// quita una excepción vieja o se crea la receta. Al quitar excepciones, baja el tope aquí (nunca sube sin el OK de Fernando).
/// Regla en `docs/sistema-de-diseno.md` § «Excepciones contadas». La TV tiene su tope en `tests/web/design-system.test.mjs`.
extension DesignRulesTests {
    /// Todas las de la app.
    static let exceptionBudget = 221
    /// Las que no son dibujo (`BrandGuide*`, `StoryScenes*`) ni la definición de un token (`Tokens*`): las de las pantallas.
    static let screenExceptionBudget = 138

    func testExceptionsOnlyGoDown() throws {
        let root = repo.appendingPathComponent("ios/App/Sources")
        var all = 0, screens = 0
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)).allObjects
        for case let file as URL in files where file.pathExtension == "swift" {
            let n = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").filter { $0.contains("ds-exception") }.count
            all += n
            let name = file.lastPathComponent
            if !["Tokens", "BrandGuide", "StoryScenes"].contains(where: name.hasPrefix) { screens += n }
        }
        XCTAssertLessThanOrEqual(all, Self.exceptionBudget, "Más excepciones al sistema (\(all) > \(Self.exceptionBudget)): usa una receta o un token")
        XCTAssertLessThanOrEqual(screens, Self.screenExceptionBudget, "Más excepciones en pantallas (\(screens) > \(Self.screenExceptionBudget)): usa una receta o un token")
        // Si bajaron, el tope también baja: así no queda hueco para que vuelvan a subir.
        XCTAssertEqual(all, Self.exceptionBudget, "Quitaste excepciones: baja exceptionBudget a \(all)")
        XCTAssertEqual(screens, Self.screenExceptionBudget, "Quitaste excepciones: baja screenExceptionBudget a \(screens)")
    }
}
