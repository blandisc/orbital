import Foundation
import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

enum Fixtures {
    static let root: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("tests/fixtures")
    }()
    static func json(_ path: String) throws -> JSON { try XCTUnwrap(JSON.parse(try Data(contentsOf: root.appendingPathComponent(path)))) }
}

final class FakeHTTP: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _json: [String: JSON] = [:], _calls: [String] = [], _bodies: [String: [Data]] = [:], _statuses: [String: Int] = [:]
    var json: [String: JSON] { get { lock.withLock { _json } } set { lock.withLock { _json = newValue } } }
    private var _prefix: [String: JSON] = [:]
    /// Respuestas por el comienzo de la URL (cuando la consulta cambia, como las fechas del historial).
    var prefix: [String: JSON] { get { lock.withLock { _prefix } } set { lock.withLock { _prefix = newValue } } }
    private var _raw: [String: Data] = [:]
    /// Respuestas que no son JSON (el diario de Letterboxd, una página HTML).
    var raw: [String: Data] { get { lock.withLock { _raw } } set { lock.withLock { _raw = newValue } } }
    var statuses: [String: Int] { get { lock.withLock { _statuses } } set { lock.withLock { _statuses = newValue } } }
    private var _statusesContaining: [String: Int] = [:]
    /// Como `statuses`, para toda dirección que contenga el texto (una página de una búsqueda: «page=2»).
    var statusesContaining: [String: Int] { get { lock.withLock { _statusesContaining } } set { lock.withLock { _statusesContaining = newValue } } }
    private var _delays: [String: Int] = [:]
    /// Milisegundos de demora por URL (para que dos peticiones se crucen).
    var delays: [String: Int] { get { lock.withLock { _delays } } set { lock.withLock { _delays = newValue } } }
    /// Como `delays`, por el principio de la dirección.
    private var _prefixDelays: [String: Int] = [:]
    var prefixDelays: [String: Int] { get { lock.withLock { _prefixDelays } } set { lock.withLock { _prefixDelays = newValue } } }
    /// Lo que espera una dirección antes de contestar (un cerrojo que suelta la prueba: las del número de un filtro).
    nonisolated(unsafe) var holdFor: (@Sendable (String) async -> Void)?
    /// Lo que contesta una dirección según toda ella (nil: lo de `json` o `prefix`). Para contar distinto por filtro.
    nonisolated(unsafe) var bodyFor: (@Sendable (String) -> JSON?)?
    /// Con qué falla una dirección (nil: contesta normal).
    nonisolated(unsafe) var statusFor: (@Sendable (String) -> Int?)?
    var calls: [String] { lock.withLock { _calls } }
    private var _requests: [HTTPRequest] = []
    /// Las peticiones tal cual (encabezados, si sigue redirecciones).
    var requests: [HTTPRequest] { lock.withLock { _requests } }
    /// Con esto, una demora más larga que el plazo de la petición vence como en la red de verdad.
    var honorsTimeout: Bool { get { lock.withLock { _honorsTimeout } } set { lock.withLock { _honorsTimeout = newValue } } }
    private var _honorsTimeout = false
    func bodies(_ url: String) -> [Data] { lock.withLock { _bodies[url] ?? [] } }
    /// Modo avión: toda petición falla sin respuesta.
    var offline: Bool { get { lock.withLock { _offline } } set { lock.withLock { _offline = newValue } } }
    private var _offline = false
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let key = request.url.absoluteString
        if offline { throw URLError(.notConnectedToInternet) }
        lock.withLock { _calls.append(key); _requests.append(request); if let b = request.body { _bodies[key, default: []].append(b) } }
        await holdFor?(key)
        if let ms = lock.withLock({ _delays[key] ?? _prefixDelays.first { key.hasPrefix($0.key) }?.value }) {
            if honorsTimeout, Double(ms) / 1000 > request.timeout {
                try? await Task.sleep(nanoseconds: UInt64(request.timeout * 1e9))
                throw URLError(.timedOut)
            }
            try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
        }
        let forced = lock.withLock { _statuses[key] ?? _statusesContaining.first { key.contains($0.key) }?.value } ?? statusFor?(key)
        if let data = lock.withLock({ _raw[key] }) { return HTTPResponse(status: forced ?? 200, data: data) }
        guard let body = bodyFor?(key) ?? lock.withLock({ _json[key] ?? _prefix.first { key.hasPrefix($0.key) }?.value }) else { return HTTPResponse(status: forced ?? 404, data: Data()) }
        return HTTPResponse(status: forced ?? 200, data: body.serialized())
    }
}

final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var _now = Date(timeIntervalSince1970: 1_760_000_000)
    var now: Date { get { lock.withLock { _now } } set { lock.withLock { _now = newValue } } }
    func advance(_ s: TimeInterval) { now = now.addingTimeInterval(s) }
}

final class FakeEngine: PlayerEngine, @unchecked Sendable {
    private let lock = NSLock()
    private var _loads: [(url: URL, start: Double)] = [], _calls: [String] = [], _subs: [URL] = []
    var failing: Set<String> = []
    /// La primera carga de estas direcciones termina cancelada (como cuando el cierre del video anterior alcanza a la nueva).
    var cancelOnce: Set<String> = []
    var loads: [(url: URL, start: Double)] { lock.withLock { _loads } }
    var calls: [String] { lock.withLock { _calls } }
    var subs: [URL] { lock.withLock { _subs } }
    var snapshots: AsyncStream<EngineSnapshot> { AsyncStream { _ in } }
    func load(url: URL, startAt: Double) async throws {
        let stopsAtStart = lock.withLock { _loads.append((url, startAt)); return stops }
        if failing.contains(url.absoluteString) { throw NetworkError("no abre") }
        if lock.withLock({ cancelOnce.remove(url.absoluteString) }) != nil { throw CancellationError() }
        // Como el motor del iPhone el 29 oct: se queda abriendo el archivo y no vuelve hasta que lo detienen. Si `stop()`
        // llegó entre que empezó y que se quedó esperando, termina ya (antes se quedaba colgada para siempre y la CI de la
        // Mac se paraba a los 30 min en InstantSwitchingTests, 30 nov 2026).
        if hangLoads { try await hang(since: stopsAtStart) }
        // Una carga lenta que sí termina bien (y no se entera del `stop`): como un archivo que tarda en abrir.
        if let slowLoad { try? await Task.sleep(nanoseconds: UInt64(slowLoad * 1_000_000_000)); note("loaded") }
    }
    var slowLoad: TimeInterval?
    private var stops = 0
    private func hang(since stopsAtStart: Int) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            let late = lock.withLock { () -> Bool in
                if stops != stopsAtStart { return true }
                hung.append(c); return false
            }
            if late { c.resume(throwing: CancellationError()) }
        }
    }
    var hangLoads = false
    private var hung: [CheckedContinuation<Void, Error>] = []
    var hungLoads: Int { lock.withLock { hung.count } }
    private func note(_ s: String) { lock.withLock { _calls.append(s) } }
    /// SL-1: lo que el motor lleva bajado (nil: no lo sabe).
    var bytes: Int? { get { lock.withLock { _bytes } } set { lock.withLock { _bytes = newValue } } }
    private var _bytes: Int?
    func receivedBytes() async -> Int? { bytes }
    func play() async { note("play") }
    func pause() async { note("pause") }
    /// Lo que contesta al volver de segundo plano (false: no pudo rearmar el video).
    var restores = true
    var hangRestore = false
    /// Si a la última vuelta se le dijo que la app estuvo congelada.
    var restoredFrozen: Bool? { lock.withLock { _restoredFrozen } }
    private var _restoredFrozen: Bool?
    func restoreAfterBackground(resume: Bool, frozen: Bool) async -> Bool {
        let stopsAtStart = lock.withLock { _calls.append("restore \(resume)"); _restoredFrozen = frozen; return stops }
        if hangRestore { try? await hang(since: stopsAtStart) }
        return restores
    }
    func seek(to seconds: Double) async { note("seek \(Int(seconds))") }
    func stop() async {
        note("stop")
        let pending = lock.withLock { stops += 1; let all = hung; hung = []; return all }
        for c in pending { c.resume(throwing: CancellationError()) }
    }
    func selectAudio(_ id: Int?) async { note("audio \(id.map(String.init) ?? "none")") }
    func selectSubtitle(_ id: Int?) async { note("sub \(id.map(String.init) ?? "none")") }
    /// Los idiomas de subtítulos que se le pidieron antes de abrir (el motor real los enciende solo).
    var preparedSubtitles: [String]? { lock.withLock { _preparedSubtitles } }
    private var _preparedSubtitles: [String]?
    /// Los idiomas de audio que se le pidieron antes de abrir, en orden.
    var preparedAudio: [String]? { lock.withLock { _preparedAudio } }
    private var _preparedAudio: [String]?
    func prepare(audioLanguages: [String], subtitleLanguages: [String], externalSubtitles: [URL]) async {
        lock.withLock { _preparedSubtitles = subtitleLanguages; _preparedAudio = audioLanguages }
    }
    func addSubtitle(url: URL, language: String?) async { lock.withLock { _subs.append(url) }; note("addsub \(language ?? "")") }
    func setRate(_ rate: Float) async { note("rate \(rate)") }
    /// SU-A: el audio que «suena» (nil: como AVPlayer, sin audio que oír). Cada pedido entrega todo y se cierra.
    var voice: [VoiceChunk]?
    func voiceTap() async -> AsyncStream<VoiceChunk>? {
        guard let chunks = lock.withLock({ voice }) else { return nil }
        return AsyncStream { c in for chunk in chunks { c.yield(chunk) }; c.finish() }
    }
}

let stremioGet = "https://api.strem.io/api/datastoreGet", stremioPut = "https://api.strem.io/api/datastorePut"

/// Lo que el reproductor guardó en el teléfono, en orden; `delay` hace lento cada guardado (como una red lenta).
final class SaveLog: @unchecked Sendable {
    private let lock = NSLock()
    private var _all: [ProgressEvent] = [], _delay: TimeInterval = 0
    var all: [ProgressEvent] { lock.withLock { _all } }
    var delay: TimeInterval { get { lock.withLock { _delay } } set { lock.withLock { _delay = newValue } } }
    func add(_ event: ProgressEvent) async {
        let wait = delay
        if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
        lock.withLock { _all.append(event) }
    }
}

/// Un entorno completo con red falsa: complementos con fuentes y una ficha de serie.
@MainActor
final class Rig {
    let http = FakeHTTP(), clock = Clock(), engine = FakeEngine(), kv = InMemoryKeyValueStore(), pending = InMemoryPendingStore()
    let settings: SettingsStore, titlePrefs: TitlePreferences, finder: StreamFinder, watch: WatchService, model: PlayerModel
    let series: JSON
    let library: LocalLibrary
    let saves: SaveLog

    init(streams: [String: [JSON]] = [:], remote: JSON? = nil, trakt: Trakt? = nil, scrobbleLog: ScrobbleLog? = nil) throws {
        series = try Fixtures.json("cinemeta/meta_series_tt0386676.json")
        let http = self.http, clock = self.clock
        http.json["https://a.example/manifest.json"] = ["name": "Torrentio", "resources": ["stream", "subtitles"], "types": ["movie", "series"], "idPrefixes": ["tt"]]
        for (video, list) in streams {
            let kind = video.contains(":") ? "series" : "movie"
            http.json["https://a.example/stream/\(kind)/\(video.replacingOccurrences(of: ":", with: "%3A")).json"] = ["streams": .array(list)]
        }
        http.json["https://v3-cinemeta.strem.io/meta/series/tt0386676.json"] = ["meta": series]
        let registry = AddonRegistry(http: http, own: { ["https://a.example"] }, clock: { clock.now })
        settings = SettingsStore(kv)
        settings.update { $0.audio = "es"; $0.subtitles = "es"; $0.quality = "1080p" }
        titlePrefs = TitlePreferences(kv)
        finder = StreamFinder(http: http, registry: registry, clock: { clock.now })
        let cinemeta = Cinemeta(http: http, clock: { clock.now })
        // Lo de `remote` como si ya se hubiera traído de Stremio al teléfono (la app ya no le pregunta a Stremio dónde ibas).
        let library = LocalLibrary()
        if let remote, let id = remote["_id"]?.string {
            let state = remote["state"] ?? [:]
            var entry = LibraryEntry(metaID: id, kind: "series", name: remote["name"]?.string ?? "The Office")
            entry.videoID = state["video_id"]?.string
            entry.position = Double(state["timeOffset"]?.intValue ?? 0) / 1000; entry.duration = Double(state["duration"]?.intValue ?? 0) / 1000
            entry.updatedAt = LibraryRules.epoch(state["lastWatched"]) ?? 0
            library.update(id, make: { entry }) { _ in }
        }
        self.library = library
        let saves = SaveLog()
        self.saves = saves
        watch = WatchService(library: library, cinemeta: cinemeta, trakt: trakt, pending: pending,
                             clock: { clock.now }, scrobbleLog: scrobbleLog, sleep: { _ in }, onSave: { await saves.add($0) })
        model = PlayerModel(engine: engine, finder: finder, watch: watch, titlePrefs: titlePrefs, settings: settings, clock: { clock.now })
        model.queued = QueuedOnRealDebrid()   // cada prueba con su propia lista de lo ya pedido a Real-Debrid
    }

    func stream(_ id: String, title: String = "Show 1080p", size: String = "💾 2 GB", url: String? = nil, name: String = "T\n1080p [RD+]", binge: String? = nil) -> JSON {
        var s: [String: JSON] = ["name": .string(name), "title": .string("\(title)\n\(size) 🇲🇽"), "url": .string(url ?? "https://rd.example/\(id).mkv")]
        if let binge { s["behaviorHints"] = ["bingeGroup": .string(binge)] }
        return .object(s)
    }

    func request(video: String = "tt0386676:1:1", fromStart: Bool = false) -> PlayRequest {
        PlayRequest(kind: "series", metaID: "tt0386676", videoID: video, originalTitle: "The Office", displayTitle: "La Oficina", episodeLabel: "T1 · E1", meta: series, fromStart: fromStart)
    }

    /// Cada guardado en el teléfono, en orden.
    func saved() -> [ProgressEvent] { saves.all }

    func playing(_ position: Double, duration: Double = 1320, audio: [MediaTrack] = [], subs: [MediaTrack] = [], chapters: [Chapter] = [], state: EngineState = .playing,
                 selectedAudio: Int? = nil, selectedSubtitle: Int? = nil) -> EngineSnapshot {
        EngineSnapshot(state: state, position: position, duration: duration, audioTracks: audio, subtitleTracks: subs, selectedAudio: selectedAudio, selectedSubtitle: selectedSubtitle, chapters: chapters)
    }
}

/// Los servicios completos con red falsa (para probar los modelos de pantalla).
@MainActor
final class ServicesRig {
    let http = FakeHTTP(), clock = Clock(), kv = InMemoryKeyValueStore(), secrets = InMemorySecrets(), pending = InMemoryPendingStore()
    let transport = FakeDownloadTransport()
    let services: Services
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("orbital-svc-\(UUID().uuidString)")

    init(signedIn: Bool = true, traktLinked: Bool = false, traktClientID: String = "", tmdbKey: String = "", builtInTraktClientID: String = "",
         platform: String? = nil, allowsOrbital: Bool = true, edition: Edition = .ultra, cacheRoot: URL? = nil) throws {
        // La TV simulada vive en memoria. No publicar su conexión en el llavero de la Mac.
        EngineLink.publica = false
        if signedIn { secrets.set(SecretKey.stremioAuth, "KEY") }
        if !tmdbKey.isEmpty { secrets.set(SecretKey.tmdbKey, tmdbKey) }
        if !traktClientID.isEmpty {
            let s = SettingsStore(kv); s.update { $0.traktClientID = traktClientID }
        }
        if traktLinked { secrets.set(SecretKey.traktTokens, #"{"access_token":"AT","refresh_token":"RT","expires_at":\#(1_760_000_000 + 86400)}"#) }
        let clock = self.clock
        services = Services(http: http, secrets: secrets, kv: kv, pending: pending, downloadTransport: transport, downloadsRoot: root,
                            freeSpace: { 50_000_000_000 }, cacheRoot: cacheRoot, clock: { clock.now }, builtInTraktClientID: builtInTraktClientID, platform: platform,
                            capabilities: Capabilities(edition: edition, talksToOrbital: allowsOrbital),
                            traktPause: { _ in })   // el reloj de prueba no avanza: con la espera real, la escritura n esperaba n segundos
        let series = try Fixtures.json("cinemeta/meta_series_tt0386676.json")
        http.json["https://v3-cinemeta.strem.io/meta/series/tt0386676.json"] = ["meta": series]
        http.json["https://a.example/manifest.json"] = ["name": "Torrentio", "resources": ["stream", "subtitles"], "types": ["movie", "series"], "idPrefixes": ["tt"]]
        secrets.set(SecretKey.ownAddons, "https://a.example/manifest.json")
    }
}

final class FakeDownloadTransport: DownloadTransport, @unchecked Sendable {
    let events: AsyncStream<DownloadEvent>
    private let continuation: AsyncStream<DownloadEvent>.Continuation
    private let lock = NSLock()
    private var _starts: [String] = []
    init() { (events, continuation) = AsyncStream.makeStream() }
    var starts: [String] { lock.withLock { _starts } }
    func start(id: String, url: URL, resumeFrom: Int64, file: URL) async { lock.withLock { _starts.append(url.absoluteString) } }
    func cancel(id: String) async {}
    func emit(_ e: DownloadEvent) { continuation.yield(e) }
}

/// Un cerrojo: lo que lo espera sigue hasta que la prueba lo suelta (en lugar de demoras fijas).
actor Latch {
    private var opened = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func wait() async { if opened { return }; await withCheckedContinuation { waiting.append($0) } }
    func open() { opened = true; waiting.forEach { $0.resume() }; waiting = [] }
}

/// Espera con tope; si vence, suelta el cerrojo para que la prueba falle en lugar de colgarse.
func waitOrOpen(_ exp: XCTestExpectation, _ latch: Latch) async {
    let result = await XCTWaiter.fulfillment(of: [exp], timeout: 10)
    if result != .completed { XCTFail("se quedó esperando al número"); await latch.open() }
}
