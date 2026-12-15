import XCTest

/// En las pruebas de interfaz se espera a que aparezca lo que importa, no un tiempo fijo (PR4-B, Fernando, 15 dic 2026: las
/// esperas fijas sumaban ~24 min). Una espera fija (`sleep(`, `usleep(`, `Thread.sleep`) solo se queda si la prueba de verdad
/// mide un tiempo, con `espera-fija: <porqué>` en el mismo renglón. Lo de esperar vive en `ios/App/UITests/Esperas.swift`.
final class UITestFixedWaitTests: XCTestCase {
    func testUITestsWaitForWhatMattersNotAFixedTime() throws {
        let base = SourceCache.repo.appendingPathComponent("ios/App/UITests")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)).allObjects
        let fixed = try NSRegularExpression(pattern: #"(?<![A-Za-z_])(u?sleep\(|Thread\.sleep)"#)
        var found: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            for (i, line) in try SourceCache.lines(file).enumerated() {
                let code = line.trimmingCharacters(in: .whitespaces)
                if code.hasPrefix("//") { continue }
                let range = NSRange(code.startIndex..., in: code)
                if fixed.firstMatch(in: code, range: range) != nil, !code.contains("espera-fija:") {
                    found.append("\(file.lastPathComponent):\(i + 1)")
                }
            }
        }
        XCTAssertGreaterThan(files.count, 10, "encontró las pruebas de interfaz")
        XCTAssertEqual(found, [], "espera fija sin «espera-fija: <porqué>»: espera a que aparezca lo que importa (Esperas.swift)")
    }
}
