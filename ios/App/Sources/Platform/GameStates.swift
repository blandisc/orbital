import Foundation
import Observation
import OrbitalCore
import OrbitalPartidas

/// Lo que las apps de consola y quien baja dejan en el llavero (partidas y bajadas) y los ROM que ya están en el iPhone,
/// leídos fuera del hilo principal y guardados en memoria (R1, R2). Las pantallas solo consultan: antes cada ficha leía el
/// llavero y recorría carpetas al pintarse, y mientras algo bajaba se releía todo cada segundo en el hilo principal.
@Observable @MainActor final class GameStates {
    static let shared = GameStates()

    private(set) var saves: [String: EngineLink.SaveState] = [:]
    private(set) var downloads: [String: EngineLink.DownloadState] = [:]
    /// Los archivos de la carpeta de cada juego bajado para un motor de adentro, por `<motor>/<PhoneGame.id>`.
    private(set) var romFiles: [String: [URL]] = [:]

    /// Vuelve a leer el llavero y las carpetas. Solo cambia (y repinta) lo que de verdad cambió.
    func refresh() async {
        let read = await Self.readSnapshot()
        if read.saves != saves { saves = read.saves }
        if read.downloads != downloads { downloads = read.downloads }
        if read.roms != romFiles { romFiles = read.roms }
    }

    /// Solo para pruebas y la muestra: pone lo que se leería.
    func set(saves: [String: EngineLink.SaveState]? = nil, downloads: [String: EngineLink.DownloadState]? = nil) {
        if let saves { self.saves = saves }
        if let downloads { self.downloads = downloads }
    }

    private struct Snapshot: Sendable {
        let saves: [String: EngineLink.SaveState]
        let downloads: [String: EngineLink.DownloadState]
        let roms: [String: [URL]]
    }

    /// El llavero y las carpetas se leen fuera del hilo principal (`@concurrent`: sin tarea suelta que nadie cancela).
    @concurrent nonisolated private static func readSnapshot() async -> Snapshot {
        let states = EngineLink.states()
        return Snapshot(saves: states.saves, downloads: states.downloads, roms: scanRoms())
    }

    nonisolated private static func scanRoms(fm: FileManager = .default) -> [String: [URL]] {
        var out: [String: [URL]] = [:]
        for engine in InsideGame.engines {
            guard let base = CarpetaCompartida.de(motor: engine),
                  let games = try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil) else { continue }
            for folder in games {
                guard let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { continue }
                out["\(engine)/\(folder.lastPathComponent)"] = files
            }
        }
        return out
    }
}
