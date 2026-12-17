import Foundation
import OrbitalCore
import OrbitalModels

/// Trakt de mentira para el modo demostración: watchlist, listas, scrobble y el calendario de estrenos.
extension DemoHTTPClient {
    /// El calendario de Trakt de mentira: tres series que salen hoy, mañana y en tres días.
    func calendarDemo() -> HTTPResponse {
        func row(_ imdb: String, _ title: String, days: Double, hour: Double, season: Int, episode: Int, network: String) -> JSON {
            let when = Calendar.current.startOfDay(for: Date()).addingTimeInterval(days * 86_400 + hour * 3600)
            return ["first_aired": .string(LibraryRules.iso(when.timeIntervalSince1970)),
                    "episode": ["season": .int(season), "number": .int(episode), "title": "Episodio de prueba"],
                    "show": ["title": .string(title), "year": 2022, "network": .string(network), "ids": ["imdb": .string(imdb), "trakt": 1]]]
        }
        #if DEBUG && targetEnvironment(simulator)
        if Demo.has("-demo-local-releases") {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("orbital-releases.json")
            guard let data = Log.attempt("Calendario de prueba", { try Data(contentsOf: url) }), let rows = JSON.parse(data)?["rows"]?.array else {
                return HTTPResponse(status: 503, data: Data())
            }
            return HTTPResponse(status: 200, data: JSON.array(rows).serialized())
        }
        #endif
        // Una sola serie semanal, con estreno hace tres días y el siguiente en cuatro.
        if Demo.has("-demo-weekly-releases") {
            let pair: JSON = .array([row("tt14452776", "The Bear", days: -3, hour: 20, season: 3, episode: 3, network: "FX"),
                                     row("tt14452776", "The Bear", days: 4, hour: 20, season: 3, episode: 4, network: "FX")])
            return HTTPResponse(status: 200, data: pair.serialized())
        }
        let rows: JSON = .array([row("tt14452776", "The Bear", days: 0, hour: 20, season: 3, episode: 4, network: "FX"),
                                 // Ya salió hoy en la madrugada: lleva la cinta «Nuevo» en Inicio.
                                 row("tt5180504", "The Witcher", days: 0, hour: 0, season: 4, episode: 1, network: "Netflix"),
                                 row("tt11280740", "Severance", days: 1, hour: 21, season: 2, episode: 7, network: "Apple TV+"),
                                 row("tt0903747", "Breaking Bad", days: 3, hour: 19, season: 1, episode: 4, network: "AMC"),
                                 // Para el calendario del mes: dos el mismo día, tres otro día y unos que ya salieron.
                                 row("tt8649186", "Only Murders in the Building", days: 0, hour: 21, season: 5, episode: 8, network: "Hulu"),
                                 row("tt5753856", "Dark", days: 6, hour: 9, season: 1, episode: 2, network: "Netflix"),
                                 row("tt2085059", "Black Mirror", days: 6, hour: 10, season: 7, episode: 1, network: "Netflix"),
                                 row("tt11280740", "Severance", days: 6, hour: 21, season: 2, episode: 8, network: "Apple TV+"),
                                 row("tt14452776", "The Bear", days: -7, hour: 20, season: 3, episode: 3, network: "FX"),
                                 row("tt11280740", "Severance", days: -6, hour: 21, season: 2, episode: 6, network: "Apple TV+")])
        return HTTPResponse(status: 200, data: rows.serialized())
    }

    /// El año de cada título de la watchlist de mentira (Guardado decía «2022» en todos; PT23, 4 nov 2026).
    static let demoYears: [String: Int] = ["tt11280740": 2022, "tt15239678": 2024, "tt0903747": 2008, "tt0386676": 2005, "tt0816692": 2014,
                                           "tt1160419": 2021, "tt14452776": 2022, "tt1375666": 2010, "tt7366338": 2019, "tt5753856": 2017,
                                           "tt0068646": 1972]

    /// Lo público de Trakt (sin sesión) y MDBList, de mentira: «Lo más popular hoy», «Por género», la búsqueda y «Aprobadas
    /// por la crítica» salen de aquí sin tocar internet. Una búsqueda sin coincidencias contesta nil (cae a Cinemeta).
    static func publicDemo(_ url: URL) -> HTTPResponse? {
        let titles: [(imdb: String, title: String, year: Int, kind: String)] = [
            ("tt1160419", "Dune", 2021, "movie"), ("tt11280740", "Severance", 2022, "series"), ("tt15239678", "Dune: Part Two", 2024, "movie"),
            ("tt0903747", "Breaking Bad", 2008, "series"), ("tt0816692", "Interstellar", 2014, "movie"), ("tt14452776", "The Bear", 2022, "series"),
            ("tt1375666", "Inception", 2010, "movie"), ("tt7366338", "Chernobyl", 2019, "series"), ("tt0133093", "The Matrix", 1999, "movie"),
            ("tt0386676", "The Office", 2005, "series"), ("tt0068646", "The Godfather", 1972, "movie"), ("tt5753856", "Dark", 2017, "series")]
        func item(_ t: (imdb: String, title: String, year: Int, kind: String)) -> JSON {
            // Con su calificación de Trakt, como llega con `extended=full` (la del héroe de Inicio, «81 %»).
            var fields: [String: JSON] = ["title": .string(t.title), "year": .int(t.year), "runtime": t.kind == "movie" ? 140 : 50,
                                          "ids": ["trakt": 1, "imdb": .string(t.imdb)]]
            if let rating = watchlistFacts[t.imdb]?.rating { fields["rating"] = .double(rating) }
            return .object(fields)
        }
        func json(_ value: JSON) -> HTTPResponse { HTTPResponse(status: 200, data: value.serialized()) }
        // «Esta semana» (`ExploreTable`): Navidad de Los Simpson en temporada todo el año (así se ve en la demo) y tres famosas.
        if url.host == "raw.githubusercontent.com", url.path.hasSuffix("/listas/explorar.json") {
            let xmas: [JSON] = [("1:1", "Especial de Navidad", 1989), ("7:11", "El bebé de mamá", 1995), ("9:10", "Milagro en la avenida Siempreviva", 1997)]
                .map { ["id": .string("tt0096697:\($0.0)"), "kind": "episode", "title": .string($0.1), "year": .int($0.2)] }
            // LR-A y LN-A (7 dic 2026): las ocho que rotan, con su porqué, qué son y su fuente (como `listas/explorar.json`).
            func famous(_ id: String, _ eyebrow: String, _ title: String, _ source: String, _ art: String) -> JSON {
                ["id": .string(id), "eyebrow": .string(eyebrow), "title": .string(title), "full": .string(title), "about": .string(title),
                 "source": .string(source), "mdblist": .string("demo/\(id)"), "art": .string(art)]
            }
            // `-demo-empty simpsons-navidad,afi-100,animo-reir`: esas llegan vacías (como sin red o sin Trakt), y la Navidad va
            // con sus fechas de verdad (12-01 a 01-06): así se ve que entra la siguiente (regla de Explorar, 8 dic 2026).
            let empty = Set((Demo.value(after: "-demo-empty") ?? "").split(separator: ",").map(String.init))
            let (from, to): (JSON, JSON) = empty.isEmpty ? ("01-01", "12-31") : ("12-01", "01-06")
            func emptied(_ list: JSON) -> JSON {
                guard case .object(var o) = list, let id = o["id"]?.string, empty.contains(id) else { return list }
                if o["items"] != nil { o["items"] = .array([]) }
                if o["mdblist"] != nil { o["mdblist"] = "demo/empty" }
                if o["filter"] != nil { o["filter"] = ["format": "movie", "minRating": .double(9.9)] }   // el discover de la demo no trae nada
                return .object(o)
            }
            return json(["rotate": 2, "lists": .array(([
                // NS-A (8 dic 2026): la portada de Navidad en Springfield y Las 100 de Navidad rotan por turno (todo el año en la demo).
                ["id": "simpsons-navidad", "eyebrow": "Cada diciembre", "title": "Navidad en Springfield", "full": "Los Simpson en Navidad",
                 "about": "Los capítulos de Navidad, desde el primero de todos", "from": from, "to": to, "items": .array(xmas), "art": "navidad", "cover": true],
                ["id": "navidad-100", "eyebrow": "Para esta temporada", "title": "Las 100 de Navidad", "full": "Las 100 mejores de Navidad",
                 "about": "Clásicos navideños según la crítica", "source": "Clásicos navideños según la crítica", "from": from, "to": to,
                 "mdblist": "demo/navidad-100", "art": "familia"],
                famous("sight-sound", "Las que nunca fallan", "Las mejores de la historia", "Sight & Sound, 1639 críticos", "drama"),
                famous("sight-sound-directores", "Lo que ven los que hacen cine", "Las favoritas de los directores", "Sight & Sound 2022", "drama"),
                famous("tspdt-1000", "Para ir de una en una", "Mil películas esenciales", "They Shoot Pictures", "misterio"),
                famous("tspdt-siglo-xxi", "Lo mejor de tu tiempo", "Lo más grande desde el 2000", "They Shoot Pictures", "ciencia-ficcion"),
                famous("letterboxd-250", "Lo que aman los fans", "Las favoritas de la comunidad", "Letterboxd", "comedia"),
                famous("cahiers", "Lo que eligió la crítica francesa", "Las mejores de cada año", "Cahiers du Cinéma", "romance"),
                famous("1001-peliculas", "Antes de que se acabe el tiempo", "1001 que hay que ver", "El libro de Schneider", "aventura"),
                famous("afi-100", "Lo mejor de Hollywood", "Las 100 clásicas de Estados Unidos", "AFI, 2007", "accion"),
            ] as [JSON]).map(emptied)), "recipes": .array(([   // OE-A: «Para hoy», dos de ánimo por turno (con `-demo-tmdb` traen títulos)
                ["id": "animo-reir", "title": "Para reírte a carcajadas", "about": "Comedia pura, sin dramas", "art": "comedia", "filter": ["format": "movie", "genres": ["comedia"]]],
                ["id": "animo-familia", "title": "Para toda la familia", "about": "Para verla con los niños", "art": "familia", "filter": ["format": "movie", "genres": ["familia"]]],
                ["id": "animo-ideas", "title": "Para pensar un rato", "about": "Ideas grandes", "art": "ciencia-ficcion", "filter": ["format": "movie", "genres": ["ciencia-ficcion"]]],
            ] as [JSON]).map(emptied))])
        }
        if url.host == "mdblist.com" {
            if url.path.contains("/demo/empty/") { return json(.array([])) }
            // OE-A: cada lista trae doce de `demoIMDb` desde su propio lugar (se enciman con las de al lado: así se ve que Explorar
            // nunca repite una película entre entradas).
            let pool = Self.demoCanon, start = abs(url.path.unicodeScalars.reduce(0) { $0 &* 31 &+ Int($1.value) }) % pool.count
            return json(.array((0..<12).map { pool[(start + $0) % pool.count] }.map { t in
                ["imdb_id": .string(t.0), "title": .string(t.1), "mediatype": "movie", "release_year": .int(t.2)]
            }))
        }
        guard url.host == "api.trakt.tv" else { return nil }
        let path = url.path, kind = path.hasPrefix("/movies/") ? "movie" : "series", key = kind == "movie" ? "movie" : "show"
        // Tu avance en Los Simpson: el especial de Navidad de 1989 ya lo viste («Esta semana» lo cuenta).
        if path == "/shows/tt0096697/progress/watched" {
            return json(["seasons": [["number": 1, "episodes": [["number": 1, "completed": true]]]]])
        }
        if path.hasSuffix("/trending") { return json(.array(titles.filter { $0.kind == kind }.map { ["watchers": 120, key: item($0)] })) }
        if path.hasSuffix("/popular") {
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            // «Por año» pide un solo año. La demo de géneros pide un intervalo y usa la selección habitual.
            guard let value = query?.first(where: { $0.name == "years" })?.value, let year = Int(value) else {
                return json(.array(titles.filter { $0.kind == kind }.reversed().map(item)))
            }
            var matches = titles.filter { $0.kind == kind && $0.year == year }
            if kind == "movie" {
                for film in earlyMovies where film.year == year {
                    matches.append((film.imdb, film.title, year, kind))
                }
            }
            // El estreno (year), no la ceremonia (awardYear). Una película puede ganar varios premios.
            for award in Awards.all where award.kind == kind {
                for winner in award.winners where winner.year == year {
                    matches.append((winner.imdb, winner.title, year, kind))
                }
            }
            let limit = query?.first(where: { $0.name == "limit" })?.value.flatMap { Int($0) } ?? matches.count
            var seen = Set<String>()
            return json(.array(matches.filter { seen.insert($0.imdb).inserted }.prefix(max(0, limit)).map(item)))
        }
        if path.hasPrefix("/users/truckclancy/lists/") { return json(.array(titles.filter { $0.kind == "series" }.map { ["type": "show", "show": item($0)] })) }
        if path == "/search/movie,show" {
            let query = (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "query" }?.value ?? "").lowercased()
            let found = titles.filter { $0.title.lowercased().contains(query) }
            guard !found.isEmpty else { return nil }
            return json(.array(found.map { $0.kind == "movie" ? ["type": "movie", "movie": item($0)] : ["type": "show", "show": item($0)] }))
        }
        return nil
    }

    /// Antes del primer año de Awards.all. Estrenos de listas/explorar.json, scripts/demo_foryou.py,
    /// HomeMoment, docs/producto/explorar-recetas/catalogo.mjs y Vacation de OneDriveTests.
    private static let earlyMovies: [(imdb: String, title: String, year: Int)] = [
        ("tt0081398", "Raging Bull", 1980), ("tt0082971", "Raiders of the Lost Ark", 1981),
        ("tt0083658", "Blade Runner", 1982), ("tt0083866", "E.T. the Extra-Terrestrial", 1982),
        ("tt0084805", "Tootsie", 1982), ("tt0084707", "Sophie's Choice", 1982),
        ("tt0085995", "National Lampoon's Vacation", 1983), ("tt0088247", "Terminator", 1984),
        ("tt0088763", "Volver al futuro", 1985), ("tt0090605", "Aliens: el regreso", 1986),
        ("tt0091763", "Platoon", 1986), ("tt0093870", "RoboCop", 1987), ("tt0093773", "Depredador", 1987),
        ("tt0096283", "Mi vecino Totoro", 1988), ("tt0097757", "La sirenita", 1989),
        ("tt0097216", "Do the Right Thing", 1989), ("tt0099685", "Goodfellas", 1990),
        ("tt0102926", "The Silence of the Lambs", 1991), ("tt0101414", "La bella y la bestia", 1991),
        ("tt0105695", "Unforgiven", 1992), ("tt0103639", "Aladdín", 1992),
        ("tt0107290", "Jurassic Park", 1993), ("tt0108052", "Schindler's List", 1993),
        ("tt0111161", "The Shawshank Redemption", 1994), ("tt0109830", "Forrest Gump", 1994),
        ("tt0110912", "Pulp Fiction", 1994), ("tt0110357", "El rey león", 1994),
        ("tt0114709", "Toy Story", 1995), ("tt0114148", "Pocahontas", 1995),
        ("tt0116583", "El jorobado de Notre Dame", 1996), ("tt0119282", "Hércules", 1997),
        ("tt0120338", "Titanic", 1997), ("tt0119698", "La princesa Mononoke", 1997),
        ("tt0120382", "The Truman Show", 1998), ("tt0120815", "Saving Private Ryan", 1998),
        ("tt0120762", "Mulán", 1998), ("tt0154506", "Following", 1998),
    ]

    /// Las listas famosas de la demo (OE-A): cuarenta clásicos de verdad (sus pósters salen de metahub).
    static let demoCanon: [(String, String, Int)] = [
        ("tt0111161", "Sueño de fuga", 1994), ("tt0068646", "El padrino", 1972), ("tt0071562", "El padrino II", 1974), ("tt0468569", "Batman: El caballero de la noche", 2008),
        ("tt0050083", "12 hombres en pugna", 1957), ("tt0108052", "La lista de Schindler", 1993), ("tt0167260", "El retorno del rey", 2003), ("tt0110912", "Tiempos violentos", 1994),
        ("tt0060196", "El bueno, el malo y el feo", 1966), ("tt0137523", "El club de la pelea", 1999), ("tt0109830", "Forrest Gump", 1994), ("tt1375666", "El origen", 2010),
        ("tt0080684", "El imperio contraataca", 1980), ("tt0133093", "Matrix", 1999), ("tt0099685", "Buenos muchachos", 1990), ("tt0073486", "Atrapado sin salida", 1975),
        ("tt0114369", "Seven", 1995), ("tt0038650", "¡Qué bello es vivir!", 1946), ("tt0047478", "Los siete samuráis", 1954), ("tt0102926", "El silencio de los inocentes", 1991),
        ("tt0120815", "Rescatando al soldado Ryan", 1998), ("tt0317248", "Ciudad de Dios", 2002), ("tt0118799", "La vida es bella", 1997), ("tt0245429", "El viaje de Chihiro", 2001),
        ("tt0120689", "Milagros inesperados", 1999), ("tt0076759", "La guerra de las galaxias", 1977), ("tt0816692", "Interestelar", 2014), ("tt0054215", "Psicosis", 1960),
        ("tt0034583", "Casablanca", 1942), ("tt0033467", "El ciudadano Kane", 1941), ("tt0052357", "Vértigo", 1958), ("tt0062622", "2001: Odisea del espacio", 1968),
        ("tt0043014", "El ocaso de una vida", 1950), ("tt0057012", "Dr. Insólito", 1964), ("tt0081505", "El resplandor", 1980), ("tt0078788", "Apocalipsis ahora", 1979),
        ("tt0082971", "Los cazadores del arca perdida", 1981), ("tt0095327", "La tumba de las luciérnagas", 1988), ("tt0056172", "Lawrence de Arabia", 1962), ("tt0053125", "Intriga internacional", 1959),
    ]

    /// Real-Debrid de mentira (`-demo-rd`): `GET /rest/1.0/user` con la cuenta que se pidió.
    static func realDebridDemo(_ url: URL) -> HTTPResponse? {
        // D4: canjear puntos (`-demo-rd-points`): contesta la demo, nada sale a Real-Debrid.
        if url.host == "api.real-debrid.com", url.path.hasSuffix("/settings/convertPoints"), Demo.realDebrid != nil {
            return HTTPResponse(status: Demo.rdPoints >= 1000 ? 204 : 503, data: Data())
        }
        guard url.host == "api.real-debrid.com", url.path.hasSuffix("/user"), let state = Demo.realDebrid else { return nil }
        let days: Double = switch state { case "soon": 3; case "expired": -2; case "free": -400; default: Double(state) ?? 143 }
        // `-demo-rd unreachable`: hay clave, pero Real-Debrid no contesta (para ver «No pude ver tu cuenta»).
        guard state != "unreachable" else { return HTTPResponse(status: 503, data: Data()) }
        guard state != "invalid", state != "revoked" else { return HTTPResponse(status: 401, data: JSON.object(["error": "bad_token", "error_code": 8]).serialized()) }
        let expires = ISO8601DateFormatter().string(from: Date().addingTimeInterval(days * 86_400))
        let premium = state == "free" || days < 0 ? 0 : Int(days * 86_400)
        let user: JSON = ["id": 1, "username": "demo", "type": premium > 0 ? "premium" : "free", "premium": .int(premium), "expiration": .string(expires),
                          "points": .int(Demo.rdPoints)]
        return HTTPResponse(status: 200, data: user.serialized())
    }

    /// Los nombres de lo que hay en tus listas de mentira, y cuáles son series.
    static let demoTitles = ["tt7366338": "Chernobyl", "tt0068646": "The Godfather", "tt0111161": "The Shawshank Redemption", "tt0386676": "The Office",
                             "tt0108778": "Friends", "tt1591095": "Insidious", "tt15239678": "Dune: Part Two"]
    static let demoShows: Set<String> = ["tt7366338", "tt0386676", "tt0108778"]

    /// Los géneros y la calificación de Trakt de lo que hay en la watchlist de mentira.
    static let watchlistFacts: [String: (genres: [String], rating: Double)] = [
        "tt11280740": (["drama", "science-fiction"], 8.6), "tt15239678": (["science-fiction", "adventure"], 8.3), "tt0903747": (["drama", "crime"], 9.2),
        "tt0386676": (["comedy"], 8.6), "tt0816692": (["science-fiction", "drama"], 8.6), "tt1160419": (["science-fiction", "adventure"], 7.9),
        "tt14452776": (["comedy", "drama"], 8.4), "tt1375666": (["science-fiction", "action"], 8.4), "tt7366338": (["drama", "history"], 9.0),
        "tt5753856": (["science-fiction", "mystery"], 8.7), "tt0068646": (["crime", "drama"], 9.2),
    ]

    /// Trakt de mentira para «Guardar en…»: la watchlist, tus listas (tardan ~1,5 s, como la red) y lo que escribes en ellas.
    /// Una lista tuya de mentira: nombre, cuándo se creó y cambió (horas atrás), qué tiene, quién la ve y el orden a mano (G4-A:
    /// lo que no está en `rank` va después, por IMDb).
    struct DemoTraktList {
        var id: Int; var name: String; var created: Double; var updated: Double; var items: Set<String>
        var privacy = "private"; var rank: [String] = []
        var ordered: [String] { items.sorted { a, b in (rank.firstIndex(of: a) ?? .max, a) < (rank.firstIndex(of: b) ?? .max, b) } }
    }

    func traktDemo(_ request: HTTPRequest) async -> HTTPResponse? {
        let path = request.url.path, post = request.method == "POST"
        // `-demo-empty`: todo lo tuyo de Trakt, vacío (lo que se lee; lo que mandas se contesta como siempre).
        let lists = ["/sync/watchlist", "/sync/history", "/sync/watched", "/sync/playback", "/sync/ratings", "/users/me/lists", "/users/me/history", "/users/me/watched", "/users/me/watchlist"]
        if Demo.empty, !post, lists.contains(where: { path.hasPrefix($0) }) {
            return HTTPResponse(status: 200, data: JSON.array([]).serialized())
        }
        if let found = historyDemo(request) { return found }   // historial, VIP, notas y temporadas (O3-B)
        let body = request.body.flatMap(JSON.parse)
        func iso(_ hoursAgo: Double) -> JSON { .string(LibraryRules.iso(Date().timeIntervalSince1970 - hoursAgo * 3600)) }
        func imdbs(_ body: JSON?) -> [String] { ((body?["movies"]?.array ?? []) + (body?["shows"]?.array ?? [])).compactMap { $0["ids"]?["imdb"]?.string } }
        func json(_ value: JSON, status: Int = 200) -> HTTPResponse { HTTPResponse(status: status, data: value.serialized()) }
        if path == "/users/me/lists", !post {
            _ = await Task.nap(for: .milliseconds(1500))   // ds-exception: demora de red simulada (solo modo demo), para ver «Guardar en…» cargando
            return lock.withLock {
                json(.array(traktLists.map { l in
                    ["name": .string(l.name), "ids": ["trakt": .int(l.id), "slug": .string(l.name.lowercased())], "privacy": .string(l.privacy),
                     "item_count": .int(l.items.count), "created_at": iso(l.created), "updated_at": iso(l.updated)]
                }))
            }
        }
        if path == "/users/me/lists", post {
            return lock.withLock {
                let name = body?["name"]?.string ?? "Lista"
                traktLists.append(.init(id: nextTraktList, name: name, created: 0, updated: 0, items: []))
                defer { nextTraktList += 1 }
                return json(["name": .string(name), "ids": ["trakt": .int(nextTraktList)], "created_at": iso(0), "updated_at": iso(0)], status: 201)
            }
        }
        let parts = path.split(separator: "/").map(String.init)   // users · me · lists · {id} · items [· remove | reorder]
        // El renglón de cada título (lo que pide «ordenar a mano»): sale del número de su IMDb.
        func row(_ imdb: String) -> Int { Int(imdb.dropFirst(2)) ?? 0 }
        // G4-A: cambiar nombre o quién la ve (PUT) y borrar (DELETE).
        if parts.count == 4, parts[2] == "lists", let id = Int(parts[3]), request.method == "PUT" || request.method == "DELETE" {
            return lock.withLock {
                guard let i = traktLists.firstIndex(where: { $0.id == id }) else { return json([:], status: 404) }
                if request.method == "DELETE" { traktLists.remove(at: i); return json([:], status: 204) }
                if let name = body?["name"]?.string { traktLists[i].name = name }
                if let privacy = body?["privacy"]?.string { traktLists[i].privacy = privacy }
                return json(["name": .string(traktLists[i].name), "ids": ["trakt": .int(id)], "privacy": .string(traktLists[i].privacy)])
            }
        }
        if parts.count == 6, parts[2] == "lists", parts[5] == "reorder", let id = Int(parts[3]) {
            return lock.withLock {
                guard let i = traktLists.firstIndex(where: { $0.id == id }) else { return json([:], status: 404) }
                let rows = body?["rank"]?.array?.compactMap(\.intValue) ?? []
                traktLists[i].rank = rows.compactMap { r in traktLists[i].items.first { row($0) == r } }
                return json(["updated": .int(rows.count)])
            }
        }
        if path == "/sync/watchlist/reorder" {
            return lock.withLock {
                let rows = body?["rank"]?.array?.compactMap(\.intValue) ?? []
                traktWatchlist.sort { (rows.firstIndex(of: row($0.imdb)) ?? .max) < (rows.firstIndex(of: row($1.imdb)) ?? .max) }
                return json(["updated": .int(rows.count)])
            }
        }
        if parts.count >= 5, parts[2] == "lists", parts[4] == "items", let id = Int(parts[3]) {
            return lock.withLock {
                guard let i = traktLists.firstIndex(where: { $0.id == id }) else { return json([:], status: 404) }
                if post {
                    let ids = imdbs(body)
                    if parts.count == 6 { traktLists[i].items.subtract(ids) } else { traktLists[i].items.formUnion(ids) }
                    traktLists[i].updated = 0
                    return json(["added": [:]], status: 201)
                }
                // Con su nombre y su año (Biblioteca › Guardado las enseña; «Guardar en…» solo mira los IMDb).
                return json(.array(traktLists[i].ordered.map { imdb in
                    let kind = Self.demoShows.contains(imdb) ? "show" : "movie"
                    return ["id": .int(row(imdb)), "type": .string(kind), kind: ["title": .string(Self.demoTitles[imdb] ?? imdb), "year": .int(Self.demoYears[imdb] ?? 2020), "ids": ["imdb": .string(imdb), "trakt": 1]]]
                }))
            }
        }
        // Las series que viste (Ajustes › Avisos › Series que sigues) y seguir o dejar de seguir una (se acepta sin más).
        let shows = [("tt0386676", "The Office", 2), ("tt11280740", "Severance", 20), ("tt0903747", "Breaking Bad", 70),
                     ("tt14452776", "The Bear", 200), ("tt5753856", "Dark", 400), ("tt7366338", "Chernobyl", 900)]
        // Cuántos capítulos han salido y cuántos viste (Biblioteca › Guardado: «A medias» con su barra, «Vistas»).
        let episodes: [String: (aired: Int, seen: Int)] = ["tt0386676": (201, 27), "tt11280740": (19, 9), "tt0903747": (62, 62),
                                                           "tt14452776": (38, 10), "tt5753856": (26, 26), "tt7366338": (5, 5)]
        if path == "/sync/watched/shows" {
            return json(.array(shows.map { show in
                let count = episodes[show.0] ?? (1, 1)
                let seen: JSON = .array((1...max(1, count.seen)).map { ["number": .int($0)] })
                return ["last_watched_at": iso(Double(show.2)), "seasons": [["number": 1, "episodes": seen]],
                        "show": ["title": .string(show.1), "year": 2020, "aired_episodes": .int(count.aired), "ids": ["imdb": .string(show.0), "trakt": 1]]]
            }))
        }
        if path == "/sync/watched/movies" {   // Dune y El origen, vistas
            return json(.array(["tt1160419", "tt1375666"].map { ["last_watched_at": iso(100), "movie": ["ids": ["imdb": .string($0), "trakt": 1]]] }))
        }
        // Esconder una serie (SS1-A): `progress_watched` se recuerda (sale en «Escondidas»); el calendario se acepta sin más.
        if path == "/users/hidden/progress_watched", !post {
            return lock.withLock {
                json(.array(shows.filter { traktHidden.contains($0.0) }.map {
                    ["hidden_at": iso(1), "type": "show", "show": ["title": .string($0.1), "year": 2020, "ids": ["imdb": .string($0.0), "trakt": 1]]]
                }))
            }
        }
        if path.hasPrefix("/users/hidden/progress_watched"), post {
            lock.withLock { if path.hasSuffix("/remove") { traktHidden.subtract(imdbs(body)) } else { traktHidden.formUnion(imdbs(body)) } }
            return json(["added": [:]], status: 201)
        }
        if path.hasPrefix("/users/hidden/") { return json(["added": [:]], status: 201) }
        if path.hasPrefix("/sync/watchlist"), !post, Demo.savedEmpty { return json([]) }   // Guardado vacío (`-demo-saved-empty`)
        if path.hasPrefix("/sync/watchlist") {
            return lock.withLock {
                if post {
                    let ids = imdbs(body)
                    if path.hasSuffix("/remove") { traktWatchlist.removeAll { ids.contains($0.imdb) } }
                    else { for id in ids where !traktWatchlist.contains(where: { $0.imdb == id }) { traktWatchlist.insert((id, id, body?["shows"] != nil ? "show" : "movie", 0), at: 0) } }
                    return json(["added": [:]], status: 201)
                }
                return json(.array(traktWatchlist.map { w in
                    // Con géneros y calificación, como Trakt (`extended=full`): «Género» y «Calificación» del filtro tienen qué usar.
                    let facts = Self.watchlistFacts[w.imdb] ?? (["drama"], 7.5)
                    return ["id": .int(row(w.imdb)), "listed_at": iso(w.hoursAgo), "type": .string(w.kind),
                            w.kind: ["title": .string(w.title), "year": .int(Self.demoYears[w.imdb] ?? 2022), "genres": .array(facts.genres.map { .string($0) }), "rating": .double(facts.rating),
                                     "ids": ["imdb": .string(w.imdb), "trakt": 1]]]
                }))
            }
        }
        return nil
    }
}

extension DemoHTTPClient {
    /// «Porque viste…» de mentira: tu historial, las relacionadas y las sugerencias de Trakt.
    static func becauseDemo(_ path: String) -> JSON? {
        func show(_ id: String, _ title: String) -> JSON { ["title": .string(title), "year": 2020, "ids": ["imdb": .string(id), "trakt": 1]] }
        if path == "/sync/history" {
            // Vistas hace 2, 5, 9, 16 y 30 días (para «la viste hace…»).
            let days = [2, 5, 9, 16, 30]
            return .array(becauseShows.enumerated().map { i, s in
                let at = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-Double(days[i % days.count]) * 86_400))
                return ["type": "episode", "show": show(s.0, s.1), "watched_at": .string(at)]
            })
        }
        if path.hasPrefix("/shows/"), path.hasSuffix("/related"), let found = becauseShows.first(where: { path.contains($0.0) }) {
            return .array(found.2.map { show($0.0, $0.1) })
        }
        if path == "/recommendations/shows" { return .array(becauseShows.flatMap { $0.2 }.prefix(8).map { show($0.0, $0.1) }) }   // «Sugerencias para ti»
        if path == "/recommendations/movies" { return .array([("tt1375666", "Inception"), ("tt0816692", "Interstellar"), ("tt6751668", "Parasite")].map { show($0.0, $0.1) }) }
        return nil
    }
}
