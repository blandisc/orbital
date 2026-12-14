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
        let mine = Huella(arranged)
        guard !mine.isEmpty else { return nil }
        let shared = skins.filter { $0.standardizedFileURL != arranged.standardizedFileURL }.compactMap { skin -> (URL, Int)? in
            let other = Huella(skin)
            // De otra consola no pudo salir (el editor no cambiaba `gameTypeIdentifier`).
            guard other.console == mine.console else { return nil }
            return (skin, other.shared(with: mine))
        }
        guard let best = shared.max(by: { $0.1 < $1.1 }), best.1 > 0 else { return nil }
        return best.0
    }

    /// Lo que el editor no tocaba de una piel: sus dibujos y, en `info.json`, la consola y las posturas que no redibujaste.
    /// Una importada de un solo dibujo comparte su único PDF con cualquier otra que lo use; las posturas la distinguen.
    struct Huella {
        var drawings: [String: Data] = [:]
        var postures: [String: Data] = [:]
        var console: String?
        var isEmpty: Bool { drawings.isEmpty && postures.isEmpty }

        init(_ url: URL) {
            guard let data = try? Data(contentsOf: url), let files = try? Zip.entries(data) else { return }
            let all = Dictionary(files, uniquingKeysWith: { a, _ in a })
            drawings = all.filter { $0.key != "info.json" }
            guard let json = all["info.json"] else { return }
            let info: [String: Any]
            do { info = try JSONSerialization.jsonObject(with: json) as? [String: Any] ?? [:] } catch { return }
            console = info["gameTypeIdentifier"] as? String
            for (device, screens) in info["representations"] as? [String: Any] ?? [:] {
                for (screen, orientations) in screens as? [String: Any] ?? [:] {
                    for (orientation, rep) in orientations as? [String: Any] ?? [:] {
                        do { postures["\(device)/\(screen)/\(orientation)"] = try JSONSerialization.data(withJSONObject: rep, options: [.sortedKeys]) } catch { continue }
                    }
                }
            }
        }

        func shared(with other: Huella) -> Int {
            drawings.filter { other.drawings[$0.key] == $0.value }.count + postures.filter { other.postures[$0.key] == $0.value }.count
        }
    }
}
