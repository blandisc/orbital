import XCTest

/// Regla «El avance se ve igual en toda la app» (11 dic 2026): la barra de la temporada en la ficha era la nativa
/// (`ProgressView`), que en la Mac sale azul de sistema y gruesa, mientras Canales, Biblioteca y Seguir viendo usan la de la
/// app (`DSProgress`). Las pantallas dibujan el avance con `DSProgress`.
extension DesignRulesTests {
    func testScreensDrawProgressWithTheAppsBar() throws {
        for file in try sources(["Screens"]) {
            for (i, line) in file.lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                XCTAssertFalse(line.contains("ProgressView(value"), "\(file.path):\(i + 1): el avance va con `DSProgress`, no con `ProgressView(value:)`")
            }
        }
    }
}

/// Regla «Un botón de solo ícono dice qué hace al pasar el puntero» (11 dic 2026, crítica de la Mac): el círculo común
/// (`DSIconButton`) y «Más» (`DSMoreMenu`) llevan `.help` con su nombre.
extension DesignRulesTests {
    func testIconButtonsExplainThemselvesOnHover() throws {
        let file = try XCTUnwrap(try sources(["Design"]).first { $0.path.hasSuffix("Buttons.swift") })
        let code = file.lines.joined(separator: "\n")
        for piece in ["struct DSIconButton", "struct DSMoreMenu"] {
            let start = try XCTUnwrap(code.range(of: piece), "falta \(piece)")
            let rest = code[start.upperBound...]
            let end = rest.range(of: "\n}\n")?.lowerBound ?? rest.endIndex
            XCTAssertTrue(rest[..<end].contains(".help(Text("), "\(piece) dice qué hace con el puntero (`.help`)")
        }
    }
}
