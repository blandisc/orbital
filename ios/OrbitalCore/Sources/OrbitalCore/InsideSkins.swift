import Foundation

/// DL-5 (TP-A, Fer, 2 dic 2026): pieles como en Delta para los juegos que se abren dentro. La estándar viene en el motor; las
/// demás son archivos `.deltaskin` que tú importas (las mismas que usa Delta). Se guardan en este iPhone por consola y la
/// elegida vale para todos los juegos de esa consola. Una piel que no trae acomodo para la pantalla de ahora (acostado, el
/// Duo abierto) cede a la estándar en esa postura: eso lo decide el motor.
public enum InsideSkins {
    public static let fileExtension = "deltaskin"

    /// GB y GBC comparten núcleo y pieles en Delta (Gambatte), así que comparten carpeta y elección.
    public static func skinConsole(_ console: String) -> String {
        switch console.lowercased() {
        case "gb", "gbc": "gbc"
        case "ds": "nds"
        default: console.lowercased()
        }
    }

    /// Dónde viven las pieles importadas de una consola (en Application Support de la app; no van a la TV).
    public static func folder(base: URL, console: String) -> URL {
        base.appendingPathComponent("Pieles", isDirectory: true).appendingPathComponent(skinConsole(console), isDirectory: true)
    }

    /// La clave de la piel elegida de una consola (el nombre del archivo; sin clave, la estándar).
    public static func choiceKey(console: String) -> String { "games.skin.\(skinConsole(console))" }

    /// El archivo de una piel por su identificador (`com.autor.piel`): importar la misma otra vez la reemplaza.
    public static func fileName(identifier: String) -> String {
        let safe = identifier.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || "._-".unicodeScalars.contains($0) ? Character($0) : "_" }
        let name = String(safe).trimmingCharacters(in: CharacterSet(charactersIn: "._"))
        return (name.isEmpty ? "piel" : name) + "." + fileExtension
    }

    /// Las pieles de la carpeta, por nombre de archivo.
    public static func skins(in files: [URL]) -> [URL] {
        files.filter { $0.pathExtension.lowercased() == fileExtension && !$0.lastPathComponent.hasPrefix(".") }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// ¿La piel leída sirve para esta consola? `skinConsoleOfFile` es lo que dice el motor al leerla.
    public static func fits(skinConsoleOfFile: String, console: String) -> Bool {
        skinConsole(skinConsoleOfFile) == skinConsole(console)
    }

    /// Lo que dejó a medias el editor que ya no existe (`.<UUID>.tmp`, si la app se cerraba al guardar): se borra al abrir.
    public static func leftovers(in files: [URL]) -> [URL] {
        files.filter { file in
            let name = file.lastPathComponent
            guard name.hasPrefix("."), name.hasSuffix(".tmp") else { return false }
            return UUID(uuidString: String(name.dropFirst().dropLast(4))) != nil
        }
    }

    /// De qué piel importada salió una «Tuya» del editor que ya no existe (JC2-A, quitado el 13 dic 2026): el editor copiaba
    /// la piel de origen entera y solo redibujaba una postura, así que es la importada con la que comparte más dibujos
    /// iguales. nil: salió de la de Orbital (no comparte ninguno). Al retirarla vuelve esa (revisión del 14 dic 2026).
    public static func origin(of arranged: URL, among skins: [URL]) -> URL? {
        func drawings(_ url: URL) -> [String: Data] {
            guard let data = try? Data(contentsOf: url), let files = try? Zip.entries(data) else { return [:] }
            return Dictionary(files.filter { $0.0 != "info.json" }, uniquingKeysWith: { a, _ in a })
        }
        let mine = drawings(arranged)
        guard !mine.isEmpty else { return nil }
        let shared = skins.filter { $0.standardizedFileURL != arranged.standardizedFileURL }.map { skin in
            (skin, drawings(skin).filter { mine[$0.key] == $0.value }.count)
        }
        guard let best = shared.max(by: { $0.1 < $1.1 }), best.1 > 0 else { return nil }
        return best.0
    }
}
