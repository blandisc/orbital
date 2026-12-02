import CryptoKit
import Foundation
import SQLite3

/// DL-4 (TP-A, Fer, 2 dic 2026): trucos como en Delta para los juegos que se abren dentro. En GB, GBC y GBA se escriben a
/// mano; en el DS también se eligen del catálogo (CheatBase, el mismo que usa Delta). Se guardan por juego junto al ROM, en
/// `trucos.json`; no van a la TV (su emulador no los lee).
public enum InsideCheats {
    public static let file = "trucos.json"

    /// Un truco de un juego.
    public struct Cheat: Codable, Identifiable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        /// Ya con su forma (`XXXXXXXX YYYYYYYY`, una línea por código), como lo recibe el motor.
        public var code: String
        /// El nombre del formato («Action Replay», «GameShark», «Code Breaker», «Game Genie»).
        public var format: String
        public var on: Bool

        public init(id: UUID = UUID(), name: String, code: String, format: String, on: Bool = true) {
            self.id = id; self.name = name; self.code = code; self.format = format; self.on = on
        }
    }

    /// Cómo se escribe un tipo de código: el nombre y la forma de una línea (X, Y y Z son caracteres hexadecimales).
    public struct Format: Equatable, Sendable, Identifiable {
        public let name: String
        public let pattern: String
        public var id: String { name }
        /// Caracteres de una línea, sin separadores.
        public var length: Int { pattern.filter(\.isLetter).count }
    }

    /// Los formatos de cada consola, los mismos que los núcleos de Delta (`supportedCheatFormats`).
    public static func formats(console: String) -> [Format] {
        switch console.lowercased() {
        case "gba":
            [Format(name: "Action Replay", pattern: "XXXXXXXX YYYYYYYY"), Format(name: "GameShark", pattern: "XXXXXXXX YYYYYYYY"),
             Format(name: "Code Breaker", pattern: "XXXXXXXX YYYY")]
        case "gb", "gbc":
            [Format(name: "Game Genie", pattern: "XXX-YYY-ZZZ"), Format(name: "GameShark", pattern: "XXXXXXXX")]
        case "nds", "ds":
            [Format(name: "Action Replay", pattern: "XXXXXXXX YYYYYYYY")]
        default: []
        }
    }

    /// El código ya con su forma, una línea por código; nil si sobra o falta algo o trae letras que no son hexadecimales.
    /// Acepta lo que se pega de una página: espacios, guiones y saltos de línea en cualquier lugar.
    public static func normalize(_ raw: String, format: Format) -> String? {
        let hex = raw.uppercased().filter { !$0.isWhitespace && $0 != "-" && $0 != ":" }
        guard !hex.isEmpty, hex.allSatisfy(\.isHexDigit), hex.count % format.length == 0 else { return nil }
        var chars = Array(hex)[...]
        var lines: [String] = []
        while !chars.isEmpty {
            var line = ""
            for p in format.pattern {
                if p.isLetter { line.append(chars.removeFirst()) } else { line.append(p) }
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Guardar por juego

    public static func load(folder: URL) -> [Cheat] {
        let url = folder.appendingPathComponent(file)
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        do { return try JSONDecoder().decode([Cheat].self, from: Data(contentsOf: url)) } catch { return [] }  // dañado: como si no hubiera
    }

    public static func save(_ cheats: [Cheat], folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(cheats).write(to: folder.appendingPathComponent(file), options: .atomic)
    }

    // MARK: Catálogo del DS (CheatBase)

    /// Un truco del catálogo.
    public struct CatalogCheat: Equatable, Sendable, Identifiable {
        public let id: Int
        public let name: String
        /// Ya con su forma de Action Replay.
        public let code: String
        /// Cómo se activa en el juego («Press Select to activate»), si hace falta.
        public let hint: String?
        public let category: String
    }

    /// Los trucos del catálogo para un ROM (por su SHA-1, como Delta), ordenados por categoría y nombre. Vacío si el juego
    /// no está o el archivo no abre. `db` es la base que trae el motor (tablas `juegos` y `trucos`).
    public static func catalog(sha1: String, db: URL) -> [CatalogCheat] {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(db.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { sqlite3_close(handle); return [] }
        defer { sqlite3_close(handle) }
        let sql = """
            SELECT t.rowid, t.nombre, t.codigo, t.activar, t.categoria FROM trucos t JOIN juegos j ON j.romID = t.romID
            WHERE j.sha1 = ? ORDER BY t.categoria, t.nombre
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, sha1.lowercased(), -1, transient)
        let ar = formats(console: "nds")[0]
        var out: [CatalogCheat] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            func text(_ i: Int32) -> String? { sqlite3_column_text(stmt, i).map { String(cString: $0) } }
            guard let name = text(1), let raw = text(2), let code = normalize(raw, format: ar) else { continue }
            let hint = text(3).flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
            out.append(CatalogCheat(id: Int(sqlite3_column_int64(stmt, 0)), name: name, code: code, hint: hint,
                                    category: text(4) ?? ""))
        }
        return out
    }

    /// El SHA-1 de un ROM, leído por partes (un DS pesa hasta 512 MB).
    public static func sha1(of url: URL) -> String? {
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { handle.closeFile() }
            var hasher = Insecure.SHA1()
            while let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        } catch { return nil }
    }
}
