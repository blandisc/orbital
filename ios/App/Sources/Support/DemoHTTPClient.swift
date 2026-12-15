import Foundation
import SwiftUI
import OrbitalCore
import OrbitalModels


/// La red fingida del modo demostración: Cinemeta, complementos, Trakt, TMDB y tu Orbital contestan desde aquí (solo Debug).

/// Responde como un complemento (y Trakt, TMDB y la consola en sus extensiones); lo demás va a la red de verdad.
final class DemoHTTPClient: HTTPClient, @unchecked Sendable {
    private let real = URLSessionHTTPClient()
    let lock = NSLock()

    init() {}

    /// Avance de mentira de «Viendo en la TV», que sigue corriendo mientras no esté en pausa (como la consola de verdad).
    private var nowPlayingPosition = 420.0
    private var nowPlayingTicked = Date()
    private var nowPlayingPaused = false
    private var inboxAcked = false
    private var demoVolume = 40, demoMuted = false

    /// `-net-latency`: las respuestas de mentira tardan 80–150 ms, como un servidor de verdad.
    private static let netLatency = Demo.has("-net-latency")
    /// Cuándo arrancó la demo (para `-demo-rescue-down`).
    private static let started = Date()
    /// `-net-latency-ms 1500`: cada respuesta tarda eso (una red de verdad, lenta), para ver lo que pasa mientras llega.
    private static let slowMs = Demo.value(after: "-net-latency-ms").flatMap(Int.init)

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let start = Perf.now()
        if Demo.offline { throw URLError(.notConnectedToInternet) }
        if Self.isDown(request.url) { return HTTPResponse(status: 503, data: Data()) }
        do {
            let response: HTTPResponse
            if let real = Self.toRealTV(request) {
                response = try await self.real.send(real)   // `-demo-tv-address`: tu Orbital de la demo es un servidor de verdad
            } else if let fake = try await fake(request) {
                if Self.netLatency { _ = await Task.nap(for: .milliseconds(Self.slowMs ?? Int.random(in: 80...150))) }
                response = fake
            } else {
                response = try await real.send(request)
            }
            Perf.net(kind: "api", url: request.url, method: request.method, start: start, end: Perf.now(), bytes: response.data.count, status: response.status)
            return response
        } catch {
            Perf.net(kind: "api", url: request.url, method: request.method, start: start, end: Perf.now(), bytes: 0, status: -1)
            throw error
        }
    }

    /// `-demo-down`: ¿este servicio está «caído»? (contesta 503 aunque haya internet).
    private static func isDown(_ url: URL) -> Bool {
        let down = Demo.down
        guard !down.isEmpty else { return false }
        let host = url.host ?? ""
        if down.contains("trakt"), host.hasSuffix("trakt.tv") { return true }
        if down.contains("rd"), host.hasSuffix("real-debrid.com") { return true }
        if down.contains("tmdb"), host.hasSuffix("themoviedb.org") { return true }
        if down.contains("cinemeta"), host.contains("cinemeta") { return true }
        if down.contains("orbital"), host == "tv.demo.invalid" { return true }
        if down.contains("addons"), url.path.contains("/stream/") { return true }
        return false
    }

    /// La respuesta de mentira, o nada si la petición va a la red de verdad.
    private func fake(_ request: HTTPRequest) async throws -> HTTPResponse? {
        let url = request.url; if let found = DemoViento.respond(request) { return found }   // `-demo-viento` (3 nov)
        if let found = try await DemoTVLink.shared.respond(request) { return found }   // `-demo-tv-link`, `-demo-tv-screen` (CT-C)
        if let found = await DemoLatinoNube.respond(request) { return found }   // `-demo-latino-nube` (12 nov)
        if url.host == "demo.orbital.invalid" {
            // `-demo-search-slow`: tres complementos que contestan a destiempo (0.8, 1.6 y 2.4 s), para ver la órbita de
            // «Buscando la mejor versión» llenarse como con la red de verdad.
            if Demo.searchSlow, let lane = Demo.slowLanes.firstIndex(where: { url.path.hasPrefix("/\($0)/") }) {
                if url.path.contains("/stream/") { _ = await Task.nap(for: .milliseconds(800 * (lane + 1))) }   // ds-exception: demora de red simulada (solo modo demo)
                return addon(String(url.path.dropFirst(Demo.slowLanes[lane].count + 1)))
            }
            return addon(url.path)
        }
        // OpenSubtitles de mentira: varias versiones por idioma (con copia, descargas, y unas SDH/forzadas que se esconden).
        if url.host == "opensubtitles-v3.strem.io" { return HTTPResponse(status: 200, data: Self.subtitlesDemo.serialized()) }
        if url.host == "api.trakt.tv", url.path.hasPrefix("/calendars/my/shows") { return calendarDemo() }
        if url.host == "api.trakt.tv", Demo.rate, let found = Self.ratingsDemo(url.path) { return HTTPResponse(status: 200, data: found.serialized()) }
        if url.host == "api.trakt.tv", Demo.because, let found = Self.becauseDemo(url.path) {
            // Los relacionados tardan lo que tarda Trakt de verdad (para medir qué tan fluido se siente cambiar de título).
            if url.path.hasSuffix("/related") { _ = await Task.nap(nanoseconds: 1_200_000_000) }   // ds-exception: demora de red simulada (solo modo demo)
            return HTTPResponse(status: 200, data: found.serialized())
        }
        if url.host == "api.trakt.tv", Demo.trakt, let found = await traktDemo(request) { return found }
        if let found = await guideDemo(request) { return found }   // la guía de la primera vez (`-demo-first-run`)
        if let found = Self.publicDemo(url) { return found }
        if Demo.rdSlow, url.host == "api.real-debrid.com", url.path.hasSuffix("/user") { _ = await Task.nap(nanoseconds: 3_000_000_000) }   // ds-exception: demora de red simulada (solo modo demo)
        if let found = DemoCX.realDebrid(request) { return found }   // `-demo-cx`: la copia de tu clave en tus aparatos Apple
        if let found = Self.realDebridDemo(url) { return found }
        if url.host == "torrentio.strem.fun", url.path.contains("/stream/"), let heavy = Self.heavyStreams(keyless: !url.absoluteString.contains("realdebrid")) { return heavy }   // `-demo-heavy` (N5-A)
        // Tu Torrentio sin Real-Debrid (R4) con `-demo-rd-request`: el torrent que existe (o ninguno, con `none`).
        if url.host == "torrentio.strem.fun", Demo.rdRequest != nil {
            let found: [JSON] = Demo.rdRequest == "none" ? [] : [["name": "Torrentio\n1080p", "title": "Demo.S02E06.1080p.WEB-DL.LATINO\n👤 12 💾 1.2 GB 🇲🇽",
                                                                  "infoHash": .string(Self.demoTorrent), "fileIdx": 1]]
            return HTTPResponse(status: 200, data: JSON.object(["streams": .array(found)]).serialized())
        }   // tendencia, popular, búsqueda y la crítica (Trakt y MDBList)
        if let found = Demo.torrentioDemo(url) { return found }   // Torrentio con tus opciones (T9), sin salir a internet
        // La calificación de la comunidad de Trakt (la ficha la enseña con su logo junto a IMDb y TMDB).
        if url.host == "api.trakt.tv", url.path.hasSuffix("/ratings") { return HTTPResponse(status: 200, data: JSON.object(["rating": .double(8.4), "votes": 52_310]).serialized()) }
        if url.host == "api.trakt.tv" {   // con `-demo-scrobble` Trakt es de mentira: ni una petición sale a internet
            let user: JSON = url.path == "/users/settings" ? ["user": ["username": "demo"]] : [:]
            return HTTPResponse(status: url.path == "/users/settings" ? 200 : 404, data: user.serialized())
        }
        // `-demo-rescue-down`: los primeros segundos TMDB falla con lo que no da cero (la salida de «Nada con esos filtros» no
        // llega en el cajón); al abrir otra vez los resultados se vuelve a pedir (revisión 4 del 14 dic 2026).
        if url.host == "api.themoviedb.org", Demo.tmdb, Demo.has("-demo-rescue-down"), url.path.contains("/discover/"),
           url.query?.contains("vote_average.gte=9.9") != true, Date().timeIntervalSince(Self.started) < 6 {
            return HTTPResponse(status: 500, data: Data())
        }
        if url.host == "api.themoviedb.org", Demo.tmdb { return tmdbDemo(url) }
        if url.host == "apis.justwatch.com", Demo.topGap { return HTTPResponse(status: 200, data: Self.topGapDemo().serialized()) }
        if Demo.oneDrive != nil, url.host == "login.microsoftonline.com" || url.host == "graph.microsoft.com" { return Self.oneDriveDemo(url) }
        if let found = try await DemoTVAddons.shared.respond(request) { return found }   // `-demo-tv-addons`: tu lista y la de la TV
        if let found = DemoCX.respond(request) { return found }   // `-demo-cx`: CX4, CX5, CX8 y «Tu TV es nueva»
        if let found = DemoDevices.respond(request) { return found }   // `-demo-keys`: las llaves por aparato (K1)
        if url.host == "tv.demo.invalid", Demo.tvNow, let found = DemoTVWatch.shared.respond(url.path, query: url.query, body: request.body.flatMap(JSON.parse)) { return found }
        if url.host == "tv.demo.invalid", Demo.tvNow || Demo.inbox != nil || Demo.game, url.path.hasPrefix("/api/companion/") {
            return lock.withLock { nowPlaying(path: url.path, body: request.body.flatMap(JSON.parse)) }
        }
        // IN2-A: dos controles en la TV, uno con la pila baja (`-demo-no-controllers`: ninguno).
        if url.host == "tv.demo.invalid", url.path == "/api/system" {
            let players: JSON = Demo.has("-demo-no-controllers") ? [] : [["player": 1, "battery": "full"], ["player": 2, "battery": "low"]]
            return HTTPResponse(status: 200, data: JSON.object(["players": players]).serialized())
        }
        if url.host == "tv.demo.invalid", url.path == "/api/voice" || url.path == "/api/voice/hints" || url.path == "/api/ping" {
            // `-demo-voice-fail hang`: tu Orbital no contesta (apagada, otra red) y la orden espera hasta vencerse.
            if Demo.voiceFail == "hang", url.path == "/api/voice" {
                try await Task.sleep(for: .seconds(request.timeout))   // Demo: la espera de la red sin respuesta
                throw URLError(.timedOut)
            }
            return Self.voiceDemo(path: url.path, body: request.body.flatMap(JSON.parse))
        }
        if url.host == "tv.demo.invalid" {
            // «Para ti» por el puerto público: sin `-demo-console`, tu Orbital de mentira no la contesta (404, como una
            // consola de una versión anterior) y el modelo cae solo a su lógica local — sin aviso, como siempre.
            if url.path.hasPrefix("/api/foryou") { return Demo.console ? foryouDemo(url) : HTTPResponse(status: 404, data: Data()) }
            return HTTPResponse(status: 200, data: JSON.object(["ok": true]).serialized())
        }
        return nil
    }

    /// `-demo-release-alert`: pide permiso y manda el aviso de ejemplo unos segundos después (para verlo con la app cerrada).
    @MainActor static func postReleaseAlert(language: String) {
        guard Demo.isOn, Demo.has("-demo-release-alert") else { return }
        Task {
            guard await ReleaseNotifier.requestPermission() else { return }
            _ = await Task.nap(for: .seconds(4))
            await ReleaseNotifier.post([releaseAlert], language: language)
        }
    }

    /// Un aviso «Ya está para ver» de ejemplo (`-demo-release-alert`).
    static let releaseAlert = ReleaseAlerts.Alert(id: "tt14452776:4:2", metaID: "tt14452776", show: "The Bear", season: 4, episode: 2, episodeTitle: "Bolognese",
                                                  poster: "https://images.metahub.space/poster/medium/tt14452776/img",
                                                  art: "https://images.metahub.space/background/medium/tt14452776/img", quality: "1080p", instant: true, minutes: 34)

    /// «Porque viste» de mentira: lo último que viste (cinco series) y lo que Trakt relaciona con cada una.
    static let becauseShows: [(String, String, [(String, String)])] = [
        ("tt0472954", "It's Always Sunny in Philadelphia", [("tt0367279", "Arrested Development"), ("tt0290988", "Trailer Park Boys"), ("tt1759761", "Veep"), ("tt0387764", "Peep Show")]),
        ("tt0386676", "The Office", [("tt1266020", "Parks and Recreation"), ("tt2467372", "Brooklyn Nine-Nine"), ("tt4477976", "Superstore"), ("tt3526078", "Schitt's Creek")]),
        ("tt14452776", "The Bear", [("tt15677150", "Shrinking"), ("tt11815682", "Hacks"), ("tt14403178", "Beef"), ("tt5687612", "Fleabag")]),
        ("tt11280740", "Severance", [("tt14688458", "Silo"), ("tt2085059", "Black Mirror"), ("tt5753856", "Dark"), ("tt0475784", "Westworld")]),
        ("tt0903747", "Breaking Bad", [("tt3032476", "Better Call Saul"), ("tt5071412", "Ozark"), ("tt2707408", "Narcos"), ("tt0306414", "The Wire")]),
    ]

    /// TMDB de mentira (`-demo-tmdb`): cualquier título es el 1; su ficha trae reparto (con caras de metahub), tráiler, saga,
    /// recomendaciones y dónde verlo; una persona trae su biografía y su trabajo.
    private func tmdbDemo(_ url: URL) -> HTTPResponse {
        let path = url.path.replacingOccurrences(of: "/3", with: "")
        let body: JSON
        if path.hasPrefix("/find/") {
            // Los de `demoSpanish` tienen su propio id (300+): su nombre en español, sin sinopsis de México (sale la de España).
            let id = Self.demoSpanish.firstIndex { $0.0 == url.lastPathComponent }.map { 300 + $0 } ?? 1
            body = ["movie_results": [["id": .int(id)]], "tv_results": [["id": .int(id)]]]
        } else if path.hasSuffix("/translations"), let id = Int(url.deletingLastPathComponent().lastPathComponent), id >= 300, Self.demoSpanish.indices.contains(id - 300) {
            body = ["translations": [["iso_639_1": "es", "iso_3166_1": "ES", "data": ["title": .string(Self.demoSpanish[id - 300].1), "name": .string(Self.demoSpanish[id - 300].1),
                                                                                      "overview": "Sinopsis de demostración en español de España."]]]]
        } else if let id = Int(url.lastPathComponent), id >= 300, Self.demoSpanish.indices.contains(id - 300) {
            body = ["id": .int(id), "title": .string(Self.demoSpanish[id - 300].1), "name": .string(Self.demoSpanish[id - 300].1), "overview": "",
                    "imdb_id": .string(Self.demoSpanish[id - 300].0), "runtime": 166, "belongs_to_collection": ["id": 9, "name": "Dune: colección"],
                    // «Más como esto» también aquí (Succession y Ted Lasso abren su ficha por su id 109/110): lo toca RelatedTitlesUITests.
                    "recommendations": ["results": [["id": 109, "name": "Succession", "first_air_date": "2018-06-03", "poster_path": "/p.jpg"],
                                                    ["id": 110, "name": "Ted Lasso", "first_air_date": "2020-08-14", "poster_path": "/b.jpg"]]]]
        } else if path.hasPrefix("/person/") {
            body = ["id": 1, "name": "Steve Carell", "birthday": "1962-08-16", "place_of_birth": "Concord, Massachusetts",
                    "biography": "Actor, comediante y productor estadounidense. Conocido por Michael Scott en The Office, y por Foxcatcher, Little Miss Sunshine y The Big Short.",
                    "combined_credits": ["cast": [["id": 2, "media_type": "tv", "name": "The Office", "poster_path": "/o.jpg", "popularity": 90, "character": "Michael Scott"],
                                                  ["id": 3, "media_type": "movie", "title": "Foxcatcher", "poster_path": "/f.jpg", "popularity": 40, "character": "John du Pont"]]]]
        } else if path.hasPrefix("/watch/providers/") {
            body = ["results": [["provider_id": 8, "provider_name": "Netflix"], ["provider_id": 337, "provider_name": "Disney Plus"], ["provider_id": 1899, "provider_name": "HBO Max"]]]
        } else if path.hasPrefix("/search/keyword") {
            // «Temporadas»: la palabra clave de cada una (cualquiera sirve: el discover de abajo no la mira).
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "query" }?.value ?? ""
            body = ["results": [["id": .int(1 + query.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 997), "name": .string(query)]]]   // una por temporada: listas distintas
        } else if path.hasPrefix("/discover/movie"), url.query?.contains("with_companies=10342") == true, url.query?.contains("vote_count.desc") == true {
            // MO-A dinámico (sin TV): Studio Ghibli en los 80 alcanza un momento («Una década · Los clásicos de Studio Ghibli»),
            // ocho de `demoIMDb` con año, póster y fondo. Los demás estudios no traen fechas: no alcanzan.
            body = ["total_pages": 1, "results": .array(Self.demoIMDb.prefix(8).enumerated().map { i, pick in
                ["id": .int(100 + i), "title": .string(pick.1), "release_date": .string("\(1981 + i)-07-01"), "poster_path": "/p.jpg",
                 "backdrop_path": "/b.jpg", "vote_count": .int(1000 - i)]
            })]
        } else if path.hasSuffix("/external_ids"), let id = Int(url.deletingLastPathComponent().lastPathComponent), id >= 100,
                  Self.demoIMDb.indices.contains(id - 100) {
            body = ["imdb_id": .string(Self.demoIMDb[id - 100].0)]
        } else if path.hasPrefix("/discover/"), url.query?.contains("vote_average.gte=9.9") == true {
            body = ["results": [], "total_results": 0]   // `-demo-empty` con una receta: llega vacía
        } else if path.hasPrefix("/discover/") {
            // Colecciones › Estudios y «Nuevo en tus plataformas»: ids 100+ que la ficha de abajo vuelve títulos reales.
            // «Lo mejor del género» y «Temporadas» piden 12 (con nota y popularidad): así llega a 10 al primer intento y el año es el de hoy.
            let ranked = url.query?.contains("with_genres") == true || url.query?.contains("with_keywords") == true
            // Tus plataformas (FR-5 A): cada plataforma trae sus cuatro (Netflix, Disney+ y HBO Max sin repetirse), siempre los
            // mismos, para ver que Para ti cambia de orden al marcarlas. Lo demás, como antes (un revuelto por consulta).
            let provider = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "with_watch_providers" }?.value
            let own = ranked ? nil : provider.flatMap { Self.demoProviderOffset[$0] }
            let offset = own ?? abs(url.query?.hashValue ?? 0) % Self.demoIMDb.count
            let count: Int = ranked ? Self.demoIMDb.count : (own != nil ? 4 : 8)
            let rows: [JSON] = (0..<count).map { (i: Int) -> JSON in
                let id: Int = 100 + (offset + i) % Self.demoIMDb.count
                return ["id": .int(id), "vote_average": .double(9 - Double(i) / 10), "popularity": .double(100 - Double(i))]
            }
            // `-demo-many`: el número topado («Más de 20,000»). Géneros con «|» («Cualquiera», BA-G): 2,400, para que la prueba
            // vea que «Cualquiera» cambia lo que se pide.
            let anyGenres = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "with_genres" }?.value?.contains("|") == true
            body = Demo.has("-demo-many") ? ["results": .array(rows), "total_results": 25_000]
                : anyGenres ? ["results": .array(rows), "total_results": 2_400] : ["results": .array(rows)]
        } else if let id = Int(url.lastPathComponent), id >= 100, Self.demoIMDb.indices.contains(id - 100) {
            let pick = Self.demoIMDb[id - 100]
            body = ["id": .int(id), "title": .string(pick.1), "name": .string(pick.1), "imdb_id": .string(pick.0), "release_date": "2024-03-01", "first_air_date": "2024-03-01"]
        } else if path.hasPrefix("/movie/upcoming") {
            // EN5 «Llega pronto»: estrenos de mentira a 2, 9 y 23 días (arte de metahub de títulos reales).
            let day = { (n: Int) -> JSON in
                let c = Calendar.current.dateComponents([.year, .month, .day], from: Calendar.current.date(byAdding: .day, value: n, to: Date())!)
                return .string(String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!))
            }
            body = ["results": .array(Self.demoIMDb.prefix(3).enumerated().map { i, pick in
                ["id": .int(100 + i), "title": .string(pick.1), "release_date": day([2, 9, 23][i]), "poster_path": "/u.jpg", "backdrop_path": "/b.jpg"]
            })]
        } else if path.hasPrefix("/collection/") {
            // EN6: Duna (302) y Duna: Parte dos (300), con su id de IMDb (la saga en mosaico de Inicio: viste la primera).
            body = ["name": "Dune: colección", "parts": [["id": 302, "title": "Duna", "release_date": "2021-09-15", "poster_path": "/d1.jpg"],
                                                        ["id": 300, "title": "Duna: Parte dos", "release_date": "2024-02-27", "poster_path": "/d2.jpg"]]]
        } else {
            body = ["id": 1, "vote_average": .double(8.6), "vote_count": 4000, "belongs_to_collection": ["id": 9],
                    "networks": [["name": "NBC"]], "created_by": [["id": 7, "name": "Greg Daniels"]],
                    "credits": ["cast": [["id": 1, "name": "Steve Carell", "character": "Michael Scott"], ["id": 2, "name": "Rainn Wilson", "character": "Dwight Schrute"],
                                         ["id": 3, "name": "John Krasinski", "character": "Jim Halpert"], ["id": 4, "name": "Jenna Fischer", "character": "Pam Beesly"]], "crew": []],
                    // México y EE. UU. (la escala la elige el idioma: design/clasificaciones.json); «B12» no existe en México.
                    "content_ratings": ["results": [["iso_3166_1": "MX", "rating": "B"], ["iso_3166_1": "US", "rating": "TV-14"]]],
                    "release_dates": ["results": [["iso_3166_1": "US", "release_dates": [["certification": "PG-13"]]]]],
                    "videos": ["results": [["site": "YouTube", "key": "LHOtME2DL4g", "type": "Trailer", "name": "Tráiler"],
                                           ["site": "YouTube", "key": "gO8N3L_aERg", "type": "Featurette", "name": "Así se hizo"]]],
                    "recommendations": ["results": [["id": 109, "name": "Succession", "first_air_date": "2018-06-03", "poster_path": "/p.jpg"],
                                                    ["id": 110, "name": "Ted Lasso", "first_air_date": "2020-08-14", "poster_path": "/b.jpg"]]],
                    "watch/providers": ["results": ["MX": ["flatrate": [["provider_name": "Prime Video"], ["provider_name": "Netflix"]]]]]]
        }
        return HTTPResponse(status: 200, data: body.serialized())
    }

    /// Nombres en español para el TMDB de mentira (Mi media y la ficha los enseñan traducidos).
    static let demoSpanish: [(String, String)] = [("tt15239678", "Duna: Parte dos"), ("tt11280740", "Separación"), ("tt1160419", "Duna"),
                                                  ("tt0386676", "La Oficina"), ("tt0816692", "Interestelar")]

    /// Títulos reales para el TMDB de mentira (sus pósters salen de metahub).
    /// `-demo-top-gap`: diez puestos; el 3 sin IMDb (el nombre tal cual de la lista).
    static func topGapDemo() -> JSON {
        let edges: [JSON] = demoIMDb.prefix(10).enumerated().map { i, pair in
            let ids: JSON = i == 2 ? .object([:]) : .object(["imdbId": .string(pair.0)])
            return .object(["node": .object(["content": .object(["title": .string(i == 2 ? "Un título que no se encontró" : pair.1), "externalIds": ids])])])
        }
        return .object(["data": .object(["streamingCharts": .object(["edges": .array(edges)])])])
    }

    /// Dónde empieza lo de cada plataforma de mentira en `demoIMDb` (Netflix 8, Disney+ 337, HBO Max 1899): cuatro cada una.
    static let demoProviderOffset: [String: Int] = ["8": 0, "337": 4, "1899": 8]

    static let demoIMDb: [(String, String)] = [
        ("tt11280740", "Severance"), ("tt15239678", "Dune: Part Two"), ("tt6710474", "Everything Everywhere All at Once"), ("tt14452776", "The Bear"),
        ("tt5788792", "Moonlight"), ("tt13623632", "Alien: Romulus"), ("tt8111088", "The Mandalorian"), ("tt2560140", "Attack on Titan"),
        ("tt0386676", "The Office"), ("tt7660850", "Succession"), ("tt10986410", "Ted Lasso"), ("tt5180504", "The Witcher"),
    ]

    /// Un overview de «Para ti» de mentira con varios estantes (Lo tuyo, Top 10 de Netflix con puesto, una plataforma, tendencias y el
    /// catálogo de un complemento), para ver el feed de Listas completo sin una consola real (`-demo-console`).
    private func foryouDemo(_ url: URL) -> HTTPResponse {
        switch url.path {
        case "/api/foryou":
            func list(_ id: String, _ title: String, _ source: String, _ meta: String, split: Bool, brand: String? = nil, logo: String? = nil) -> JSON {
                var row: [String: JSON] = ["id": .string(id), "title": .string(title), "icon": "list", "source": .string(source), "meta": .string(meta), "split": .bool(split)]
                if let brand { row["brand"] = .string(brand) }
                if let logo { row["logo"] = .string(logo) }
                return .object(row)
            }
            let logo = { (id: String) in "https://images.metahub.space/logo/medium/\(id)/img" }
            let overview: JSON = [
                "lists": [list("watchlist", "Mi lista", "Trakt", "Lo que dejaste pendiente", split: false),
                          list("mine", "Tus series", "Trakt", "Las que estás viendo", split: false),
                          list("chart:netflix", "Top 10 en Netflix", "Netflix", "Esta semana en México", split: true, brand: "netflix", logo: logo("tt1160419")),
                          list("jw:disney", "Tendencias en Disney+", "JustWatch", "Tendencia en JustWatch · México", split: true, brand: "disney", logo: logo("tt4154796")),
                          list("trend", "En tendencia", "Trakt", "Lo más visto esta semana en Trakt", split: true),
                          list("critics", "Aprobadas por la crítica", "Rotten Tomatoes", "Películas y series recientes con buena crítica", split: true),
                          list("addon:cat", "Clásicos", "Complemento", "De Clásicos del cine", split: false),
                          list("addon:empty", "Un catálogo vacío", "Complemento", "De nadie", split: false)],
                "mosaic": [Self.demoRow("tt1160419", "Dune", 2021, "movie", rank: 1, why: "En Netflix")],
            ]
            return HTTPResponse(status: 200, data: overview.serialized())
        case "/api/foryou/list":
            let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value ?? ""
            return HTTPResponse(status: 200, data: JSON.object(["items": .array(Self.demoItems(id))]).serialized())
        case "/api/foryou/details": return HTTPResponse(status: 200, data: JSON.object(["overview": "Sinopsis de prueba (modo demostración)."]).serialized())
        case "/api/foryou/dismiss": return HTTPResponse(status: 200, data: JSON.object(["ok": true]).serialized())
        default: return HTTPResponse(status: 404, data: Data())
        }
    }

    /// Tus listas de Trakt de mentira (`-demo-trakt`): nombre, cuándo se crearon y cuándo cambiaron (horas atrás) y qué tienen.
    /// Trakt las manda en el orden en que las acomodaste (aquí, de la más vieja a la más nueva): la app decide cuál va arriba.
    var traktLists: [DemoTraktList] = [
        .init(id: 101, name: "Documentales", created: 9000, updated: 8000, items: ["tt7366338"]),
        .init(id: 102, name: "Clásicos pendientes", created: 6000, updated: 4000, items: ["tt0068646", "tt0111161"]),
        .init(id: 103, name: "Para ver con Ana", created: 2000, updated: 900, items: ["tt0386676", "tt0108778"]),
        .init(id: 104, name: "Terror de octubre", created: 400, updated: 30, items: ["tt1591095"]),
        .init(id: 105, name: "Fin de semana", created: 48, updated: 2, items: ["tt15239678"]),
    ]
    var traktWatchlist: [(imdb: String, title: String, kind: String, hoursAgo: Double)] = [("tt11280740", "Severance", "show", 5),
        ("tt15239678", "Dune: Part Two", "movie", 30), ("tt0903747", "Breaking Bad", "show", 200),
        // Biblioteca › Guardado: de todo un poco (a medias aquí o en Trakt, vistas y por ver).
        ("tt0386676", "The Office", "show", 260), ("tt0816692", "Interstellar", "movie", 300), ("tt1160419", "Dune", "movie", 340),
        ("tt14452776", "The Bear", "show", 400), ("tt1375666", "Inception", "movie", 450), ("tt7366338", "Chernobyl", "show", 500),
        ("tt5753856", "Dark", "show", 600), ("tt0068646", "The Godfather", "movie", 700)]
    var nextTraktList = 106
    var traktHidden: Set<String> = Demo.has("-demo-hidden-shows") ? ["tt7366338"] : []   // SS1-A

    /// Lo que manda `orbital/foryou.py` para un `video_item`, con `rank` si es de un chart.
    private static func demoRow(_ imdb: String, _ title: String, _ year: Int, _ kind: String, rank: Int? = nil, why: String) -> JSON {
        var row: [String: JSON] = [
            "key": .string("video:\(imdb)"), "id": .string("cinemeta:\(kind):\(imdb)"), "source": "cinemeta", "kind": .string(kind), "meta_id": .string(imdb),
            "title": .string(title), "year": .int(year), "why": .string(why),
            "image": .string("https://images.metahub.space/poster/medium/\(imdb)/img"), "hero": .string("https://images.metahub.space/background/medium/\(imdb)/img"),
            "logo": .string("https://images.metahub.space/logo/medium/\(imdb)/img"), "overview": "", "video_id": .string(imdb), "action": "Ver",
        ]
        if let rank {
            row["rank"] = .int(rank)
            // El Top 10 real de la TV trae cuánto se movió y si es nuevo: unos suben, otros bajan, uno entra.
            let moves = [2, 0, -1, 3, -2, 0, 1, -3, 0, 4]
            row["movement"] = .int(moves[(rank - 1) % moves.count])
            row["new"] = .bool(rank == 4)
        }
        return .object(row)
    }

    private static func demoItems(_ list: String) -> [JSON] {
        let top: [(String, String, Int, String)] = [("tt1160419", "Dune", 2021, "movie"), ("tt11280740", "Severance", 2022, "series"), ("tt0903747", "Breaking Bad", 2008, "series"),
                                                    ("tt0816692", "Interstellar", 2014, "movie"), ("tt15239678", "Dune: Part Two", 2024, "movie"), ("tt0386676", "The Office", 2005, "series"),
                                                    ("tt0944947", "Game of Thrones", 2011, "series"), ("tt7366338", "Chernobyl", 2019, "series"), ("tt0108778", "Friends", 1994, "series"),
                                                    ("tt1375666", "Inception", 2010, "movie")]
        switch list {
        case "chart:netflix": return top.enumerated().map { demoRow($1.0, $1.1, $1.2, $1.3, rank: $0 + 1, why: "N.º \($0 + 1) en Netflix") }
        case "watchlist", "mine": return [top[1], top[0], top[4], top[2]].map { demoRow($0.0, $0.1, $0.2, $0.3, why: "En Mi lista") }
        case "jw:disney":
            return [("tt4154796", "Avengers: Endgame", 2019, "movie"), ("tt2250912", "Spider-Man: Homecoming", 2017, "movie"), ("tt3896198", "Guardianes de la Galaxia 2", 2017, "movie"),
                    ("tt2527338", "Star Wars: El ascenso de Skywalker", 2019, "movie"), ("tt0076759", "Star Wars", 1977, "movie"), ("tt1630029", "Avatar: El camino del agua", 2022, "movie")]
                .enumerated().map { demoRow($1.0, $1.1, $1.2, $1.3, rank: $0 + 1, why: "En Disney+") }
        case "trend":
            return [("tt0137523", "El club de la pelea", 1999, "movie"), ("tt0111161", "Cadena perpetua", 1994, "movie"), ("tt0133093", "Matrix", 1999, "movie"),
                    ("tt0110912", "Tiempos violentos", 1994, "movie"), ("tt0068646", "El padrino", 1972, "movie")].map { demoRow($0.0, $0.1, $0.2, $0.3, why: "En tendencia") }
        case "critics":
            return [("tt15239678", "Dune: Part Two", 2024, "movie", 92), ("tt7366338", "Chernobyl", 2019, "series", 96), ("tt11280740", "Severance", 2022, "series", 97),
                    ("tt0816692", "Interstellar", 2014, "movie", 73)].map { demoRow($0.0, $0.1, $0.2, $0.3, why: $0.4 >= 90 ? "Certified Fresh" : "Fresh en Rotten Tomatoes") }
        case "addon:cat":
            return [("tt0099685", "Buenos muchachos", 1990, "movie"), ("tt0114369", "Seven", 1995, "movie"), ("tt0109830", "Forrest Gump", 1994, "movie"),
                    ("tt0120737", "El señor de los anillos", 2001, "movie")].map { demoRow($0.0, $0.1, $0.2, $0.3, why: "Popular") }
        default: return []
        }
    }

    private static let nowPlayingDuration = 1_320.0

    /// La voz de mentira: «pon dune» pone la más popular y manda las otras (`picked`); «busca dune» solo las enseña;
    /// «qué puedo decir» pide la guía; lo demás contesta como la consola. `-demo-voice-fail` hace que no llegue.
    static func voiceDemo(path: String, body: JSON?) -> HTTPResponse {
        let codes = ["orbital": 502, "token": 401, "tunnel": 530]
        if let fail = Demo.voiceFail, let code = codes[fail], path != "/api/voice/hints" { return HTTPResponse(status: code, data: Data()) }
        if path == "/api/ping" { return HTTPResponse(status: 200, data: JSON.object(["ok": true, "service": "orbital"]).serialized()) }
        let hints: JSON = .array(["pausa", "siguiente episodio", "pon subtítulos"])
        if path == "/api/voice/hints" { return HTTPResponse(status: 200, data: JSON.object(["moment": "series", "hints": hints]).serialized()) }
        let said = (body?["text"]?.string ?? "").lowercased()
        var reply: [String: JSON] = ["ok": true, "heard": .string(said), "hints": hints]
        if said.contains("dune") {
            let choices: [JSON] = [("tt15239678", "Dune: Parte dos", "Película · 2024"), ("tt1160419", "Dune", "Película · 2021"), ("tt0087182", "Dune", "Película · 1984")]
                .map { .object(["id": .string($0.0), "meta_id": .string($0.0), "title": .string($0.1), "subtitle": .string($0.2), "kind": "movie"]) }
            reply["choices"] = .array(choices)
            if said.hasPrefix("busca") { reply["speech"] = "Encontré varias: elige una." }
            else { reply["speech"] = "Poniendo Dune: Parte dos. Si no es esa, di «otro»."; reply["picked"] = "tt15239678" }
        } else if said.contains("qué puedo decir") || said.contains("que puedo decir") {
            reply["speech"] = "Te enseño lo que puedes decir."; reply["guide"] = true
        } else if said.contains("office") || said == "otro" {
            reply["speech"] = "Poniendo The Office, temporada 2, episodio 5."
        } else {
            reply["speech"] = "Listo."
        }
        return HTTPResponse(status: 200, data: JSON.object(reply).serialized())
    }

    /// `/api/companion/now` y `/api/companion/player`: una serie de mentira, viendo su episodio 5 de la temporada 2.
    private var demoGamePaused = Demo.has("-demo-game-paused"), demoGameOpen = true, demoPowerMode = "balanced"

    private func nowPlaying(path: String, body: JSON?) -> HTTPResponse {
        let now = Date()
        if !nowPlayingPaused { nowPlayingPosition = min(Self.nowPlayingDuration, nowPlayingPosition + now.timeIntervalSince(nowPlayingTicked)) }
        nowPlayingTicked = now
        if path == "/api/companion/player", let action = body?["action"]?.string {
            switch action {
            case "pause": nowPlayingPaused = true
            case "play": nowPlayingPaused = false
            case "toggle": nowPlayingPaused.toggle()
            case "skip": nowPlayingPosition = min(Self.nowPlayingDuration, max(0, nowPlayingPosition + Double(body?["delta"]?.intValue ?? 0)))
            case "volume": demoVolume = max(0, min(100, demoVolume + Int(body?["delta"]?.doubleValue ?? 0))); demoMuted = false
            case "mute": demoMuted.toggle()
            case "audio", "subtitles": DemoTVWatch.shared.control(body)
            default: break
            }
        }
        // El control completo: la TV de mentira acepta las teclas y el texto (no hay interfaz que mover).
        if path == "/api/companion/input" || path == "/api/companion/text" {
            return HTTPResponse(status: 200, data: JSON.object(["ok": true]).serialized())
        }
        if path == "/api/companion/inbox/ack" {
            inboxAcked = true
            return HTTPResponse(status: 200, data: JSON.object(["removed": .int(1)]).serialized())
        }
        // La bandeja de mentira: lo que «dejó» la TV, hasta que la app avisa que ya lo atendió.
        var inbox: [JSON] = []
        if Demo.inbox == "played", !inboxAcked {   // `-demo-inbox played`: se cerró un juego (el resumen de la sesión)
            inbox = [.object(["id": "demo-played", "action": "played", "meta_id": "steam:1245620", "video_id": "1", "title": "Elden Ring",
                              "seconds": .int(4380), "total_seconds": .int(312_000), "crashed": false, "low_memory": true, "captures": .int(3),
                              "at": .double(Date().timeIntervalSince1970)])]
        } else if let action = Demo.inbox, !inboxAcked {
            let open = action == "open"
            inbox = [.object(["id": "demo-inbox", "kind": .string(open ? "movie" : "series"), "meta_id": .string(open ? "tt1160419" : "tt0386676"),
                              "video_id": .string(open ? "tt1160419" : "tt0386676:2:5"), "title": .string(open ? "Dune" : "The Office"),
                              "episode_label": .string(open ? "" : "T2 · E5"),
                              "poster": .string("https://images.metahub.space/poster/medium/\(open ? "tt1160419" : "tt0386676")/img"),
                              "action": .string(open ? "open" : "download"), "at": .double(Date().timeIntervalSince1970)])]
        }
        // El modo acompañante de mentira: Elden Ring abierto, la consola con su batería, controles y memoria.
        if Demo.game {
            if path == "/api/companion/game", let action = body?["action"]?.string {
                switch action { case "home": demoGamePaused = true; case "resume": demoGamePaused = false; case "close": demoGameOpen = false; default: break }
            }
            if path == "/api/companion/console" {
                if let mode = body?["power_mode"]?.string { demoPowerMode = mode }
                let state: JSON = ["battery": ["percent": 58, "plugged": false, "minutes_left": 130], "power_mode": .string(demoPowerMode), "brightness": 70,
                                   "wifi": ["ssid": "Casa 5G", "signal": 82],
                                   "controllers": [["kind": "legion", "battery": "full"], ["kind": "xbox", "battery": "low"]],
                                   "memory": ["free_gb": .double(6.1), "apps": [["name": "Chrome", "gb": .double(2.3), "closable": true], ["name": "Discord", "gb": .double(0.8), "closable": true]]]]
                return HTTPResponse(status: 200, data: state.serialized())
            }
            let game: JSON = demoGameOpen ? .object(["id": "steam:1245620", "title": "Elden Ring", "system": "steam",
                                                     "art": ["cover": "https://cdn.cloudflare.steamstatic.com/steam/apps/1245620/library_600x900.jpg",
                                                             "hero": "https://cdn.cloudflare.steamstatic.com/steam/apps/1245620/library_hero.jpg",
                                                             "logo": "https://cdn.cloudflare.steamstatic.com/steam/apps/1245620/logo.png"],
                                                     "started": .double(Date().timeIntervalSince1970 - 72 * 60), "paused": .bool(demoGamePaused), "closes_at": .null]) : .null
            if path == "/api/companion/game" { return HTTPResponse(status: 200, data: JSON.object(["game": game]).serialized()) }
            return HTTPResponse(status: 200, data: JSON.object(["playing": .null, "inbox": .array(inbox), "game": game]).serialized())
        }
        guard Demo.tvNow else {
            return HTTPResponse(status: 200, data: JSON.object(["playing": .null, "inbox": .array(inbox)]).serialized())
        }
        if let ui = DemoTVWatch.focusUI {
            return HTTPResponse(status: 200, data: JSON.object(["playing": .null, "inbox": .array(inbox), "ui": ui]).serialized())
        }
        if Demo.horror {
            let movie: JSON = .object(["kind": .string("movie"), "live": .bool(false), "meta_id": .string("tt1591095"), "video_id": .string("tt1591095"),
                                       "title": .string("Insidious"), "poster": .string("https://images.metahub.space/poster/medium/tt1591095/img"),
                                       "position": .double(1300 + nowPlayingPosition), "duration": .double(6180), "paused": .bool(nowPlayingPaused),
                                       "tracks": DemoTVWatch.shared.tracks])
            // Con el reproductor abierto la consola dice también el Extra (100: sin Extra), como `companion.volume_state`.
            let extra = Demo.volumeExtra ?? 100
            let playerUI: JSON = ["screen": "player", "text_field": false, "section": "Películas y series", "legend": ["select": "Pausa", "alt": "Audio y subtítulos", "options": "Versión", "back": "Salir"],
                                  "volume": ["level": .int(extra > 100 ? 100 : demoVolume), "muted": .bool(demoMuted), "extra": .int(extra), "extra_max": 200]]
            return HTTPResponse(status: 200, data: JSON.object(["playing": movie, "inbox": .array(inbox), "ui": playerUI]).serialized())
        }
        let playing: JSON = .object(["kind": .string("series"), "live": .bool(false), "meta_id": .string("tt0386676"),
                                     "video_id": .string("tt0386676:2:5"), "title": .string("The Office"),
                                     "episode_label": .string("T2 · E5"), "poster": .string("https://images.metahub.space/poster/small/tt0386676/img"),
                                     "position": .double(nowPlayingPosition), "duration": .double(Self.nowPlayingDuration), "paused": .bool(nowPlayingPaused)])
        // El póster «small», como lo manda la consola de verdad (Cinemeta). La pantalla de la TV de mentira: en su ficha, con la leyenda del pie (como la manda la consola de verdad).
        let ui: JSON = ["screen": "title", "text_field": false, "section": "Películas y series",
                        "legend": ["select": "Reproducir", "back": "Atrás", "alt": "Mi lista", "options": "Más", "menu": "Menú", "search": "Buscar",
                                   "page": "De 5 en 5", "section": "Secciones"],
                        "volume": ["level": .int(demoVolume), "muted": .bool(demoMuted), "extra_max": 200]]
        return HTTPResponse(status: 200, data: JSON.object(["playing": playing, "inbox": .array(inbox), "ui": ui]).serialized())
    }

    static var subtitlesDemo: JSON {
        let rows: [(String, String, Int, Bool, Bool)] = [
            ("eng", "Elephants.Dream.1080p.WEB-DL.DDP5.1.H264-NTb", 4210, false, false), ("eng", "Elephants.Dream.720p.BluRay.x264-SPARKS", 18_400, false, false),
            ("eng", "Elephants.Dream.1080p.WEB-DL.H264-NTb.SDH", 3100, true, false), ("eng", "Elephants.Dream.HDTV.x264-LOL", 950, false, false),
            ("spa", "Elephants.Dream.1080p.WEB-DL.H264-NTb", 1290, false, false), ("spa", "Elephants.Dream.DVDRip.XviD-FXG", 3400, false, false),
            ("spa", "Elephants.Dream.Forzados", 220, false, true), ("fre", "Elephants.Dream.1080p.BluRay-AMIABLE", 610, false, false),
            ("ger", "Elephants.Dream.WEBRip-GER", 120, false, false), ("por", "Elephants.Dream.1080p.WEB-DL-NTb", 480, false, false),
        ]
        return ["subtitles": .array(rows.enumerated().map { i, r in
            // `-demo-subsync-srt <file:///…>`: todas apuntan a ese archivo (SU-A: un subtítulo atrasado a propósito, con
            // `-demo-video` de un video con voz; así se prueba la sincronía automática en el simulador).
            ["id": .string("\(i)"), "url": .string(Demo.value(after: "-demo-subsync-srt").map { "\($0)?v=\(i)" } ?? "https://demo.orbital.invalid/sub/\(i).srt"), "lang": .string(r.0), "release": .string(r.1),
             "downloads": .int(r.2), "hearing_impaired": .bool(r.3), "foreign_parts_only": .bool(r.4)]
        })]
    }

    /// La huella del torrent de mentira de `-demo-rd-request`.
    static let demoTorrent = String(repeating: "a", count: 40)

    static let manifest: JSON = ["id": "orbital.demo", "name": "Demo (videos de prueba)", "resources": ["stream"], "types": ["movie", "series"], "idPrefixes": ["tt"]]

    private func addon(_ path: String) -> HTTPResponse {
        if path.hasSuffix("manifest.json") { return HTTPResponse(status: 200, data: Self.manifest.serialized()) }
        guard path.hasPrefix("/stream/") else { return HTTPResponse(status: 404, data: Data()) }
        // Como Torrentio con Real-Debrid: título con resolución, tamaño e idioma. Videos públicos de prueba.
        // `-demo-slow`: una «película» de 1 GB (un archivo de prueba de velocidad) para ver la descarga y su actividad en vivo.
        if Demo.has("-demo-slow") {
            return HTTPResponse(status: 200, data: JSON.object(["streams": [["name": "[RD+] Demo\n1080p", "title": "Archivo.Grande.1080p.WEB-DL.mkv\n💾 125 MB 🇪🇸",
                                                                             "url": "https://proof.ovh.net/files/1Gb.dat"]]]).serialized())
        }
        if let found = Self.requestStreams() { return found }   // `-demo-rd-request …` (DemoHTTPClient+RD)
        if let heavy = Self.heavyStreams() { return heavy }   // `-demo-heavy` (N5-A, DemoHTTPClient+Heavy)
        // `-demo-video <url>` solo (sin `-demo-versions`): una sola versión con ese video, para cualquier título (p. ej. el MKV 4:3
        // de `scripts/ios_software_path.sh`, como los de Los Simpson). Antes solo valía junto con `-demo-versions`.
        if let video = Demo.value(after: "-demo-video"), !Demo.has("-demo-versions") {
            return HTTPResponse(status: 200, data: JSON.object(["streams": [["name": "[RD+] Demo\n480p", "title": "Demo.4x3.mkv\n💾 50 MB",
                                                                             "url": .string(video)]]]).serialized())
        }
        // `-demo-versions`: las versiones reales de Intensa-Mente 2 (nombres de Torrentio, octubre de 2026), con videos de prueba,
        // para ver «Elegir versión» con latino, castellano, el original y los demás.
        if Demo.has("-demo-versions") {
            // Un video largo (el de prueba de Apple): con uno de 10 s el reproductor se cerraba antes de poder verlo.
            // `-demo-video <url>`: otro video (p. ej. un MKV largo servido desde la Mac, para probar la vuelta de segundo plano).
            let video = Demo.value(after: "-demo-video") ?? "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8"
            let rows: [(String, String, String, String)] = [
                ("[RD+] Torrentio\n4k DV | HDR", "Inside.Out.2.2024.2160p.WEB-DL.DV.HDR10.PLUS.ENG.LATINO.DDP5.1.Atmos.H265-BEN.THE.MEN", "17.72 GB", "TorrentGalaxy\n🇬🇧 🇲🇽"),
                ("[RD+] Torrentio\n1080p", "IntensaMente.2.2024.1080p-Dual-Lat", "2.93 GB", "Cinecalidad\n🇲🇽"),
                // T8-A: las que Real-Debrid aún no tiene, tapadas antes por las de al instante de su idioma y calidad.
                ("[RD download] Torrentio\n4k DV | HDR", "Inside.Out.2.2024.2160p.BluRay.REMUX.DV.HDR.LATINO.ENG.TrueHD.Atmos-FGT", "58.2 GB", "TorrentGalaxy\n🇬🇧 🇲🇽"),
                ("[RD download] Torrentio\n1080p", "IntensaMente.2.2024.1080p.BluRay.REMUX.LATINO", "24.6 GB", "Cinecalidad\n🇲🇽"),
                ("[RD+] Torrentio\n1080p", "IntensaMente 2 (2024) 1080p WEBDL LAT - ZeiZ", "12.32 GB", "Cinecalidad\n🇲🇽"),
                ("[RD+] Torrentio\n1080p", "Inside.Out.2.2024.1080p.WEB-DL.ENG.LATINO.DDP5.1.Atmos.H264-BEN.THE.MEN", "7.5 GB", "TorrentGalaxy\n🇬🇧 🇪🇸 🇲🇽"),
                ("[RD+] Torrentio\n4k DV | HDR", "Inside.Out.2.2024.2160p.WEB-DL.DDP5.1.Atmos.DV.HDR.H.265-FLUX[TGx]", "16.65 GB", "TorrentGalaxy"),
                ("[RD+] Torrentio\n1080p", "Inside Out 2 2024 1080p BluRay", "1.78 GB", "YTS"),
                ("[RD download] Torrentio\n720p", "Inside Out 2 2024 720p BluRay", "886.99 MB", "YTS"),
                ("[RD+] Torrentio\n1080p", "Del reves 2 (Inside Out 2) (2024) [Bluray 1080p][Esp]", "6.73 GB", "Wolfmax4k\n🇪🇸"),
                ("[RD download] Torrentio\n720p", "Del reves 2 (Inside Out 2) (2024) [Bluray 720p][Esp]", "4.73 GB", "Wolfmax4k\n🇪🇸"),
                ("[RD download] Torrentio\n4k HDR", "Inside Out 2 2024 Bluray 2160p AV1 HDR10 EN/FR/ES OPUS 7.1-UH [UserHEVC]", "6.43 GB", "1337x\n🇬🇧 🇪🇸 🇫🇷"),
                ("[RD+] Torrentio\n1080p", "Izvrnuto.obrnuto.2.(2024).1080p.x265.4Mbps.2CH.224.crtani.film.hrvatski", "3.03 GB", "1337x\n🇭🇷"),
                ("[RD+] Torrentio\nTeleSync", "Inside Out 2 (Intensa-mente 2) (2024) ts-hq lat.mp4", "1.94 GB", "Cinecalidad\n🇲🇽"),
            ]
            let streams = rows.enumerated().map { i, r -> JSON in
                let parts = r.3.components(separatedBy: "\n")
                let url = r.0.hasPrefix("[RD download]") ? "https://demo.orbital.invalid/resolve/realdebrid/DEMO/\(String(repeating: String(i % 10), count: 40))/null/0/\(i).mkv" : video + "?v=\(i)"   // con huella: se piden
                return ["name": .string(r.0), "title": .string("\(r.1)\n👤 \(40 - i) 💾 \(r.2) ⚙️ \(parts[0])\n\(parts.count > 1 ? parts[1] : "")"), "url": .string(url)]
            }
            return HTTPResponse(status: 200, data: JSON.object(["streams": .array(streams)]).serialized())
        }
        let streams: [JSON] = [
            // MKV con varias pistas de subtítulos SRT (archivo de prueba oficial de Matroska): lo abre AetherEngine por su vía propia.
            ["name": "[RD+] Demo\n1080p", "title": "Elephants.Dream.1080p.WEB-DL.MKV.Multi.Subs\n💾 2.4 GB 🇬🇧 🇪🇸 🇫🇷",
             "url": "https://raw.githubusercontent.com/ietf-wg-cellar/matroska-test-files/master/test_files/test5.mkv"],
            ["name": "[RD+] Demo\n1080p", "title": "Apple.BipBop.HLS.1080p.WEB-DL.Multi\n💾 2.1 GB 🇬🇧 🇪🇸",
             "url": "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8",
             "behaviorHints": ["bingeGroup": "demo-1080p"]],
            ["name": "[RD+] Demo\n1080p", "title": "Big.Buck.Bunny.1080p.BluRay.x264\n💾 30.7 MB 🇬🇧",
             "url": "https://test-videos.co.uk/vids/bigbuckbunny/mp4/h264/1080/Big_Buck_Bunny_1080_10s_30MB.mp4"],
            ["name": "[RD+] Demo\n4K", "title": "Jellyfish.2160p.DV.HDR.WEB-DL.DDP5.1.Atmos\n💾 14.8 GB 🇬🇧",
             "url": "https://test-videos.co.uk/vids/jellyfish/mp4/h264/1080/Jellyfish_1080_10s_20MB.mp4"],
        ]
        return HTTPResponse(status: 200, data: JSON.object(["streams": .array(streams)]).serialized())
    }

    /// «Tu año» con un historial inventado (siempre el mismo): unas noches de serie, unas de película, rachas.
    static var demoYear: YearInReview {
        let cal = Calendar.current, now = Date()
        let start = cal.date(from: cal.dateComponents([.year], from: now)) ?? now
        let days = cal.dateComponents([.day], from: start, to: now).day ?? 0
        let shows = [("tt0903747", "Breaking Bad"), ("tt5180504", "The Witcher"), ("tt11280740", "Severance")]
        let movies = [("tt15239678", "Dune: Part Two", ["science-fiction", "adventure"]), ("tt6710474", "Everything Everywhere All at Once", ["science-fiction", "comedy"]),
                      ("tt1160419", "Dune", ["science-fiction", "drama"])]
        var plays: [TraktPlay] = []
        for d in 0...max(days, 0) {
            let seed = (d * 7919) % 23
            guard let day = cal.date(byAdding: .day, value: d, to: start), seed < 13 else { continue }
            if seed % 3 != 0 {
                let show = shows[(d / 9) % shows.count]
                for e in 0..<(1 + seed % 3) { plays.append(TraktPlay(at: day.addingTimeInterval(Double(e) * 3600), kind: "series", imdb: show.0, title: show.1, minutes: 50, genres: ["drama"],
                                                                         season: 1 + d / 60, episode: 1 + (d + e) % 10, episodeTitle: "Episodio \(1 + (d + e) % 10)")) }
            }
            if seed % 4 == 0 {
                let movie = movies[(d / 5) % movies.count]
                plays.append(TraktPlay(at: day.addingTimeInterval(7200), kind: "movie", imdb: movie.0, title: movie.1, minutes: 140, genres: movie.2))
            }
        }
        return YearInReview.make(plays, year: cal.component(.year, from: now), calendar: cal)
    }
}

