import XCTest

/// Las excepciones al sistema son contadas y solo bajan (3 dic 2026, auditoría de toda la app: 252 líneas con `ds-exception`
/// y ningún tope; cualquiera podía sumar otra). Una pieza nueva usa una receta o un token; si de verdad no cabe, primero se
/// quita una excepción vieja o se crea la receta. Al quitar excepciones, baja el tope aquí (nunca sube sin el OK de Fernando).
/// Regla en `docs/sistema-de-diseno.md` § «Excepciones contadas». La TV tiene su tope en `tests/web/design-system.test.mjs`.
extension DesignRulesTests {
    /// Todas las de la app.
    static let exceptionBudget = 216
    /// Las que no son dibujo (`BrandGuide*`, `StoryScenes*`) ni la definición de un token (`Tokens*`): las de las pantallas.
    static let screenExceptionBudget = 133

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

    /// Un aire es un token (`DS.Space`) o la medida con nombre de su dibujo, nunca un número suelto en `.padding(…)` (9 dic
    /// 2026: el dibujo de la guía tenía tres sin marcar). Si de verdad no cabe, lleva su `ds-exception` y cuenta en el tope.
    func testPaddingIsNeverABareNumber() throws {
        let files = try sources()
        check(hits(#"\.padding\((\.[a-zA-Z]+, *)?(-?[0-9.]+|[^)(]*\? *[0-9.]+ *: *[0-9.]+)\)"#, in: files, unless: "ds-exception"),
              "Aire con número suelto: usa DS.Space o la medida con nombre de su dibujo")
    }

    /// Cargar es una sola pieza: `DSLoadingState` (un área o el botón grande del reproductor). Nadie arma su ruedita aparte.
    func testLoadingUsesTheCatalog() throws {
        let files = try sources()
        check(hits(#"struct [A-Za-z]*(Spinner|Loading)[A-Za-z]*: *View"#, in: files, skip: { ["Feedback.swift", "Surfaces.swift"].contains($0.name) }),
              "Una ruedita propia: usa DSLoadingState (size: .area o .player)")
    }

    /// Cada pieza del catálogo (`design/catalogo-iphone.json`) la usa al menos una pantalla: lo que nadie usa se borra.
    func testCatalogPiecesAreUsed() throws {
        let data = try Data(contentsOf: repo.appendingPathComponent("design/catalogo-iphone.json"))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let pieces = json["piezas"] as? [String] ?? []
        let files = try sources().filter { $0.name != "ComponentPreviews.swift" }
        let unused = pieces.filter { name in
            !files.contains { f in
                // Se usa por su nombre (`DSCard {`) o por su atajo (`.fittedSheet()` de `FittedSheet`).
                let short = name.prefix(1).lowercased() + name.dropFirst()
                return f.lines.contains { line in
                    !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") && !line.contains("struct \(name)") && !line.contains("modifier(\(name)")
                        && (line.range(of: "\\b\(name)\\b", options: .regularExpression) != nil || line.contains(".\(short)("))
                }
            }
        }
        XCTAssertTrue(unused.isEmpty, "Piezas del catálogo que ninguna pantalla usa (bórralas): \(unused)")
    }
}
