import XCTest

/// Nada se vuelve un monolito sin que se note: ningún archivo de Swift de la app o del paquete pasa de `budget` líneas.
/// Los que hoy lo pasan están en `pending` con su tamaño: solo pueden encogerse (al partir uno, bájalo o quítalo de la lista).
final class FileBudgetTests: XCTestCase {
    var repo: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url
    }

    static let budget = 600
    /// Margen para no pedir que se baje el número con cada línea que se quita.
    static let slack = 100
    static let roots = ["ios/App/Sources", "ios/App/Widgets", "ios/App/Shared", "ios/OrbitalCore/Sources"]
    /// Y las fuentes de cada paquete de `ios/Engines` (ronda 7 de Partidas, 14 dic 2026: `OrbitalPartidas.swift` llegó a
    /// 1039 sin que esta prueba lo viera).
    var allRoots: [String] {
        let engines = (try? FileManager.default.contentsOfDirectory(atPath: repo.appendingPathComponent("ios/Engines").path)) ?? []
        return Self.roots + engines.sorted().map { "ios/Engines/\($0)/Sources" }
            .filter { FileManager.default.fileExists(atPath: repo.appendingPathComponent($0).path) }
    }

    /// Pendientes (ruta desde `ios/`): su tamaño el día de la auditoría (29 oct 2026). Solo puede bajar.
    /// 25 nov 2026: seis crecieron en las tandas del 24–25 nov (Mac, mosaico, guía). 27 nov 2026: se partieron (Tokens+Imagery,
    /// MacDrive, TitleTypes, OrbitalRemote+Choices, Routes, TitleMeasure, ContinueSortMenu, HomeView+Flags); quedan dos, con su tamaño nuevo.
    static let pending: [String: Int] = [
        "App/Sources/Screens/TitleView.swift": 625,   // 7 dic 2026: guardar y bajar con un toque pasaron a TitleView+Descargas
        "Engines/OrbitalPartidas/Sources/OrbitalPartidas/JuegoBajada.swift": 1622,   // 14 dic 2026: al sumar ios/Engines
    ]

    func testNoSwiftFileOutgrowsItsBudget() throws {
        let ios = repo.appendingPathComponent("ios")
        var sizes: [String: Int] = [:]
        for root in allRoots {
            let files = try XCTUnwrap(FileManager.default.enumerator(at: repo.appendingPathComponent(root), includingPropertiesForKeys: nil)).allObjects
            for case let file as URL in files where file.pathExtension == "swift" {
                let relative = file.path.replacingOccurrences(of: ios.path + "/", with: "")
                sizes[relative] = try String(contentsOf: file, encoding: .utf8).filter { $0 == "\n" }.count   // como `wc -l`
            }
        }
        XCTAssertGreaterThan(sizes.count, 100, "faltan las fuentes de ios/")
        XCTAssertNotNil(sizes["Engines/OrbitalPartidas/Sources/OrbitalPartidas/OrbitalPartidas.swift"], "también ios/Engines")
        var problems: [String] = []
        for (file, lines) in sizes.sorted(by: { $0.key < $1.key }) {
            let allowed = Self.pending[file] ?? Self.budget
            if lines > allowed { problems.append("\(file): \(lines) líneas (tope \(allowed)). Pártelo por responsabilidad en vez de seguir creciendo") }
            if let listed = Self.pending[file], lines < listed - Self.slack { problems.append("\(file): ya tiene \(lines), la lista dice \(listed). ¡Bien! Baja el número en `pending`") }
        }
        for (file, listed) in Self.pending {
            if sizes[file] == nil { problems.append("\(file): ya no existe (la lista dice \(listed)). Quítalo de `pending`") }
            else if sizes[file]! <= Self.budget { problems.append("\(file): ya cabe en el tope (\(sizes[file]!) líneas). Quítalo de `pending`") }
        }
        XCTAssertTrue(problems.isEmpty, "Archivos fuera de presupuesto:\n" + problems.joined(separator: "\n"))
    }
}
