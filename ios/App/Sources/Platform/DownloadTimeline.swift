import Foundation
import OrbitalAddons
import UIKit
import OrbitalCore

/// La bitácora de velocidad de las descargas (`Library/Application Support/download-timeline.txt`): cada ~2 s mientras baja
/// algo, si la app está a la vista o no, por qué carril va, si sigue viva la tarea continua de iOS y a cuánto baja. Sirve para
/// ver en el iPhone de verdad qué pasa al salir de la app (se lee desde la Mac con `devicectl … copy from`); los huecos son
/// ratos en que iOS tuvo la app suspendida. Se queda chica: al pasar de ~200 KB se empieza otra. Escrita fuera del hilo
/// principal (V10, 10 nov 2026). Desde el 15 dic 2026 también en la versión del iPhone de Fer (antes solo en Debug: cuando una
/// descarga se trabó no había con qué verlo), con un renglón por cada momento clave (`event`).
@MainActor
enum DownloadTimeline {
    static let file = AppFiles.support.appendingPathComponent("download-timeline.txt")
    private static var last: (bytes: Int64, at: Date)?
    private static let interval = 2.0
    nonisolated private static let limit = 200_000

    static func record(_ items: [DownloadItem], fastLane: Bool, continued: Bool) {
        let active = items.filter { $0.state == .downloading }
        guard !active.isEmpty else { last = nil; return }
        let now = Date(), written = active.reduce(Int64(0)) { $0 + $1.writtenBytes }
        if let last, now.timeIntervalSince(last.at) < interval { return }
        let rate = last.map { max(0, Double(written - $0.bytes) / now.timeIntervalSince($0.at)) / 1e6 }
        last = (written, now)
        let state = switch UIApplication.shared.applicationState { case .active: "abierta"; case .inactive: "inactiva"; default: "fuera" }
        let line = [ISODates.string(now), state, fastLane ? "rapido" : "fondo", continued ? "tarea-ios" : "sin-tarea",
                    String(format: "%.1f MB", Double(written) / 1e6), rate.map { String(format: "%.1f MB/s", $0) } ?? "-"].joined(separator: " ")   // ds-exception: bitácora técnica, nadie la lee en pantalla
        append(line + "\n")
    }

    /// Un momento clave de una descarga: iOS da, vence o acaba su tarea continua; un pedazo se atora y se vuelve a pedir; una
    /// descarga falla o espera red. Se puede llamar desde cualquier hilo.
    nonisolated static func event(_ text: String) {
        let line = ISODates.string(Date()) + " · " + text + "\n"   // ds-exception: bitácora técnica, nadie la lee en pantalla
        writer.async { write(line, to: file) }
    }

    /// Agrega un renglón a una bitácora (esta o la de los avisos de estrenos); al pasar de ~200 KB empieza otra.
    static func append(_ text: String, to file: URL = file) {
        writer.async { write(text, to: file) }
    }

    nonisolated private static let writer = DispatchQueue(label: "orbital.timeline", qos: .utility)

    nonisolated private static func write(_ text: String, to file: URL) {
        let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        if size > limit { FileManager.default.discard(file) }
        if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: file) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data(text.utf8))
    }
}
