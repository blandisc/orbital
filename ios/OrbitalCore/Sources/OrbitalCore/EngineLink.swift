import Foundation

/// Las apps de cada consola (iCube, XeniOS, Olympus, DukeX, nxnative, Delta) juntan sus partidas con la TV por su cuenta
/// (ios/Engines/OrbitalPartidas). Para eso necesitan saber dónde está tu TV y con qué llave hablarle: Orbital lo deja en la
/// carpeta que comparten (`OrbitalPartidas/tv.json`, el mismo formato que `TVLink`). Solo en Ultra y con la TV conectada;
/// al desconectarla se borra.
public enum EngineLink {
    public static let groupID = "group.mx.iracheta.orbital"

    /// Lo que se escribe (sin tocar disco): para las pruebas.
    public static func payload(base: URL?, key: String) -> Data? {
        guard let base, !key.isEmpty else { return nil }
        return try? JSONSerialization.data(withJSONObject: ["base": base.absoluteString, "key": key], options: [.sortedKeys])
    }

    public static func publish(base: URL?, key: String, fileManager fm: FileManager = .default) {
        guard let folder = fm.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent("OrbitalPartidas", isDirectory: true) else { return }
        let file = folder.appendingPathComponent("tv.json")
        guard let data = payload(base: base, key: key) else { try? fm.removeItem(at: file); return }
        guard (try? Data(contentsOf: file)) != data else { return }
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
