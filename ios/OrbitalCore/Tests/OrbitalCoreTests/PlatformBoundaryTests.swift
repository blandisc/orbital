import XCTest

/// iPhone, iPad y Mac con una sola app (`docs/producto/ipad-y-mac-2026-10.md`): lo que depende del aparato o de la pantalla
/// vive solo en `ios/App/Sources/Platform/`. Las pantallas deciden por el espacio de su ventana, nunca por «qué aparato es».
/// Lo que queda fuera es la lista de pendientes: solo puede encogerse.
final class PlatformBoundaryTests: XCTestCase {
    var repo: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url
    }

    /// Mide la pantalla en vez de la ventana, pregunta qué aparato es, fuerza el giro o supone una sola ventana. «¿Es iPad?»
    /// tampoco: el iPhone Duo abierto tiene el espacio de un iPad (26 nov 2026); la pantalla pregunta por el espacio.
    static let deviceAPI = #"UIScreen|UIDevice|userInterfaceIdiom|requestGeometryUpdate|supportedInterfaceOrientations|AppDelegate\.orientations|connectedScenes|import ActivityKit|MPVolumeView|platform == "ipad""#

    /// Pendientes por archivo (ruta desde `ios/App/Sources/`): cuántos usos quedan. Al quitar uno, baja aquí el número.
    static let pending: [String: Int] = [
        "App/AppDelegate.swift": 1,   // el método del AppDelegate que iOS pregunta (responde `Orientation.supported`)
        "Screens/OrbitalDevicesSection.swift": 1,   // el nombre del aparato que se le dice a la TV («ipad» o «iphone»), no un acomodo
    ]

    func testDeviceSpecificCodeLivesInPlatform() throws {
        let sources = repo.appendingPathComponent("ios/App/Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)).allObjects
        XCTAssertFalse(files.isEmpty, "falta ios/App/Sources")
        let pattern = try NSRegularExpression(pattern: Self.deviceAPI)
        var found: [String: Int] = [:]
        for case let file as URL in files where file.pathExtension == "swift" {
            let relative = file.path.replacingOccurrences(of: sources.path + "/", with: "")
            if relative.hasPrefix("Platform/") { continue }
            let text = try String(contentsOf: file, encoding: .utf8)
            for line in text.components(separatedBy: "\n") {
                let code = line.trimmingCharacters(in: .whitespaces)
                if code.hasPrefix("//") { continue }
                let hits = pattern.numberOfMatches(in: code, range: NSRange(code.startIndex..., in: code))
                if hits > 0 { found[relative, default: 0] += hits }
            }
        }
        var problems: [String] = []
        for (file, count) in found.sorted(by: { $0.key < $1.key }) {
            let allowed = Self.pending[file] ?? 0
            if count > allowed { problems.append("\(file): \(count) usos de API del aparato (permitidos \(allowed)). Muévelos a Platform/ o decide por el tamaño de la ventana") }
            if count < allowed { problems.append("\(file): quedan \(count), la lista dice \(allowed). ¡Bien! Baja el número en `pending`") }
        }
        for (file, allowed) in Self.pending where found[file] == nil {
            problems.append("\(file): ya no tiene usos (la lista dice \(allowed)). Quítalo de `pending`")
        }
        XCTAssertTrue(problems.isEmpty, "Código del aparato fuera de Platform/ (docs/producto/ipad-y-mac-2026-10.md):\n" + problems.joined(separator: "\n"))
    }

    /// Las ventanas se buscan solo en `AppWindows` (`Platform/Orientation.swift`), que pone primero la que está al frente.
    /// Cada lugar las buscaba a su modo y con dos ventanas en el iPad o la Mac tomaba la primera que se abrió (AR4, 1 dic 2026).
    func testWindowsGoThroughAppWindows() throws {
        let root = repo.appendingPathComponent("ios/App")   // los motores (Engines/) son paquetes aparte, sin `AppWindows`; `Build/` es la copia local de paquetes de Xcode (ignorada por git)
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)).allObjects
        var problems: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" && !file.path.contains("/Tests/") && !file.path.contains("/UITests/") && !file.path.contains("/.build/") && !file.path.contains("/App/Build/") {
            if file.path.hasSuffix("App/Sources/Platform/Orientation.swift") { continue }
            let text = try String(contentsOf: file, encoding: .utf8)
            for line in text.components(separatedBy: "\n") where line.contains("connectedScenes") && !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                problems.append(file.lastPathComponent)
            }
        }
        XCTAssertTrue(problems.isEmpty, "Busca la ventana con `AppWindows`, no con `connectedScenes`: " + problems.joined(separator: ", "))
    }

    /// Orbital es de una sola ventana: el tamaño vive en un solo lugar (`WindowMetrics.shared`). Si algún día se abren varias
    /// ventanas en el iPad o la Mac, cada una debe medir lo suyo antes de prenderlo (AR7, 1 dic 2026): con dos, las dos
    /// creerían medir lo mismo.
    func testOneWindowWhileSizeIsShared() throws {
        let yml = try String(contentsOf: repo.appendingPathComponent("ios/App/project.yml"), encoding: .utf8)
        let metrics = try String(contentsOf: repo.appendingPathComponent("ios/App/Sources/Platform/WindowMetrics.swift"), encoding: .utf8)
        if metrics.contains("static let shared") {
            XCTAssertFalse(yml.contains("UIApplicationSupportsMultipleScenes: true") || yml.contains("UIApplicationSupportsMultipleScenes: YES"),
                           "Varias ventanas con un solo tamaño compartido: pasa `WindowMetrics` a cada ventana primero")
        }
    }

    /// La vibración pasa por `dsFeedback` (`Platform/Haptics.swift`): en el iPad y la Mac no hace nada. Un `sensoryFeedback`
    /// directo tronaba la app en el iPad al abrir el reproductor (10 nov 2026).
    func testHapticsGoThroughDSFeedback() throws {
        let sources = repo.appendingPathComponent("ios/App/Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)).allObjects
        var problems: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            let relative = file.path.replacingOccurrences(of: sources.path + "/", with: "")
            if relative == "Platform/Haptics.swift" { continue }
            let text = try String(contentsOf: file, encoding: .utf8)
            for (n, line) in text.components(separatedBy: "\n").enumerated() where line.contains("sensoryFeedback(") {
                if line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
                problems.append("\(relative):\(n + 1)")
            }
        }
        XCTAssertTrue(problems.isEmpty, "Usa `.dsFeedback(…)` en vez de `.sensoryFeedback(…)` (solo el iPhone vibra):\n" + problems.joined(separator: "\n"))
    }
}
