import XCTest

/// Reglas de estabilidad (revisión del 9 dic 2026, docs/producto/revision-2026-12-09). Cada una cuida algo que la persona
/// nota: un archivo a medias, una demostración que se cuela en la app de verdad o una espera que sigue tras cerrar la pantalla.
final class StabilityRulesTests: XCTestCase {
    var repo: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url
    }

    func swiftFiles(_ dirs: [String]) throws -> [URL] {
        try dirs.flatMap { dir -> [URL] in
            let root = repo.appendingPathComponent(dir)
            return try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)).allObjects
                .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        }
    }

    /// Regla: un archivo se escribe completo o no se escribe (`.atomic`): si la app se cierra a medias, queda el de antes.
    /// Solo las bitácoras que se van sumando línea a línea (`else { … }` tras abrirlas para agregar) y Perf quedan fuera.
    func testArchivosSeEscribenCompletos() throws {
        var offenders: [String] = []
        for file in try swiftFiles(["ios/App/Sources", "ios/App/Shared", "ios/OrbitalCore/Sources"]) where file.lastPathComponent != "Perf.swift" {
            for (i, line) in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").enumerated() {
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("//") || t.hasPrefix("else {") { continue }
                if line.contains(".write(to:"), !line.contains("atomic") { offenders.append("\(file.lastPathComponent):\(i + 1)") }
            }
        }
        XCTAssertEqual(offenders, [], "Escribe con `options: .atomic` (un archivo a medias rompe lo guardado)")
    }

    /// Regla: la demostración no se prende en la app de verdad. En Screens/, `Demo.has` y `Demo.isOn` van dentro de
    /// `#if DEBUG`; los de hoy son un tope que solo puede bajar.
    static let demoOutsideDebugCeiling = 43

    func testDemoEnPantallasSoloEnDebug() throws {
        var count = 0
        for file in try swiftFiles(["ios/App/Sources/Screens"]) {
            var stack: [Bool] = []
            for line in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n") {
                let t = line.trimmingCharacters(in: .whitespaces)
                // `DEBUG` y `MAC_DRIVE` (compilaciones de medición) no llegan a la app de verdad.
                let quiet = { (t: String) in (t.contains("DEBUG") || t.contains("MAC_DRIVE")) && !t.contains("!") }
                if t.hasPrefix("#if") { stack.append(quiet(t)); continue }
                if t.hasPrefix("#elseif") { if !stack.isEmpty { stack[stack.count - 1] = quiet(t) }; continue }
                if t.hasPrefix("#else") { if !stack.isEmpty { stack[stack.count - 1] = false }; continue }
                if t.hasPrefix("#endif") { _ = stack.popLast(); continue }
                if t.hasPrefix("//") || stack.contains(true) { continue }
                count += line.components(separatedBy: "Demo.has(").count - 1 + line.components(separatedBy: "Demo.isOn").count - 1
            }
        }
        XCTAssertLessThanOrEqual(count, Self.demoOutsideDebugCeiling, "Demo.has / Demo.isOn nuevo fuera de `#if DEBUG` en Screens/ (\(count))")
    }

    /// Regla: una espera dice qué pasa si la cancelan. `Task.nap` no se puede ignorar sin `_ =` (sin `@discardableResult`).
    func testLaEsperaNoSeIgnora() throws {
        let nap = try String(contentsOf: repo.appendingPathComponent("ios/OrbitalCore/Sources/OrbitalCore/TaskNap.swift"), encoding: .utf8)
        XCTAssertFalse(nap.contains("@discardableResult"), "Un ciclo hace `guard await Task.nap(…) else { return }`")
    }
}
