import XCTest

/// Un archivo bajado o guardado nunca queda a medias (10 dic 2026): se reemplaza de un golpe (`replaceItemAt`, o
/// `JuegoBajada.ponerEnSuLugar`), no se borra el de antes y luego se mueve el nuevo. Si iOS cerraba la app entre los dos
/// pasos, el juego quedaba sin su archivo y había que bajarlo otra vez.
extension DesignRulesTests {
    func testAFileIsReplacedWithoutAGap() throws {
        let fm = FileManager.default
        var offenders: [String] = []
        for folder in ["ios/App/Sources", "ios/Engines/OrbitalPartidas/Sources", "ios/Engines/OrbitalDeltaMotor/Sources"] {
            let base = repo.appendingPathComponent(folder)
            guard let files = fm.enumerator(at: base, includingPropertiesForKeys: nil)?.allObjects as? [URL] else { continue }
            for file in files where file.pathExtension == "swift" {
                let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
                for (i, line) in lines.enumerated().dropFirst() where line.contains(".moveItem(at:") {
                    let previous = lines[i - 1]
                    guard previous.contains(".removeItem(at:"),
                          let moved = line.range(of: "to: ").map({ line[$0.upperBound...].prefix { $0 != ")" } }),
                          previous.contains("removeItem(at: \(moved))") else { continue }
                    offenders.append("\(file.lastPathComponent):\(i + 1)")
                }
            }
        }
        XCTAssertEqual(offenders, [], "se borra el archivo y luego se mueve el nuevo: usa replaceItemAt / ponerEnSuLugar")
    }
}
