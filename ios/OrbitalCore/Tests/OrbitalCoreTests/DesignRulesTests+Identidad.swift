import XCTest

/// Rapidez (auditoría del 9 dic 2026): una lista reconoce cada renglón por lo que es, no por su lugar, y ninguna pantalla
/// arma un formateador cada vez que se pinta. Por su lugar (`id: \.offset`, `indices, id: \.self`), al cambiar la portada o
/// llegar un dato SwiftUI rehace cada renglón y pierde su animación; un formateador nuevo en cada pasada pesaba en el
/// reproductor y en Ajustes. Regla en `docs/ios-interfaz.md` § «Cambiar de pantalla no relee nada…».
extension DesignRulesTests {
    func testRowsKeepTheirIdentityAndFormattersAreBuiltOnce() throws {
        let files = try sources(["Design", "Screens"])
        // 1 · Por su lugar solo lo que de veras es un lugar (los pasos fijos de una lección, las barras de una gráfica): el
        // número no puede crecer. Lo que llega de la red o cambia de orden va por su id.
        let byPlace = files.flatMap { file in
            file.lines.filter { $0.contains(#"id: \.offset"#) || $0.contains(#"indices, id: \.self"#) }.map { "\(file.name): \($0)" }
        }
        XCTAssertLessThanOrEqual(byPlace.count, Self.placeIdentityCeiling,
                                 "Un ForEach nuevo por su lugar: usa el id de lo que pinta.\n" + byPlace.joined(separator: "\n"))
        for hot in ["PlayerControls.swift", "Remote.swift", "HomeView.swift"] {
            XCTAssertFalse(byPlace.contains { $0.hasPrefix(hot + ":") }, "\(hot) se repinta seguido: sus renglones van por su id")
        }

        // 2 · Un formateador se arma una vez (`static let`, o uno por idioma en su caché), nunca dentro de lo que se pinta.
        let formatter = try NSRegularExpression(pattern: #"(Date|Number|RelativeDateTime|DateComponents|ByteCount|Measurement|List)Formatter\(\)"#)
        var built: [String] = []
        for file in files {
            for (n, line) in file.lines.enumerated() where formatter.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                let context = file.lines[max(0, n - 3)...n]
                if context.contains(where: { $0.contains("static let") || $0.contains("?? {") }) { continue }
                built.append("\(file.name): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        XCTAssertEqual(built, [], "Arma el formateador una vez (static let o caché por idioma), no al pintar")
    }

    /// Los que quedan por su lugar y lo son de veras (pasos fijos, letras de un logo, barras). Solo puede bajar.
    static let placeIdentityCeiling = 35
}
