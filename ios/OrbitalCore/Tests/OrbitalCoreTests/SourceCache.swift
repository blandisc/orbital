import Foundation

/// Las reglas que leen el código de la app (DesignRulesTests, DesignTests, StabilityRulesTests…) lo leen de aquí: cada archivo
/// del repo se lee y se parte en renglones una sola vez por corrida, no una vez por prueba (15 dic 2026: unas 400 pruebas
/// leían cada una las ~350 pantallas, unos 4 MB, otra vez). Un archivo fuera del repo (los temporales que escribe una prueba)
/// se lee siempre de nuevo: esos sí cambian durante la corrida.
enum SourceCache {
    /// La raíz del repo (este archivo vive en ios/OrbitalCore/Tests/OrbitalCoreTests/).
    static let repo: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url
    }()

    private static let lock = NSLock()
    nonisolated(unsafe) private static var texts: [String: String] = [:]
    nonisolated(unsafe) private static var split: [String: [String]] = [:]

    private static func cacheable(_ url: URL) -> Bool {
        url.isFileURL && url.standardizedFileURL.path.hasPrefix(repo.standardizedFileURL.path + "/") && !url.path.contains("/.build/")
    }

    /// El texto de un archivo (como `String(contentsOf:encoding: .utf8)`).
    static func text(_ url: URL) throws -> String {
        guard cacheable(url) else { return try String(contentsOf: url, encoding: .utf8) }
        let key = url.standardizedFileURL.path
        if let hit = lock.withLock({ texts[key] }) { return hit }
        let read = try String(contentsOf: url, encoding: .utf8)
        lock.withLock { texts[key] = read }
        return read
    }

    /// Sus renglones (como `.components(separatedBy: "\n")`).
    static func lines(_ url: URL) throws -> [String] {
        guard cacheable(url) else { return try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n") }
        let key = url.standardizedFileURL.path
        if let hit = lock.withLock({ split[key] }) { return hit }
        let parts = try text(url).components(separatedBy: "\n")
        lock.withLock { split[key] = parts }
        return parts
    }
}

/// Las reglas buscan con el mismo patrón en miles de renglones: el patrón se compila una vez y se guarda (antes
/// `range(of:options: .regularExpression)` lo compilaba en cada renglón y era lo más lento de las reglas).
enum RegexCache {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var compiled: [String: NSRegularExpression] = [:]

    static func regex(_ pattern: String) -> NSRegularExpression? {
        if let hit = lock.withLock({ compiled[pattern] }) { return hit }
        guard let made = try? NSRegularExpression(pattern: pattern) else { return nil }
        lock.withLock { compiled[pattern] = made }
        return made
    }
}

extension String {
    /// Igual que `range(of: pattern, options: .regularExpression)`, con el patrón compilado una sola vez.
    func range(ofRegex pattern: String) -> Range<String.Index>? {
        guard let regex = RegexCache.regex(pattern) else { return range(of: pattern, options: .regularExpression) }
        guard let match = regex.firstMatch(in: self, range: NSRange(startIndex..., in: self)) else { return nil }
        return Range(match.range, in: self)
    }
}

extension Substring {
    /// Lo mismo sobre un pedazo de texto (`^` y `$` cuentan desde los bordes del pedazo, como antes).
    func range(ofRegex pattern: String) -> Range<String.Index>? {
        guard let regex = RegexCache.regex(pattern) else { return range(of: pattern, options: .regularExpression) }
        guard let match = regex.firstMatch(in: base, range: NSRange(startIndex..<endIndex, in: base)) else { return nil }
        return Range(match.range, in: base)
    }
}
