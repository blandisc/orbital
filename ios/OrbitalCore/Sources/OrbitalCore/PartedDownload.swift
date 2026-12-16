import CryptoKit
import Foundation

/// La lógica de una descarga por pedazos que no depende de `URLSession` (revisión de estabilidad, 9 dic 2026): cómo se parte,
/// cómo se reconoce una tarea, cómo se retoma con un enlace renovado, cómo se juntan los pedazos del formato viejo (aunque la
/// app se cierre a media junta) y cómo se guarda lo que va. `BackgroundDownloadTransport` (en la app) solo mueve bytes.
public enum PartedDownload {
    /// `Context.layout` del formato nuevo: cada pedazo escribe en su lugar del archivo `.descargando`.
    public static let inPlace = 2

    public struct Part: Codable, Sendable, Equatable {
        public var start: Int64
        public var end: Int64            // incluido
        public var done = false
        /// Formato nuevo: cuánto lleva escrito este pedazo en su lugar (el archivo ya mide el total, así que su tamaño no lo
        /// dice). Se guarda cada poco y al soltar el pedazo; lo que se escribió después de guardarlo se vuelve a bajar.
        public var got: Int64?
        /// Formato nuevo, en segundo plano: la tarea de este pedazo cubre hasta el pedazo `through` (un rango de varios).
        public var through: Int?
        public var size: Int64 { end - start + 1 }

        public init(start: Int64, end: Int64, done: Bool = false, got: Int64? = nil, through: Int? = nil) {
            self.start = start; self.end = end; self.done = done; self.got = got; self.through = through
        }
    }

    public struct Context: Codable, Sendable, Equatable {
        public var file: String            // relativo a la carpeta de descargas: la ruta del contenedor cambia al actualizar la app
        /// La huella del enlace (`fingerprint`), no el enlace: el de Torrentio lleva tu clave de Real-Debrid adentro y esto
        /// se guarda en los ajustes de la app (D2, Fase 2). El enlace vive en el llavero (`Downloads`) y en memoria.
        public var url: String
        public var usedResumeData = false
        /// La marca de las tareas de ahora (`id#token` o `id#token#pedazo`). Antes las tareas se reconocían solo por `id`, y al
        /// cambiar una descarga por otra versión la nueva «adoptaba» la vieja que se estaba cancelando y se atoraba.
        public var token: String?
        /// Por partes: los pedazos, el tamaño total y hasta qué pedazo ya se juntó en el video.
        public var parts: [Part]?
        public var total: Int64?
        /// Solo en memoria (no se guarda): el enlace de Real-Debrid ya resuelto, para no pasar por Torrentio en cada pedazo.
        public var resolved: String?
        public var assembled: Int?
        /// `nil`: formato viejo (pedazos aparte que se juntan). `inPlace`: en su lugar del archivo `.descargando`.
        public var layout: Int?
        /// De una pieza por el carril rápido (sin `Range`).
        public var fastSingle: Bool?

        enum CodingKeys: String, CodingKey { case file, url, usedResumeData, token, parts, total, assembled, layout, fastSingle }

        public init(file: String, url: String, usedResumeData: Bool = false, token: String? = nil, parts: [Part]? = nil, total: Int64? = nil,
                    resolved: String? = nil, assembled: Int? = nil, layout: Int? = nil, fastSingle: Bool? = nil) {
            self.file = file; self.url = url; self.usedResumeData = usedResumeData; self.token = token; self.parts = parts; self.total = total
            self.resolved = resolved; self.assembled = assembled; self.layout = layout; self.fastSingle = fastSingle
        }
    }

    /// La huella de un enlace: para saber si es el mismo sin guardarlo (ni su clave) en disco.
    public static func fingerprint(_ url: URL) -> String {
        "sha256:" + SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// `id#token#pedazo` → (id, token, pedazo). Las tareas de versiones anteriores no traen token.
    public static func parse(_ description: String?) -> (id: String, token: String?, part: Int?)? {
        guard let description else { return nil }
        let pieces = description.components(separatedBy: "#")
        switch pieces.count {
        case 1: return (description, nil, nil)
        case 2: return (pieces[0], pieces[1], nil)
        default: return (pieces[0], pieces[1], Int(pieces[2]))
        }
    }

    /// Los pedazos de un archivo de `total` bytes (formato nuevo): la fila de `DownloadPlan.chunks`.
    public static func split(_ total: Int64) -> [Part] {
        DownloadPlan.chunks(total: total).map { Part(start: $0.start, end: $0.end, got: 0) }
    }

    /// Solo al soltar la última conexión lenta. Conserva el prefijo escrito y el orden de los rangos en disco.
    public static func redistributeTail(_ context: inout Context, index: Int, slots: Int) -> Bool {
        guard context.layout == inPlace, var parts = context.parts, parts.indices.contains(index),
              !parts[index].done, parts.allSatisfy({ $0.through == nil }),
              parts.filter({ !$0.done }).count == 1 else { return false }
        let part = parts[index], got = part.got ?? 0
        guard got >= 0, got < part.size else { return false }
        let left = part.size - got
        let count = min(slots, DownloadPlan.connectionBudget, Int(left / 2_000_000))
        guard count > 1 else { return false }
        let first = part.start + got
        let slices = (0..<count).map { i -> Part in
            let begin = first + left * Int64(i) / Int64(count)
            let end = first + left * Int64(i + 1) / Int64(count) - 1
            return Part(start: i == 0 ? part.start : begin, end: end, got: i == 0 ? got : 0)
        }
        parts.replaceSubrange(index...index, with: slices)
        context.parts = parts
        return true
    }

    /// Una descarga por partes nueva o con enlace renovado. Si el archivo mide lo mismo, los pedazos terminados se quedan (y su
    /// formato, viejo o nuevo); si no, se parte de cero (`fresh`: hay que borrar lo de antes).
    public static func renewed(existing: Context?, file: String, url: URL, total: Int64, resolved: URL, token: String) -> (context: Context, fresh: Bool) {
        var context = Context(file: file, url: fingerprint(url), token: token, total: total, resolved: resolved.absoluteString, layout: inPlace)
        if let old = existing?.parts, existing?.total == total {
            context.parts = old; context.assembled = existing?.assembled; context.layout = existing?.layout
            if context.layout == inPlace { for i in old.indices { context.parts?[i].through = nil } }
            return (context, false)
        }
        context.parts = split(total)
        return (context, true)
    }

    /// ¿Se retoma por pedazos con este enlace? Solo si ya iba por partes y es el mismo enlace (por su huella).
    public static func resumesParts(_ existing: Context?, url: URL) -> Bool {
        guard let existing, existing.parts != nil else { return false }
        return existing.url == fingerprint(url)
    }

    /// Lo guardado antes de la Fase 2 traía el enlace tal cual (con tu clave de Real-Debrid): se reescribe con su huella.
    /// Devuelve si cambió algo.
    public static func migrateLinks(_ contexts: inout [String: Context]) -> Bool {
        var changed = false
        for (id, context) in contexts where !context.url.hasPrefix("sha256:") {
            contexts[id]?.url = URL(string: context.url).map(fingerprint) ?? ""
            changed = true
        }
        return changed
    }

    /// Formato viejo: junta los pedazos en el video, uno tras otro, desde el que sigue a `context.assembled`. `record(i)` se
    /// llama al terminar cada uno, antes de borrar su archivo: si la app se cierra a media junta, se sigue desde ahí.
    public static func join(_ context: Context, partFile: (Int) -> URL, destination: URL, record: (Int) throws -> Void) throws {
        guard let parts = context.parts else { return }
        let files = FileManager.default
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        var next = (context.assembled ?? -1) + 1
        if next == 0 {
            // El primer pedazo ya se movió y la app se cerró antes de anotarlo: el video ya lo tiene (antes se borraba).
            let moved = !files.fileExists(atPath: partFile(0).path) && files.fileExists(atPath: destination.path)
            if !moved {
                files.discard(destination)
                try files.moveItem(at: partFile(0), to: destination)
            }
            try record(0)
            next = 1
        }
        guard next < parts.count else { return }
        for i in next..<parts.count {
            let handle = try FileHandle(forWritingTo: destination)
            try handle.truncate(atOffset: UInt64(parts[i].start))
            try handle.close()
            try append(partFile(i), to: destination)
            // Se anota antes de borrar el pedazo: cerrar la app entre las dos cosas dejaba la descarga «falló» al 100 %.
            try record(i)
            files.discard(partFile(i))
        }
    }

    /// Formato nuevo: todo ya está en su lugar; solo se renombra (si la app se cerró justo después, el video ya está).
    public static func finalize(partial source: URL, destination: URL) throws {
        let files = FileManager.default
        if files.fileExists(atPath: source.path) {
            files.discard(destination)
            try files.moveItem(at: source, to: destination)
        } else if !files.fileExists(atPath: destination.path) {
            throw CocoaError(.fileNoSuchFile)
        }
    }

    /// Copia lo que bajó una tarea de segundo plano a su lugar del archivo.
    public static func write(_ source: URL, into destination: URL, at offset: Int64) throws {
        let handle = try FileHandle(forWritingTo: destination)
        defer { close(handle) }
        try handle.seek(toOffset: UInt64(offset))
        let reader = try FileHandle(forReadingFrom: source)
        defer { close(reader) }
        while let chunk = try reader.read(upToCount: 8 << 20), !chunk.isEmpty { try handle.write(contentsOf: chunk) }
    }

    public static func append(_ source: URL, to destination: URL) throws {
        let handle = try FileHandle(forWritingTo: destination)
        defer { close(handle) }
        try handle.seekToEnd()
        let reader = try FileHandle(forReadingFrom: source)
        defer { close(reader) }
        while let chunk = try reader.read(upToCount: 8 << 20), !chunk.isEmpty { try handle.write(contentsOf: chunk) }
    }

    static func close(_ handle: FileHandle) {
        do { try handle.close() } catch { Log.swallowed(error, where: "PartedDownload cerrar archivo") }
    }
}

/// Dónde se guarda lo que va de cada descarga (en la app, los ajustes). Si no se puede armar el JSON no se escribe nada: lo
/// guardado antes se queda.
public protocol DownloadContextStore: Sendable {
    func load() -> [String: PartedDownload.Context]
    func save(_ contexts: [String: PartedDownload.Context])
}

public struct KeyValueDownloadContextStore: DownloadContextStore {
    public static let key = "orbital.download-contexts"
    let read: @Sendable () -> Data?
    let write: @Sendable (Data) -> Void
    public init(read: @escaping @Sendable () -> Data?, write: @escaping @Sendable (Data) -> Void) { self.read = read; self.write = write }

    public func load() -> [String: PartedDownload.Context] {
        guard let data = read() else { return [:] }
        do { return try JSONDecoder().decode([String: PartedDownload.Context].self, from: data) } catch {
            Log.swallowed(error, where: "contextos de descarga"); return [:]
        }
    }

    public func save(_ contexts: [String: PartedDownload.Context]) {
        do { write(try JSONEncoder().encode(contexts)) } catch { Log.swallowed(error, where: "guardar contextos de descarga") }
    }
}
