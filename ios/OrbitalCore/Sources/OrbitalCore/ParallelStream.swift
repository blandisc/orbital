import Foundation
import os

/// ST6 (Fernando, 5 nov 2026): el video se baja como las descargas, en pedazos y con varias conexiones a la vez, delante de
/// lo que estás viendo. Medido en su iPhone: Real-Debrid da 15.8 MB/s con una conexión y 50 MB/s con ocho; el reproductor
/// leía con una sola y un 4K HDR (8–10 MB/s) se quedaba sin colchón con cualquier bajón.
///
/// Cada pedazo va a su propio archivo temporal (se borran los que quedan lejos de donde vas: una película de 60 GB no se
/// queda en el disco). El que alguien está esperando va primero; luego, en orden, los que siguen al lector principal
/// (el que más ha leído: el que va reproduciendo, no los que leen el final del archivo o los subtítulos) hasta el colchón.
public actor ParallelStream {
    public struct Config: Sendable, Equatable {
        /// Conexiones a la vez (8 con Wi-Fi, 4 con datos).
        public var connections: Int
        /// Tamaño de cada pedazo: chico, para que lo que el reproductor necesita ya (el arranque, un salto, el final del
        /// archivo) llegue pronto.
        public var chunkBytes: Int
        /// Lo de adelante (el colchón) se pide de a varios pedazos seguidos por conexión: menos saludos con el servidor.
        public var runChunks = 4
        /// El colchón: cuántos segundos por delante (2 min con Wi-Fi, 30 s con datos, ST2).
        public var aheadSeconds: Double
        /// Mientras no se sabe cuánto pesa cada segundo, el colchón en bytes.
        public var fallbackAheadBytes: Int
        /// Lo que se guarda detrás de donde vas (un salto atrás de unos segundos no vuelve a la red).
        public var behindBytes: Int

        public static let wifi = Config(connections: 8, chunkBytes: 1 << 20, aheadSeconds: 120, fallbackAheadBytes: 400 << 20, behindBytes: 24 << 20)
        public static let cellular = Config(connections: 4, chunkBytes: 1 << 20, aheadSeconds: 30, fallbackAheadBytes: 60 << 20, behindBytes: 8 << 20)

        public init(connections: Int, chunkBytes: Int, aheadSeconds: Double, fallbackAheadBytes: Int, behindBytes: Int) {
            self.connections = connections; self.chunkBytes = chunkBytes; self.aheadSeconds = aheadSeconds
            self.fallbackAheadBytes = fallbackAheadBytes; self.behindBytes = behindBytes
        }
    }

    /// Un pedazo de la red: los bytes, el tamaño total (de `Content-Range`) y la dirección final (tras las redirecciones de
    /// Torrentio a Real-Debrid: los demás pedazos van directo ahí).
    public struct Piece: Sendable { public var data: Data; public var total: Int?; public var finalURL: URL?
        public init(data: Data, total: Int?, finalURL: URL?) { self.data = data; self.total = total; self.finalURL = finalURL } }
    public typealias Fetch = @Sendable (_ url: URL, _ range: ClosedRange<Int>) async throws -> Piece

    public enum Failure: Error, Equatable { case closed, refused(Int), empty }

    private let fetch: Fetch
    private var url: URL
    public let config: Config
    private let folder: URL
    public private(set) var total: Int?
    private var duration: Double?
    private var connections: Int
    private var done: Set<Int> = []
    private var inflight: [Int: Task<Void, Never>] = [:]
    private var waiters: [Int: [CheckedContinuation<Void, Error>]] = [:]
    private var tries: [Int: Int] = [:]
    /// Dónde va cada lector y cuánto ha leído (el principal es el que más).
    private var readers: [Int: (at: Int, read: Int)] = [:]
    private var closed = false
    /// Sube con cada `rearm`: lo pedido antes ya no cuenta (ni sus fallos).
    private var epoch = 0
    /// Para el diagnóstico (y las pruebas): cuántos pedazos se pidieron a la red.
    public private(set) var fetched = 0
    /// SL-1: los bytes que llegaron de la red (para medir a qué velocidad baja cuando el video se traba): conforme llegan si
    /// hay medidor (`ByteMeter`, el de `urlSessionFetch`); si no, al terminar cada pedido.
    public var receivedBytes: Int { meter?.total ?? completedBytes }
    private var completedBytes = 0
    /// El medidor que comparte con su `fetch` (`urlSessionFetch(meter:)`).
    public nonisolated let meter: ByteMeter?

    public init(url: URL, config: Config, folder: URL, fetch: @escaping Fetch, meter: ByteMeter? = nil) {
        self.meter = meter
        self.url = url; self.config = config; self.folder = folder; self.fetch = fetch; connections = max(1, config.connections)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// Cuánto dura el video (cuando el motor lo sabe): con eso el colchón se mide en segundos.
    public func setDuration(_ seconds: Double) { if seconds > 0 { duration = seconds; schedule() } }

    /// El colchón en bytes: los segundos pedidos al peso de cada segundo de este archivo.
    var aheadBytes: Int {
        guard let total, let duration, duration > 0 else { return config.fallbackAheadBytes }
        return min(Int(Double(total) / duration * config.aheadSeconds), 2 << 30)
    }

    /// El tamaño del archivo (pide el primer pedazo si aún no se sabe).
    public func size() async throws -> Int {
        if let total { return total }
        try await wait(0)
        guard let total else { throw Failure.empty }
        return total
    }

    /// Hasta `maxLength` bytes desde `offset` (a lo más lo que queda del pedazo). `reader`: quién lee (cada respuesta del
    /// intermediario es uno).
    public func read(offset: Int, maxLength: Int, reader: Int) async throws -> Data {
        let chunk = config.chunkBytes, index = offset / chunk
        let before = readers[reader]
        readers[reader] = (offset, (before?.read ?? 0))
        try await wait(index)
        guard let data = try? Data(contentsOf: file(index)) else {   // se borró mientras: se vuelve a pedir
            done.remove(index)
            try await wait(index)
            return try await read(offset: offset, maxLength: maxLength, reader: reader)
        }
        let start = offset - index * chunk
        guard start < data.count else { return Data() }
        let piece = data.subdata(in: start..<min(data.count, start + maxLength))
        readers[reader] = (offset + piece.count, (readers[reader]?.read ?? 0) + piece.count)
        schedule()
        return piece
    }

    /// Ese lector terminó (su respuesta se cerró).
    public func finished(reader: Int) { readers[reader] = nil }

    /// S2: baja solo los primeros `bytes` (lo que pide un arranque), sin colchón: nadie lee todavía. Lo usa la ficha de un 4K
    /// (`ParallelPrewarm`) para que «Ver» encuentre el principio ya en disco.
    public func prefetch(bytes: Int) async {
        let count = max(1, (bytes + config.chunkBytes - 1) / config.chunkBytes)
        try? await wait(0)   // el primero dice el tamaño (y la dirección final)
        let last = min(lastIndex, count - 1)
        guard last >= 1 else { return }
        await withTaskGroup(of: Void.self) { group in
            for index in 1...last { group.addTask { try? await self.wait(index) } }
        }
    }

    /// Para las pruebas: qué pedazos ya están en disco.
    public var doneChunks: Set<Int> { done }

    /// Se acabó el video: se cancela lo que va en camino y se borran los pedazos.
    public func close() {
        closed = true
        for task in inflight.values { task.cancel() }
        inflight = [:]
        for (_, list) in waiters { for c in list { c.resume(throwing: Failure.closed) } }
        waiters = [:]
        FileManager.default.discard(folder)
    }

    /// La app estuvo congelada (segundo plano): lo que iba en camino se quedó colgado en conexiones que iOS ya cortó, y quien
    /// lo esperaba podía quedarse hasta 20 s sin nada. Se suelta y se pide otra vez ya; lo bajado se conserva y quien espera
    /// sigue esperando lo suyo. Los lectores de antes (respuestas a conexiones muertas) se olvidan: el que llegue manda.
    public func rearm() {
        guard !closed else { return }
        epoch += 1
        for task in Set(inflight.values) { task.cancel() }
        inflight = [:]; tries = [:]; readers = [:]
        schedule()
    }

    private func file(_ index: Int) -> URL { folder.appendingPathComponent("\(index).part") }
    private var lastIndex: Int { total.map { max(0, ($0 - 1) / config.chunkBytes) } ?? Int.max }

    private func wait(_ index: Int) async throws {
        if closed { throw Failure.closed }
        if done.contains(index) { return }
        guard index <= lastIndex else { throw Failure.empty }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            waiters[index, default: []].append(c)
            schedule()
        }
    }

    /// El lector principal: el que más ha leído (el que va reproduciendo).
    private var primary: Int? { readers.max { $0.value.read < $1.value.read }?.value.at }

    private func schedule() {
        guard !closed else { return }
        let chunk = config.chunkBytes
        var wanted = waiters.keys.sorted()
        if let at = primary {
            let first = at / chunk, last = min(lastIndex, (at + aheadBytes) / chunk)
            if first <= last { wanted += Array(first...last) }
        }
        let waited = Set(waiters.keys)
        var busy = Set(inflight.values).count
        for index in wanted where !done.contains(index) && inflight[index] == nil && index <= lastIndex {
            // El colchón deja una conexión libre: lo que alguien espera (el arranque, un salto) sale ya, sin pasar del tope.
            guard busy < (waited.contains(index) ? connections : max(1, connections - 1)) else { continue }
            // Lo que alguien espera, solo (llega antes); lo de adelante, de a `runChunks` seguidos.
            var last = index
            if !waited.contains(index) {
                while last - index + 1 < config.runChunks, last + 1 <= lastIndex, !done.contains(last + 1), inflight[last + 1] == nil,
                      !waited.contains(last + 1), wanted.contains(last + 1) { last += 1 }
            }
            let range = index...last
            let task = Task { await self.run(range) }
            for i in index...last { inflight[i] = task }
            busy += 1
        }
        evict()
    }

    private func run(_ indices: ClosedRange<Int>) async {
        let chunk = config.chunkBytes, low = indices.lowerBound * chunk, index = indices.lowerBound
        let high = (total.map { min($0, (indices.upperBound + 1) * chunk) } ?? (indices.upperBound + 1) * chunk) - 1
        let mine = epoch
        do {
            fetched += 1
            let piece = try await fetch(url, low...high)
            if closed || mine != epoch { return }   // de antes de `rearm`: ya se pidió otra vez
            guard !piece.data.isEmpty else { throw Failure.empty }
            completedBytes += piece.data.count
            if let final = piece.finalURL { url = final }
            if let size = piece.total { total = size }
            for i in indices {
                let start = (i - indices.lowerBound) * chunk
                guard start < piece.data.count else { inflight[i] = nil; continue }
                try piece.data.subdata(in: start..<min(piece.data.count, start + chunk)).write(to: file(i), options: .atomic)
                done.insert(i); tries[i] = nil; inflight[i] = nil
                for c in waiters.removeValue(forKey: i) ?? [] { c.resume() }
            }
        } catch {
            if mine != epoch { return }   // lo soltó `rearm`: ni cuenta como fallo ni pisa lo que se pidió después
            for i in indices { inflight[i] = nil }
            if closed { return }
            // Real-Debrid dice «demasiadas»: se baja a la mitad (como mucho hasta una conexión) en vez de insistir.
            if case Failure.refused(let status) = error, status == 429 || status == 503 || status == 509 { connections = max(1, connections / 2) }
            let count = (tries[index] ?? 0) + 1
            tries[index] = count
            // Lo que el reproductor espera se reintenta más (6 veces, ~8 s): rendirse es un tropiezo en la película.
            // Al abrir (aún sin una sola respuesta), a los 3: el reproductor abre directo sin esperar.
            if count >= (total == nil ? 3 : 6) || waiters[index] == nil && count >= 2 {
                for c in waiters.removeValue(forKey: index) ?? [] { c.resume(throwing: error) }
                if waiters[index] == nil { tries[index] = nil }
            } else {
                _ = await Task.nap(nanoseconds: UInt64(count) * 400_000_000)
            }
        }
        schedule()
    }

    /// Se borran los pedazos lejos de todos los lectores (detrás de su colchón de atrás o más allá del de adelante).
    private func evict() {
        guard !readers.isEmpty else { return }   // aún nadie lee (solo se preguntó el tamaño): nada está lejos
        let chunk = config.chunkBytes, ahead = aheadBytes
        let keep = readers.values.map { r in ((r.at - config.behindBytes) / chunk)...((r.at + ahead) / chunk + 1) }
        for index in done where !keep.contains(where: { $0.contains(index) }) && waiters[index] == nil {
            done.remove(index)
            FileManager.default.discard(file(index))
        }
    }
}

/// Qué videos van por varias conexiones (Fernando, 6 nov: «se sigue tardando mucho en iniciar»). Solo 4K: en 1080p una
/// conexión de Real-Debrid (15.8 MB/s) sobra y leer directo arranca en 3–4 s; el intermediario agregaba segundos.
public enum ParallelPlayback {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var wanted: Set<String> = []
    public static func want(_ url: URL) { lock.withLock { if wanted.count > 50 { wanted.removeAll() }; wanted.insert(url.absoluteString) } }
    public static func wants(_ url: URL) -> Bool { lock.withLock { wanted.contains(url.absoluteString) } }
}

/// ST5 (Fernando, 5 nov): al abrir la ficha, la versión que va a sonar se le pide a Real-Debrid (un solo byte): Torrentio
/// resuelve el enlace y abre la conexión con su servidor, que se queda abierta en la misma sesión con que luego lee el
/// reproductor. Al dar «Ver» ya no se espera ese saludo. Una vez por enlace cada 10 min; nunca baja el video.
///
/// Arranque rápido (6 nov): si la app pone `engineWarm`, el motor calienta el video él mismo (AetherEngine guarda los
/// primeros 8 MB y la dirección final de Real-Debrid tras Torrentio, y el «Ver» los usa: medido con un origen como
/// Real-Debrid, de 5.2 a 2.8 s hasta que suena). El saludo de un byte queda para los 4K (van por el intermediario local,
/// que no aprovecha lo del motor) y cuando la app no lo pone.
public enum StreamWarmup {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var warmed: [String: Date] = [:]
    /// Calentar con el motor (dirección, datos extra que pide el enlace). Lo pone la app al arrancar.
    nonisolated(unsafe) public static var engineWarm: (@Sendable (URL, [String: String]) -> Void)?

    @discardableResult
    public static func warm(_ url: URL, parallel: Bool = false, session: URLSession = ParallelStream.session, now: Date = Date()) -> Bool {
        guard url.scheme == "https" || url.scheme == "http" else { return false }
        let fresh: Bool = lock.withLock {
            if let at = warmed[url.absoluteString], now.timeIntervalSince(at) < 600 { return false }
            if warmed.count > 200 { warmed.removeAll() }
            warmed[url.absoluteString] = now
            return true
        }
        guard fresh else { return false }
        // 23 nov: primero la redirección del complemento (`StreamLinks`, sin abrir el archivo) y luego se calienta la dirección
        // final, la misma que abrirá «Ver»: así el motor no vuelve a pasar por Torrentio aunque esto no termine a tiempo.
        if let resolving = links.start(url) {
            Task { send(await resolving.value ?? url, original: url, parallel: parallel, session: session) }
            return true
        }
        send(url, original: url, parallel: parallel, session: session)
        return true
    }

    /// Dónde se resuelven las redirecciones (las pruebas ponen la suya).
    nonisolated(unsafe) static var links = StreamLinks.shared

    private static func send(_ url: URL, original: URL, parallel: Bool, session: URLSession) {
        if !parallel, let engineWarm = lock.withLock({ Self.engineWarm }) { engineWarm(url, PlaybackHeaders.headers(for: url)); return }
        if parallel, ParallelPrewarm.start(url, aliases: [original]) { return }   // S2: un 4K con Wi-Fi, el principio al disco
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        for (k, v) in PlaybackHeaders.headers(for: url) { request.setValue(v, forHTTPHeaderField: k) }
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        session.dataTask(with: request).resume()
    }
}

/// S2 (6 dic): el principio de un 4K desde la ficha. Los 4K van por el intermediario local (`ParallelStream`), que no
/// aprovecha lo que calienta el motor; aquí se arma ese mismo `ParallelStream` y se bajan sus primeros `bytes` al disco. Al
/// dar «Ver» del mismo enlace, el reproductor lo adopta (`take`) en vez de empezar de cero. Uno a la vez (el de la ficha que
/// abriste al último); si nadie lo toma en `lifetime` s, se cierra y se borra. Solo con Wi-Fi (`allowed`, lo pone la app).
public enum ParallelPrewarm {
    /// Lo que se baja: lo mismo que calienta el motor para los demás (8 MB, `SourcePrewarmFetcher`).
    public static let bytes = 8 << 20
    /// Cuánto se guarda esperando el «Ver».
    public static let lifetime: TimeInterval = 120
    /// ¿Se vale bajar ahora? (Wi-Fi.) Sin la app, no: queda el saludo de un byte de siempre.
    public static var allowed: (@Sendable () -> Bool)? {
        get { allowedBox.withLock { $0 } }
        set { allowedBox.withLock { $0 = newValue } }
    }
    private static let allowedBox = OSAllocatedUnfairLock<(@Sendable () -> Bool)?>(initialState: nil)
    /// Cómo se arma el `ParallelStream` (las pruebas ponen el suyo).
    private static let makeBox = OSAllocatedUnfairLock<@Sendable (URL) -> ParallelStream>(initialState: { url in
        let meter = ByteMeter()
        return ParallelStream(url: url, config: .wifi, folder: FileManager.default.temporaryDirectory.appendingPathComponent("warm-\(UUID().uuidString)", isDirectory: true),
                              fetch: ParallelStream.urlSessionFetch(headers: PlaybackHeaders.headers(for: url), meter: meter), meter: meter)
    })
    static var make: @Sendable (URL) -> ParallelStream {
        get { makeBox.withLock { $0 } }
        set { makeBox.withLock { $0 = newValue } }
    }

    private struct Entry: Sendable { var keys: Set<String>; var stream: ParallelStream; var at: Date; var id: UUID }
    private static let lock = OSAllocatedUnfairLock<Entry?>(initialState: nil)

    /// Empieza a bajar el principio de `url`. false: no se vale ahora (datos móviles o sin la app).
    @discardableResult
    public static func start(_ url: URL, aliases: [URL] = [], now: Date = Date()) -> Bool {
        guard allowed?() == true else { return false }
        let stream = make(url), id = UUID()
        let entry = Entry(keys: Set(([url] + aliases).map(\.absoluteString)), stream: stream, at: now, id: id)
        let old: Entry? = lock.withLock { current in let o = current; current = entry; return o }
        if let old { Task { await old.stream.close() } }
        Task { await stream.prefetch(bytes: bytes) }
        Task {
            _ = await Task.nap(nanoseconds: UInt64(lifetime * 1_000_000_000))
            let stale: Entry? = lock.withLock { current in guard current?.id == id else { return nil }; let e = current; current = nil; return e }
            if let stale { await stale.stream.close() }
        }
        return true
    }

    /// Lo bajado para `url` (y deja de guardarse aquí: ya es del reproductor). nil si no hay o ya caducó.
    public static func take(_ url: URL, now: Date = Date()) -> ParallelStream? {
        let found: Entry? = lock.withLock { current in
            guard let e = current, e.keys.contains(url.absoluteString) else { return nil }
            current = nil
            return e
        }
        guard let found else { return nil }
        guard now.timeIntervalSince(found.at) < lifetime else { Task { await found.stream.close() }; return nil }
        return found.stream
    }

    /// Se suelta lo que haya (al cerrar sesión, en las pruebas).
    public static func drop() {
        let old: Entry? = lock.withLock { current in let o = current; current = nil; return o }
        if let old { Task { await old.stream.close() } }
    }
}

/// En qué pista del archivo está cada variante del español («es-419», «es-ES») de un título (Fernando, 6 nov: «primero
/// castellano y luego latino»). El motor elige el audio solo por idioma («spa»); cambiarlo después de abrir es volver a
/// abrir el archivo (medido con un origen como Real-Debrid: +2.4 s). Se recuerda por enlace y por título (los episodios de
/// una serie suelen traer las pistas en el mismo orden) y se pide desde el primer cuadro; el motor revisa que la pista
/// exista y la app, que sea la variante (si no, la cambia como antes).
public final class AudioVariantMemory: @unchecked Sendable {
    public static let shared = AudioVariantMemory(defaults: .standard)
    static let key = "orbital.audio-variant-tracks", most = 400
    private let defaults: UserDefaults
    private let lock = NSLock()
    public init(defaults: UserDefaults) { self.defaults = defaults }

    public func remember(_ index: Int, variant: String, keys: [String]) {
        lock.withLock {
            var all = defaults.dictionary(forKey: Self.key) as? [String: Int] ?? [:]
            if all.count > Self.most { all = [:] }
            for key in keys where !key.isEmpty { all["\(key)|\(variant)"] = index }
            defaults.set(all, forKey: Self.key)
        }
    }

    /// La primera de `keys` que se recuerde (el enlace antes que el título).
    public func index(variant: String, keys: [String]) -> Int? {
        let all = lock.withLock { defaults.dictionary(forKey: Self.key) as? [String: Int] ?? [:] }
        return keys.lazy.compactMap { all["\($0)|\(variant)"] }.first
    }
}
