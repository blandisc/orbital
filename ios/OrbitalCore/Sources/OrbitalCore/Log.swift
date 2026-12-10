import Foundation
import os

/// La bitácora de la app por tema (se lee en Consola filtrando por `mx.iracheta.orbital`). Va en las cargas y guardados que
/// antes se tragaban el error con `try?`: un archivo dañado o una caché que no se pudo escribir ya dejan rastro (auditoría,
/// 31 oct 2026).
public enum Log {
    static let subsystem = "mx.iracheta.orbital"
    /// Lo tuyo en disco: biblioteca del teléfono y trabajo pendiente.
    public static let storage = Logger(subsystem: subsystem, category: "storage")
    /// Las cachés (lo último que se vio, en Caches).
    public static let cache = Logger(subsystem: subsystem, category: "cache")
    /// Lo que se pide a la red y no se pudo armar (una dirección inválida).
    public static let network = Logger(subsystem: subsystem, category: "network")

    /// Un error que se deja pasar a propósito (la red o el disco fallaron y se sigue con lo que hay), pero con rastro en la
    /// bitácora en vez de un `try?` mudo (revisión de estabilidad, 9 dic 2026). `where`: quién lo tragó, para encontrarlo.
    public static func swallowed(_ error: any Error, where place: String, _ logger: Logger = Log.storage) {
        logger.error("\(place, privacy: .public): \(String(describing: error), privacy: .public)")
    }

    /// `try?` con rastro: el valor, o nil y una línea en la bitácora.
    public static func attempt<T>(_ place: String, _ logger: Logger = Log.storage, _ work: () throws -> T) -> T? {
        do { return try work() } catch { swallowed(error, where: place, logger); return nil }
    }
}

public extension FileManager {
    /// Borra un archivo o carpeta que ya no sirve. Que no exista es lo normal (ya se había borrado) y se calla; cualquier otro
    /// error (permisos, disco) deja rastro en la bitácora en vez de tragarse con `try?` (trinquete AR6, 7 dic 2026).
    func discard(_ url: URL) {
        do { try removeItem(at: url) } catch CocoaError.fileNoSuchFile {
        } catch { Log.storage.error("no se pudo borrar \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)") }
    }
}
