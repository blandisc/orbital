import Foundation
import OrbitalAddons

/// Lo que dice en pantalla: `userText` (UserText.swift).
public enum CinemetaError: Error, Sendable {
    case network(String), unexpected, notFound
}

public struct Episode: Sendable, Equatable, Identifiable {
    public var id: String
    public var episode: Int
    public var title: String
    public var thumbnail: String?
    public var overview: String
    public var released: String?
    /// `false` si no trae nombre propio («Episodio 5»): la interfaz puede mostrarlo en su idioma.
    public var hasTitle: Bool
    /// El idioma del nombre y de la sinopsis cuando no son el de la app («en»: no había traducción); nil si están en el tuyo.
    public var titleLanguage: String?
    public var overviewLanguage: String?
    public init(id: String, episode: Int, title: String, thumbnail: String?, overview: String, released: String?, hasTitle: Bool,
                titleLanguage: String? = nil, overviewLanguage: String? = nil) {
        self.id = id; self.episode = episode; self.title = title; self.thumbnail = thumbnail; self.overview = overview; self.released = released; self.hasTitle = hasTitle
        self.titleLanguage = titleLanguage; self.overviewLanguage = overviewLanguage
    }
}

public struct Season: Sendable, Equatable, Identifiable {
    public var season: Int
    public var episodes: [Episode]
    public var id: Int { season }
    public var isSpecials: Bool { season == 0 }
}

public struct MetaInfo: Sendable, Equatable {
    public var year: String
    public var rating: String
    public var genres: [String]
    public var description: String
    public var logo: String?
    public var runtime: String
    public init(year: String, rating: String, genres: [String], description: String, logo: String?, runtime: String) {
        self.year = year; self.rating = rating; self.genres = genres; self.description = description; self.logo = logo; self.runtime = runtime
    }
}

public struct Credits: Sendable, Equatable {
    public var cast: [String], directors: [String], writers: [String]
    public var released: String, awards: String, country: String
    public init(cast: [String], directors: [String], writers: [String], released: String, awards: String, country: String) {
        self.cast = cast; self.directors = directors; self.writers = writers; self.released = released; self.awards = awards; self.country = country
    }
}

public struct SearchResult: Sendable, Equatable, Identifiable {
    public var kind: String      // movie | series
    public var metaID: String
    public var title: String
    public var poster: String?
    public var year: String
    public var id: String { "\(kind):\(metaID)" }
    public init(kind: String, metaID: String, title: String, poster: String?, year: String) {
        self.kind = kind; self.metaID = metaID; self.title = title; self.poster = poster; self.year = year
    }
}

/// Cinemeta: el catálogo público de Stremio (no necesita cuenta). La ficha original siempre viene de aquí,
/// en inglés; el idioma de la interfaz se aplica aparte (`Localizer`) y lo que se guarda en Stremio usa
/// SIEMPRE el nombre original.
public actor Cinemeta {
    public static let base = URL(string: "https://v3-cinemeta.strem.io")!
    public static let manifestURL = "https://v3-cinemeta.strem.io/manifest.json"
    static let cacheSeconds: TimeInterval = 6 * 3600
    static let cacheMax = 400

    private let http: HTTPClient
    /// Solo para Cinemeta mismo (sin claves en sus direcciones): guarda en disco lo que Cinemeta deja guardar (un día), así una
    /// búsqueda ya hecha sale al instante aunque cierres la app. Los complementos siguen por `http`, sin disco.
    private let cached: HTTPClient?
    private let root: URL
    private let registry: AddonRegistry?
    private let clock: @Sendable () -> Date
    private var cache: [URL: (expires: Date, json: JSON)] = [:]
    /// Lo que ya se está pidiendo: dos pantallas que piden lo mismo a la vez comparten la petición.
    private var inflight: [URL: Task<JSON, Error>] = [:]
    /// Carpeta donde se guardan los catálogos grandes (stale-while-revalidate): se enseña lo guardado al instante
    /// y, si tiene más de `cacheSeconds`, se revalida en segundo plano. nil = sin disco (pruebas).
    private let disk: URL?

    public init(http: HTTPClient, cached: HTTPClient? = nil, base: URL = Cinemeta.base, registry: AddonRegistry? = nil,
                disk: URL? = nil, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.http = http; self.cached = cached; self.root = base; self.registry = registry; self.disk = disk; self.clock = clock
    }

    /// Cuánto se espera una búsqueda (el doble como plazo total): Cinemeta a veces se cuelga con una búsqueda nueva, y
    /// antes eso dejaba la pantalla en blanco hasta 20 s por intento. Lo demás (fichas, catálogos) espera lo de siempre.
    public static let searchTimeout: TimeInterval = 4

    /// Cada cuánto se vuelve a saludar a Cinemeta mientras Buscar está a la vista: la conexión sigue abierta aunque escribas un
    /// rato después (Fer, 13 dic 2026: los pósters de una búsqueda en «no más de 10 % del tiempo»). Un HEAD sin cuerpo.
    public static let keepAlive: Duration = .seconds(25)

    /// Abre la conexión con Cinemeta antes de la primera búsqueda (DNS y TLS ya hechos al escribir la primera letra).
    public func warmUp() async {
        _ = try? await (cached ?? http).send(HTTPRequest(url: root.appendingPathComponent("manifest.json"), method: "HEAD", timeout: 5))
    }

    private func get(_ url: URL, timeout: TimeInterval = 10, persist: Bool = false) async throws -> JSON {
        let now = clock()
        if let hit = cache[url], now < hit.expires { return hit.json }
        if persist, let saved = readDisk(url) {
            let fresh = (0..<Self.cacheSeconds).contains(now.timeIntervalSince(saved.date))
            // Viejo: se enseña igual y se revalida aparte (un minuto en memoria para no relanzarlo en cada llamada).
            remember(url, saved.json, expires: fresh ? saved.date.addingTimeInterval(Self.cacheSeconds) : now.addingTimeInterval(60))
            if !fresh { Task { _ = try? await self.fetch(url, timeout: timeout, persist: true) } }
            return saved.json
        }
        return try await fetch(url, timeout: timeout, persist: persist)
    }

    private func fetch(_ url: URL, timeout: TimeInterval, persist: Bool) async throws -> JSON {
        if let running = inflight[url] { return try await running.value }
        let client = url.host == root.host ? (cached ?? http) : http
        let task = Task<JSON, Error> {
            let json: JSON?
            do { json = try await client.getJSON(url, timeout: timeout) } catch { throw CinemetaError.network("\(error)") }
            guard let json, json.object != nil else { throw CinemetaError.unexpected }
            return json
        }
        inflight[url] = task
        defer { inflight[url] = nil }
        let json = try await task.value
        remember(url, json, expires: clock().addingTimeInterval(Self.cacheSeconds))
        if persist { writeDisk(url, json) }
        return json
    }

    private func remember(_ url: URL, _ json: JSON, expires: Date) {
        let now = clock()
        if cache[url] == nil, cache.count >= Self.cacheMax {  // la caché no crece sin tope
            for key in cache.filter({ now >= $0.value.expires }).keys { cache[key] = nil }
            if cache.count >= Self.cacheMax { for key in cache.sorted(by: { $0.value.expires < $1.value.expires }).prefix(Self.cacheMax / 4).map(\.key) { cache[key] = nil } }
        }
        cache[url] = (expires, json)
    }

    private func diskFile(_ url: URL) -> URL? {
        guard let disk else { return nil }
        let name = url.path.split(separator: "/").joined(separator: "_").replacingOccurrences(of: ":", with: "-")
        return disk.appendingPathComponent(name)
    }

    private func readDisk(_ url: URL) -> (date: Date, json: JSON)? {
        guard let file = diskFile(url), let data = try? Data(contentsOf: file), let json = JSON.parse(data), json.object != nil,
              let date = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date else { return nil }
        return (date, json)
    }

    private func writeDisk(_ url: URL, _ json: JSON) {
        guard let disk, let file = diskFile(url) else { return }
        try? FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
        try? json.serialized().write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.modificationDate: clock()], ofItemAtPath: file.path)
    }

    private func url(_ path: String, base: String? = nil) -> URL? { URL(string: (base ?? root.absoluteString) + path) }

    /// Lo más popular (`top`), o lo más popular de un género de Cinemeta («Action», «Sci-Fi»: los nombres en inglés).
    public func catalog(_ kind: String, genre: String? = nil) async throws -> [JSON] {
        let path = genre.map { "/catalog/\(kind)/top/genre=\(uriComponent($0)).json" } ?? "/catalog/\(kind)/top.json"
        guard let url = url(path) else { throw CinemetaError.unexpected }
        return CinemetaParsing.usable(try await get(url, persist: genre == nil)["metas"]?.array)
    }

    /// Búsqueda tolerante a errores («ofice» encuentra The Office); 2-3 letras suelen bastar.
    public func search(_ kind: String, query: String) async throws -> [JSON] {
        let q = uriComponent(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let url = url("/catalog/\(kind)/top/search=\(q).json") else { throw CinemetaError.unexpected }
        return CinemetaParsing.usable(try await get(url, timeout: Self.searchTimeout)["metas"]?.array)
    }

    /// Películas y series juntas, alternando tipos.
    /// `fame`: qué tan conocida es cada una (id → fama), para ordenar como Buscar (parecido × fama); nil, el orden de Cinemeta.
    public func searchAll(_ query: String, limit: Int = 18,
                          fame: (@Sendable ([(kind: String, id: String)]) async -> [String: Double])? = nil) async throws -> [SearchResult] {
        // Si falla solo un tipo, lo del otro se ve (30 nov 2026: «Agregar a…» decía «Sin conexión» con las películas a la mano).
        func attempt(_ kind: String) async -> Result<[JSON], Error> {
            do { return .success(try await search(kind, query: query)) } catch { return .failure(error) }
        }
        async let movies = attempt("movie")
        async let series = attempt("series")
        let (m, s) = await (movies, series)
        if case .failure(let error) = m, case .failure = s { throw error }
        let movieList = (try? m.get()) ?? [], seriesList = (try? s.get()) ?? []
        let known = await fame?(CinemetaParsing.fameCandidates(movies: movieList, series: seriesList)) ?? [:]
        return CinemetaParsing.searchResults(query: query, movies: movieList, series: seriesList, limit: limit, fame: known)
    }

    /// De dónde pedir la ficha, en orden (nil = Cinemeta). Un id de IMDb, primero Cinemeta; otro (kitsu:…),
    /// primero los complementos que saben de él.
    func metaSources(kind: String, metaID: String) async -> [String?] {
        let others = ((try? await registry?.addons()) ?? []).filter { $0.handles("meta", kind: kind, itemID: metaID) && $0.base != root.absoluteString }.map(\.base)
        return metaID.hasPrefix("tt") ? [nil] + others : others + [nil]
    }

    /// La ficha ORIGINAL (sin traducir).
    /// `persist`: la de Cinemeta también se guarda en disco (stale-while-revalidate), para fichas grandes que se piden al abrir.
    public func meta(kind: String, id: String, persist: Bool = false) async throws -> JSON {
        let path = "/meta/\(uriComponent(kind))/\(uriComponent(id, safe: ":")).json"
        var failure: Error = CinemetaError.notFound
        // Un id de IMDb va primero a Cinemeta: se pide ya, sin esperar a saber los complementos (que solo hacen falta si falla).
        let cinemetaFirst = id.hasPrefix("tt")
        for pass in 0..<2 {
            let sources: [String?] = pass == 0 ? (cinemetaFirst ? [nil] : [])
                : await metaSources(kind: kind, metaID: id).dropFirst(cinemetaFirst ? 1 : 0).map { $0 }
            for source in sources {
                guard let url = url(path, base: source) else { continue }
                do {
                    if let meta = try await get(url, persist: persist && source == nil)["meta"], meta.object != nil { return meta }
                } catch { failure = error }
            }
        }
        throw failure
    }
}

/// Las partes de Cinemeta que no necesitan red (se prueban con las respuestas guardadas de Python).
public enum CinemetaParsing {
    /// «Episode 3», «Episodio 3», «Ep. 3», «TBA», «TBD»: lo que pone Cinemeta cuando todavía no hay nombre.
    public static func isPlaceholderEpisodeName(_ name: String) -> Bool {
        let n = name.trimmingCharacters(in: .whitespaces)
        return n.range(of: #"^(episode|episodio|ep\.?|capítulo|chapter)\s*\d+$"#, options: [.regularExpression, .caseInsensitive]) != nil
            || ["tba", "tbd", "to be announced"].contains(n.lowercased())
    }

    static func list(_ value: JSON?) -> [JSON] { value?.array ?? [] }

    /// Un título con id y nombre de texto: un nombre numérico (1917) o una lista tumbaban la biblioteca.
    public static func isUsable(_ meta: JSON) -> Bool {
        meta.object != nil && (meta["id"]?.string.map { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? false)
            && (meta["name"]?.string.map { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? false)
    }
    public static func usable(_ metas: [JSON]?) -> [JSON] { (metas ?? []).filter(isUsable) }

    public static func medium(_ url: String?) -> String? {
        guard let url, !url.isEmpty else { return nil }
        return url.replacingOccurrences(of: "/poster/small/", with: "/poster/medium/")
    }

    private static func text(_ json: JSON?) -> String {
        switch json {
        case .string(let s)?: return s
        case .int(let i)?: return String(i)
        case .double(let d)?: return String(d)
        default: return ""
        }
    }

    public static func describe(_ meta: JSON) -> MetaInfo {
        let rating = text(meta["imdbRating"]).trimmingCharacters(in: .whitespaces)
        let year = (text(meta["releaseInfo"]).isEmpty ? text(meta["year"]) : text(meta["releaseInfo"])).trimmingCharacters(in: .whitespaces)
        let genres = (meta["genres"]?.array ?? meta["genre"]?.array ?? []).compactMap(\.string)
        return MetaInfo(year: year, rating: rating == "0" ? "" : rating, genres: Array(genres.prefix(3)),
                        description: text(meta["description"]).trimmingCharacters(in: .whitespacesAndNewlines),
                        logo: meta["logo"]?.string, runtime: text(meta["runtime"]).trimmingCharacters(in: .whitespaces))
    }

    static func names(_ value: JSON?) -> [String] {
        if let s = value?.string { return s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        return (value?.array ?? []).map { text($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Reparto, dirección, guion, estreno y premios (Cinemeta los trae).
    public static func credits(_ meta: JSON) -> Credits {
        var byCategory: [String: [String]] = [:]
        for link in list(meta["links"]) {
            if let name = link["name"]?.nonEmptyString { byCategory[text(link["category"]).lowercased(), default: []].append(name) }
        }
        let cast = names(meta["cast"]).isEmpty ? byCategory["cast", default: []] : names(meta["cast"])
        let directors = names(meta["director"]).isEmpty ? byCategory["directors", default: []] : names(meta["director"])
        let writers = names(meta["writer"]).isEmpty ? byCategory["writers", default: []] : names(meta["writer"])
        return Credits(cast: Array(cast.prefix(6)), directors: Array(directors.prefix(3)), writers: Array(writers.prefix(3)),
                       released: String(text(meta["released"]).prefix(10)), awards: text(meta["awards"]).trimmingCharacters(in: .whitespaces),
                       country: text(meta["country"]).trimmingCharacters(in: .whitespaces))
    }

    /// Temporadas con sus episodios, en orden; los especiales (temporada 0) al final.
    public static func seasons(_ meta: JSON) -> [Season] {
        var bySeason: [Int: [Episode]] = [:]
        for video in list(meta["videos"]) {
            guard let season = video["season"]?.intValue, let episode = video["episode"]?.intValue, case .int = video["season"]!, case .int = video["episode"]!,
                  let id = video["id"]?.nonEmptyString else { continue }
            var named = text(video["name"]).isEmpty ? text(video["title"]) : text(video["name"])
            // Un nombre de relleno («Episode 1», «Episodio 1», «TBA»): como si no tuviera (se ve «T1 E1», no inglés suelto).
            if CinemetaParsing.isPlaceholderEpisodeName(named) { named = "" }
            let overview = text(video["overview"]).isEmpty ? text(video["description"]) : text(video["overview"])
            bySeason[season, default: []].append(Episode(
                id: id, episode: episode, title: named.isEmpty ? "Episodio \(episode)" : named, thumbnail: video["thumbnail"]?.nonEmptyString,
                overview: overview.trimmingCharacters(in: .whitespacesAndNewlines), released: video["released"]?.nonEmptyString, hasTitle: !named.isEmpty,
                titleLanguage: named.isEmpty ? nil : video[Localizer.nameLanguageKey]?.nonEmptyString,
                overviewLanguage: video[Localizer.overviewLanguageKey]?.nonEmptyString))
        }
        let order = bySeason.keys.sorted { ($0 == 0 ? 1 : 0, $0) < ($1 == 0 ? 1 : 0, $1) }
        return order.map { Season(season: $0, episodes: bySeason[$0]!.sorted { $0.episode < $1.episode }) }
    }

    /// El episodio que sigue a `videoID` (pasa de temporada; los especiales no cuentan). Uno que aún no se emite no cuenta
    /// (como en la consola): al terminar el último que salió, la serie no se queda en Seguir viendo con uno que no existe.
    public static func nextEpisode(_ meta: JSON, after videoID: String, now: Double = Date().timeIntervalSince1970,
                                   calendar: Calendar = .current) -> String? {
        let episodes = seasons(meta).filter { $0.season != 0 }.flatMap(\.episodes)
        guard let i = episodes.firstIndex(where: { $0.id == videoID }), i + 1 < episodes.count,
              aired(episodes[i + 1].released, now: now, calendar: calendar) else { return nil }
        return episodes[i + 1].id
    }

    /// ¿Ya salió? Sin fecha (o con una rara) se da por emitido. Cinemeta suele dar solo el día (medianoche UTC): cuenta desde
    /// que empieza ese día en tu calendario. Con hora de verdad, desde esa hora. Antes había medio día de margen y «Nuevo» salía
    /// en Seguir viendo hasta 12 horas antes del estreno, con un episodio sin fuentes (revisión del 28 nov 2026).
    public static func aired(_ released: String?, now: Double = Date().timeIntervalSince1970, calendar: Calendar = .current) -> Bool {
        guard let released, let when = airsAt(released, calendar: calendar) else { return true }
        return when <= now
    }

    /// Desde cuándo cuenta como salido: con solo el día, desde que empieza ese día en tu calendario; con hora, esa hora.
    static func airsAt(_ released: String, calendar: Calendar = .current) -> Double? {
        guard let when = LibraryRules.epoch(JSON.string(released)) else { return nil }
        let dayOnly = released.count <= 10 || released.dropFirst(11).hasPrefix("00:00:00")
        if dayOnly, let day = ISODates.localDay(released, calendar: calendar) { return calendar.startOfDay(for: day).timeIntervalSince1970 }
        return when
    }

    /// Ibas al día: terminaste `videoID` y el siguiente aún no salía. Si ya salió (después de `since`, cuando lo terminaste),
    /// su id y su fecha; si no, nil. Así la serie vuelve sola a Seguir viendo con su episodio nuevo. La fecha cuenta igual que
    /// en `aired`: antes, terminar uno la noche antes del estreno (después de las 18 h en México, ya otro día en UTC) dejaba la
    /// serie fuera para siempre (revisión del 30 nov 2026).
    public static func newEpisode(_ meta: JSON, after videoID: String, since: Double,
                                  now: Double = Date().timeIntervalSince1970, calendar: Calendar = .current) -> (id: String, released: Double)? {
        guard let next = nextEpisode(meta, after: videoID, now: now, calendar: calendar),
              let episode = seasons(meta).flatMap(\.episodes).first(where: { $0.id == next }),
              let when = episode.released.flatMap({ airsAt($0, calendar: calendar) }), when > since else { return nil }
        return (next, when)
    }

    /// «the office» → «office»: el artículo no le quita lo exacto (como `_without_article` de la consola). Con «office», una
    /// serie nueva llamada «Office» subía sola y The Office quedaba atrás.
    static func withoutArticle(_ name: String) -> String {
        for article in ["the ", "el ", "la ", "los ", "las "] where name.hasPrefix(article) { return String(name.dropFirst(article.count)) }
        return name
    }

    /// Para comparar nombres: sin acentos, mayúsculas ni signos, y sin el artículo («Amélie» = «amelie», «WALL·E» = «wall-e»;
    /// 30 nov 2026: «amelie» dejaba Amélie como cualquier otra). Igual que `_plain` de la consola.
    public static func plain(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        let spaced = String(folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " })
        return withoutArticle(spaced.split(separator: " ").joined(separator: " "))
    }

    /// Las coincidencias exactas de tipos distintos («matrix»: la película The Matrix y la serie Matrix de 1993), como
    /// `(tipo, id)`. Con dos o más, la búsqueda pide su ficha para saber cuál es la más conocida (S1-A, 16 nov 2026).
    public static func exactTies(query: String, movies: [JSON], series: [JSON]) -> [(kind: String, id: String)] {
        let q = plain(query)
        let exact: (String, [JSON]) -> [(kind: String, id: String)] = { kind, metas in
            metas.filter { plain($0["name"]?.string ?? "") == q }
                .compactMap { meta in meta["id"]?.string.map { (kind, $0) } }
        }
        let movie = exact("movie", movies), show = exact("series", series)
        return movie.isEmpty || show.isEmpty ? [] : movie + show
    }

    /// Qué tan vista es, según su ficha de Cinemeta (`popularity`; si no, la de Stremio en `popularities`).
    public static func popularity(_ meta: JSON) -> Double? {
        meta["popularity"]?.doubleValue ?? meta["popularities"]?["stremio"]?.doubleValue
    }

    /// Qué tan conocida es para ordenar la búsqueda: la media geométrica de las tres popularidades de la ficha (TMDB, Trakt
    /// entre 3, Stremio por 25, a la misma escala) por la calificación de IMDb arriba de 4. Ninguna sola sirve: Trakt y TMDB
    /// miden lo de moda («shrek» daba Shrek Forever After) y Stremio y TMDB ponían la serie The Avengers de 1961 al nivel de
    /// la película. Medido con `scripts/medir_busqueda.py relevancia` (Fernando, 26 nov 2026). La misma cuenta en la TV.
    public static func fame(_ meta: JSON) -> Double? {
        let p = meta["popularities"]
        let values = [("moviedb", 1.0), ("trakt", 1.0 / 3), ("stremio", 25.0)].compactMap { key, scale in
            p?[key]?.doubleValue.flatMap { $0 > 0 ? $0 * scale : nil }
        }
        guard !values.isEmpty else { return nil }
        let rating = meta["imdbRating"]?.string.flatMap(Double.init) ?? meta["imdbRating"]?.doubleValue ?? 0
        return exp(values.map(log).reduce(0, +) / Double(values.count)) * max(rating - 4, 0.5)
    }

    /// Las primeras de cada tipo, de las que se pide qué tan conocidas son (en paralelo y con tope).
    public static let fameCandidates = 10
    public static func fameCandidates(movies: [JSON], series: [JSON]) -> [(kind: String, id: String)] {
        let pick: (String, [JSON]) -> [(kind: String, id: String)] = { kind, metas in
            metas.prefix(fameCandidates).compactMap { m in m["id"]?.string.map { (kind, $0) } }
        }
        return pick("movie", movies) + pick("series", series)
    }

    /// Qué tanto se parece el nombre a lo escrito: igual (sin «The») 3, empieza igual 2, trae todas las palabras 1.5, otra 1.
    public static func relevance(query: String, name: String?) -> Double {
        let q = plain(query), n = plain(name ?? "")
        if n == q { return 3 }
        if n.hasPrefix(q) { return 2 }
        let words = q.split(separator: " ")
        if !words.isEmpty, words.allSatisfy({ n.contains($0) }) { return 1.5 }
        return 1
    }

    /// Une películas y series alternando tipos y respetando el orden de Cinemeta; solo sube una coincidencia exacta. Con
    /// `fame` (id → qué tan conocida), ordena por parecido × fama.
    /// `popularity` (id → qué tan vista): entre las exactas gana la más conocida, no la serie por ir primero (S1-A).
    public static func searchResults(query: String, movies: [JSON], series: [JSON], limit: Int = 18,
                                     popularity: [String: Double] = [:], fame: [String: Double] = [:]) -> [SearchResult] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        var merged: [(String, JSON)] = []
        for i in 0..<min(series.count, movies.count) { merged.append(("series", series[i])); merged.append(("movie", movies[i])) }
        let longer = series.count > movies.count ? series : movies
        let kindLeft = series.count > movies.count ? "series" : "movie"
        merged += longer.dropFirst(min(series.count, movies.count)).map { (kindLeft, $0) }
        let isExact: ((String, JSON)) -> Bool = { plain($0.1["name"]?.string ?? "") == plain(q) }
        var exact = merged.filter(isExact)
        if !popularity.isEmpty {
            // Estable: las que no tienen dato conservan su lugar entre ellas, después de las que sí.
            exact = exact.enumerated().sorted { a, b in
                let pa = a.element.1["id"]?.string.flatMap { popularity[$0] } ?? -1
                let pb = b.element.1["id"]?.string.flatMap { popularity[$0] } ?? -1
                return pa != pb ? pa > pb : a.offset < b.offset
            }.map(\.element)
        }
        let rest = merged.filter { !isExact($0) }  // estable
        var ordered = exact + rest
        // Con qué tan conocidas son (`fame`): arriba lo que más se parece a lo escrito y más gente ve, en una sola cuenta
        // (parecido × fama). Antes, película y serie se alternaban una a una: con «avengers» la caricatura «Avengers
        // Assemble» quedaba segunda y Endgame sexta. Lo que no tiene dato, después y en el orden de siempre.
        if !fame.isEmpty {
            let score: ((String, JSON)) -> Double? = { km in
                // parecido al cuadrado y fama en logaritmo: que la fama desempate, no que aplaste al nombre
                km.1["id"]?.string.flatMap { fame[$0] }.map { pow(relevance(query: query, name: km.1["name"]?.string), 2) * log1p($0) }
            }
            let known = ordered.enumerated().compactMap { i, km in score(km).map { (i, km, $0) } }
                .sorted { $0.2 != $1.2 ? $0.2 > $1.2 : $0.0 < $1.0 }.map(\.1)
            ordered = known + ordered.filter { score($0) == nil }
        }
        // Lo que no tiene dato de fama, por parecido (estable): lo que no trae ni una palabra de lo escrito, hasta abajo.
        let firstUnknown = fame.isEmpty ? ordered.count : ordered.firstIndex { km in km.1["id"]?.string.flatMap { fame[$0] } == nil } ?? ordered.count
        let tail = ordered[firstUnknown...].enumerated().sorted { a, b in
            let ra = relevance(query: query, name: a.element.1["name"]?.string), rb = relevance(query: query, name: b.element.1["name"]?.string)
            return ra != rb ? ra > rb : a.offset < b.offset
        }.map(\.element)
        ordered = Array(ordered[..<firstUnknown]) + tail
        var seen = Set<String>(), results: [SearchResult] = []
        for (kind, meta) in ordered {
            guard let id = meta["id"]?.string, seen.insert(id).inserted else { continue }
            let info = describe(meta)
            results.append(SearchResult(kind: kind, metaID: id, title: meta["name"]?.string ?? "", poster: medium(meta["poster"]?.string), year: info.year))
            if results.count >= limit { break }
        }
        return results
    }
}
