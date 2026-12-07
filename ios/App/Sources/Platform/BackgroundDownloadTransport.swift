import CryptoKit
import Foundation
import OrbitalCore

/// Descargas con `URLSession`: dentro de la app mientras está abierta, y en segundo plano cuando te vas (el sistema sigue
/// bajando con la app suspendida y la relanza al terminar; no sobreviven a cerrar la app a la fuerza: iOS las cancela).
///
/// - **Dos carriles**: la sesión de segundo plano de iOS baja lento (en el iPhone, ~1 MB/s contra 30–50 MB/s de Real-Debrid
///   dentro de la app; ver «Probar la velocidad»). Con la app abierta, cada pedazo se baja con una conexión normal que escribe
///   directo a su archivo; al irte, lo que le falta a cada pedazo pasa a la sesión de segundo plano desde donde iba, y al
///   volver regresa al carril rápido. Lo que hay en el archivo del pedazo nunca se pierde (es la verdad de cuánto lleva).
///
/// - **Por partes** (`DownloadPlan`): desde 30 MB, si el servidor acepta `Range`, el archivo se parte en una fila de pedazos
///   que van tomando hasta 8 conexiones (repartidas entre todas las descargas) conforme terminan. Cada pedazo escribe en SU
///   lugar de un archivo ya del tamaño final (`.descargando`, junto al video); al terminar el último solo se renombra: ya no
///   se juntan pedazos al final (eso frenaba todas las descargas y pedía 1/8 de espacio extra). En segundo plano lo pendiente
///   va en pocos rangos. Las descargas a medias del formato viejo (8 archivos de pedazo que se juntan) siguen como estaban.
/// - **De una pieza**: si no acepta pedazos (o mide menos de 30 MB), con la app a la vista baja por el carril rápido en una
///   conexión; al irte se vuelve a pedir por la sesión de segundo plano (sin `Range` no hay desde dónde seguir).
/// - **Pausa o corte**: se conserva lo bajado con los *datos de reanudación* de `URLSession` y se continúa con ellos
///   mientras el enlace siga valiendo.
/// - **Enlace caducado** (Real-Debrid): los pedazos ya terminados se quedan; los demás se piden otra vez con el enlace nuevo.
/// - **Relanzar la app**: una descarga que el sistema siguió en segundo plano se *adopta*, no se reinicia; si se cerró a media
///   unión de pedazos, la unión se retoma donde iba.
final class BackgroundDownloadTransport: NSObject, DownloadTransport, URLSessionDownloadDelegate, URLSessionDataDelegate, @unchecked Sendable {
    /// No se cambia aunque diga «com.example»: el sistema reconoce por este nombre las descargas que siguen con la app cerrada;
    /// con otro, una actualización perdería las que iban a medias (F10, 11 nov 2026).
    static let identifier = "com.example.orbital.ios.downloads"
    /// Los pedazos del formato viejo (8 archivos aparte que se juntaban al final): solo para las que iban a medias.
    static let legacyParts = 8
    /// Cuántas conexiones a la vez baja un archivo (la prueba de velocidad lo usa).
    static let parts = DownloadPlan.connectionBudget
    /// `Context.layout` del formato nuevo: cada pedazo escribe en su lugar del archivo `.descargando`.
    static let inPlace = 2

    struct Part: Codable {
        var start: Int64
        var end: Int64            // incluido
        var done = false
        /// Formato nuevo: cuánto lleva escrito este pedazo en su lugar (el archivo ya mide el total, así que su tamaño no lo
        /// dice). Se guarda cada poco y al soltar el pedazo; lo que se escribió después de guardarlo se vuelve a bajar.
        var got: Int64?
        /// Formato nuevo, en segundo plano: la tarea de este pedazo cubre hasta el pedazo `through` (un rango de varios).
        var through: Int?
        var size: Int64 { end - start + 1 }
    }

    struct Context: Codable {
        var file: String            // relativo a `root`: la ruta del contenedor cambia al actualizar la app
        /// La huella del enlace (`Self.fingerprint`), no el enlace: el de Torrentio lleva tu clave de Real-Debrid adentro y
        /// esto se guarda en los ajustes de la app (D2, Fase 2). El enlace vive en el llavero (`Downloads`) y en memoria (`links`).
        var url: String
        var usedResumeData = false
        /// La marca de las tareas de ahora (`id#token` o `id#token#pedazo`). Antes las tareas se reconocían solo por `id`, y al
        /// cambiar una descarga por otra versión la nueva «adoptaba» la vieja que se estaba cancelando y se atoraba.
        var token: String?
        /// Por partes: los pedazos, el tamaño total, el enlace ya resuelto (sin pasar por la redirección de Torrentio cada
        /// vez) y hasta qué pedazo ya se juntó en el video.
        var parts: [Part]?
        var total: Int64?
        /// Solo en memoria (no se guarda): el enlace de Real-Debrid ya resuelto, para no pasar por Torrentio en cada pedazo.
        var resolved: String?
        var assembled: Int?
        /// `nil`: formato viejo (pedazos aparte que se juntan). `inPlace`: en su lugar del archivo `.descargando`.
        var layout: Int?
        /// De una pieza por el carril rápido (sin `Range`).
        var fastSingle: Bool?

        enum CodingKeys: String, CodingKey { case file, url, usedResumeData, token, parts, total, assembled, layout, fastSingle }
    }

    /// La huella de un enlace: para saber si es el mismo sin guardarlo (ni su clave) en disco.
    static func fingerprint(_ url: URL) -> String {
        "sha256:" + SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// `id#token#pedazo` → (id, token, pedazo). Las tareas de versiones anteriores no traen token.
    static func parse(_ description: String?) -> (id: String, token: String?, part: Int?)? {
        guard let description else { return nil }
        let pieces = description.components(separatedBy: "#")
        switch pieces.count {
        case 1: return (description, nil, nil)
        case 2: return (pieces[0], pieces[1], nil)
        default: return (pieces[0], pieces[1], Int(pieces[2]))
        }
    }

    /// El contexto de una tarea, solo si es la vigente de esa descarga (no una vieja que se está cancelando).
    func current(_ task: URLSessionTask) -> (id: String, part: Int?, context: Context)? {
        guard let (id, token, part) = Self.parse(task.taskDescription), let context = lock.withLock({ contexts[id] }) else { return nil }
        return context.token == token ? (id, part, context) : nil
    }

    let lock = NSLock()
    var contexts: [String: Context] = [:]
    /// El enlace de cada descarga mientras la app está abierta (en disco va solo su huella, `Context.url`).
    var links: [String: URL] = [:]
    var lastProgress: [String: Date] = [:]
    /// Lo bajado de cada pedazo en marcha (para el avance de todo el archivo).
    var partWritten: [String: [Int: Int64]] = [:]
    /// Ya se avisó el fallo de esta tanda (varios pedazos pueden fallar a la vez: un solo aviso).
    var failedTokens = Set<String>()
    /// Cuántas veces el servidor dijo «espera» (429/503) a cada pedazo: se reintenta solo ese, sin tirar los demás.
    var throttled: [String: Int] = [:]
    static let throttleRetries = 8
    var session: URLSession!
    /// El carril rápido: dentro de la app, con la app a la vista.
    var foregroundSession: URLSession!
    var inForeground = false
    /// Un pedazo que se baja dentro de la app: su tarea, su archivo abierto y cuánto lleva escrito.
    final class Stream {
        let task: URLSessionDataTask
        let handle: FileHandle
        var got: Int64
        init(task: URLSessionDataTask, handle: FileHandle, got: Int64) { self.task = task; self.handle = handle; self.got = got }
    }
    var streams: [String: [Int: Stream]] = [:]
    /// Lo que ya tenía el archivo de un pedazo cuando arrancó su tarea de segundo plano (su avance se suma a eso).
    var backgroundBase: [String: [Int: Int64]] = [:]
    /// Descargas que se quedaron con menos conexiones de las que les tocan: al soltarse una, se les da (D5).
    var hungry = Set<String>()
    var lastSaved: [String: Date] = [:]
    let continuation: AsyncStream<DownloadEvent>.Continuation
    let events: AsyncStream<DownloadEvent>
    let defaults: UserDefaults
    let root: URL
    let resumeFolder: URL
    let partsFolder: URL
    var allowsCellular: @Sendable () -> Bool = { false }
    /// Lo guarda `AppDelegate.application(_:handleEventsForBackgroundURLSession:)`.
    var backgroundCompletion: (() -> Void)?

    init(root: URL = AppFiles.downloadsRoot, defaults: UserDefaults = .standard) {
        self.root = root
        self.defaults = defaults
        resumeFolder = AppFiles.support.appendingPathComponent("Resume", isDirectory: true)
        partsFolder = AppFiles.support.appendingPathComponent("Parts", isDirectory: true)
        try? FileManager.default.createDirectory(at: resumeFolder, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: partsFolder, withIntermediateDirectories: true)
        // Lo que se está bajando no va a la copia de iCloud: eran GB a medias subiéndose de noche (con el iPhone cargando y en
        // Wi‑Fi, justo cuando bajan) y regresaban como pedazos huérfanos al restaurar (revisión del 28 nov 2026).
        for folder in [resumeFolder, partsFolder] {
            var url = folder
            var excluded = URLResourceValues(); excluded.isExcludedFromBackup = true
            try? url.setResourceValues(excluded)
        }
        (events, continuation) = AsyncStream.makeStream(bufferingPolicy: .unbounded)
        super.init()
        contexts = (defaults.data(forKey: "orbital.download-contexts").flatMap { try? JSONDecoder().decode([String: Context].self, from: $0) }) ?? [:]
        // Lo guardado antes de la Fase 2 traía el enlace tal cual (con tu clave de Real-Debrid): se reescribe con su huella.
        if contexts.values.contains(where: { !$0.url.hasPrefix("sha256:") }) {
            for (id, context) in contexts where !context.url.hasPrefix("sha256:") {
                contexts[id]?.url = URL(string: context.url).map(Self.fingerprint) ?? ""
            }
            saveContexts()
        }
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.identifier)
        configuration.isDiscretionary = false          // las pides tú: que empiecen ya
        configuration.sessionSendsLaunchEvents = true
        configuration.waitsForConnectivity = true
        configuration.httpMaximumConnectionsPerHost = DownloadPlan.connectionBudget
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        let fast = URLSessionConfiguration.default
        fast.httpMaximumConnectionsPerHost = DownloadPlan.connectionBudget
        fast.timeoutIntervalForRequest = 30
        fast.requestCachePolicy = .reloadIgnoringLocalCacheData
        fast.urlCache = nil
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1   // cada pedazo escribe en orden (ya sin juntar nada aquí al final)
        foregroundSession = URLSession(configuration: fast, delegate: self, delegateQueue: queue)
    }

    // MARK: archivos
    func relative(_ file: URL) -> String { file.path.hasPrefix(root.path + "/") ? String(file.path.dropFirst(root.path.count + 1)) : file.path }
    func absolute(_ path: String) -> URL { path.hasPrefix("/") ? URL(fileURLWithPath: path) : root.appendingPathComponent(path) }
    func safe(_ id: String) -> String { Data(id.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_") }
    func resumeFile(_ id: String, part: Int? = nil) -> URL { resumeFolder.appendingPathComponent(safe(id) + (part.map { "-\($0)" } ?? "")) }
    func partFolder(_ id: String) -> URL { partsFolder.appendingPathComponent(safe(id), isDirectory: true) }
    func partFile(_ id: String, _ part: Int) -> URL { partFolder(id).appendingPathComponent("\(part)") }
    /// El archivo del tamaño final donde cada pedazo escribe en su lugar (formato nuevo y de una pieza rápida).
    func partial(_ context: Context) -> URL { absolute(context.file).appendingPathExtension("descargando") }
    /// Lo que ya tiene un pedazo: en el formato nuevo, lo anotado; en el viejo, el tamaño de su archivo.
    func got(_ id: String, _ part: Int) -> Int64 {
        let parts = lock.withLock { contexts[id]?.layout == Self.inPlace ? contexts[id]?.parts : nil }
        if let parts { return part >= 0 && part < parts.count ? parts[part].got ?? 0 : 0 }
        return (try? FileManager.default.attributesOfItem(atPath: partFile(id, part).path)[.size] as? Int64) ?? 0
    }
    func removeResumeFiles(_ id: String, count: Int) {
        for i in 0..<max(count, Self.legacyParts) { FileManager.default.discard(resumeFile(id, part: i)) }
    }
    func saveContexts() { defaults.set(try? JSONEncoder().encode(contexts), forKey: "orbital.download-contexts") }

    // MARK: DownloadTransport
    func start(id: String, url: URL, resumeFrom: Int64, file: URL) async {
        let tasks = await session.allTasks.filter { Self.parse($0.taskDescription)?.id == id }
        let existing = lock.withLock { contexts[id] }
        // Por partes, con el mismo enlace: se retoma (los pedazos vivos se adoptan, los que faltan se piden, y si ya estaban
        // todos, se juntan).
        lock.withLock { links[id] = url }   // en memoria: el de disco es solo su huella
        if let existing, existing.parts != nil, existing.url == Self.fingerprint(url) {
            return startParts(id: id, context: existing, live: tasks)
        }
        // De una pieza: si el sistema siguió bajando con la app cerrada, la tarea viva se adopta.
        if let existing, existing.parts == nil, let token = existing.token,
           let live = tasks.first(where: { $0.state == .running || $0.state == .suspended }), Self.parse(live.taskDescription)?.token == token {
            live.resume()
            return
        }
        // Nueva (o con enlace nuevo): ¿cuánto mide y acepta pedazos? Así se decide si se parte.
        // (Con pedazos de antes y enlace renovado, aunque ya haya una parte del video juntada en disco: sigue por pedazos.)
        let probed = resumeFrom == 0 || existing?.parts != nil ? await probe(url) : nil
        if let probe = probed, probe.total >= DownloadPlan.fastLaneMinimum {
            var context = Context(file: relative(file), url: Self.fingerprint(url), token: UUID().uuidString, total: probe.total,
                                  resolved: probe.resolved.absoluteString, layout: Self.inPlace)
            // Enlace renovado del mismo archivo: los pedazos terminados se quedan (y su formato, viejo o nuevo).
            if let old = existing?.parts, existing?.total == probe.total {
                context.parts = old; context.assembled = existing?.assembled; context.layout = existing?.layout
                if context.layout == Self.inPlace { for i in old.indices { context.parts?[i].through = nil } }
            } else {
                context.parts = Self.split(probe.total)
                FileManager.default.discard(partFolder(id))
                FileManager.default.discard(partial(context))
            }
            for task in tasks { task.cancel() }
            removeResumeFiles(id, count: existing?.parts?.count ?? 0)   // atados al enlace viejo
            lock.withLock { contexts[id] = context; partWritten[id] = nil; saveContexts() }
            continuation.yield(.progress(id: id, written: written(id, context), total: probe.total))
            return startParts(id: id, context: context, live: [])
        }
        // De una pieza con la app a la vista: por el carril rápido (antes iba a la sesión de segundo plano, ~1 MB/s, aunque
        // la app estuviera abierta).
        if resumeFrom == 0, lock.withLock({ inForeground }) {
            for task in tasks { task.cancel() }
            return startFastSingle(id: id, url: url, target: probed?.resolved ?? url, file: file)
        }
        // De una pieza, también desde el enlace ya resuelto si se conoce: los datos de reanudación que guarda iOS llevan la
        // dirección, y la de Torrentio trae tu clave de Real-Debrid.
        startSingle(id: id, url: url, target: probed?.resolved ?? url, resumeFrom: resumeFrom, file: file, existing: existing)
    }

    /// M3: los datos extra que pide el enlace (`behaviorHints.proxyHeaders`), también al bajarlo (antes solo al verlo). Se
    /// buscan por el enlace original (el de la búsqueda), aunque se pida el ya resuelto. «Range» lo pone Orbital; si el enlace
    /// pide su «User-Agent», gana el suyo.
    static func addLinkHeaders(_ request: inout URLRequest, for link: URL) {
        for (name, value) in PlaybackHeaders.headers(for: link) where name.lowercased() != "range" {
            request.setValue(value, forHTTPHeaderField: name)
        }
    }

    /// Los pedazos de un archivo de `total` bytes (formato nuevo): la fila de `DownloadPlan.chunks`.
    static func split(_ total: Int64) -> [Part] {
        DownloadPlan.chunks(total: total).map { Part(start: $0.start, end: $0.end, got: 0) }
    }

    /// Formato nuevo: el archivo `.descargando` existe y mide el total. Si desapareció, lo anotado ya no vale: todo desde cero.
    func preparePartial(_ id: String) -> Context? {
        guard let context = lock.withLock({ contexts[id] }), let total = context.total else { return nil }
        let file = partial(context)
        if FileManager.default.fileExists(atPath: file.path) { return context }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard FileManager.default.createFile(atPath: file.path, contents: nil) else { return nil }
            let handle = try FileHandle(forWritingTo: file)
            try handle.truncate(atOffset: UInt64(total))
            try handle.close()
            excludeFromBackup(file)
        } catch { return nil }
        return lock.withLock { () -> Context? in
            for i in contexts[id]?.parts?.indices ?? 0..<0 { contexts[id]?.parts?[i].got = 0; contexts[id]?.parts?[i].done = false; contexts[id]?.parts?[i].through = nil }
            saveContexts()
            return contexts[id]
        }
    }

    /// Cuántas conexiones más le tocan a esta descarga en el carril rápido (tope entre todas: `DownloadPlan`).
    func streamSlots(_ id: String) -> Int {
        lock.withLock {
            let busy = streams.filter { !$0.value.isEmpty }
            let active = Set(busy.keys).union(hungry).union([id]).count
            return DownloadPlan.slots(mine: streams[id]?.count ?? 0, total: busy.values.reduce(0) { $0 + $1.count }, active: active)
        }
    }

    /// Se soltó una conexión: las descargas que se quedaron con menos de las que les tocan toman la suya.
    func refill() {
        guard lock.withLock({ inForeground }) else { return }
        let waiting = lock.withLock { () -> [(String, Context)] in
            let ids = hungry; hungry.removeAll()
            return ids.compactMap { id in contexts[id].map { (id, $0) } }
        }
        for (id, context) in waiting where context.parts != nil { startParts(id: id, context: context, live: [], refill: true) }
    }

    /// Cuánto mide de verdad y si el servidor da pedazos: un `Range: bytes=0-0` (sigue la redirección de Torrentio a
    /// Real-Debrid; ese enlace final es el que piden los pedazos).
    func probe(_ url: URL) async -> (total: Int64, resolved: URL)? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        Self.addLinkHeaders(&request, for: url)
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        if request.value(forHTTPHeaderField: "User-Agent") == nil { request.setValue("Orbital", forHTTPHeaderField: "User-Agent") }
        request.allowsCellularAccess = allowsCellular()
        // Solo los encabezados: un servidor que no hace caso del «Range» manda la película entera, y con `data(for:)` se bajaba
        // toda a la memoria solo para saber cuánto mide (y luego otra vez de verdad).
        let probing = URLSession(configuration: .ephemeral)
        defer { probing.invalidateAndCancel() }
        guard let (bytes, response) = try? await probing.bytes(for: request) else { return nil }
        bytes.task.cancel()
        guard let http = response as? HTTPURLResponse, http.statusCode == 206,
              let range = http.value(forHTTPHeaderField: "Content-Range"), let total = range.split(separator: "/").last.flatMap({ Int64($0) }),
              let resolved = http.url else { return nil }
        return (total, resolved)
    }

    /// `background`: por el carril de segundo plano aunque la app se vea (el que espera a que vuelva la red). `refill`: solo
    /// tomar los pedazos que siguen en la fila (no tocar las tareas de segundo plano).
    func startParts(id: String, context: Context, live: [URLSessionTask], background: Bool = false, refill: Bool = false) {
        var context = context
        guard context.parts != nil, let token = context.token else { return }
        if context.parts!.allSatisfy(\.done) { return assemble(id) }
        let inPlace = context.layout == Self.inPlace
        if inPlace {
            guard let ready = preparePartial(id) else {
                return failParts(id, token: token, status: nil, message: "No pude guardar el archivo: no hay dónde escribirlo")
            }
            context = ready
        }
        guard let parts = context.parts else { return }
        let foreground = !background && lock.withLock { inForeground }
        // Con la app a la vista, las tareas de segundo plano de este archivo se sueltan: el carril rápido sigue desde lo que hay en
        // cada pedazo (lo que la de segundo plano llevaba a medias se vuelve a bajar en segundos).
        var running: [Int: Int] = [:]   // pedazo → hasta qué pedazo cubre su tarea
        if !foreground {
            for task in live {
                guard let p = Self.parse(task.taskDescription), p.token == token, let head = p.part,
                      task.state == .running || task.state == .suspended else { continue }
                task.resume()
                running[head] = inPlace ? max(head, min(parts.count - 1, (parts.indices.contains(head) ? parts[head].through ?? head : head))) : head
            }
        }
        if foreground && !refill {
            for task in live { task.cancel() }
            if inPlace {
                removeResumeFiles(id, count: parts.count)
                lock.withLock { for i in parts.indices { contexts[id]?.parts?[i].through = nil }; saveContexts() }
            }
        }
        lock.withLock { _ = failedTokens.remove(token) }
        guard let target = context.resolved.flatMap(URL.init(string:)) ?? lock.withLock({ links[id] }) else { return }
        var covered = Set<Int>()
        for (head, through) in running { covered.formUnion(head...through) }
        var finished: [Int] = []
        if foreground {
            // Una fila: cada conexión libre toma el siguiente pedazo pendiente; al terminar uno, se toma otro (`markPartsDone`).
            var free = streamSlots(id)
            for (i, part) in parts.enumerated() where !part.done && !covered.contains(i) {
                if lock.withLock({ streams[id]?[i] != nil }) { continue }   // ya baja dentro de la app
                let have = min(part.size, got(id, i))
                if have >= part.size { finished.append(i); continue }   // se terminó y la app se cerró antes de anotarlo
                guard free > 0 else { lock.withLock { _ = hungry.insert(id) }; break }
                startStream(id: id, part: i, range: part, have: have, token: token, target: target, inPlace: inPlace, context: context)
                free -= 1
            }
        } else if inPlace {
            // Segundo plano: lo pendiente en pocos rangos (iOS relanza la app por cada tarea que acaba). Primero los que tienen
            // datos de reanudación con el mismo rango.
            var left = Set(parts.indices.filter { !parts[$0].done && !covered.contains($0) })
            for i in left.sorted() where left.contains(i) {
                guard let through = parts[i].through, through < parts.count, (i...through).allSatisfy(left.contains),
                      let data = try? Data(contentsOf: resumeFile(id, part: i)), !data.isEmpty else { continue }
                startBackground(id: id, head: i, through: through, have: min(parts[i].size, got(id, i)), task: session.downloadTask(withResumeData: data), token: token)
                left.subtract(i...through)
            }
            for run in DownloadPlan.backgroundRuns(pending: Array(left)) {
                let head = run.lowerBound, have = min(parts[head].size, got(id, head))
                var request = URLRequest(url: target)
                if let link = lock.withLock({ links[id] }) { Self.addLinkHeaders(&request, for: link) }
                request.allowsCellularAccess = allowsCellular()
                if request.value(forHTTPHeaderField: "User-Agent") == nil { request.setValue("Orbital", forHTTPHeaderField: "User-Agent") }
                request.setValue("bytes=\(parts[head].start + have)-\(parts[run.upperBound].end)", forHTTPHeaderField: "Range")
                startBackground(id: id, head: head, through: run.upperBound, have: have, task: session.downloadTask(with: request), token: token)
            }
        } else {
            for (i, part) in parts.enumerated() where !part.done && !covered.contains(i) {
                if lock.withLock({ streams[id]?[i] != nil }) { continue }
                let have = min(part.size, got(id, i))
                if have >= part.size { finished.append(i); continue }
                let resume = resumeFile(id, part: i)
                let task: URLSessionDownloadTask
                if have == 0, let data = try? Data(contentsOf: resume), !data.isEmpty { task = session.downloadTask(withResumeData: data) }
                else {
                    var request = URLRequest(url: target)
                    if let link = lock.withLock({ links[id] }) { Self.addLinkHeaders(&request, for: link) }
                    request.allowsCellularAccess = allowsCellular()
                    if request.value(forHTTPHeaderField: "User-Agent") == nil { request.setValue("Orbital", forHTTPHeaderField: "User-Agent") }
                    request.setValue("bytes=\(part.start + have)-\(part.end)", forHTTPHeaderField: "Range")
                    task = session.downloadTask(with: request)
                }
                startBackground(id: id, head: i, through: nil, have: have, task: task, token: token)
            }
        }
        for i in finished { markPartsDone(id, parts: i...i) }
    }

    /// Una tarea de segundo plano para el pedazo `head` (y, en el formato nuevo, hasta `through`).
    func startBackground(id: String, head: Int, through: Int?, have: Int64, task: URLSessionDownloadTask, token: String) {
        FileManager.default.discard(resumeFile(id, part: head))
        lock.withLock {
            backgroundBase[id, default: [:]][head] = have
            if let through { contexts[id]?.parts?[head].through = through; saveContexts() }
        }
        task.taskDescription = "\(id)#\(token)#\(head)"
        task.resume()
    }

    /// Un pedazo dentro de la app: desde lo que ya tiene su archivo hasta el final de su tramo, escribiendo conforme llega.
    func startStream(id: String, part i: Int, range part: Part, have: Int64, token: String, target: URL, inPlace: Bool, context: Context) {
        let handle: FileHandle
        do {
            if inPlace {
                // Formato nuevo: en su lugar del archivo que ya mide el total; nada que juntar al final.
                handle = try FileHandle(forWritingTo: partial(context))
                try handle.seek(toOffset: UInt64(part.start + have))
            } else {
                let file = partFile(id, i)
                try FileManager.default.createDirectory(at: partFolder(id), withIntermediateDirectories: true)
                if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
                handle = try FileHandle(forWritingTo: file)
                try handle.truncate(atOffset: UInt64(have))
                try handle.seekToEnd()
            }
        } catch {
            return failParts(id, token: token, status: nil, message: "No pude guardar el archivo: \(error.localizedDescription)")
        }
        FileManager.default.discard(resumeFile(id, part: i))   // atados a un punto que ya pasó
        var request = URLRequest(url: target)
        if let link = lock.withLock({ links[id] }) { Self.addLinkHeaders(&request, for: link) }
        request.allowsCellularAccess = allowsCellular()
        if request.value(forHTTPHeaderField: "User-Agent") == nil { request.setValue("Orbital", forHTTPHeaderField: "User-Agent") }
        request.setValue("bytes=\(part.start + have)-\(part.end)", forHTTPHeaderField: "Range")
        let task = foregroundSession.dataTask(with: request)
        task.taskDescription = "\(id)#\(token)#\(i)"
        lock.withLock {
            streams[id, default: [:]][i] = Stream(task: task, handle: handle, got: have)
            partWritten[id, default: [:]][i] = have
        }
        task.resume()
    }

    /// Suelta los pedazos que se bajan dentro de la app (lo escrito se queda en sus archivos; en el formato nuevo se anota
    /// cuánto lleva cada uno).
    func stopStreams(_ id: String) {
        let stopped = lock.withLock { () -> [Stream] in
            let all = streams[id] ?? [:]
            streams[id] = nil
            hungry.remove(id)
            if contexts[id]?.layout == Self.inPlace {
                for (i, stream) in all where i >= 0 { contexts[id]?.parts?[i].got = stream.got }
                saveContexts()
            }
            return Array(all.values)
        }
        for stream in stopped { stream.task.cancel(); try? stream.handle.close() }
    }

    /// De una pieza por el carril rápido (el servidor no da pedazos o el archivo es chico): una conexión al `.descargando`.
    func startFastSingle(id: String, url: URL, target: URL, file: URL) {
        let token = UUID().uuidString
        let context = Context(file: relative(file), url: Self.fingerprint(url), token: token, fastSingle: true)
        let destination = partial(context)
        let handle: FileHandle
        do {
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard FileManager.default.createFile(atPath: destination.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
            handle = try FileHandle(forWritingTo: destination)
        } catch {
            continuation.yield(.failed(id: id, status: nil, message: "No pude guardar el archivo: \(error.localizedDescription)"))
            return
        }
        FileManager.default.discard(resumeFile(id))
        var request = URLRequest(url: target)
        Self.addLinkHeaders(&request, for: url)
        request.allowsCellularAccess = allowsCellular()
        if request.value(forHTTPHeaderField: "User-Agent") == nil { request.setValue("Orbital", forHTTPHeaderField: "User-Agent") }
        let task = foregroundSession.dataTask(with: request)
        task.taskDescription = "\(id)#\(token)#-1"
        lock.withLock {
            contexts[id] = context; saveContexts()
            streams[id, default: [:]][-1] = Stream(task: task, handle: handle, got: 0)
        }
        task.resume()
    }

    /// La de una pieza rápida pasa a la sesión de segundo plano (al irte o sin red): sin `Range`, desde el principio.
    func fallBackSingle(_ id: String, _ context: Context) {
        stopStreams(id)
        FileManager.default.discard(partial(context))
        guard let link = lock.withLock({ links[id] }) else {
            continuation.yield(.failed(id: id, status: nil, message: "Se perdió la descarga; se vuelve a pedir"))
            return
        }
        startSingle(id: id, url: link, target: link, resumeFrom: 0, file: absolute(context.file), existing: nil)
    }

    /// ¿Va por el carril rápido? (para la bitácora de velocidad).
    var isFastLane: Bool { lock.withLock { inForeground } }

    /// La app se ve (o se va): cada archivo por pedazos cambia de carril desde donde iba.
    func setForeground(_ value: Bool) async {
        let changed = lock.withLock { () -> Bool in defer { inForeground = value }; return inForeground != value }
        guard changed else { return }
        if !value {
            let singles = lock.withLock { contexts.filter { $0.value.fastSingle == true && streams[$0.key]?[-1] != nil } }
            for (id, context) in singles { fallBackSingle(id, context) }
        }
        let ids = lock.withLock { contexts.filter { $0.value.parts != nil }.map(\.key) }
        let tasks = await session.allTasks
        for id in ids {
            guard let context = lock.withLock({ contexts[id] }), let token = context.token else { continue }
            let live = tasks.filter { Self.parse($0.taskDescription).map { $0.id == id && $0.token == token } ?? false }
            let streaming = lock.withLock { !(streams[id] ?? [:]).isEmpty }
            // Solo las que estaban bajando (no las pausadas ni las que esperan turno en la cola).
            guard streaming || live.contains(where: { $0.state == .running || $0.state == .suspended }) else { continue }
            if !value { stopStreams(id) }
            startParts(id: id, context: context, live: live)
        }
    }

    func startSingle(id: String, url: URL, target: URL, resumeFrom: Int64, file: URL, existing: Context?) {
        let resumeURL = resumeFile(id)
        let sameLink = existing?.url == Self.fingerprint(url)
        let task: URLSessionDownloadTask
        var usedResume = false
        if sameLink, let data = try? Data(contentsOf: resumeURL), !data.isEmpty {
            task = session.downloadTask(withResumeData: data)
            usedResume = true
        } else {
            FileManager.default.discard(resumeURL)     // enlace nuevo: lo bajado con el viejo no sirve
            var request = URLRequest(url: target)
            Self.addLinkHeaders(&request, for: url)
            request.allowsCellularAccess = allowsCellular()
            if request.value(forHTTPHeaderField: "User-Agent") == nil { request.setValue("Orbital", forHTTPHeaderField: "User-Agent") }
            if resumeFrom > 0 { request.setValue("bytes=\(resumeFrom)-", forHTTPHeaderField: "Range") }
            task = session.downloadTask(with: request)
        }
        let token = UUID().uuidString
        task.taskDescription = "\(id)#\(token)"
        lock.withLock { contexts[id] = Context(file: relative(file), url: Self.fingerprint(url), usedResumeData: usedResume, token: token); saveContexts() }
        FileManager.default.discard(resumeURL)
        task.resume()
    }

    /// Pausa: se detiene y se guardan los datos de reanudación (de cada pedazo).
    func cancel(id: String) async {
        stopStreams(id)
        let tasks = await session.allTasks
        for task in tasks where Self.parse(task.taskDescription)?.id == id && (task.state == .running || task.state == .suspended) {
            let part = Self.parse(task.taskDescription)?.part
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                guard let download = task as? URLSessionDownloadTask else { task.cancel(); return done.resume() }
                download.cancel(byProducingResumeData: { [weak self] data in
                    if let self, let data { try? data.write(to: self.resumeFile(id, part: part), options: .atomic) }
                    done.resume()
                })
            }
        }
    }

    /// Borrar: se detiene y se olvida todo (también los pedazos).
    func discard(id: String) async {
        stopStreams(id)
        let tasks = await session.allTasks
        for task in tasks where Self.parse(task.taskDescription)?.id == id { task.cancel() }
        FileManager.default.discard(resumeFile(id))
        let context = lock.withLock { contexts[id] }
        removeResumeFiles(id, count: context?.parts?.count ?? 0)
        FileManager.default.discard(partFolder(id))
        if let context { FileManager.default.discard(partial(context)) }
        lock.withLock { contexts[id] = nil; lastProgress[id] = nil; partWritten[id] = nil; backgroundBase[id] = nil; saveContexts() }
    }
}
