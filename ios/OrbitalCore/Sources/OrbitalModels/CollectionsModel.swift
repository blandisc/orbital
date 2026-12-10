import Foundation
import OrbitalCore

/// Colecciones (Para ti › Listas): Mi lista de Stremio, los premios (fijos), lo más popular de cada año (con varios pósters
/// por año) y lo que ya viste (para «Ocultar lo que ya vi» en una lista abierta).
@MainActor
public final class CollectionsModel: ObservableModel {
    public let awards: [AwardCollection] = Awards.all
    /// Mi lista de Stremio (tu biblioteca), lo más reciente primero.
    public private(set) var myList: [Suggestion] = [] { didSet { if myList != oldValue { changed() } } }   // la misma lista al volver a la pestaña no redibuja
    /// Los pósters de cada año en «Por año» (hasta cuatro): ganadoras de ese año y, si faltan, lo más popular.
    /// Las cachés por llave (pósters del año, estudios y sus logos, temporadas, géneros) avisan sin comparar todo el
    /// diccionario: cada una se escribe con `put`, que mira solo su llave. Comparar todo en cada llegada, con decenas de listas
    /// cargadas, costaba 0.3 s de la primera visita a Explorar en la Mac (22 nov 2026).
    public private(set) var yearPosters: [Int: [String]] = [:] { didSet { changed() } }
    private var watchedCache: Set<String>?

    /// Viste algo: «Ocultar lo que ya vi» se vuelve a preguntar.
    public func forgetWatched() { watchedCache = nil; watchedGeneration += 1 }
    /// Cambia cada vez que lo visto cambia: una lista con «Ocultar lo que ya vi» abierto vuelve a preguntar (revisión del
    /// 28 nov 2026: lo que marcabas como vista desde su póster se quedaba en la lista).
    public private(set) var watchedGeneration = 0 { didSet { changed() } }
    /// Otra cuenta (o desconectaste Trakt): nada de la anterior se queda.
    public func resetAccount() { watchedCache = nil; myList = [] }
    /// Los estudios (Colecciones › Estudios) y lo que tiene cada uno (se pide al verlo).
    public let studios: [(id: Int, name: String)] = Tmdb.studios
    public private(set) var studioItems: [Int: [Suggestion]] = [:] { didSet { changed() } }
    /// El logo de cada estudio (TMDB), si lo tiene; se guarda en el iPhone (no cambia).
    public private(set) var studioLogos: [Int: String] = [:] { didSet { changed() } }
    public var tmdbReady: Bool { services.tmdb.configured }
    /// «Temporadas»: la de hoy primero (o la siguiente en llegar) y las demás en el orden en que llegan; lo de cada una se pide al verla.
    public var seasons: [TmdbSeason] { Tmdb.orderedSeasons(today: services.now()) }
    /// Las temporadas con los días que faltan (0: ya va), de la más cercana a la más lejana.
    public var seasonCountdown: [(season: TmdbSeason, days: Int)] { Tmdb.seasonCountdown(today: services.now()) }
    public private(set) var seasonItems: [String: [Suggestion]] = [:] { didSet { changed() } }
    /// «Lo mejor del género»: los 14 géneros y el Top de cada uno (con el año de verdad), que se pide al verlo.
    public let genres: [TmdbGenre] = Tmdb.genres
    public private(set) var genreCharts: [String: GenreChart] = [:] { didSet { changed() } }
    /// Los años de «Por año», del actual hacia atrás.
    public let years: [Int]

    private let services: Services
    private var yearItems: [String: [Suggestion]] = [:]

    public init(_ services: Services) {
        self.services = services
        let now = Calendar.current.component(.year, from: services.now())
        years = Array(stride(from: now, through: Self.firstYear, by: -1))
        super.init()
    }

    static let firstYear = 1980

    public var traktLinked: Bool { services.trakt?.linked ?? false }

    /// Mi lista (el teléfono, al día con tu watchlist de Trakt), lo último que agregaste primero.
    public func loadMyList() async {
        let listed = Dictionary(services.library.all.map { ($0.metaID, $0.listedAt ?? 0) }, uniquingKeysWith: max)
        myList = await services.watch.library().filter(\.inLibrary).sorted { (listed[$0.id] ?? 0) > (listed[$1.id] ?? 0) }.compactMap { w in
            guard w.type == "movie" || w.type == "series" else { return nil }
            var s = Suggestion(art: w.id, kind: w.type, title: w.name, year: nil, reason: .inList("Mi lista"))
            s.addedAt = listed[w.id].flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil }   // «Agregadas: más recientes»
            if let poster = w.poster, !poster.isEmpty { s.poster = poster }
            return s
        }
    }

    /// Hasta cuatro pósters de un año: primero las películas premiadas de ese año (sin consultas), luego lo más popular.
    public func loadYearPosters(_ year: Int) async {
        guard yearPosters[year] == nil else { return }
        var posters: [String] = []
        for award in awards where award.kind == "movie" {
            for w in award.winners where w.year == year && !posters.contains(String(format: ForYou.metahubPoster, w.imdb)) {
                posters.append(String(format: ForYou.metahubPoster, w.imdb))
            }
        }
        if posters.count < Self.yearCover, let trakt = services.trakt {
            // Si se cancela (la tarjeta salió de la vista) o falla, no se guarda nada: la próxima vez se vuelve a pedir (antes
            // quedaba vacía para siempre).
            guard let popular = try? await trakt.popular(kind: "movie", limit: Self.yearCover, years: String(year)), !Task.isCancelled else {
                if !posters.isEmpty, !Task.isCancelled { put(&yearPosters, year, Array(posters.prefix(Self.yearCover))) }
                return
            }
            for e in popular where posters.count < Self.yearCover {
                let poster = String(format: ForYou.metahubPoster, e.imdb)
                if !posters.contains(poster) { posters.append(poster) }
            }
        }
        put(&yearPosters, year, Array(posters.prefix(Self.yearCover)))
    }

    static let yearCover = 4

    /// Lo más popular de un estudio (una vez; luego de la caché).
    public func loadStudio(_ id: Int) async {
        guard studioItems[id] == nil, let studio = studios.first(where: { $0.id == id }) else { return }
        let found = await services.forYou.studioItems(companyID: id, name: studio.name)
        if !found.isEmpty { put(&studioItems, id, found) }
        await loadStudioLogo(id)
    }

    /// Solo el logo de un estudio (el filtro avanzado los enseña sin pedir sus películas); una vez, luego de la caché.
    /// TMDB contestó que no tiene logo: se recuerda (guardado vacío) y no se vuelve a preguntar en cada pasada (antes, cada
    /// vez que se pintaba el estudio; auditoría del 31 oct 2026). Si no contestó, sí se vuelve a intentar.
    public func loadStudioLogo(_ id: Int) async {
        guard studioLogos[id] == nil, !studiosWithoutLogo.contains(id) else { return }
        let key = "studio-logo.\(id)"
        if let saved = services.kv.data(key).flatMap({ String(data: $0, encoding: .utf8) }) {
            if saved.isEmpty { studiosWithoutLogo.insert(id) } else { put(&studioLogos, id, saved) }
        } else if services.tmdb.configured {
            let answer: String?
            do { answer = try await services.tmdb.companyLogo(id) } catch { return }   // no contestó: se intenta otra vez luego
            if let answer { put(&studioLogos, id, answer) } else { studiosWithoutLogo.insert(id) }
            services.kv.set(key, data: (answer ?? "").data(using: .utf8))
        }
    }
    private var studiosWithoutLogo = Set<Int>()

    /// Lo de una temporada (una vez; luego de la caché).
    public func loadSeason(_ slug: String) async {
        guard seasonItems[slug] == nil else { return }
        let found = await services.forYou.seasonItems(slug: slug)
        if !found.isEmpty { put(&seasonItems, slug, found) }
    }

    /// El Top de un género (una vez; luego de la caché).
    public func loadGenre(_ slug: String) async {
        guard genreCharts[slug] == nil else { return }
        if let chart = await services.forYou.genreChart(slug: slug), !chart.items.isEmpty { put(&genreCharts, slug, chart) }
    }

    /// La calificación de IMDb de cada título (de Cinemeta, 12 a la vez), para «Mejor calificadas en IMDb»; se recuerda.
    public func imdbRatings(_ ids: [(kind: String, imdb: String)]) async -> [String: Double] {
        // Una ventana de pedidos a la vez (al terminar uno entra el siguiente). Antes iban en tandas de 12 que esperaban a la
        // más lenta: una watchlist de cientos de títulos dejaba el botón de ordenar cargando minutos.
        var seen = Set<String>()
        let missing = ids.filter { imdbCache[$0.imdb] == nil && seen.insert($0.imdb).inserted }
        let cinemeta = services.cinemeta
        let found = await withTaskGroup(of: (String, Double?, [String], Bool).self) { group in
            var next = 0, out: [(String, Double?, [String], Bool)] = []
            func add() {
                guard next < missing.count, !Task.isCancelled else { return }
                let item = missing[next]
                next += 1
                group.addTask {
                    let meta = try? await cinemeta.meta(kind: item.kind, id: item.imdb)
                    let genres = (meta?["genres"]?.array ?? meta?["genre"]?.array ?? []).compactMap(\.string)
                    return (item.imdb, (meta?["imdbRating"]?.string).flatMap(Double.init) ?? meta?["imdbRating"]?.doubleValue, genres, meta != nil)
                }
            }
            for _ in 0..<Self.ratingConcurrency { add() }
            for await r in group { out.append(r); add() }
            return out
        }
        // Solo se guarda lo que Cinemeta contestó: lo que falló (o no llegó por cancelación) se vuelve a pedir la próxima vez.
        // Antes un fallo quedaba como «sin calificación» toda la sesión y el título se iba al final o desaparecía con «7 o más».
        for (id, rating, genres, answered) in found where answered {
            imdbCache[id] = rating ?? 0
            if !genres.isEmpty { genreCache[id] = genres }
        }
        return imdbCache.filter { $0.value > 0 }
    }

    /// La calificación de IMDb y los géneros de cada título (los dos salen de la misma ficha de Cinemeta): lo que filtra una
    /// colección de la repisa, cuyos títulos no traen ni uno ni otro.
    public func imdbFacts(_ ids: [(kind: String, imdb: String)]) async -> (ratings: [String: Double], genres: [String: [String]]) {
        let ratings = await imdbRatings(ids)
        return (ratings, genreCache)
    }

    private var genreCache: [String: [String]] = [:]

    static let ratingConcurrency = 16

    /// El promedio de Letterboxd de cada película (0.5–5), para «Mejor calificadas en Letterboxd»: de su página, de pocas en
    /// pocas y recordado unos días. Las que Letterboxd no tiene no salen.
    public func letterboxdRatings(_ imdbs: [String]) async -> [String: Double] {
        await Letterboxd(http: services.http, kv: services.kv).averages(Array(imdbs.prefix(Self.letterboxdLimit)))
    }
    /// Cuántas películas de una lista se preguntan a Letterboxd (cada una es una página la primera vez).
    public static let letterboxdLimit = 150

    private var imdbCache: [String: Double] = [:]

    /// Lo que ya viste (Trakt), para «Ocultar lo que ya vi»; se pide una vez.
    public func watchedIDs() async -> Set<String> { await knownWatchedIDs() ?? [] }
    /// Igual, pero nil si Trakt no contestó: «no sé» no es «no has visto nada» (revisión del 28 nov 2026: con Trakt caído,
    /// «Pasarlas» mandaba todo tu diario de Letterboxd otra vez).
    /// Lo visto aquí cuenta aunque Trakt no lo sepa (revisión de estabilidad, 9 dic 2026): lo que terminaste en el teléfono
    /// y lo que marcaste en la Repisa sin Trakt se suman a lo de Trakt. Sin Trakt vinculado, basta lo de aquí; con Trakt
    /// vinculado y caído sigue siendo nil («no sé»).
    public func knownWatchedIDs() async -> Set<String>? {
        let local = localWatchedIDs()
        if let watchedCache { return watchedCache.union(local) }
        guard let trakt = services.trakt, trakt.linked else { return local }
        let found: Set<String>
        do { found = try await trakt.watchedIDs() } catch { Log.swallowed(error, where: "watchedIDs", Log.network); return nil }
        watchedCache = found
        return found.union(local)
    }

    /// Lo visto en este teléfono: películas que terminaste (su id en `seen`) y lo marcado a mano en la Repisa.
    public func localWatchedIDs() -> Set<String> {
        var ids = Set(services.library.all.filter { $0.seen.contains($0.metaID) }.map(\.metaID))
        ids.formUnion(services.kv.decoded(Set<String>.self, Self.markedKey) ?? [])
        return ids
    }

    /// «Ya la vi» desde la Repisa: queda guardado aquí aunque Trakt no esté o no conteste.
    public func rememberWatched(_ imdb: String) {
        var marked = services.kv.decoded(Set<String>.self, Self.markedKey) ?? []
        marked.insert(imdb)
        services.kv.setEncoded(Self.markedKey, marked)
    }
    static let markedKey = "collections.markedWatched"

    /// Lo más popular de un año en Trakt (películas o series).
    public func items(year: Int, kind: String) async -> [Suggestion] {
        let key = "\(kind):\(year)"
        if let cached = yearItems[key] { return cached }
        guard let trakt = services.trakt else { return [] }
        guard let entries = try? await trakt.popular(kind: kind, limit: 60, years: String(year)), !Task.isCancelled else { return [] }   // sin guardar el vacío
        let found = entries.map { Suggestion($0, reason: .popular) }
        yearItems[key] = found
        return found
    }
}
