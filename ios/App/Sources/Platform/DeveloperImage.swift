import Foundation
import os

/// La imagen de desarrollador (DDI) que el motor del modo rápido monta tras un reinicio del iPhone (10 dic 2026: antes la
/// montaba StikDebug, y después de reiniciar el modo rápido caía al camino lento sin decir por qué). Orbital la baja una vez
/// a `Application Support/DDI` (la misma carpeta que lee `Dispositivo.carpetaDeImagen` en el motor) y ya no la vuelve a pedir.
/// Son los archivos públicos de la imagen de Xcode para iOS 26.4 en adelante (cryptex), del mismo lugar que usa StikDebug.
@MainActor enum DeveloperImage {
    private static let log = Logger(subsystem: "mx.iracheta.orbital", category: "jit")
    private static let base = "https://github.com/doronz88/DeveloperDiskImage/raw/refs/heads/main/PersonalizedImages/Xcode_iOS_DDI_Cryptex/"
    static let files = ["BuildManifest.plist", "Image.dmg", "Image.dmg.trustcache", "Image.dmg.cryptex_info", "Image.dmg.root_hash"]

    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DDI", isDirectory: true)
    }

    /// Si ya están todos los archivos.
    static var ready: Bool { files.allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) } }

    private static var running: Task<Void, Never>?

    /// Baja lo que falte (una sola bajada a la vez; si ya está, no hace nada). Solo Ultra en el iPhone con el motor del modo
    /// rápido: en lo demás no hace falta.
    static func ensure() async {
        guard !ready, !Demo.isOn, LocalTunnel.available else { return }
        if let running { await running.value; return }
        let task = Task { await download() }
        running = task
        await task.value
        running = nil
    }

    private static func download() async {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            var excluded = URLResourceValues(); excluded.isExcludedFromBackup = true
            var dir = folder; try? dir.setResourceValues(excluded)
            for name in files where !fm.fileExists(atPath: folder.appendingPathComponent(name).path) {
                guard let url = URL(string: base + name) else { continue }
                let (temp, response) = try await URLSession.shared.download(from: url)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                let target = folder.appendingPathComponent(name)
                if fm.fileExists(atPath: target.path) { _ = try fm.replaceItemAt(target, withItemAt: temp) }
                else { try fm.moveItem(at: temp, to: target) }
            }
            RapidLaunch.trace("imagen de desarrollador lista")
        } catch {
            log.error("No se bajó la imagen de desarrollador: \(error.localizedDescription, privacy: .public)")
            RapidLaunch.trace("imagen de desarrollador: \(error.localizedDescription)")
        }
    }
}
