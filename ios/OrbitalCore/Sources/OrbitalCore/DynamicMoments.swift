import Foundation

/// Una película de TMDB para armar un momento (discover, créditos, colecciones, recomendaciones): `movie_rows` de la TV.
public struct MomentRow: Equatable, Sendable {
    public var tmdbID: Int, title: String, year: Int, poster: String?, backdrop: String?, votes: Int

    /// Sin repetir y sin las que no tienen nombre ni año.
    public static func rows(_ raw: [JSON]) -> [MomentRow] {
        var seen = Set<Int>(), out: [MomentRow] = []
        for r in raw {
            guard let id = r["id"]?.intValue, !seen.contains(id) else { continue }
            let title = (r["title"]?.string ?? "").trimmingCharacters(in: .whitespaces)
            guard !title.isEmpty, let date = r["release_date"]?.string, date.count >= 4, let year = Int(date.prefix(4)) else { continue }
            seen.insert(id)
            out.append(MomentRow(tmdbID: id, title: title, year: year, poster: Tmdb.image(r["poster_path"], size: "w342"),
                                 backdrop: Tmdb.image(r["backdrop_path"], size: "original"), votes: r["vote_count"]?.intValue ?? 0))
        }
        return out
    }
}

/// Lo que viste según Trakt, para los momentos: `watched_movies_full` de la TV.
public struct MomentWatched: Codable, Equatable, Sendable {
    public var imdb: String, tmdb: Int, title: String, year: Int?, genres: [String], last: Double
    public init(imdb: String, tmdb: Int, title: String, year: Int?, genres: [String], last: Double) {
        self.imdb = imdb; self.tmdb = tmdb; self.title = title; self.year = year; self.genres = genres; self.last = last
    }
}

// MARK: TMDB (las mismas consultas que `orbital/library/tmdb.py`)

extension Tmdb {
    static func today(_ now: Date = Date()) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: now)
    }

    /// Las películas de un estudio, las más votadas primero (hasta 3 páginas; ya estrenadas).
    public func companyMovies(_ companyID: Int, pages: Int = 3) async throws -> [MomentRow] {
        var rows: [JSON] = []
        for page in 1...pages {
            let data = try await get("/discover/movie", [("with_companies", String(companyID)), ("sort_by", "vote_count.desc"),
                                                         ("page", String(page)), ("vote_count.gte", "30"), ("primary_release_date.lte", Tmdb.today())])
            let found = data["results"]?.array ?? []
            rows += found
            if page >= (data["total_pages"]?.intValue ?? 1) || found.isEmpty { break }
        }
        return MomentRow.rows(rows)
    }

    /// Las más votadas de un género entre dos años (una página).
    public func genreMovies(_ genreID: Int, from first: Int, to last: Int) async throws -> [MomentRow] {
        let data = try await get("/discover/movie", [("with_genres", String(genreID)), ("sort_by", "vote_count.desc"), ("page", "1"),
                                                     ("vote_count.gte", "200"), ("primary_release_date.gte", "\(first)-01-01"),
                                                     ("primary_release_date.lte", min("\(last)-12-31", Tmdb.today()))])
        return MomentRow.rows(data["results"]?.array ?? [])
    }

    /// De una película que viste: quién la dirigió y de qué colección es.
    public func movieLinks(_ tmdbID: Int) async throws -> (directors: [(id: Int, name: String)], collection: (id: Int, name: String)?) {
        let raw = try await get("/movie/\(tmdbID)", [("append_to_response", "credits")])
        let directors: [(id: Int, name: String)] = (raw["credits"]?["crew"]?.array ?? []).compactMap { c in
            guard c["job"]?.string == "Director", let id = c["id"]?.intValue, let name = c["name"]?.nonEmptyString else { return nil }
            return (id, name.trimmingCharacters(in: .whitespaces))
        }
        let part = raw["belongs_to_collection"]
        let collection = part?["id"]?.intValue.map { (id: $0, name: (part?["name"]?.string ?? "").trimmingCharacters(in: .whitespaces)) }
        return (directors, collection)
    }

    /// Las películas que dirigió una persona (ya estrenadas).
    public func directorMovies(_ personID: Int) async throws -> [MomentRow] {
        let today = Tmdb.today()
        let crew = try await get("/person/\(personID)/movie_credits")["crew"]?.array ?? []
        return MomentRow.rows(crew.filter { $0["job"]?.string == "Director" && ($0["release_date"]?.nonEmptyString ?? "9999") <= today })
    }

    /// Las películas de una colección (ya estrenadas), con su arte.
    public func collectionMovies(_ id: Int) async throws -> [MomentRow] {
        let today = Tmdb.today()
        let parts = try await get("/collection/\(id)")["parts"]?.array ?? []
        return MomentRow.rows(parts.filter { ($0["release_date"]?.nonEmptyString ?? "9999") <= today })
    }

    /// Lo que TMDB recomienda para quien vio esa película (una página).
    public func recommendedMovies(_ tmdbID: Int) async throws -> [MomentRow] {
        MomentRow.rows(try await get("/movie/\(tmdbID)/recommendations", [("page", "1")])["results"]?.array ?? [])
    }

    /// El IMDb de una película de TMDB.
    public func imdbOfMovie(_ tmdbID: Int) async throws -> String? {
        try await get("/movie/\(tmdbID)/external_ids")["imdb_id"]?.nonEmptyString
    }
}

extension Trakt {
    /// Las películas que viste, en una sola llamada (con sus géneros), lo último primero.
    public func watchedMoviesFull() async throws -> [MomentWatched] {
        let rows = try await get("/sync/watched/movies", [("extended", "full")])?.array ?? []
        let found: [MomentWatched] = rows.compactMap { row in
            let movie = row["movie"]
            guard let imdb = movie?["ids"]?["imdb"]?.string, imdb.hasPrefix("tt"), let tmdb = movie?["ids"]?["tmdb"]?.intValue,
                  let at = row["last_watched_at"]?.string.flatMap(TraktParsing.date) else { return nil }
            return MomentWatched(imdb: imdb, tmdb: tmdb, title: (movie?["title"]?.string ?? "").trimmingCharacters(in: .whitespaces),
                                 year: movie?["year"]?.intValue, genres: (movie?["genres"]?.array ?? []).compactMap(\.string),
                                 last: at.timeIntervalSince1970)
        }
        return found.sorted { $0.last > $1.last }
    }
}

// MARK: el armado (`orbital/foryou/moments.py`)

/// De dónde salen los datos del armado: TMDB y tu Trakt. Un protocolo para poder probarlo sin red.
public protocol MomentSources: Sendable {
    var configured: Bool { get }
    func watched() async throws -> [MomentWatched]
    func company(_ id: Int) async throws -> [MomentRow]
    func links(_ tmdbID: Int) async throws -> (directors: [(id: Int, name: String)], collection: (id: Int, name: String)?)
    func director(_ personID: Int) async throws -> [MomentRow]
    func collection(_ id: Int) async throws -> [MomentRow]
    func genre(_ id: Int, from: Int, to: Int) async throws -> [MomentRow]
    func recommended(_ tmdbID: Int) async throws -> [MomentRow]
    func imdb(_ tmdbID: Int) async throws -> String?
}

/// TMDB y Trakt de verdad.
public struct LiveMomentSources: MomentSources {
    let tmdb: Tmdb, trakt: Trakt?
    public init(tmdb: Tmdb, trakt: Trakt?) { self.tmdb = tmdb; self.trakt = trakt }
    public var configured: Bool { tmdb.configured }
    public func watched() async throws -> [MomentWatched] { try await trakt?.watchedMoviesFull() ?? [] }
    public func company(_ id: Int) async throws -> [MomentRow] { try await tmdb.companyMovies(id) }
    public func links(_ id: Int) async throws -> (directors: [(id: Int, name: String)], collection: (id: Int, name: String)?) { try await tmdb.movieLinks(id) }
    public func director(_ id: Int) async throws -> [MomentRow] { try await tmdb.directorMovies(id) }
    public func collection(_ id: Int) async throws -> [MomentRow] { try await tmdb.collectionMovies(id) }
    public func genre(_ id: Int, from: Int, to: Int) async throws -> [MomentRow] { try await tmdb.genreMovies(id, from: from, to: to) }
    public func recommended(_ id: Int) async throws -> [MomentRow] { try await tmdb.recommendedMovies(id) }
    public func imdb(_ id: Int) async throws -> String? { try await tmdb.imdbOfMovie(id) }
}

/// Los momentos que arma el iPhone sin TV (Fernando, 7 dic 2026, 2A), como `moments.py` de la TV: estudio × década,
/// colecciones de tu historial que no son una saga a medias, el género × década que más ves y «Hace N años, por estas fechas».
/// El de director ya lo arma `HomeMoments` (`director`). Se guardan 24 h (`ttl`), servidos aunque estén vencidos.
public enum DynamicMoments {
    public static let key = "moments:v1"
    public static let ttl: TimeInterval = 24 * 3600
    static let top = 16, linksRecent = 150, genresTop = 5, genreMin = 3, agoWindow = 7, agoMax = 3, classicAge = 20
    /// (id de TMDB, nombre, desde qué década). Walt Disney Animation Studios es el 6125.
    public static let studios: [(id: Int, name: String, first: Int)] = [
        (6125, "Disney", 1930), (3, "Pixar", 1990), (10342, "Studio Ghibli", 1980), (521, "DreamWorks", 1990), (56, "Amblin", 1980), (41077, "A24", 2010),
    ]
    /// Los géneros de Trakt con su slug de `Tmdb.genres`.
    public static let traktGenres: [String: String] = [
        "action": "accion", "adventure": "aventura", "animation": "animacion", "comedy": "comedia", "crime": "crimen",
        "documentary": "documental", "drama": "drama", "family": "familia", "fantasy": "fantasia", "horror": "terror",
        "mystery": "misterio", "romance": "romance", "science-fiction": "ciencia-ficcion", "thriller": "suspenso",
    ]

    /// Lo guardado: los momentos y cuándo se armaron.
    public struct Saved: Codable, Sendable { public var at: Double; public var moments: [BuiltMoment] }

    // MARK: nombres (puros)

    public static func span(_ years: [Int]) -> String {
        guard let a = years.min(), let b = years.max() else { return "" }
        return a == b ? String(a) : "\(a)–\(b)"
    }

    /// «James Bond - Colección», «Colección Harry Potter», «Toy Story: colección» → «James Bond», «Harry Potter», «Toy Story».
    public static func collectionName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        var clean = trimmed.replacingOccurrences(of: #"(?i)\s*[-:–(]?\s*(colecci[oó]n|collection)\)?\s*$"#, with: "", options: .regularExpression)
        clean = clean.replacingOccurrences(of: #"(?i)^colecci[oó]n\s*(de\s+)?"#, with: "", options: .regularExpression)
        clean = clean.trimmingCharacters(in: CharacterSet(charactersIn: " -:–"))
        return clean.isEmpty ? trimmed : clean
    }

    public static func studioNames(_ studio: String, decade: Int, thisYear: Int) -> (eyebrow: String, title: String) {
        ("Una década", decade + 9 <= thisYear - classicAge ? "Los clásicos de \(studio)" : "Lo mejor de \(studio)")
    }

    // MARK: armar (con red)

    struct Raw { var id: String, eyebrow: String, title: String, rows: [MomentRow] }

    /// Los posibles. Una parte que falla no tumba a las otras.
    public static func build(_ src: MomentSources, now: Date = Date(), calendar: Calendar = .current) async -> [BuiltMoment] {
        guard src.configured else { return [] }
        let thisYear = calendar.component(.year, from: now)
        var raw: [Raw] = []
        for s in studios {
            let rows = (try? await src.company(s.id)) ?? []
            for decade in stride(from: s.first, through: thisYear, by: 10) {
                let names = studioNames(s.name, decade: decade, thisYear: thisYear)
                raw.append(Raw(id: "studio-\(s.id)-\(decade)", eyebrow: names.eyebrow, title: names.title,
                               rows: rows.filter { (decade...decade + 9).contains($0.year) }))
            }
        }
        let history = (try? await src.watched()) ?? []
        if !history.isEmpty { raw += await fromHistory(src, history, now: now, calendar: calendar) }
        var out: [BuiltMoment] = []
        for r in raw { if let m = await resolve(src, r) { out.append(m) } }
        return out
    }

    static func fromHistory(_ src: MomentSources, _ history: [MomentWatched], now: Date, calendar: Calendar) async -> [Raw] {
        var out: [Raw] = []
        // Las colecciones de lo que viste que no son la saga del Inicio (a la que le faltan 1 o 2).
        var collections: [(Int, String)] = [], seenIDs = Set<Int>()
        for movie in history.prefix(linksRecent) {
            guard let c = (try? await src.links(movie.tmdb))?.collection, seenIDs.insert(c.id).inserted else { continue }
            collections.append((c.id, c.name))
        }
        let seenTmdb = Set(history.map(\.tmdb))
        for (cid, name) in collections {
            let rows = (try? await src.collection(cid)) ?? []
            let seen = rows.filter { seenTmdb.contains($0.tmdbID) }.count
            if [1, 2].contains(rows.count - seen) { continue }
            out.append(Raw(id: "collection-\(cid)", eyebrow: "Viste \(seen) de \(rows.count)", title: "La colección de \(collectionName(name))", rows: rows))
        }
        // El género × década que más ves (los empates, en el orden en que aparecen: `most_common` de Python).
        var count: [String: Int] = [:], order: [String] = []
        for m in history {
            guard let y = m.year else { continue }
            for g in m.genres { if let slug = traktGenres[g] {
                let k = "\(slug)|\(y / 10 * 10)"
                if count[k] == nil { order.append(k) }
                count[k, default: 0] += 1
            } }
        }
        let ranked = order.enumerated().sorted { (-(count[$0.element] ?? 0), $0.offset) < (-(count[$1.element] ?? 0), $1.offset) }.map(\.element)
        for k in ranked.prefix(genresTop) {
            guard (count[k] ?? 0) >= genreMin else { break }
            let parts = k.split(separator: "|"); let slug = String(parts[0]); let decade = Int(parts[1]) ?? 0
            guard let genre = Tmdb.genres.first(where: { $0.slug == slug }) else { continue }
            let rows = (try? await src.genre(genre.movie, from: decade, to: decade + 9)) ?? []
            out.append(Raw(id: "genre-\(genre.movie)-\(decade)", eyebrow: "Lo que más ves", title: genre.title, rows: rows))
        }
        // «Hace N años, por estas fechas».
        var cal = calendar; cal.timeZone = calendar.timeZone
        let today = cal.dateComponents([.year, .month, .day], from: now)
        var ago: [(Int, MomentWatched)] = []
        for m in history {
            let when = cal.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: m.last))
            guard let wy = when.year, let ty = today.year else { continue }
            let years = ty - wy
            if years < 1 || (when.month == 2 && when.day == 29) { continue }
            guard let same = cal.date(from: DateComponents(year: ty, month: when.month, day: when.day)),
                  let t = cal.date(from: today) else { continue }
            if abs(cal.dateComponents([.day], from: t, to: same).day ?? 99) <= agoWindow { ago.append((years, m)) }
        }
        for (years, m) in ago.prefix(agoMax) {
            let rows = (try? await src.recommended(m.tmdb)) ?? []
            out.append(Raw(id: "ago-\(m.tmdb)", eyebrow: "Hace \(years) \(years == 1 ? "año" : "años"), por estas fechas",
                           title: "Si te gustó \(m.title)", rows: rows))
        }
        return out
    }

    /// Los `top` más votados con póster y fondo, cada uno con su IMDb. nil si no llegan a `Motor.momentMin`.
    static func resolve(_ src: MomentSources, _ m: Raw) async -> BuiltMoment? {
        let rows = m.rows.filter { $0.poster != nil && $0.backdrop != nil }
            .enumerated().sorted { ($1.element.votes, $0.offset) < ($0.element.votes, $1.offset) }.map(\.element).prefix(top)
        guard rows.count >= Motor.momentMin else { return nil }
        var titles: [MomentTitle] = []
        for r in rows {
            guard let imdb = try? await src.imdb(r.tmdbID), imdb.hasPrefix("tt") else { continue }
            titles.append(MomentTitle(imdb: imdb, title: r.title, year: r.year, image: r.poster, hero: r.backdrop))
        }
        guard titles.count >= Motor.momentMin else { return nil }
        return BuiltMoment(id: m.id, eyebrow: m.eyebrow, title: m.title, titles: titles)
    }

    // MARK: la caché de 24 h

    public static func saved(_ store: KeyValueStore) -> Saved? {
        store.data(key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
    }

    /// Lo guardado y, si venció (o nunca se armó), lo arma de nuevo y lo guarda. Si el armado sale vacío, se queda lo de antes.
    public static func load(_ src: MomentSources, store: KeyValueStore, now: Date = Date()) async -> [BuiltMoment] {
        let old = saved(store)
        if let old, now.timeIntervalSince1970 - old.at < ttl { return old.moments }
        let fresh = await build(src, now: now)
        if fresh.isEmpty, let old { return old.moments }
        store.set(key, data: try? JSONEncoder().encode(Saved(at: now.timeIntervalSince1970, moments: fresh)))
        return fresh
    }

    /// Los del turno que alcanzan, con sus títulos (`turn_moments` de la TV): {id: (eyebrow, título, títulos)}.
    public static func turnMoments(_ built: [BuiltMoment], watched: Set<String>, turn: Int, fatigue: [String: Int],
                                   away: Set<String> = []) -> [BuiltMoment] {
        built.compactMap { m in
            guard Motor.momentFits(m.titles, watched: watched) else { return nil }
            var copy = m
            copy.titles = Motor.momentItems(m.titles, watched: watched, turn: turn, fatigue: fatigue, away: away)
            return copy
        }
    }
}
