import XCTest

/// Un valor del entorno que no sabe decir «no cambié» hace que SwiftUI repinte todo lo que lo lee en cada pasada: así se
/// congeló la ruleta en iOS 27 y así redibujaba de más la puerta del nombre (`TitleDoor`, AR1, 1 dic 2026). Todo struct que
/// se pone con `@Entry` es `Equatable` (si guarda una acción, compara solo lo que cambia lo que hace).
final class EnvironmentEquatableTests: XCTestCase {
    func testEntryStructsAreEquatable() throws {
        var repo = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { repo.deleteLastPathComponent() }
        let root = repo.appendingPathComponent("ios/App/Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)).allObjects
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        let text = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
        let entry = try NSRegularExpression(pattern: #"@Entry var \w+(?:: ([A-Z]\w+)\??)?(?: = ([A-Z]\w+)\()?"#)
        var types = Set<String>()
        for m in entry.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            for i in 1...2 { if let r = Range(m.range(at: i), in: text) { types.insert(String(text[r])) } }
        }
        var problems: [String] = []
        for type in types.sorted() {
            guard let decl = try NSRegularExpression(pattern: #"\bstruct "# + type + #"\b([^{]*)\{"#)
                .firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let r = Range(decl.range(at: 1), in: text) else { continue }   // no es nuestro, o es una clase (cuenta por identidad)
            if !text[r].contains("Equatable") { problems.append(type) }
        }
        XCTAssertTrue(problems.isEmpty, "Estos valores del entorno no son Equatable y hacen repintar de más: " + problems.joined(separator: ", "))
    }
}
