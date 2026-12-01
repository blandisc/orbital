import XCTest

/// Las cuatro superficies: una pantalla completa se cierra con Esc (iPad con teclado, Mac), igual que las hojas
/// (`escapeCloses`). 30 nov 2026: el Wrapped, la ruleta de Los Simpson, el lector de QR y el lanzador de juegos no se
/// cerraban con el teclado. Una pantalla completa nueva entra a esta lista con su Esc. La guía (con «Ahora no» en cada paso) y
/// el reproductor (con sus controles) tienen su propia salida. El lanzador de juegos se abre desde su ficha, desde «Seguir jugando»
/// en Inicio (UX2-A) y desde «Jugar» en la portada de Juegos (HR1): la misma pantalla, tres puertas. Las hojas en la mitad
/// derecha del Duo abierto (`AppSheet.swift`) también son una cubierta (30 nov 2026).
extension DesignRulesTests {
    static let fullScreens = ["WrappedView.swift", "SimpsonsRoulette.swift", "QRScanner.swift", "GameLaunchView.swift", "LessonView.swift", "AppSheet.swift"]

    func testEveryFullScreenClosesWithEscape() throws {
        let files = try sources()
        var missing: [String] = []
        for name in Self.fullScreens {
            guard let file = files.first(where: { $0.name == name }) else { missing.append("\(name): no está"); continue }
            let text = file.lines.joined(separator: "\n")
            if !(text.contains(".cancelAction") || text.contains("onKeyPress(.escape") || text.contains("escapeCloses()")) { missing.append(name) }
        }
        check(missing, "Cada pantalla completa se cierra con Esc (.keyboardShortcut(.cancelAction) o onKeyPress(.escape))")
        let presented = hits(#"\.fullScreenCover\("#, in: files)
        XCTAssertLessThanOrEqual(presented.count, 12, "Una pantalla completa nueva: agrégala a fullScreens con su Esc y sube este número\n" + presented.joined(separator: "\n"))
    }
}
