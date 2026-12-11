import XCTest
import CoreText

/// Regla «La letra que pide la app existe» (11 dic 2026): la app pedía «Inter», pero el archivo se llama por dentro
/// «InterVariable», y en el iPhone y la Mac todo el texto caía a Helvetica sin avisar (Fernando: «no me gusta la letra»).
/// Cada nombre de letra del código tiene que estar dentro de un archivo de `ios/App/Resources/Fonts`.
final class FontNamesTests: XCTestCase {
    private var repo: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url
    }

    func testEveryRequestedFontExistsInTheBundledFiles() throws {
        let fonts = repo.appendingPathComponent("ios/App/Resources/Fonts")
        var names = Set<String>()
        for file in try FileManager.default.contentsOfDirectory(at: fonts, includingPropertiesForKeys: nil) {
            let descriptors = (CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor]) ?? []
            for d in descriptors {
                if let name = CTFontDescriptorCopyAttribute(d, kCTFontNameAttribute) as? String { names.insert(name) }
            }
        }
        XCTAssertFalse(names.isEmpty, "no encontré letras en \(fonts.path)")

        let tokens = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Design/Tokens.swift"), encoding: .utf8)
        let faces = tokens.split(separator: "\n").first { $0.contains("static let titleFace") }.map(String.init) ?? ""
        let requested = faces.matches(of: /"([^"]+)"/).map { String($0.output.1) }
        XCTAssertEqual(requested.count, 2, "no encontré titleFace y textFace en Tokens.swift")
        // Y cualquier `.custom("…")` escrito a mano en las pantallas.
        let sources = repo.appendingPathComponent("ios/App/Sources")
        var literal: [String] = []
        for case let url as URL in FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)! where url.pathExtension == "swift" {
            let code = try String(contentsOf: url, encoding: .utf8)
            literal += code.matches(of: /\.custom\("([^"]+)"/).map { String($0.output.1) }
        }
        for name in requested + literal {
            XCTAssertTrue(names.contains(name), "la letra «\(name)» no existe en los archivos de letras (hay: \(names.sorted().joined(separator: ", "))); el sistema la cambiaría por Helvetica")
        }
    }
}
