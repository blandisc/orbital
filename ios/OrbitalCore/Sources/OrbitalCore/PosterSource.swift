import Foundation

/// P1 (Fernando, 8 nov): primero el póster de TMDB y, si TMDB no lo tiene (o no hay clave), el de metahub. El de metahub de
/// «Star Wars: Clone Wars» (2003) es de un programa coreano. Como `ForYou.poster_source` de la TV: lo encontrado se recuerda
/// 30 días (también «no lo tiene», para no volver a preguntar).
public final class PosterSource: @unchecked Sendable {
    static let storeKey = "poster-source"
    public static let ttl: TimeInterval = 30 * 86400
    static let maxEntries = 4000
    /// Cuántas consultas a TMDB a la vez (A12, 10 nov 2026: una fila, no decenas de golpe al abrir Explorar). Eran 4 y el
    /// mosaico de Explorar (96 pósters) esperaba en fila 24 tandas antes de bajar la última imagen; con 32 todos se ven en
    /// la mitad del tiempo (MP1, 25 nov 2026: 4.6 s → 2.4 s en `ios/scripts/medir-posters.py`). Sigue habiendo tope: TMDB
    /// acepta ~50 por segundo.
    static let concurrentLookups = 32
    /// Lo encontrado se escribe un rato después y de una vez (no un archivo entero por cada póster).
    static let writeDelay: Duration = .seconds(3)
    private struct Entry: Codable { var path: String; var at: Date }   // path vacío: TMDB no lo tiene

    private let lock = NSLock()
    private var map: [String: Entry]
    private let save: @Sendable (Data) -> Void
    private let lookup: @Sendable (String) async -> String??   // nil: no se pudo preguntar; .some(nil): no lo tiene
    private let clock: @Sendable () -> Date
    /// El idioma de los pósters (24 nov 2026: «cuando le cambias el idioma de los metadatos, también deberían de llegar los
    /// pósters en el idioma que seleccionaste»): cada idioma se recuerda aparte. Vacío, el de siempre (español), con las
    /// llaves de antes para no volver a preguntar todo.
    private let scope: @Sendable () -> String
    private func key(_ imdb: String) -> String { let s = scope(); return s.isEmpty ? imdb : "\(s):\(imdb)" }
    /// Una sola consulta por título aunque lo pidan dos tamaños (o dos pantallas) a la vez.
    private var inflight: [String: Task<String??, Never>] = [:]
    private var saveScheduled = false
    private let gate = PosterLookupGate(limit: PosterSource.concurrentLookups)

    /// `load` lee lo guardado (una vez, al crearse) y `save` lo escribe (fuera del hilo principal, con retraso).
    public init(load: () -> Data?, save: @escaping @Sendable (Data) -> Void, clock: @escaping @Sendable () -> Date = { Date() },
                scope: @escaping @Sendable () -> String = { "" }, lookup: @escaping @Sendable (String) async -> String??) {
        self.save = save; self.lookup = lookup; self.clock = clock; self.scope = scope
        map = load().flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    }

    /// El tope de verdad (revisión del 11 nov 2026): antes, al pasar de `maxEntries` solo se quitaba lo vencido, y con más de
    /// 4000 títulos vistos en 30 días la memoria crecía sin fin. Ahora se quita lo vencido y, si aún sobra, lo más viejo.
    static func capped<V>(_ map: [String: V], at: (V) -> Date, now: Date, max: Int = maxEntries) -> [String: V] {
        let fresh = map.filter { (0..<ttl).contains(now.timeIntervalSince(at($0.value))) }
        guard fresh.count > max else { return fresh }
        return Dictionary(uniqueKeysWithValues: fresh.sorted { at($0.value) > at($1.value) }.prefix(max).map { ($0.key, $0.value) })
    }

    /// Guardado en un almacén de claves (pruebas).
    public convenience init(store: KeyValueStore, clock: @escaping @Sendable () -> Date = { Date() }, lookup: @escaping @Sendable (String) async -> String??) {
        self.init(load: { store.data(Self.storeKey) }, save: { store.set(Self.storeKey, data: $0) }, clock: clock, lookup: lookup)
    }

    /// Guardado en un archivo (en Caches: iOS puede borrarlo y solo se vuelve a preguntar). Lo que había en `legacy`
    /// (UserDefaults, hasta el 10 nov 2026: el mapa entero se leía y escribía ahí) se pasa al archivo y se borra de ahí.
    public convenience init(file: URL, legacy: KeyValueStore?, tmdb: @escaping @Sendable () -> Tmdb?) {
        let scope: @Sendable () -> String = { Self.scope(tmdb()?.language) }
        self.init(load: {
            if let data = try? Data(contentsOf: file) { legacy?.set(Self.storeKey, data: nil); return data }
            let old = legacy?.data(Self.storeKey)
            if let old {
                try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? old.write(to: file, options: .atomic)
                legacy?.set(Self.storeKey, data: nil)
            }
            return old
        }, save: { data in
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            do { try data.write(to: file, options: .atomic) } catch { Log.cache.error("Pósters de TMDB: no se pudo guardar (\(error.localizedDescription, privacy: .public))") }
        }, scope: scope, lookup: { imdb in
            guard let tmdb = tmdb(), tmdb.configured else { return nil }
            do { return .some(try await tmdb.posterPath(imdb: imdb)) } catch { return nil }
        })
    }

    /// Con la clave de TMDB de la app (`tmdb()` nil o sin clave: se queda el de metahub).
    public convenience init(store: KeyValueStore, tmdb: @escaping @Sendable () -> Tmdb?) {
        self.init(store: store) { imdb in
            guard let tmdb = tmdb(), tmdb.configured else { return nil }
            do { return .some(try await tmdb.posterPath(imdb: imdb)) } catch { return nil }
        }
    }

    /// La llave del idioma de TMDB: «» para el español de siempre (es-MX), el código para los demás («en-US»).
    public static func scope(_ language: String?) -> String {
        guard let language, !language.isEmpty, language != "es-MX" else { return "" }
        return language
    }

    /// El id de IMDb y el tamaño de un póster de metahub («…/poster/medium/tt0361243/img»). nil: no es un póster de metahub.
    public static func metahub(_ url: String) -> (imdb: String, size: String)? {
        guard url.hasPrefix("https://images.metahub.space/poster/") else { return nil }
        let parts = url.dropFirst("https://images.metahub.space/poster/".count).split(separator: "/").map(String.init)
        guard parts.count >= 2, parts[1].range(of: #"^tt[0-9]{1,12}$"#, options: .regularExpression) != nil else { return nil }
        return (parts[1], parts[0])
    }

    /// El tamaño de TMDB que corresponde al de metahub (small 300, medium 500, large 780 de ancho).
    static func tmdbSize(_ metahub: String) -> String { ["small": "w342", "large": "w780"][metahub, default: "w500"] }

    /// MP2 (25 nov 2026, «el problema de los pósters se repite en toda la aplicación»): la consulta a TMDB de cada póster
    /// empieza en cuanto llega la lista (al traducir sus títulos, `Localizer.catalog`), no cuando la pantalla ya pinta el
    /// cuadro. Cuando el póster se pide, la respuesta ya está o va en camino. La calidad no cambia: es la misma imagen.
    public static func warm(_ urls: [String]) {
        guard let source = activeLock.withLock({ active }), !urls.isEmpty else { return }
        for url in urls where metahub(url) != nil {
            Task(priority: .utility) { _ = await source.resolve(url) }   // `warm` no tiene actor: la tarea no corre en el hilo principal
        }
    }
    /// La fuente que usa la app (la registra al crearla); en las pruebas, ninguna.
    public func activate() { Self.activeLock.withLock { Self.active = self } }
    private static let activeLock = NSLock()
    nonisolated(unsafe) private static var active: PosterSource?

    /// Lo ya sabido, sin preguntar: la URL de TMDB, o nil (no es de metahub, TMDB no lo tiene o aún no se sabe).
    public func known(_ url: String) -> URL? {
        guard let (imdb, size) = Self.metahub(url), let entry = lock.withLock({ map[key(imdb)] }),
              (0..<Self.ttl).contains(clock().timeIntervalSince(entry.at)), !entry.path.isEmpty else { return nil }
        return URL(string: "\(Tmdb.images)/\(Self.tmdbSize(size))\(entry.path)")
    }

    /// ¿Ya se sabe qué póster va, sin preguntar? (no es de metahub, o TMDB ya contestó: lo tiene o no). false: pedirlo espera
    /// a TMDB (Buscar pinta primero el de metahub, `ImagePipeline.direct`).
    public func answered(_ url: String) -> Bool {
        guard let (imdb, _) = Self.metahub(url) else { return true }
        guard let entry = lock.withLock({ map[key(imdb)] }) else { return false }
        return (0..<Self.ttl).contains(clock().timeIntervalSince(entry.at))
    }

    /// La URL de TMDB para un póster de metahub; pregunta si hace falta. nil: quedarse con la de metahub.
    public func resolve(_ url: String) async -> URL? {
        guard let (imdb, size) = Self.metahub(url) else { return nil }
        let now = clock(), k = key(imdb)
        let (cached, task): (Entry?, Task<String??, Never>?) = lock.withLock {
            if let entry = map[k], (0..<Self.ttl).contains(now.timeIntervalSince(entry.at)) { return (entry, nil) }
            if let running = inflight[k] { return (nil, running) }
            let task = Task<String??, Never> { [self] in
                let answer = await gate.run { await self.lookup(imdb) }
                remember(k, answer)
                return answer
            }
            inflight[k] = task
            return (nil, task)
        }
        if let cached { return cached.path.isEmpty ? nil : URL(string: "\(Tmdb.images)/\(Self.tmdbSize(size))\(cached.path)") }
        guard let answer = await task?.value, let path = answer else { return nil }   // sin red o sin clave, o TMDB no lo tiene
        return URL(string: "\(Tmdb.images)/\(Self.tmdbSize(size))\(path)")
    }

    /// Se recuerda la respuesta (también «no lo tiene»; «no se pudo preguntar», no) y se agenda la escritura.
    private func remember(_ k: String, _ answer: String??) {
        let schedule: Bool = lock.withLock {
            inflight[k] = nil
            guard let answer else { return false }
            let now = clock()
            map[k] = Entry(path: answer ?? "", at: now)
            if map.count > Self.maxEntries { map = Self.capped(map, at: \.at, now: now) }
            guard !saveScheduled else { return false }
            saveScheduled = true
            return true
        }
        guard schedule else { return }
        Task(priority: .utility) { [self] in
            _ = await Task.nap(for: Self.writeDelay)
            flush()
        }
    }

    /// Escribe ya lo que falte (al irse a segundo plano y en pruebas).
    public func flush() {
        let data: Data? = lock.withLock { saveScheduled = false; return try? JSONEncoder().encode(map) }
        if let data { save(data) }
    }
}

/// La fila de consultas de pósters: a lo más `limit` a la vez; las demás esperan su turno.
actor PosterLookupGate {
    private let limit: Int
    private var running = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) { self.limit = limit }

    func run<T: Sendable>(_ work: @Sendable () async -> T) async -> T {
        if running < limit { running += 1 } else { await withCheckedContinuation { waiting.append($0) } }   // el lugar lo pasa quien termina
        let value = await work()
        if waiting.isEmpty { running -= 1 } else { waiting.removeFirst().resume() }
        return value
    }
}

extension Tmdb {
    /// El póster de TMDB de un título de IMDb (película o serie), como «/abc.jpg». nil: TMDB no lo tiene (`PosterSource`).
    public func posterPath(imdb: String) async throws -> String? {
        guard imdb.range(of: #"^tt[0-9]{1,12}$"#, options: .regularExpression) != nil else { return nil }
        let data = try await get("/find/\(imdb)", [("external_source", "imdb_id")])
        let rows = (data["movie_results"]?.array ?? []) + (data["tv_results"]?.array ?? [])
        return rows.lazy.compactMap { $0["poster_path"]?.string }.first { $0.hasPrefix("/") }
    }
}
