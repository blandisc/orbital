import Foundation
import OrbitalCore

/// Una fila de Inicio: un título con lo que hace falta para pintarlo y para seguir viéndolo.
public struct HomeItem: Sendable, Codable, Equatable, Identifiable {
    /// `metaID#videoID`: una serie puede salir varias veces en «Seguir viendo» (los episodios del canal a medias, 10 dic 2026).
    public var id: String { "\(metaID)#\(videoID ?? "")" }
    public var metaID: String
    public var kind: String
    public var title: String           // en tu idioma
    public var originalTitle: String
    public var poster: String?
    public var background: String?
    public var videoID: String?
    public var progress: Double?
    public var season: Int?
    public var episode: Int?
    public var timeLeft: String
    public var leftMinutes: Int
    public var nextUp: Bool            // terminaste el anterior: «Sigue: T8 E24»
    public var isNew: Bool?            // ibas al día y ya salió el episodio que sigue: «Nuevo» (opcional: la caché vieja no lo trae)

    /// Un episodio (o película) que dejaste a medias, no un «siguiente».
    public var isHalfway: Bool { !nextUp && (progress ?? 0) > 0 }

    /// ¿Va en «Seguir viendo» con estas series escondidas (SS1-A)? Una escondida no deja «siguiente episodio», pero lo que
    /// dejaste a medias (por un canal o desde la ficha) sí sale hasta que lo termines o lo quites (13 nov 2026).
    public func shownInContinue(hidden: Set<String>) -> Bool { !hidden.contains(metaID) || isHalfway }
}

/// Inicio: «Seguir viendo» y Mi lista (lo tuyo en el teléfono, al día con Trakt). Sin red se enseña lo del teléfono, no una
/// pantalla vacía.
@MainActor
public final class HomeModel: ObservableModel {
    /// V9: cada fila de Inicio se vuelve a pintar solo con lo suyo (ver `@Tracked`).
    public override var observesByProperty: Bool { true }
    @Tracked public private(set) var continueWatching: [HomeItem] = []
    @Tracked public private(set) var myList: [HomeItem] = []
    /// Mi lista como la pinta Inicio: lo del teléfono, con los datos de tu watchlist de Trakt (sinopsis, año) si ya llegaron.
    @Tracked public private(set) var traktPending: [Suggestion] = []
    /// Tu watchlist tal como la dio Trakt (con sus datos), para vestir Mi lista.
    private var watchlistDetails: [Suggestion] = []
    /// Tus favoritos de Trakt (el corazón de la ficha), lo último que marcaste primero. Vacío sin Trakt: la fila no se pinta.
    @Tracked public private(set) var favorites: [Suggestion] = []
    /// «Destacado»: lo que abre Inicio. Lo en tendencia, lo popular de la semana y lo recomendado para ti, películas y series
    /// entreveradas, sin lo que ya estás viendo.
    @Tracked public private(set) var spotlight: [Suggestion] = []
    /// Solo películas («movie»), solo series («series») o todo (nil).
    @Tracked public var spotlightKind: String? = nil
    /// Se filtra una vez por cambio (de la portada o del tipo), no en cada pasada de la vista (rapidez, 9 dic 2026).
    public var spotlightShown: [Suggestion] {
        let all = spotlight, kind = spotlightKind
        guard let kind else { return all }
        if let cache = shownCache, cache.kind == kind, cache.source.count == all.count, Self.sameStorage(cache.source, all) { return cache.value }
        let value = all.filter { $0.kind == kind }
        shownCache = (kind, all, value)
        return value
    }
    private var shownCache: (kind: String, source: [Suggestion], value: [Suggestion])?
    /// El mismo arreglo (la misma memoria): sin comparar uno por uno.
    private static func sameStorage(_ a: [Suggestion], _ b: [Suggestion]) -> Bool {
        a.withUnsafeBufferPointer { pa in b.withUnsafeBufferPointer { pb in pa.baseAddress == pb.baseAddress } }
    }
    /// Cuántos títulos pasan por la portada de Inicio.
    public static let heroCount = 10
    /// «Para ti»: tus recomendaciones de Trakt (películas y series entreveradas), lo personal que antes iba arriba.
    @Tracked public private(set) var forYouPicks: [Suggestion] = []
    /// El Top 10 de un servicio: el de Netflix (oficial, semanal, en tu país) o la tendencia del día en JustWatch de los
    /// demás. Series y películas por separado (cada una con su propio 1 al 10).
    public struct TopService: Sendable, Identifiable {
        public let brand: String, name: String, logo: String?
        public var id: String { brand }
        /// Netflix publica su Top 10 por semana; JustWatch, la tendencia del día.
        public var weekly: Bool { brand == "netflix" }
        var listID: String { brand == "netflix" ? "chart:netflix" : "jw:\(brand)" }
    }
    public static let topServices: [TopService] = [TopService(brand: "netflix", name: "Netflix", logo: Charts.netflixLogo)]
        + Charts.justWatchPlatforms.map { TopService(brand: $0.brand, name: $0.name, logo: Charts.justWatchLogo($0.brand)) }
    /// El servicio elegido (se recuerda): su Top 10 es el que se ve.
    @Tracked public private(set) var topBrand: String
    public var topService: TopService { Self.topServices.first { $0.brand == topBrand } ?? Self.topServices[0] }
    /// Lo que trajo cada servicio, por «marca:tipo» («netflix:series»).
    @Tracked public private(set) var topItems: [String: [Suggestion]] = [:]
    @Tracked public private(set) var loadingTop = false
    /// T10-1 B: los puestos sin IMDb de cada Top 10 (marca:tipo), con su nombre: una tarjeta que lo busca.
    @Tracked public private(set) var topGaps: [String: [ChartGap]] = [:]
    public func gaps(kind: String) -> [ChartGap] { topGaps["\(topBrand):\(kind)"] ?? [] }
    /// Hay algo de algún servicio (o se está trayendo): la fila se pinta.
    public var hasAnyTop: Bool { loadingTop || !topItems.isEmpty }
    /// EN-6A (7 dic 2026): el puesto oficial, nunca renumerado. Solo si la fuente da el puesto de ese tipo (Netflix publica
    /// series y películas por separado); con un ranking mezclado (JustWatch), el puesto dentro de lo que ves (1, 2, 3…): ahí
    /// el de la lista mezclada parecería un hueco que no existe.
    public nonisolated static func officialRanks(_ items: [Suggestion], perKind: Bool) -> [Int] {
        let ranks = items.compactMap(\.rank)
        let ordered = ranks.count == items.count && zip(ranks, ranks.dropFirst()).allSatisfy { $0 < $1 } && (ranks.last ?? 0) <= 10
        return perKind && ordered ? ranks : Array(1...max(1, items.count)).prefix(items.count).map { $0 }
    }

    /// Un lugar de la fila del Top 10: un título o un hueco (T10-1 B), en el orden del puesto oficial.
    public enum TopSlot: Identifiable, Equatable {
        case title(Suggestion, index: Int, rank: Int), gap(ChartGap)
        public var id: String { switch self { case .title(let s, _, _): s.id; case .gap(let g): "gap-\(g.rank)" } }
        public var rank: Int { switch self { case .title(_, _, let r): r; case .gap(let g): g.rank } }
    }

    /// Los títulos con sus puestos y los huecos, por puesto. Con huecos, el puesto es el oficial (el de la fuente).
    public nonisolated static func topSlots(_ items: [Suggestion], gaps: [ChartGap], perKind: Bool) -> [TopSlot] {
        let ranks = officialRanks(items, perKind: perKind || !gaps.isEmpty)
        let titles = zip(items, ranks).enumerated().map { TopSlot.title($1.0, index: $0, rank: $1.1) }
        let shown = Set(ranks)
        return (titles + gaps.filter { !shown.contains($0.rank) }.map(TopSlot.gap)).enumerated()
            .sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map(\.element)
    }

    public func top(kind: String) -> [Suggestion] { topItems["\(topBrand):\(kind)"] ?? [] }
    static let topBrandKey = "home-top-brand"

    /// Elegir otro servicio: su Top 10 (lo que ya se trajo sale al momento; lo demás se pide).
    public func selectTop(_ brand: String) async {
        guard brand != topBrand else { return }
        topBrand = brand
        services.kv.set(Self.topBrandKey, data: Data(brand.utf8))
        await loadTop(brand)
        if topBrand == brand { saveLists() }
    }
    /// Vuelve a pedir el Top 10 del servicio elegido (el aviso «Hoy no hay ranking…» ofrece «Reintentar»: P2, sin callejones).
    public func reloadTop() async { await loadTop(topBrand) }
    static let spotlightLimit = 16, rowLimit = 20
    @Tracked public private(set) var isLoading = false
    /// Lo que sale de tus series en los próximos días (Trakt): «Sale hoy» (portada) y «Sale pronto» en Inicio.
    @Tracked public private(set) var upcoming: [Airing] = []
    /// Lo primero que sale hoy: la portada de Inicio y el título al bajar («Sale hoy: Severance»).
    public var airingToday: Airing? { upcoming.first { Calendar.current.isDateInToday($0.day) } }
    /// Lo que salió de tus series en los últimos días (Trakt): la parte de «ya salió» de «Lo nuevo de lo tuyo».
    @Tracked public private(set) var recentAirings: [Airing] = []
    /// Cuántos días hacia atrás entra en «Lo nuevo de lo tuyo».
    static let recentDays = 7
    /// «Lo nuevo de lo tuyo»: lo que ya salió y lo que viene, en una sola línea de tiempo (de lo más viejo a lo que sigue).
    public var timeline: [Airing] { Self.timeline(recent: recentAirings, upcoming: upcoming) }
    /// Junta lo que salió y lo que viene sin repetir (Trakt puede dar el mismo día en las dos consultas) y lo ordena por hora.
    public nonisolated static func timeline(recent: [Airing], upcoming: [Airing]) -> [Airing] {
        var seen = Set<String>()
        return (recent + upcoming).filter { seen.insert($0.id).inserted }.sorted { ($0.aired, $0.series.title) < ($1.aired, $1.series.title) }
    }

    /// Cada serie conserva su último estreno y el próximo. La lista llega ordenada por hora.
    public nonisolated static func onePerSeries(_ timeline: [Airing], now: Date) -> [Airing] {
        let split = nowIndex(in: timeline, now: now)
        var past = Set<String>(), future = Set<String>()
        let available = timeline.prefix(split).reversed().filter { past.insert($0.series.imdb).inserted }
        let upcoming = timeline.dropFirst(split).filter { future.insert($0.series.imdb).inserted }
        return Array(available.reversed()) + upcoming
    }

    /// La marca va antes de lo primero que todavía no sale.
    public nonisolated static func nowIndex(in timeline: [Airing], now: Date) -> Int {
        timeline.firstIndex { $0.aired > now } ?? timeline.count
    }
    @Tracked public private(set) var offline = false
    @Tracked public private(set) var error: String? = nil
    private let services: Services
    static let cacheKey = "home-cache"

    private struct Cache: Codable { var continueWatching: [HomeItem]; var myList: [HomeItem] }
    /// Lo de la última vez (destacado, Para ti, Top 10, watchlist): Inicio abre con eso al instante mientras llega lo nuevo.
    static let listsKey = "home-lists"
    public init(_ services: Services) {
        self.services = services
        defer {
            // El corazón de una ficha (o «Quitar de favoritos» aquí): la fila cambia al momento, sin esperar la recarga.
            notifications.observe(FavoriteChange.name) { [weak self] note in
                guard let change = FavoriteChange.read(note) else { return }
                MainActor.assumeIsolated { self?.setFavorite(change.suggestion, shown: change.add) }
            }
        }
        _topBrand = Tracked(wrappedValue: services.kv.data(Self.topBrandKey).flatMap { String(data: $0, encoding: .utf8) }.flatMap { b in Self.topServices.contains { $0.brand == b } ? b : nil } ?? "netflix")
        super.init()
        if let data = services.caches.data(Self.cacheKey), let cache = try? JSONDecoder().decode(Cache.self, from: data) {
            let hidden = ForYou.hidden(services.kv)
            continueWatching = cache.continueWatching.filter { $0.shownInContinue(hidden: hidden) }; myList = cache.myList
        }
        defer {
            // Lo tuyo cambió (lo viste, lo guardaste, llegó algo de Trakt): Inicio se vuelve a armar con lo del teléfono.
            notifications.observe(LocalLibrary.changed) { [weak self] _ in
                MainActor.assumeIsolated { guard let self else { return }; Task { await self.showLibrary() } }
            }
        }
        if let data = services.caches.data(Self.listsKey), let saved = try? JSONDecoder().decode([String: Data].self, from: data) {
            spotlight = ForYou.decode(saved["spotlight"]); forYouPicks = ForYou.decode(saved["forYou"])
            for kind in ["series", "movie"] {
                let k = "\(topBrand):\(kind)"
                let found = ForYou.decode(saved["top:" + k])
                if !found.isEmpty { topItems[k] = found }
            }
            watchlistDetails = ForYou.decode(saved["pending"])
            favorites = ForYou.decode(saved["favorites"])
        }
    }

    private func saveLists() {
        var lists: [String: [Suggestion]] = ["spotlight": spotlight, "forYou": forYouPicks, "pending": Array(watchlistDetails.prefix(Self.rowLimit * 3)),
                                                     "favorites": Array(favorites.prefix(Self.rowLimit))]
        for kind in ["series", "movie"] { lists["top:\(topBrand):\(kind)"] = top(kind: kind) }
        services.caches.set(Self.listsKey) { [lists] in try? JSONEncoder().encode(lists.compactMapValues { ForYou.encode($0) }) }
    }

    /// Al volver a Inicio (otra pestaña, una ficha): solo si lo último tiene más de un minuto. Deslizar hacia abajo, volver de
    /// ver algo o abrir la app sí piden todo (`refresh`).
    public func refreshIfStale(maxAge: TimeInterval = 60) async {
        guard isStale(maxAge: maxAge) else { return }
        await refresh()
    }

    private var lastRefresh: Date?

    /// ¿Lo último tiene más de `maxAge` segundos (o nunca se pidió)?
    public func isStale(maxAge: TimeInterval = 60) -> Bool {
        guard let last = lastRefresh else { return true }
        return services.now().timeIntervalSince(last) >= maxAge
    }

    public func refresh() async {
        // Una a la vez: deslizar, volver de ver algo y volver a la app pedían todo a la vez y la que terminaba al último
        // pisaba a las demás (y regresaba lo que acababas de quitar). La que llega mientras otra corre, espera a esa.
        // Si ya va una, al terminar se da otra pasada (lo que pidió esta, p. ej. tu avance recién guardado, ya no se pierde).
        if let running = refreshing { rerun = true; return await running.value }
        let task = Task {
            repeat { rerun = false; await self.load() } while rerun
        }
        refreshing = task
        await task.value
        refreshing = nil
    }

    private var rerun = false
    /// Lo que quitaste de «Seguir viendo» mientras se cargaba: una carga que ya venía no lo regresa.
    private var dismissed: Set<String> = []

    private var refreshing: Task<Void, Never>?

    /// Todo se pide a la vez y cada fila se pinta en cuanto llega lo suyo: antes «En tendencia» esperaba a tu biblioteca de
    /// Stremio, a sus nombres en español, a tu watchlist y al calendario de Trakt (y abría segundos después de lo necesario).
    private func load() async {
        lastRefresh = services.now()
        isLoading = true
        defer { isLoading = false }
        let forYou = services.forYou
        fetchedAirings = nil
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadLibrary() }
            group.addTask { await self.loadSpotlight(forYou) }
            group.addTask { await self.loadTrakt(forYou) }
            group.addTask { await self.loadPicks(forYou) }
            group.addTask { await self.loadTop(self.topBrand) }
        }
        if !Task.isCancelled { saveLists() }
        offline = !services.isOnline()
        // Los estrenos también van a los widgets: lo que viene y lo que ya salió («Lo nuevo de lo tuyo»).
        publishWidget(airings: Task.isCancelled ? nil : fetchedAirings, recent: Task.isCancelled ? nil : recentAirings)
    }

    private var fetchedAirings: [Airing]?

    /// Tu watchlist, tus favoritos y lo que sale de tus series (Trakt).
    private func loadTrakt(_ forYou: ForYou) async {
        async let airings = try? forYou.calendar(), pending = try? forYou.items(listID: "watchlist")
        async let favs = try? forYou.items(listID: ForYou.favoritesList)
        async let past = try? forYou.calendar(skip: -Self.recentDays, days: Self.recentDays)
        let (fetchedPending, newAirings, fetchedFavorites, pastAirings) = await (pending, airings, favs, past)
        // Cancelado o sin respuesta de Trakt: no se vacía «Tu watchlist» ni el «Próximo estreno» del widget.
        guard !Task.isCancelled else { return }
        let linked = await forYou.traktLinked
        if let fetchedPending { watchlistDetails = fetchedPending }   // toda (el renglón enseña los primeros; «Ver todo», todas)
        else if !linked { watchlistDetails = [] }
        dressList()
        if let fetchedFavorites { favorites = fetchedFavorites }
        else if !linked { favorites = [] }      // ni favoritos
        #if os(iOS) && !targetEnvironment(simulator)
        Self.snapshotReleases(pastAirings, newAirings, linked: linked)
        #endif
        if let newAirings { upcoming = newAirings; fetchedAirings = newAirings }
        if let pastAirings { recentAirings = pastAirings } else if !linked { recentAirings = [] }
    }

    /// «Para ti»: tus recomendaciones, películas y series entreveradas, sin lo que ya está arriba.
    private func loadPicks(_ forYou: ForYou) async {
        async let rm = try? forYou.items(listID: "recs", kind: "movie"), rs = try? forYou.items(listID: "recs", kind: "series")
        let (recsM, recsS) = await (rm, rs)
        guard !Task.isCancelled else { return }
        let seen = Set(spotlight.map(\.imdb) + continueWatching.map(\.metaID))
        let picks = Self.mixSpotlight([recsM ?? [], recsS ?? []], excluding: seen, limit: Self.rowLimit)
        if !picks.isEmpty { forYouPicks = picks }
        // Sin Trakt no hay recomendaciones tuyas: las de la cuenta que desconectaste ya no se quedan, ni guardadas al abrir
        // (como «Tu watchlist» y los favoritos; revisión del 27 nov 2026).
        else if !(await forYou.traktLinked) { forYouPicks = [] }
    }

    /// El Top 10 de un servicio, series y películas a la vez.
    private func loadTop(_ brand: String) async {
        guard let service = Self.topServices.first(where: { $0.brand == brand }) else { return }
        let forYou = services.forYou
        loadingTop = top(kind: "series").isEmpty && top(kind: "movie").isEmpty
        defer { loadingTop = false }
        async let movies = try? forYou.items(listID: service.listID, kind: "movie"), series = try? forYou.items(listID: service.listID, kind: "series")
        async let movieGaps = forYou.chartGaps(listID: service.listID, kind: "movie"), seriesGaps = forYou.chartGaps(listID: service.listID, kind: "series")
        let (m, sr) = await (movies, series)
        let (mg, sg) = await (movieGaps, seriesGaps)
        guard !Task.isCancelled else { return }
        topGaps["\(brand):movie"] = mg
        topGaps["\(brand):series"] = sg
        if let sr, !sr.isEmpty { topItems["\(brand):series"] = Array(sr.prefix(10)) }
        if let m, !m.isEmpty { topItems["\(brand):movie"] = Array(m.prefix(10)) }
    }

    /// «Seguir viendo» y «Mi lista»: primero lo del teléfono (al instante), luego lo que cambió en Trakt.
    private func loadLibrary() async {
        await showLibrary()
        HomeWarmup.warmFirst(continueWatching, services: services)
        await services.syncLibrary()
        guard !Task.isCancelled else { return }
        await showLibrary()
        HomeWarmup.warmFirst(continueWatching, services: services)   // S1: el primero de «Seguir viendo», listo para «Ver»
    }

    /// Lo del teléfono, con los nombres en tu idioma.
    /// La lectura más nueva: una que leyó antes de marcar algo y tardó traduciendo no regresa lo de antes (30 nov 2026).
    private var libraryTurn = 0, libraryWritten = 0

    public func showLibrary() async {
        libraryTurn += 1
        let mine = libraryTurn
        let all = await services.watch.withReturning(await services.watch.library())
        let continueItems = await services.watch.continueWatching(from: all)
        // Mi lista en el orden en que la guardaste (lo último primero).
        let listed = Dictionary(services.library.all.filter(\.inList).map { ($0.metaID, $0.listedAt ?? 0) }, uniquingKeysWith: max)
        let saved = all.filter(\.inLibrary).sorted { (listed[$0.id] ?? 0) > (listed[$1.id] ?? 0) }
        async let continued = items(continueItems), named = items(saved)   // las dos traducciones a la vez
        let (c, m) = await (continued, named)
        guard !Task.isCancelled, mine > libraryWritten else { return }   // una que leyó después ya escribió
        libraryWritten = mine
        // Las series que escondiste (SS1-A) tampoco, ni en los estrenos ya cargados; salvo un episodio que dejaste a medias.
        let hidden = ForYou.hidden(services.kv)
        continueWatching = c.filter { !dismissed.contains($0.id) && $0.shownInContinue(hidden: hidden) }
        // Y de los estrenos, también las que dejaste de seguir (seguían en «Lo nuevo de lo tuyo» hasta la siguiente carga).
        let off = hidden.union(ForYou.unfollowed(services.kv))
        if upcoming.contains(where: { off.contains($0.series.imdb) }) { upcoming.removeAll { off.contains($0.series.imdb) } }
        if recentAirings.contains(where: { off.contains($0.series.imdb) }) { recentAirings.removeAll { off.contains($0.series.imdb) } }
        myList = m
        offline = !services.isOnline(); error = nil   // sin red se enseña lo del teléfono y se dice (el corte A lo había apagado)
        dressList()
        // Lo que ya estás viendo no se repite arriba.
        let watching = Set(continueWatching.map(\.metaID))
        if spotlight.contains(where: { watching.contains($0.imdb) }) { spotlight.removeAll { watching.contains($0.imdb) } }
        let cache = Cache(continueWatching: continueWatching, myList: myList)
        services.caches.set(Self.cacheKey) { try? JSONEncoder().encode(cache) }
        publishWidget()
    }

    /// Mi lista con lo que trajo Trakt de cada título (sinopsis, año, géneros); lo que aún no está allá, con lo del teléfono.
    private func dressList() {
        let details = Dictionary(watchlistDetails.map { ($0.imdb, $0) }, uniquingKeysWith: { a, _ in a })
        let shown = myList.map { item in details[item.metaID] ?? Self.suggestion(item) }
        let ids = Set(shown.map(\.imdb))
        // Lo que Trakt ya tiene y el teléfono aún no (la primera sincronización), al final; lo que quitaste aquí, no.
        let waiting = services.traktOutbox.pending.filter { $0.target == TraktOutbox.watchlist && !$0.add }.map(\.imdb)
        let extra = myList.isEmpty && services.library.isEmpty ? watchlistDetails.filter { !ids.contains($0.imdb) && !waiting.contains($0.imdb) } : []
        // Lo quitado aquí deja de esconderse en cuanto la biblioteca ya no lo tiene: si lo vuelves a guardar, regresa (antes
        // se quedaba fuera hasta cerrar la app, revisión del 27 nov 2026).
        let listed = Set(myList.map(\.metaID))
        hiddenPending = hiddenPending.filter { listed.contains($0.key) }
        let next = ParaHoy.first((shown + extra).filter { hiddenPending[$0.imdb] == nil }, kv: services.kv, now: services.now())   // lo de «Para hoy», primero
        if next != traktPending { traktPending = next }
    }

    static func suggestion(_ item: HomeItem) -> Suggestion {
        Suggestion(kind: item.kind, imdb: item.metaID, title: item.title, poster: item.poster ?? String(format: ForYou.metahubPoster, item.metaID),
                   wide: item.background ?? String(format: ForYou.metahubBackground, item.metaID), reason: .inList("Mi lista"))
    }

    private func loadSpotlight(_ forYou: ForYou) async {
        let lists = await spotlightLists(forYou)
        if !Task.isCancelled, lists.contains(where: { !$0.isEmpty }) {
            spotlight = Self.mixSpotlight(lists, excluding: Set(continueWatching.map(\.metaID)), limit: Self.spotlightLimit)
        }
    }

    /// Las listas de «Destacado», en el orden en que se entreveran: tendencia, para ti y popular, cada una en película y serie.
    private func spotlightLists(_ forYou: ForYou) async -> [[Suggestion]] {
        // Lo de todos (no lo tuyo): tendencia y popular, películas y series. Lo tuyo va abajo, en «Para ti».
        async let tm = try? forYou.items(listID: "trend", kind: "movie"), ts = try? forYou.items(listID: "trend", kind: "series")
        async let pm = try? forYou.items(listID: "popular", kind: "movie"), ps = try? forYou.items(listID: "popular", kind: "series")
        // Si Trakt no contesta, se queda el destacado guardado de la última vez (`loadSpotlight` no lo vacía).
        return await [tm ?? [], ts ?? [], pm ?? [], ps ?? []]
    }

    /// Entrevera las listas (una de cada una por vuelta), sin repetir y sin lo que ya estás viendo.
    public static func mixSpotlight(_ lists: [[Suggestion]], excluding: Set<String>, limit: Int) -> [Suggestion] {
        var seen = excluding, out: [Suggestion] = []
        let longest = lists.map(\.count).max() ?? 0
        for i in 0..<longest {
            for list in lists where i < list.count && out.count < limit {
                let s = list[i]
                guard !seen.contains(s.imdb) else { continue }
                seen.insert(s.imdb); out.append(s)
            }
            if out.count >= limit { break }
        }
        return out
    }

    /// Los títulos en tu idioma (Stremio guarda el original) y con lo que hace falta para seguir viendo.
    private func items(_ watchables: [Watchable]) async -> [HomeItem] {
        let usable = watchables.filter { ["movie", "series"].contains($0.type) }
        let localizer = services.localizer
        func metas(_ kind: String) -> [JSON] { usable.filter { $0.type == kind }.map { JSON.object(["id": .string($0.id), "name": .string($0.name)]) } }
        // Las dos a la vez con dos tareas, no con `async let`: en la versión optimizada `async let` entregaba aquí una lista
        // sin memoria y la app se cerraba al abrir Inicio (siempre en el simulador).
        let movieMetas = metas("movie"), seriesMetas = metas("series")
        let movies = Task { await localizer.catalog(kind: "movie", metas: movieMetas) }
        let series = Task { await localizer.catalog(kind: "series", metas: seriesMetas) }
        let found = await movies.value + series.value
        var localized: [String: String] = [:]
        for meta in found {
            if let id = meta["id"]?.string, let name = meta["name"]?.string { localized[id] = name }
        }
        return usable.map { w in
            let (season, episode) = w.episode
            let nextUp = w.type == "series" && w.timeOffset <= 1 && w.duration == 0 && episode != nil
            let left = w.duration > 0 && w.timeOffset > 0 ? Double(w.duration - w.timeOffset) / 1000 : 0
            return HomeItem(metaID: w.id, kind: w.type, title: localized[w.id] ?? w.name, originalTitle: w.name,
                            poster: w.id.hasPrefix("tt") ? String(format: ForYou.metahubPoster, w.id) : w.poster,
                            background: w.id.hasPrefix("tt") ? String(format: ForYou.metahubBackground, w.id) : nil,
                            videoID: w.videoID ?? (w.type == "movie" ? w.id : nil), progress: nextUp ? nil : w.progress, season: season, episode: episode,
                            timeLeft: PlaybackRules.timeLeft(left), leftMinutes: PlaybackRules.minutesLeft(left), nextUp: nextUp,
                            isNew: w.isNew ? true : nil)
        }
    }

    /// Lo que verá el widget «Lo siguiente para ti»: «Seguir viendo» tal como quedó (también la copia de la última vez, sin red).
    private func publishWidget(airings: [Airing]? = nil, recent: [Airing]? = nil) {
        services.publishWidget(continueWatching: continueWatching, airings: airings, recent: recent)
        // Siri: «Seguir viendo» y tu lista (antes solo «Seguir viendo»: «pon Los Simpson» fallaba si no estaba ahí).
        let names = services.titleNames
        services.onSiriTitles?((continueWatching + myList).map { [$0.originalTitle, names.name($0.title, id: $0.metaID, kind: $0.kind)] })
        services.onSpotlightTitles?((continueWatching + myList).map {
            SpotlightTitle(kind: $0.kind, id: $0.metaID, name: names.name($0.title, id: $0.metaID, kind: $0.kind), original: $0.originalTitle, poster: $0.poster)
        })
    }

    /// Quitado de Mi lista desde un menú (o regresado con «Deshacer»): cambia aquí al instante, en su mismo lugar.
    public func setShown(_ metaID: String, in destination: SaveDestination = .myList, shown: Bool) {
        if !shown {
            guard let i = traktPending.firstIndex(where: { $0.imdb == metaID }) else { return }
            hiddenPending[metaID] = (i, traktPending.remove(at: i))
        } else {
            guard let (i, s) = hiddenPending.removeValue(forKey: metaID), !traktPending.contains(where: { $0.imdb == metaID }) else { return }
            traktPending.insert(s, at: min(i, traktPending.count))
        }
    }
    private var hiddenPending: [String: (Int, Suggestion)] = [:]

    /// Un título que entra o sale de tus favoritos: entra al principio (o donde estaba, si fue «Deshacer»); sale al instante.
    public func setFavorite(_ s: Suggestion, shown: Bool) {
        if shown {
            guard !favorites.contains(where: { $0.imdb == s.imdb }) else { return }
            let (i, saved) = hiddenFavorites.removeValue(forKey: s.imdb) ?? (0, s)
            favorites.insert(saved, at: min(i, favorites.count))
        } else if let i = favorites.firstIndex(where: { $0.imdb == s.imdb }) {
            hiddenFavorites[s.imdb] = (i, favorites.remove(at: i))
        }
    }
    private var hiddenFavorites: [String: (Int, Suggestion)] = [:]
    /// Se dejan de escuchar al irse el modelo.
    let notifications = NotificationTokens()

    /// «Quitar de Seguir viendo», con «Deshacer» (regla «Lo que quitas se puede deshacer»): sale de la fila al instante y la
    /// biblioteca y Trakt se enteran hasta que pasa `undoWindow` sin deshacer (lo que sale del aparato espera; antes Trakt
    /// borraba tu avance en el momento y no había vuelta, 16 nov 2026).
    public func dismiss(_ item: HomeItem, undoWindow: Duration = .zero) async {
        let index = continueWatching.firstIndex { $0.id == item.id } ?? 0
        dismissed.insert(item.id)   // al instante (sin esperar la carga en curso); la carga lo filtra
        continueWatching.removeAll { $0.id == item.id }
        publishWidget()
        // Cada quitada con su ficha: quitar, deshacer y volver a quitar antes de que pase la primera espera ya no hace que esa
        // primera mande la segunda antes de tiempo (y su «Deshacer» ya no servía; revisión del 28 nov 2026).
        let token = UUID()
        undoable[item.id] = (index, item, token)
        if undoWindow > .zero { _ = await Task.nap(for: undoWindow) }
        guard undoable[item.id]?.2 == token else { return }   // lo deshiciste (o la quitaste otra vez): esta no manda nada
        undoable[item.id] = nil
        await services.watch.dismissContinue(metaID: item.metaID, videoID: item.videoID, newEpisode: item.isNew == true ? item.videoID : nil)
        // Ya lo sabe la biblioteca: si lo vuelves a ver, regresa a la fila (antes se quedaba fuera hasta cerrar la app,
        // revisión del 27 nov 2026).
        dismissed.remove(item.id)
    }

    /// «Deshacer» de «Quitar de Seguir viendo»: regresa a su lugar de la fila, como estaba.
    public func undoDismiss(_ item: HomeItem) {
        guard let (index, saved, _) = undoable.removeValue(forKey: item.id) else { return }
        dismissed.remove(item.id)
        continueWatching.insert(saved, at: min(index, continueWatching.count))
        publishWidget()
    }
    /// Lo quitado de «Seguir viendo» que aún se puede deshacer: su lugar y cómo estaba.
    private var undoable: [String: (Int, HomeItem, UUID)] = [:]
}

/// Aviso de que un título entró o salió de tus favoritos (desde la ficha o desde Inicio), para que Inicio lo refleje al momento.
public enum FavoriteChange {
    public static let name = Notification.Name("orbital.favorite-change")
    public static func post(_ suggestion: Suggestion, add: Bool) {
        NotificationCenter.default.post(name: name, object: nil, userInfo: ["change": Box(suggestion: suggestion, add: add)])
    }
    static func read(_ note: Notification) -> Box? { note.userInfo?["change"] as? Box }
    final class Box: Sendable { let suggestion: Suggestion; let add: Bool; init(suggestion: Suggestion, add: Bool) { self.suggestion = suggestion; self.add = add } }
}

#if os(iOS) && !targetEnvironment(simulator)
extension HomeModel {
    /// Diagnóstico local de Inicio solicitado al lanzar desde Xcode. Sin cuenta, historial ni credenciales.
    private static func snapshotReleases(_ past: [Airing]?, _ next: [Airing]?, linked: Bool) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("orbital-releases.json")
        guard ProcessInfo.processInfo.arguments.contains("-diagnose-releases") else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        var rows: [JSON] = []
        for a in (past ?? []) + (next ?? []) {
            for (number, date) in a.episodeTimes.isEmpty ? [a.first: a.aired] : a.episodeTimes {
                let show: JSON = ["title": .string(a.series.title), "network": .string(a.network), "ids": ["imdb": .string(a.series.imdb)]]
                let episode: JSON = ["season": .int(a.season), "number": .int(number), "title": .string(a.episodeTitle)]
                rows.append(["show": show, "episode": episode, "first_aired": .string(LibraryRules.iso(date.timeIntervalSince1970))])
            }
        }
        let data: JSON = ["linked": .bool(linked), "futureOK": .bool(next != nil), "recentOK": .bool(past != nil), "rows": .array(rows)]
        try? data.serialized().write(to: url, options: [.atomic, .completeFileProtection])
        Task {
            try? await Task.sleep(for: .seconds(240))
            try? FileManager.default.removeItem(at: url)
        }
    }
}
#endif
