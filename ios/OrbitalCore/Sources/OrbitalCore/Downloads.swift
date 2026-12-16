import CryptoKit
import Foundation

/// La cola de descargas: dos a la vez, reanuda, pide un enlace nuevo si el de Real-Debrid caducó (como mucho dos veces) y
/// reintenta con espera creciente sin frenar a las demás. Cada cambio se avisa a `onChange` (la app lo guarda en disco).
public actor Downloads {
    public static let maxActive = 2
    public static let maxAttempts = 5
    public static let maxRefreshes = 2
    /// Cuántas fuentes distintas se prueban cuando la de una descarga no da el video.
    public static let maxSourceSwaps = 3
    public static let spaceMargin: Int64 = 500_000_000   // deja al menos 500 MB libres
    static let expiredStatuses: Set<Int> = [401, 403, 404, 410]

    private let transport: DownloadTransport
    private let secrets: SecretsStore
    private let root: URL
    private let freeSpace: @Sendable () -> Int64
    private let refresh: @Sendable (DownloadItem) async -> URL?
    private let otherSource: @Sendable (DownloadItem) async -> DownloadSource?
    private let subtitles: @Sendable (DownloadItem) async -> SubtitleFetch?
    private let clock: @Sendable () -> Date
    private let backoff: @Sendable (Int) async -> Void
    private let onChange: @Sendable ([DownloadItem]) -> Void
    private var items: [String: DownloadItem] = [:]
    private var waiting = Set<String>()      // esperando su reintento (no se arrancan hasta que pase la espera)
    /// Las que bajaban al cerrarse la app: quedan «en cola», pero su tarea del sistema puede seguir viva (en segundo plano se
    /// arrancan todas). Si avisan avance, se adoptan como «bajando» en vez de quedarse «En cola» congeladas (revisión del 27 nov).
    private var relaunched = Set<String>()
    /// Un solo `pump` a la vez (el actor deja entrar otro en cada `await`: dos podían arrancar la misma o pasarse del tope).
    private var pumping = false, pumpAgain = false
    /// La app se va a segundo plano: se crean de una vez todas las de la cola. Una tarea creada en segundo plano (la siguiente
    /// al terminar una, un reintento) iOS la trata como «discrecional» y puede esperar horas a Wi‑Fi y carga; creadas antes,
    /// el sistema las va bajando en orden (dos a la vez por servidor) sin esa espera.
    private var backgrounded = false

    public func setBackgrounded(_ value: Bool) async {
        backgrounded = value
        if value { await pump() } else { await retryMissingSubtitles() }
    }
    private var listening: Task<Void, Never>?
    private nonisolated let updatesHub = UpdatesHub()

    /// - refresh: pide un enlace nuevo de ese título (mismo complemento y fuente); nil si no hay.
    /// - otherSource: otra fuente del mismo video que no esté en `skippedReleases` (la de ahora mandó algo que no es el video).
    /// - subtitles: baja los subtítulos de ese título que aún no tiene (contenido e información); nil si no hubo red.
    // Valores por omisión de los cierres asíncronos: funciones con nombre, no cierres escritos en el argumento. Con el
    // compilador de la CI, un cierre asíncrono por omisión se compilaba mal y las pruebas se cerraban (31 oct 2026).
    @Sendable public static func noOtherSource(_ item: DownloadItem) async -> DownloadSource? { nil }
    @Sendable public static func noSubtitles(_ item: DownloadItem) async -> SubtitleFetch? { SubtitleFetch(files: []) }
    /// 2, 4, 8… segundos (hasta un minuto) antes de reintentar.
    @Sendable public static func waitBeforeRetry(_ attempt: Int) async {
        await AsyncDefaults.sleep(min(60, pow(2, Double(attempt))))
    }

    public init(transport: DownloadTransport, secrets: SecretsStore, root: URL, saved: [DownloadItem] = [],
                freeSpace: @escaping @Sendable () -> Int64, refresh: @escaping @Sendable (DownloadItem) async -> URL?,
                otherSource: @escaping @Sendable (DownloadItem) async -> DownloadSource? = Downloads.noOtherSource,
                subtitles: @escaping @Sendable (DownloadItem) async -> SubtitleFetch? = Downloads.noSubtitles,
                clock: @escaping @Sendable () -> Date = { Date() }, backoff: @escaping @Sendable (Int) async -> Void = Downloads.waitBeforeRetry,
                onChange: @escaping @Sendable ([DownloadItem]) -> Void = { _ in }) {
        self.transport = transport; self.secrets = secrets; self.root = root; self.freeSpace = freeSpace; self.refresh = refresh; self.otherSource = otherSource
        self.subtitles = subtitles; self.clock = clock; self.backoff = backoff; self.onChange = onChange
        for var item in saved {
            // Tras cerrar la app lo que bajaba queda en cola: se retoma al arrancar.
            if item.state == .downloading { item.state = .queued; relaunched.insert(item.id) }
            items[item.id] = item
        }
    }

    public func start() {
        guard listening == nil else { return }
        let events = transport.events
        listening = Task { [weak self] in for await event in events { await self?.handle(event) } }
        Task { await pump(); await retryMissingSubtitles() }
    }

    public var all: [DownloadItem] { items.values.sorted { $0.createdAt < $1.createdAt } }
    public func item(_ id: String) -> DownloadItem? { items[id] }
    /// El archivo de una descarga, siempre DENTRO de la carpeta de descargas (un id raro no puede escapar de ella).
    public func fileURL(_ item: DownloadItem) -> URL { DownloadFiles.contained(root: root, relativePath: item.relativePath, id: item.id) }
    public var usedBytes: Int64 { items.values.reduce(0) { $0 + $1.writtenBytes } }

    /// Un flujo nuevo con cada cambio de la cola (cada pantalla pide el suyo: al cerrar una, las demás siguen).
    public nonisolated func makeUpdates() -> AsyncStream<[DownloadItem]> { updatesHub.makeStream() }

    /// `persist: false` para el avance: antes cada avance (4 por segundo con dos descargas) reescribía todo el índice en disco.
    /// Al relanzar, lo bajado se recupera del archivo y de los datos de reanudación, no del índice.
    private func changed(persist: Bool = true) { let snapshot = all; if persist { onChange(snapshot) }; updatesHub.send(snapshot) }

    /// Lo que falta por bajar de las que ya están en marcha o en cola (para no prometer un espacio dos veces).
    /// Cuánto espacio pide lo que falta de una descarga: lo que falta más 5 %. Ya no se junta nada al final (cada pedazo se
    /// escribe en su lugar del archivo, `DownloadPlan`), así que no hace falta apartar un pedazo extra (6 dic 2026; antes 1/8).
    static func reserve(total: Int64, remaining: Int64) -> Int64 {
        Int64(Double(max(0, remaining)) * 1.05)
    }

    private func pendingBytes(excluding id: String) -> Int64 {
        items.values.filter { $0.id != id && ($0.state == .downloading || $0.state == .queued) }
            .reduce(0) { $0 + max(0, ($1.expectedBytes ?? 0) - $1.writtenBytes) }
    }

    /// Añade a la cola. `url` es el enlace de la fuente (se guarda en el Keychain, no en el archivo de la cola).
    /// ¿Cabe esta descarga si se borra `freeing`? La misma cuenta que `enqueue` (con su margen y lo que falta de las demás):
    /// cambiar de fuente no borra tu copia si la nueva no va a caber.
    public func canFit(_ item: DownloadItem, freeing: String) -> Bool {
        guard let size = item.expectedBytes else { return true }
        let old = items[freeing]?.writtenBytes ?? 0
        let needed = Self.reserve(total: size, remaining: size) + Self.spaceMargin + pendingBytes(excluding: item.id)
        return needed <= freeSpace() + old
    }

    public func enqueue(_ item: DownloadItem, url: URL) throws {
        if let existing = items[item.id] {
            if existing.state == .done { throw DownloadError.alreadyDownloaded }
            if existing.state == .downloading || existing.state == .queued { return }   // ya está en marcha
        }
        if let size = item.expectedBytes {
            let free = freeSpace(), needed = Self.reserve(total: size, remaining: size) + Self.spaceMargin + pendingBytes(excluding: item.id)
            if needed > free { throw DownloadError.notEnoughSpace(needed: needed, free: free) }
        }
        secrets.set(SecretKey.download(item.id), url.absoluteString)
        var new = item
        new.state = .queued; new.attempts = 0; new.refreshes = 0; new.lastError = nil
        items[item.id] = new
        changed()
        Task { await pump() }
    }

    public func pause(_ id: String) async {
        guard let before = items[id], before.state == .downloading || before.state == .queued else { return }
        waiting.remove(id); relaunched.remove(id)
        await transport.cancel(id: id)
        // Se vuelve a leer después de esperar: la borraron o terminó mientras se pausaba (no se pisa un «listo» con «en pausa»).
        guard var item = items[id], item.state == .downloading || item.state == .queued else { return }
        item.state = .paused
        items[id] = item
        changed()
        await pump()
    }

    public func resume(_ id: String) {
        guard var item = items[id], item.state == .paused || item.state == .failed else { return }
        item.state = .queued; item.attempts = 0; item.refreshes = 0; item.lastError = nil
        items[id] = item
        changed()
        Task { await pump() }
    }

    /// Cambió «Solo con Wi‑Fi»: lo que bajaba (o esperaba el Wi‑Fi) se vuelve a pedir con la red nueva, desde donde iba. El
    /// sistema lee esa regla al crear cada pedido: apagarla no soltaba las que esperaban y decían «Esperando conexión» con
    /// datos móviles (revisión del 27 nov 2026).
    public func reconnect() async {
        let ids = items.values.filter { $0.state == .downloading }.map(\.id)
        for id in ids { await transport.cancel(id: id) }
        for id in ids {
            guard var item = items[id], item.state == .downloading else { continue }
            item.state = .queued; item.waitingForNetwork = false
            items[id] = item
        }
        if !ids.isEmpty { changed(); await pump() }
    }

    /// Borra la descarga y su archivo.
    public func remove(_ id: String) async {
        guard let item = items.removeValue(forKey: id) else { return }
        waiting.remove(id)
        await transport.discard(id: id)
        let folder = fileURL(item).deletingLastPathComponent()
        // Nunca se borra la carpeta de descargas entera ni nada fuera de ella.
        if DownloadFiles.isStrictlyInside(folder, root: root) { FileManager.default.discard(folder) }
        secrets.set(SecretKey.download(id), nil)
        changed()
        await pump()
    }

    // MARK: cola
    private func pump() async {
        if pumping { pumpAgain = true; return }
        pumping = true
        repeat { pumpAgain = false; await pumpOnce() } while pumpAgain
        pumping = false
    }

    private func pumpOnce() async {
        var active = items.values.filter { $0.state == .downloading }.count
        let limit = backgrounded ? Int.max : Self.maxActive
        for var item in all where item.state == .queued && !waiting.contains(item.id) && active < limit {
            guard let latest = items[item.id], latest.state == .queued, latest.createdAt == item.createdAt else { continue }   // cambió mientras arrancaba otra
            item = latest
            var saved = secrets.get(SecretKey.download(item.id)).flatMap(URL.init(string:))
            if saved == nil {
                // Sin enlace (el llavero es de este aparato: al restaurar en otro iPhone no viene): se pide uno nuevo, como con
                // uno vencido; antes «Reintentar» fallaba igual cada vez (revisión del 28 nov 2026).
                saved = await refresh(item)
                if let saved { secrets.set(SecretKey.download(item.id), saved.absoluteString) }
                guard let again = items[item.id], again.state == .queued, again.createdAt == item.createdAt else { continue }
                item = again
            }
            guard let url = saved else {
                item.state = .failed; item.lastError = DownloadError.noURL.description
                items[item.id] = item; continue
            }
            let file = fileURL(item)
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let onDisk = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int64) ?? 0
            // Ya estaba completo (terminó en segundo plano y la app se cerró antes de anotarlo): se anota, no se baja otra vez.
            if let expected = item.expectedBytes, expected > Self.wholeVideoMinimum, onDisk >= expected {
                item.state = .done; item.writtenBytes = onDisk; item.finishedAt = clock().timeIntervalSince1970; item.lastError = nil
                items[item.id] = item
                secrets.set(SecretKey.download(item.id), nil)
                let id = item.id
                Task { await saveSubtitles(for: id); changed() }   // también sus subtítulos, como al terminar normal
                continue
            }
            // Se reanuda donde está el archivo parcial de verdad. En segundo plano lo bajado vive en los datos de reanudación
            // del sistema, no en el archivo: el avance no se regresa a cero al retomarla (al bloquear el iPhone parecía que
            // se reiniciaba); el primer avance real lo corrige si de verdad empezó de nuevo.
            item.writtenBytes = max(onDisk, item.writtenBytes)
            // Al reanudar o reintentar también se mira el espacio (antes solo al encolar): sin él no se baja hasta dejar el iPhone
            // en cero (revisión del 28 nov 2026).
            if let expected = item.expectedBytes {
                // También lo que les falta a las que ya están bajando: reanudar dos de 20 GB con 25 libres arrancaba las dos
                // y el iPhone quedaba en cero (30 nov 2026).
                let busy = items.values.filter { $0.id != item.id && $0.state == .downloading }
                    .reduce(Int64(0)) { $0 + max(0, ($1.expectedBytes ?? 0) - $1.writtenBytes) }
                let needed = Self.reserve(total: expected, remaining: expected - item.writtenBytes) + Self.spaceMargin + busy, free = freeSpace()
                if needed > free {
                    item.state = .failed; item.lastError = DownloadError.notEnoughSpace(needed: needed, free: free).description
                    items[item.id] = item; continue
                }
            }
            relaunched.remove(item.id)
            item.state = .downloading
            items[item.id] = item
            active += 1
            await transport.start(id: item.id, url: url, resumeFrom: onDisk, file: file)
            // Mientras arrancaba la borraron o la pausaron: la tarea que se acaba de crear no se queda bajando a escondidas.
            if items[item.id] == nil { await transport.discard(id: item.id) }
            else if items[item.id]?.state != .downloading { await transport.cancel(id: item.id) }
        }
        changed()
    }

    /// Reintento con espera creciente SIN detener la cola (los eventos de las demás descargas siguen llegando).
    private func scheduleRetry(_ id: String, attempt: Int) {
        waiting.insert(id)
        Task {
            await backoff(attempt)
            waiting.remove(id)
            await pump()
        }
    }

    /// Un video de verdad (no un tamaño anunciado a medias): solo con esto se da por completo un archivo que ya estaba en disco.
    static let wholeVideoMinimum: Int64 = 50_000_000

    /// Menos de 2 MB cuando se esperaban más de 50: una lista de reproducción o una página de error, nunca un video.
    static func notTheVideo(size: Int64, advertised: Int64?) -> Bool {
        guard let advertised else { return false }
        return advertised > 50_000_000 && size < 2_000_000
    }

    private func handle(_ event: DownloadEvent) async {
        switch event {
        case .waiting(let id):
            guard var item = items[id], item.state == .downloading, !item.waitingForNetwork else { return }
            item.waitingForNetwork = true
            items[id] = item
            changed()
        case .progress(let id, let written, let total):
            guard var item = items[id] else { return }
            if item.state == .queued, relaunched.remove(id) != nil { item.state = .downloading }
            guard item.state == .downloading else { return }
            item.writtenBytes = written
            item.waitingForNetwork = false
            // El tamaño del servidor manda (la fuente puede anunciar el de todo un paquete de temporada), salvo que sea
            // diminuto frente a lo anunciado: una lista HLS de 6 kB o una página de error no son el video, y la revisión
            // al terminar lo tiene que poder ver.
            if let total, !Self.notTheVideo(size: total, advertised: item.expectedBytes) { item.expectedBytes = total }
            items[id] = item
            changed(persist: false)
        case .finished(let id):
            guard var item = items[id] else { return }
            let file = fileURL(item)
            let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int64) ?? 0
            // Un «200» con una página de error o un video de aviso es muy menor de lo esperado: no es el archivo.
            if let expected = item.expectedBytes, expected > 10_000_000, size * 2 < expected || Self.notTheVideo(size: size, advertised: expected) {
                FileManager.default.discard(file)
                // Muy chico frente a lo esperado: esa fuente no da el video (Real-Debrid no la tiene lista). Se prueba otra en vez de
                // insistir cinco veces con la misma.
                if Self.notTheVideo(size: size, advertised: expected), await swapSource(id) { return }
                await fail(id, status: nil, message: "El archivo bajado está incompleto o no es el video")
                return
            }
            item.state = .done; item.finishedAt = clock().timeIntervalSince1970; item.attempts = 0; item.refreshes = 0; item.lastError = nil
            if size > 0 { item.writtenBytes = size; item.expectedBytes = size }
            secrets.set(SecretKey.download(id), nil)  // el enlace ya no hace falta
            items[id] = item
            changed()
            // La siguiente arranca ya; los subtítulos se bajan aparte (antes la cola esperaba hasta 20 s por idioma).
            await pump()
            Task { await self.saveSubtitles(for: id); self.changedAfterSubtitles() }
        case .failed(let id, let status, let message):
            guard let item = items[id], item.state == .downloading else { return }
            if status == 416, let file = Optional(fileURL(item)) { FileManager.default.discard(file) }   // el parcial no cuadra: de nuevo desde cero
            await fail(id, status: status, message: message)
        }
    }

    /// Un fallo: enlace nuevo si caducó (con tope), reintento con espera, o «falló» al agotar los intentos.
    private func fail(_ id: String, status: Int?, message: String) async {
        // Solo lo que sigue bajando: si la pausaron (o borraron) mientras se buscaba otra fuente, se queda como la dejaron.
        guard var item = items[id], item.state == .downloading else { return }
        item.attempts += 1
        item.lastError = message
        if item.attempts >= Self.maxAttempts {
            item.state = .failed
            items[id] = item
            changed()
            await pump()
            return
        }
        if let status, Self.expiredStatuses.contains(status), item.refreshes < Self.maxRefreshes {
            item.refreshes += 1
            items[id] = item
            let current = secrets.get(SecretKey.download(id))
            let fresh = await refresh(item)
            // Mientras se pedía el enlace nuevo pudieron pausar, borrar o cambiar por otra versión la descarga: se revisa.
            guard let now = items[id], now.state == .downloading, now.createdAt == item.createdAt else { return }
            if let fresh, fresh.absoluteString != current {
                secrets.set(SecretKey.download(id), fresh.absoluteString)
                item = now
                item.state = .queued
                items[id] = item
                changed()
                scheduleRetry(id, attempt: item.attempts)
                await pump()
                return
            }
            item = now        // el mismo enlace muerto (o ninguno): cuenta como fallo normal
        }
        item.state = .queued
        items[id] = item
        changed()
        scheduleRetry(id, attempt: item.attempts)
        await pump()
    }

    /// Cambia la fuente de una descarga por otra del mismo video y la vuelve a formar desde cero. false: no hay otra.
    private func swapSource(_ id: String) async -> Bool {
        guard var item = items[id], item.skippedReleases.count < Self.maxSourceSwaps else { return false }
        item.skippedReleases.append(item.release.isEmpty ? "#\(item.sourceIndex)" : item.release)
        items[id] = item
        guard let next = await otherSource(item) else { return false }
        // Mientras se buscaba pudieron pausar, borrar o cambiar la descarga: se revisa.
        guard var fresh = items[id], fresh.state == .downloading, fresh.createdAt == item.createdAt else { return true }
        await transport.discard(id: id)
        fresh.addon = next.addon; fresh.release = next.release; fresh.sourceIndex = next.sourceIndex; fresh.expectedBytes = next.size
        fresh.writtenBytes = 0; fresh.attempts = 0; fresh.refreshes = 0; fresh.lastError = nil; fresh.state = .queued
        secrets.set(SecretKey.download(id), next.url.absoluteString)
        items[id] = fresh
        changed()
        await pump()
        return true
    }

    private func changedAfterSubtitles() { changed() }

    /// Las descargas terminadas a las que les faltan subtítulos (no había red al terminar, alguno falló, o son de antes y
    /// solo tienen `es.srt`): se vuelven a pedir al abrir la app y al volver a ella, y solo se bajan los que no están. Sin red
    /// no cuenta como intento; con red, a lo más `maxSubtitleTries`.
    public func retryMissingSubtitles() async {
        for item in all where item.state == .done && !item.subtitlesComplete && item.subtitleTries < Self.maxSubtitleTries {
            await saveSubtitles(for: item.id)
        }
        changed()
    }
    static let maxSubtitleTries = 3
    private var fetchingSubtitles = Set<String>()

    private func saveSubtitles(for id: String) async {
        guard let snapshot = items[id], fetchingSubtitles.insert(id).inserted else { return }
        defer { fetchingSubtitles.remove(id) }
        let fetched = await subtitles(snapshot)
        // Lo borraron (o lo cambiaron por otra versión) mientras se bajaban los subtítulos: no son de esta.
        guard var item = items[id], item.createdAt == snapshot.createdAt else { return }
        guard let fetch = fetched else { return }   // sin red: se intenta otra vez (`retryMissingSubtitles`)
        item.subtitleTries += 1
        let folder = fileURL(item).deletingLastPathComponent().appendingPathComponent("subs")
        guard DownloadFiles.isStrictlyInside(folder, root: root) else { items[id] = item; return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Lo que ya está (también los de antes, sin índice): el mismo archivo no se guarda dos veces, aunque venga de otro enlace.
        var hashes = Set<String>()
        var ids = Set(item.savedSubtitles.compactMap(\.fileID))
        for file in item.subtitleFiles {
            if let sha = item.savedSubtitles.first(where: { $0.file == file })?.sha { hashes.insert(sha) }
            else if let data = try? Data(contentsOf: folder.deletingLastPathComponent().appendingPathComponent(file)) { hashes.insert(Self.sha(data)) }
        }
        var saveFailed = false
        for sub in fetch.files {
            let sha = Self.sha(sub.data)
            guard hashes.insert(sha).inserted else { continue }
            if let fileID = sub.info.fileID, !ids.insert(fileID).inserted { continue }
            let name = Self.freeName(language: sub.info.language, taken: Set(item.subtitleFiles), folder: folder)
            guard Log.attempt("Downloads subtítulo", { try sub.data.write(to: folder.appendingPathComponent(name), options: .atomic) }) != nil else { saveFailed = true; continue }
            var info = sub.info
            info.file = "subs/\(name)"; info.sha = sha
            item.subtitleFiles.append(info.file)
            item.savedSubtitles.append(info)
        }
        item.subtitlesComplete = fetch.complete && !saveFailed
        items[id] = item
    }

    /// «es-1.srt», «es-2.srt»…: el primero libre (ni en la lista ni en disco; `es.srt` de antes se queda como está).
    static func freeName(language: String, taken: Set<String>, folder: URL) -> String {
        var n = 1
        while taken.contains("subs/\(language)-\(n).srt") || FileManager.default.fileExists(atPath: folder.appendingPathComponent("\(language)-\(n).srt").path) { n += 1 }
        return "\(language)-\(n).srt"
    }

    static func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    /// Un subtítulo que buscaste para una descarga (en «Buscar subtítulos»): se guarda junto al video, para verlo sin conexión.
    /// El nombre («es-2.srt») se elige aquí, con lo que ya tiene: dos del mismo idioma seguidos se pisaban (revisión del 27 nov
    /// 2026: la hoja contaba con su copia vieja de la descarga y los dos se llamaban «es-2.srt»).
    @discardableResult
    public func addSubtitle(id: String, language: String, data: Data) -> Bool {
        guard var item = items[id] else { return false }
        let folder = fileURL(item).deletingLastPathComponent().appendingPathComponent("subs")
        guard DownloadFiles.isStrictlyInside(folder, root: root) else { return false }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = Self.freeName(language: DownloadFiles.component(language), taken: Set(item.subtitleFiles), folder: folder)
        guard Log.attempt("Downloads subtítulo", { try data.write(to: folder.appendingPathComponent(file), options: .atomic) }) != nil else { return false }
        if !item.subtitleFiles.contains("subs/\(file)") { item.subtitleFiles.append("subs/\(file)") }
        items[id] = item
        changed()
        return true
    }

    /// Para «reponer el siguiente episodio»: ¿qué episodio sigue a los ya descargados de esa serie y todavía no está?
    public func nextToDownload(metaID: String, meta: JSON, ahead: Int = 1) -> [String] {
        let have = Set(items.values.filter { $0.metaID == metaID }.map(\.videoID))
        let ids = CinemetaParsing.seasons(meta).filter { !$0.isSpecials }.flatMap { $0.episodes.map(\.id) }
        guard let lastDone = ids.lastIndex(where: { have.contains($0) }) else { return [] }
        return Array(ids.dropFirst(lastDone + 1).filter { !have.contains($0) }.prefix(ahead))
    }

}

public enum DownloadFiles {
    /// La extensión del archivo a partir de la URL (o `mkv`).
    public static func fileExtension(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        return ["mkv", "mp4", "m4v", "mov", "avi", "webm", "ts"].contains(ext) ? ext : "mkv"
    }

    /// Un nombre de carpeta o archivo seguro: sin caracteres raros, nunca vacío, nunca «.» ni «..», con largo acotado.
    public static func component(_ text: String) -> String {
        let cleaned = String(text.map { $0.isLetter || $0.isNumber || "-_.".contains($0) ? $0 : "_" }.prefix(80))
        return cleaned.allSatisfy({ $0 == "." }) ? "_" : cleaned
    }

    /// Carpeta del título: ids de complementos o de Stremio (que no controlamos) no pueden salirse de la carpeta de descargas.
    public static func relativePath(metaID: String, videoID: String, ext: String) -> String {
        "\(component(metaID))/\(component(videoID))/video.\(component(ext))"
    }

    static func isStrictlyInside(_ url: URL, root: URL) -> Bool {
        let base = root.standardizedFileURL.path, path = url.standardizedFileURL.path
        return path.hasPrefix(base + "/") && path.count > base.count + 1
    }

    /// La ruta bajo la carpeta de descargas; si una ruta guardada (de un índice viejo o dañado) se saldría de ella, se usa una segura.
    static func contained(root: URL, relativePath: String, id: String) -> URL {
        let candidate = root.appendingPathComponent(relativePath)
        if isStrictlyInside(candidate, root: root) { return candidate }
        let safe = String(SHA1.hex(Array(id.utf8)).prefix(16))
        return root.appendingPathComponent("_invalid").appendingPathComponent(safe).appendingPathComponent("video.mkv")
    }
}

/// Reparte la cola a cada suscriptor (el último valor al suscribirse y cada cambio después).
final class UpdatesHub: @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<[DownloadItem]>.Continuation] = [:]
    private var last: [DownloadItem]?

    func makeStream() -> AsyncStream<[DownloadItem]> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let id = UUID()
            lock.withLock {
                continuations[id] = continuation
                if let last { continuation.yield(last) }
            }
            continuation.onTermination = { [weak self] _ in self?.lock.withLock { self?.continuations[id] = nil } }
        }
    }

    func send(_ items: [DownloadItem]) {
        let targets = lock.withLock { last = items; return Array(continuations.values) }
        for continuation in targets { continuation.yield(items) }
    }
}

/// Cómo se reparte una descarga entre conexiones (lo usa el transporte del iPhone; aquí para poder probarlo).
///
/// - Desde `fastLaneMinimum` (30 MB) un archivo que acepta pedazos va por el carril rápido; antes solo desde 200 MB, y lo más
///   chico bajaba por la sesión de segundo plano (~1 MB/s) aunque la app estuviera abierta.
/// - Los chicos se parten en 1–4 pedazos; los grandes, en una fila de pedazos de `chunkBytes` que van tomando los trabajadores
///   conforme terminan: un pedazo lento ya no frena el archivo entero.
/// - `connectionBudget`: tope de conexiones a la vez entre TODAS las descargas (antes 8 por descarga, 16 con dos, más las del
///   reproductor). Cada descarga activa recibe su parte pareja.
public enum DownloadPlan {
    public static let fastLaneMinimum: Int64 = 30_000_000
    public static let chunkBytes: Int64 = 48_000_000
    public static let smallPieceBytes: Int64 = 8_000_000
    public static let connectionBudget = 8
    /// Segundos sin un solo byte para dar un pedazo por atorado y volver a pedirlo (antes 30): iOS corta la tarea continua
    /// que no avanza antes de eso y avisaba «error», y la descarga se quedaba «trabada en los últimos segundos» (15 dic 2026).
    public static let stallSeconds: TimeInterval = 10
    /// Un pedazo que gotea: cada `slowWindow` s se mide; si va a menos de 1/`slowFactor` de lo mejor que ha dado esa descarga
    /// (y a menos de `slowCeiling` B/s), se suelta y se vuelve a pedir desde lo que trae en otra conexión. En el iPhone de Fer
    /// los últimos pedazos se quedaban a 0,1 MB/s cuando los demás habían ido a 40 (15 dic 2026); con 1/20 no saltó cuando, al
    /// reabrir la app, lo mejor por conexión era ~2 MB/s y uno se quedó 25 s a 0,1. Con toda la red lenta, nada.
    ///
    /// Se compara contra sus compañeros que bajan en ese momento (`siblings`), no contra lo mejor de antes: al salir de la app
    /// iOS frena todas las conexiones a la vez y el vigilante cortaba y volvía a pedir los 8 pedazos cada 6 s, y la descarga se
    /// quedaba a la mitad (Fer, 15 dic 2026: «se trabó la mitad»). Contra lo mejor de antes (`peak`) solo cuando va solo (el
    /// último pedazo).
    public static let slowWindow: TimeInterval = 6
    public static let slowFactor: Double = 8
    public static let slowCeiling: Double = 1_000_000
    /// Un rango completo puede terminar antes del primer muestreo. Ignora restos diminutos
    /// y ráfagas de menos de un segundo para no inflar la referencia de la última conexión.
    public static func completedRangeRate(bytes: Int64, elapsed: TimeInterval) -> Double? {
        guard elapsed >= 1, elapsed < slowWindow, bytes >= 2_000_000 else { return nil }
        return Double(bytes) / elapsed
    }

    /// ¿Se vuelve a pedir un pedazo que en la última ventana bajó a `rate` B/s? `siblings`: cómo van ahora los otros pedazos de
    /// la misma descarga; `peak`: lo mejor que dio esa descarga.
    public static func isDripping(rate: Double, siblings: [Double], peak: Double, peers: Int = 0) -> Bool {
        // Sin muestra de un vecino no sabemos si es lento. El pico histórico solo sirve para la última conexión.
        guard peers == 0 || siblings.count * 2 > peers else { return false }
        guard rate < slowCeiling else { return false }
        if siblings.isEmpty { return rate * slowFactor < peak }
        let sorted = siblings.sorted()
        return rate * slowFactor < sorted[sorted.count / 2]   // contra el de en medio: uno rápido no arrastra a los demás
    }
    /// En segundo plano lo pendiente se agrupa en pocos rangos (iOS relanza la app por cada tarea que termina).
    public static let backgroundGroups = 4

    /// Los tramos (inicio, fin incluido) de un archivo de `total` bytes.
    public static func chunks(total: Int64) -> [(start: Int64, end: Int64)] {
        guard total > 0 else { return [] }
        let size: Int64
        if total <= 4 * chunkBytes {
            let count = min(4, max(1, (total + smallPieceBytes - 1) / smallPieceBytes))
            size = (total + count - 1) / count
        } else { size = chunkBytes }
        return stride(from: Int64(0), to: total, by: Int(size)).map { ($0, min(total, $0 + size) - 1) }
    }

    /// Cuántas conexiones más puede abrir una descarga que ya tiene `mine`, si entre todas hay `total` y `active` descargas
    /// quieren bajar (contándola a ella).
    public static func slots(mine: Int, total: Int, active: Int, budget: Int = connectionBudget) -> Int {
        let share = max(1, budget / max(1, active))
        return max(0, min(share - mine, budget - total))
    }

    /// Los pedazos pendientes (índices en orden) agrupados en rangos contiguos para la sesión de segundo plano: los huecos
    /// (pedazos terminados) cortan un rango; si quedan menos de `groups`, se parten los más largos.
    public static func backgroundRuns(pending: [Int], groups: Int = backgroundGroups, partial: Set<Int> = []) -> [ClosedRange<Int>] {
        var runs: [ClosedRange<Int>] = []
        for i in pending.sorted() {
            if let last = runs.last, last.upperBound + 1 == i, !partial.contains(i) { runs[runs.count - 1] = last.lowerBound...i } else { runs.append(i...i) }
        }
        while runs.count < groups, let widest = runs.indices.max(by: { runs[$0].count < runs[$1].count }), runs[widest].count > 1 {
            let run = runs[widest], middle = run.lowerBound + run.count / 2
            runs.replaceSubrange(widest...widest, with: [run.lowerBound...(middle - 1), middle...run.upperBound])
        }
        return runs
    }
}
