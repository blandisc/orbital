import Foundation

/// «Para ti»: lo tuyo (Trakt) y lo popular en tus plataformas (TMDB), siempre de películas y series. Cada fuente
/// es opcional y una que falla no tumba a las demás: su lista queda vacía y se reintenta más tarde.
public actor ForYou {
    public static let mineTTL: TimeInterval = 15 * 60
    public static let recsTTL: TimeInterval = 3600
    public static let popularTTL: TimeInterval = 6 * 3600
    public static let slowTTL: TimeInterval = 24 * 3600
    /// El mosaico de Explorar sin tu Orbital: tantas piezas como el de la TV (`foryou/base.py` › `MOSAIC_SIZE`, `PER_SOURCE`).
    /// Con 48 (lo de la TV de antes) se repetían al pasear por el muro; con la TV conectada ya llegaba el suyo de 96.
    public static let mosaicSize = 96
    static let mosaicPerSource = 16
    public static let calendarDays = 14
    public static let dawnHour = 6
    public static let metahubPoster = "https://images.metahub.space/poster/medium/%@/img"
    public static let metahubBackground = "https://images.metahub.space/background/medium/%@/img"
    public static let metahubLogo = "https://images.metahub.space/logo/medium/%@/img"

    private let trakt: Trakt?
    private let tmdb: Tmdb?
    /// Las listas con puesto (Top 10 de Netflix, tendencias de JustWatch), calculadas en el iPhone.
    private let charts: Charts?
    /// Tus complementos de Stremio (sus catálogos son estantes) y con qué pedir cada catálogo.
    private let addons: AddonRegistry?
    let http: HTTPClient?
    private let region: @Sendable () -> String
    let kv: KeyValueStore
    private let clock: @Sendable () -> Date
    private var cache: [String: (expires: Date, value: Any)] = [:]
    /// Lo que ya se está pidiendo: otra llamada igual espera esa misma respuesta (el actor atiende otra llamada mientras
    /// espera la red, y `lists()` y `mosaic()` pedían tus listas de Trakt dos veces a la vez).
    private var inflight: [String: Task<any Sendable, any Error>] = [:]
    private var dismissed: Set<String>
    /// «No recomendar por esta»: lo que viste y ya no quieres que sirva de base para «Por lo que viste».
    private var unseeded: Set<String>

    public init(trakt: Trakt?, tmdb: Tmdb?, charts: Charts? = nil, addons: AddonRegistry? = nil, http: HTTPClient? = nil,
                region: @escaping @Sendable () -> String, kv: KeyValueStore, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.trakt = trakt; self.tmdb = tmdb; self.charts = charts; self.addons = addons; self.http = http
        self.region = region; self.kv = kv; self.clock = clock
        dismissed = Set(kv.data("foryou-dismissed").flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? [])
        unseeded = Set(kv.data("foryou-unseeded").flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? [])
    }

    public var traktLinked: Bool { trakt?.linked ?? false }
    public var traktConfigured: Bool { trakt?.configured ?? false }
    public var tmdbConfigured: Bool { tmdb?.configured ?? false }

    func remember<T: Sendable>(_ key: String, ttl: TimeInterval, _ load: @escaping @Sendable () async throws -> T) async throws -> T {
        if let hit = cache[key], clock() < hit.expires, let value = hit.value as? T { return value }
        if let running = inflight[key] {
            do { if let value = try await running.value as? T { return value } } catch let partial as Partial { if let value = partial.value as? T { return value }; throw partial }
        }
        let task = Task<any Sendable, any Error> { try await load() }
        inflight[key] = task
        defer { if inflight[key] == task { inflight[key] = nil } }
        let value: T
        do {
            guard let found = try await task.value as? T else { throw CancellationError() }
            value = found
        } catch let partial as Partial {
            guard let shown = partial.value as? T else { throw partial }
            return shown   // se enseña, pero no se guarda: la próxima vez se vuelve a pedir
        }
        cache[key] = (clock().addingTimeInterval(ttl), value)
        return value
    }

    /// Lo que llegó vacío o a medias (más de la mitad de las fichas falló): se enseña, pero `remember` no lo guarda. Antes
    /// una lista vacía o recortada se quedaba horas como si fuera la de verdad.
    struct Partial: Error { let value: any Sendable }

    /// Las sugerencias tal cual si llegaron bien; si no llegó ninguna o se perdió más de la mitad de las `asked`, `Partial`.
    static func kept(_ items: [Suggestion], of asked: Int) throws -> [Suggestion] {
        if items.isEmpty || items.count * 2 < asked { throw Partial(value: items) }
        return items
    }

    public func clearCache() { cache.removeAll(); inflight.removeAll() }

    /// Olvida solo lo que empieza con alguno de estos prefijos (guardar en tu watchlist ya no tira todo Para ti).
    public func clearCache(_ prefixes: [String]) {
        let stale = { (key: String) in prefixes.contains { key.hasPrefix($0) } }
        cache = cache.filter { !stale($0.key) }
        inflight = inflight.filter { !stale($0.key) }
    }

    /// «No me interesa»: esa sugerencia no vuelve a salir.
    /// Lo que marcaste «No me interesa» (también vale para el mosaico de lo popular).
    public func dismissedIDs() -> Set<String> { dismissed }

    public func dismiss(_ imdb: String) {
        dismissed.insert(imdb)
        noteRelevance { $0.dismiss() }   // RS-A: pocos «No me interesa»
        kv.set("foryou-dismissed", data: try? JSONEncoder().encode(Array(dismissed)))
    }

    /// Deshace `dismiss` («No me interesa · Deshacer» de Decide por mí).
    public func undismiss(_ imdb: String) {
        dismissed.remove(imdb)
        kv.set("foryou-dismissed", data: try? JSONEncoder().encode(Array(dismissed)))
    }

    /// «No recomendar por esta»: ese título ya no sale en el mazo de «Por lo que viste» ni se usa para recomendar.
    public func stopSeeding(_ imdb: String) {
        unseeded.insert(imdb)
        kv.set("foryou-unseeded", data: try? JSONEncoder().encode(Array(unseeded)))
    }

    /// Deshace `stopSeeding` (el aviso de «Listo» trae «Deshacer»).
    public func resumeSeeding(_ imdb: String) {
        unseeded.remove(imdb)
        kv.set("foryou-unseeded", data: try? JSONEncoder().encode(Array(unseeded)))
    }

    // MARK: listas disponibles
    /// Tu país para «dónde verla» (MX, US…).
    public nonisolated var watchRegion: String { region() }

    public func platforms() async -> [String: PlatformInfo] {
        guard let tmdb, tmdb.configured else { return [:] }
        // v2: con Paramount+ (31 oct 2026); lo guardado antes no lo traía.
        return (try? await remember("tmdb:platforms.v2", ttl: Self.slowTTL) { try await tmdb.platforms(region: self.region()) }) ?? [:]
    }

    /// Tus listas de Trakt (recordadas un rato); vacío sin Trakt.
    private func traktListsRemembered(_ linked: Bool) async -> [(id: String, name: String)] {
        guard linked, let trakt else { return [] }
        return (try? await remember("trakt:lists", ttl: Self.mineTTL) { try await trakt.lists() }) ?? []
    }

    /// Tus listas de Trakt (las mismas de Para ti, recordadas un rato): Biblioteca › Guardado las ofrece junto a Mi lista.
    public func ownTraktLists() async -> [(id: String, name: String)] { await traktListsRemembered(trakt?.linked == true) }
    /// Igual, pero `nil` si Trakt no contestó (distinto de «no tienes listas»): Guardado no las borra sin internet.
    public func ownTraktListsIfAnswered() async -> [(id: String, name: String)]? {
        guard trakt?.linked == true, let trakt else { return [] }
        return try? await remember("trakt:lists", ttl: Self.mineTTL) { try await trakt.lists() }
    }

    /// Los estantes posibles. `includeOwn: false` deja fuera tus listas de Trakt (una petición más, que tarda): Para ti
    /// arma primero lo general con eso y agrega tus listas cuando llegan (van al final, en «Tuyo»).
    public func lists(includeOwn: Bool = true) async -> [ForYouList] {
        // Las tres consultas a la vez (antes en fila: tus listas de Trakt, luego los catálogos, luego las plataformas).
        let linked = trakt?.linked == true
        async let ownLists = traktListsRemembered(linked && includeOwn)
        async let catalogs = addonCatalogs()
        async let platformsFound = platforms()
        var out: [ForYouList] = []
        if linked {
            out += [ForYouList(id: "watchlist", title: "", group: .mine, brand: nil, logo: nil, splitsKinds: false),
                    // Tus favoritos (la lista con el corazón): van en «Tuyo» de Para ti junto a tu watchlist y tus series.
                    ForYouList(id: Self.favoritesList, title: "", group: .mine, brand: nil, logo: nil, splitsKinds: false),
                    ForYouList(id: "mine", title: "", group: .mine, brand: nil, logo: nil, splitsKinds: false),
                    ForYouList(id: "estrenos", title: "", group: .mine, brand: nil, logo: nil, splitsKinds: false)]
            let own = await ownLists
            out += own.prefix(8).map { ForYouList(id: "list:\($0.id)", title: $0.name, group: .mine, brand: nil, logo: nil, splitsKinds: false) }
        }
        if includeOwn { out += await letterboxdLists() }   // tus listas de Letterboxd, junto a las de Trakt (con o sin Trakt)
        if linked {
            out.append(ForYouList(id: "recs", title: "", group: .discover, brand: nil, logo: nil, splitsKinds: true))
        }
        if let trakt, trakt.configured {
            out += [ForYouList(id: "trend", title: "", group: .discover, brand: nil, logo: nil, splitsKinds: true),
                    ForYouList(id: "popular", title: "", group: .discover, brand: nil, logo: nil, splitsKinds: true)]
        }
        // «Aprobadas por la crítica» (Rotten Tomatoes), como en la TV: películas de MDBList y series de Trakt, sin clave.
        if http != nil {
            out.append(ForYouList(id: Critics.listID, title: "", group: .discover, brand: nil, logo: nil, splitsKinds: true, source: Critics.source))
        }
        // Los catálogos de tus complementos (como `addon_catalogs` en la TV): su sello dice «Complemento».
        for entry in await catalogs {
            out.append(ForYouList(id: entry.id, title: entry.title, group: .discover, brand: nil, logo: nil, splitsKinds: entry.kinds.count > 1,
                                  source: ForYouList.addonSource, meta: "De \(entry.addon)"))
        }
        // Las listas con puesto, como en la TV: el Top 10 oficial de Netflix y la tendencia de cada plataforma en JustWatch.
        // Ninguna pide clave; si una no trae nada, su estante no se pinta (y entra el respaldo de TMDB de esa marca).
        if charts != nil {
            let country = Self.countryName(region())
            out.append(ForYouList(id: "chart:netflix", title: "Top 10 en Netflix", group: .platforms, brand: "netflix", logo: Charts.netflixLogo,
                                  splitsKinds: true, source: "Netflix", meta: "Esta semana en \(country)"))
            for p in Charts.justWatchPlatforms {
                out.append(ForYouList(id: "jw:\(p.brand)", title: "Tendencias en \(p.name)", group: .platforms, brand: p.brand, logo: Charts.justWatchLogo(p.brand),
                                      splitsKinds: true, source: "JustWatch", meta: "Tendencia en JustWatch · \(country)"))
            }
        }
        let found = await platformsFound
        for p in Tmdb.platforms where found[p.brand] != nil {
            out.append(ForYouList(id: p.brand, title: p.name, group: .platforms, brand: p.brand, logo: found[p.brand]?.logo, splitsKinds: true))
        }
        return out
    }

    // MARK: contenido de una lista
    public func items(listID: String, kind: String? = nil) async throws -> [Suggestion] {
        let kind = kind == "movie" ? "movie" : "series"
        let hidden = listID == "mine" ? Self.hidden(kv) : []   // «Las que estás viendo», sin las que escondiste (SS1-A)
        // «No me interesa» aparta sugerencias, no lo que tú guardaste: Mi lista, favoritas y tus listas lo enseñan todo. Antes
        // un título descartado y luego guardado no salía nunca en la lista (ni en su cuenta ni al duplicarla).
        if Self.isYours(listID) { return try await raw(listID: listID, kind: kind).filter { !hidden.contains($0.imdb) } }
        return try await raw(listID: listID, kind: kind).filter { !dismissed.contains($0.imdb) && !hidden.contains($0.imdb) }
    }

    /// Una lista como sugerencia (el mosaico): sin lo que marcaste «No me interesa», aunque sea de Mi lista.
    func suggestions(listID: String, kind: String) async throws -> [Suggestion] {
        try await items(listID: listID, kind: kind).filter { !dismissed.contains($0.imdb) }
    }

    /// Mi lista, favoritas o una de tus listas (lo que guardaste tú, no una sugerencia).
    public static func isYours(_ listID: String) -> Bool {
        listID == "watchlist" || listID == favoritesList || listID.hasPrefix("list:")
    }

    /// «Porque viste X»: lo último que viste (película o serie) y lo que Trakt relaciona con él, sin lo que ya descartaste.
    ///
    /// Sin elegir, cambia solo: cada día con otro de lo último que viste (antes era siempre lo más reciente, y si veías la
    /// misma serie varios días se quedaba clavado). `seed` (un id de IMDb): «Porque vi esto», el que elegiste tú.
    public func becauseYouWatched(seed chosen: String? = nil, calendar: Calendar = .current) async -> (seed: TraktEntry, items: [Suggestion])? {
        let seeds = await recentSeeds()
        guard !seeds.isEmpty else { return nil }
        let start: Int
        if let chosen, let i = seeds.firstIndex(where: { $0.imdb == chosen }) { start = i }
        else { start = (calendar.ordinality(of: .day, in: .era, for: clock()) ?? 0) % min(seeds.count, Self.becauseRotation) }
        // Si el elegido no tiene relacionados, el siguiente.
        for seed in seeds[start...] + seeds[..<start] {
            if let found = await related(to: seed) { return found }
        }
        return nil
    }

    /// Lo último que viste (títulos distintos): de dónde sale «Porque viste» y lo que se puede elegir.
    public func recentSeeds() async -> [TraktEntry] {
        // Sin historial en Trakt (o sin Trakt): lo que te gusta según la guía (H1).
        let liked = Taste.seeds(kv).filter { !unseeded.contains($0.imdb) }
        guard let trakt, trakt.linked else { return liked }
        let recent = (try? await remember("trakt:recent:\(Self.becauseChoices)", ttl: Self.mineTTL) { try await trakt.recentlyWatched(limit: Self.becauseChoices) }) ?? []
        let seen = recent.filter { !unseeded.contains($0.imdb) }
        return seen.isEmpty ? liked : seen
    }

    /// «Porque viste» con cualquier título (también uno que no esté en lo último que viste: desde su ficha).
    public func related(to seed: TraktEntry) async -> (seed: TraktEntry, items: [Suggestion])? {
        guard let trakt else { return nil }
        let related = (try? await remember("trakt:related:\(seed.imdb)", ttl: Self.recsTTL) { try await trakt.related(kind: seed.kind, imdb: seed.imdb) }) ?? []
        let items = related.map { suggestion($0, .recommended) }.filter { !dismissed.contains($0.imdb) }
        return items.isEmpty ? nil : (seed, items)
    }

    /// Cuántos de lo último que viste se ofrecen para «Porque vi…», y entre cuántos rota solo, uno por día.
    static let becauseChoices = 12, becauseRotation = 5

    /// «Tu año»: lo que viste desde el 1 de enero, del historial de Trakt (se guarda unas horas: son varias páginas).
    public func yearInReview(calendar: Calendar = .current) async -> YearInReview? {
        guard let trakt, trakt.linked else { return nil }
        let now = clock()
        guard let start = calendar.date(from: calendar.dateComponents([.year], from: now)) else { return nil }
        guard let plays = try? await remember("trakt:year:\(calendar.component(.year, from: now))", ttl: Self.recsTTL, { try await trakt.plays(since: start, until: now) }) else { return nil }
        return YearInReview.make(plays, year: calendar.component(.year, from: now), calendar: calendar)
    }

    private func suggestion(_ e: TraktEntry, _ reason: SuggestionReason) -> Suggestion {
        var s = Suggestion(kind: e.kind, imdb: e.imdb, title: e.title, year: e.year, runtime: e.runtime, overview: e.overview,
                           poster: String(format: Self.metahubPoster, e.imdb), wide: String(format: Self.metahubBackground, e.imdb),
                           logo: String(format: Self.metahubLogo, e.imdb), reason: reason, next: e.next)
        s.genres = e.genres
        s.traktRating = e.rating
        s.addedAt = e.listedAt
        return s
    }

    private func raw(listID: String, kind: String) async throws -> [Suggestion] {
        if listID.hasPrefix("lb:") { return try await letterboxdItems(slug: String(listID.dropFirst(3))) }
        if listID == Critics.listID, let http {
            let critics = Critics(http: http, trakt: trakt, kv: kv)
            // La lista de MDBList trae estrenos que aún no salen (The Batman: Part II, Dune: Part Three): esos no son «aprobados».
            let now = clock()
            return try await remember("critics:\(kind)", ttl: Self.slowTTL) { await critics.releasedOnly(try await critics.items(kind: kind), now: now) }
                .map { suggestion($0, .console(Critics.reason(kind: kind))) }
        }
        if let trakt, ["recs", "mine", "watchlist", Self.favoritesList, "trend", "popular"].contains(listID) || listID.hasPrefix("list:") {
            switch listID {
            case "recs": return try await remember("trakt:recs:\(kind)", ttl: Self.recsTTL) { try await trakt.recommendations(kind: kind) }.map { suggestion($0, .recommended) }
            case "mine": return try await remember("trakt:watching", ttl: Self.mineTTL) { try await trakt.watching() }.map { suggestion($0, .watching) }
            case "watchlist": return try await remember("trakt:watchlist", ttl: Self.mineTTL) { try await trakt.watchlist() }.map { suggestion($0, .inWatchlist) }
            // Los favoritos ya se guardan un momento en `Trakt` (y se preguntan con `last_activities`): sin otra caché aquí.
            case Self.favoritesList: return try await trakt.favorites().map { suggestion($0, .inList(Self.favoritesName)) }
            case "trend": return try await remember("trakt:trend:\(kind)", ttl: Self.recsTTL) { try await trakt.trending(kind: kind) }.map { suggestion($0, .trending) }
            case "popular": return try await remember("trakt:popular:\(kind)", ttl: Self.popularTTL) { try await trakt.popular(kind: kind) }.map { suggestion($0, .popular) }
            default:
                let id = String(listID.dropFirst("list:".count))
                let name = ((try? await remember("trakt:lists", ttl: Self.mineTTL) { try await trakt.lists() }) ?? []).first { $0.id == id }?.name ?? ""
                return try await remember("trakt:list:\(id)", ttl: Self.mineTTL) { try await trakt.listItems(id) }.map { suggestion($0, .inList(name)) }
            }
        }
        if let platform = Tmdb.platforms.first(where: { $0.brand == listID }) { return try await platformItems(platform, kind: kind) }
        if listID.hasPrefix("addon:"), let entry = await addonCatalogs().first(where: { $0.id == listID }) {
            return try await remember("\(listID):\(kind)", ttl: Self.recsTTL) { try await self.addonItems(entry, kind: kind) }
        }
        if let charts, listID == "chart:netflix" { return try await charts.netflix(kind: kind).map { chartSuggestion($0, kind: kind, platform: "Netflix") } }
        if let charts, listID.hasPrefix("jw:"), let p = Charts.justWatchPlatforms.first(where: { "jw:\($0.brand)" == listID }) {
            return try await charts.justWatch(brand: p.brand, kind: kind).map { chartSuggestion($0, kind: kind, platform: p.name) }
        }
        throw TraktError.invalid("Lista desconocida")
    }

    // MARK: catálogos de complementos
    struct AddonCatalog: Sendable { var id: String; var title: String; var addon: String; var base: String; var catalog: String; var kinds: [String] }

    static let skipAddons = ["cinemeta", "torrent", "opensubtitles", "local files"]
    static let traktAddon = "trakt integration"
    static let genericCatalogs: Set<String> = ["popular", "year", "language", "search", "new", "featured", "top seeded", "trending",
                                               "last videos", "calendar videos", "realdebrid", "anime"]

    /// Los catálogos de tus complementos que agregan algo: uno por nombre, con sus tipos y de qué complemento salen (las
    /// mismas reglas que la TV). Sin Stremio conectado o sin red: ninguno.
    func addonCatalogs() async -> [AddonCatalog] {
        guard let addons else { return [] }
        async let installedTask = try? addons.addons()   // los dos a la vez (antes en fila)
        async let platformsFound = platforms()
        guard let installed = await installedTask else { return [] }
        let covered: Set<String> = await platformsFound.isEmpty ? [] : Set(Tmdb.platforms.map { Charts.fold($0.name) })
        var found: [String: AddonCatalog] = [:], order: [String] = []
        for addon in installed where addon.url.hasPrefix("https://") {
            let name = addon.name, lower = name.lowercased()
            if Self.skipAddons.contains(where: { lower.contains($0) }) { continue }
            if lower == Self.traktAddon, trakt?.linked == true { continue }   // Trakt conectado: esas listas ya llegan de Trakt
            for cat in addon.catalogs {
                guard let id = cat["id"]?.string, let catName = cat["name"]?.string, let type = cat["type"]?.string,
                      type == "movie" || type == "series",
                      !(cat["extra"]?.array ?? []).contains(where: { $0["isRequired"]?.bool == true }) else { continue }
                let title = lower == Self.traktAddon && catName.hasPrefix("Trakt ") ? String(catName.dropFirst(6)).trimmingCharacters(in: .whitespaces) : catName
                if Self.genericCatalogs.contains(catName.lowercased()) || covered.contains(Charts.fold(title)) { continue }
                let key = "addon:\(Charts.fold(name)):\(id)"
                if found[key] == nil { found[key] = AddonCatalog(id: key, title: title, addon: name, base: addon.base, catalog: id, kinds: []); order.append(key) }
                found[key]?.kinds.append(type)
            }
        }
        return order.compactMap { found[$0] }
    }

    private func addonItems(_ entry: AddonCatalog, kind: String) async throws -> [Suggestion] {
        guard let http else { return [] }
        let kind = entry.kinds.contains(kind) ? kind : entry.kinds[0]
        let catalog = entry.catalog.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? entry.catalog
        guard let url = addonURL("\(entry.base)/catalog/\(kind)/\(catalog).json") else { return [] }
        let response = try await http.send(HTTPRequest(url: url, headers: ["User-Agent": "Orbital"], timeout: 12))
        guard response.status < 400, let json = JSON.parse(response.data) else { throw NetworkError("\(entry.addon) no respondió") }
        let reason: SuggestionReason = entry.title == "Watchlist" ? .inWatchlist : entry.title == "Recommendations" ? .recommended : .inList(entry.title)
        return (json["metas"]?.array ?? []).compactMap { m in
            guard let imdb = m["id"]?.string, imdb.range(of: #"^tt\d+$"#, options: .regularExpression) != nil, let name = m["name"]?.string else { return nil }
            let year = (m["releaseInfo"]?.string ?? m["year"]?.string).flatMap { Int($0.prefix(4)) }
            return Suggestion(kind: kind, imdb: imdb, title: name, year: year, runtime: nil, overview: m["description"]?.string ?? "",
                              poster: String(format: Self.metahubPoster, imdb), wide: String(format: Self.metahubBackground, imdb),
                              logo: String(format: Self.metahubLogo, imdb), reason: reason, next: nil)
        }
    }

    /// Un título de una lista con puesto, como `_chart_item` de la TV: «N.º 3 en Netflix», con puesto, movimiento y «Nuevo».
    private func chartSuggestion(_ e: ChartEntry, kind: String, platform: String) -> Suggestion {
        var s = Suggestion(kind: kind, imdb: e.imdb, title: e.title, year: e.year, runtime: nil, overview: "",
                           poster: String(format: Self.metahubPoster, e.imdb), wide: String(format: Self.metahubBackground, e.imdb),
                           logo: String(format: Self.metahubLogo, e.imdb), reason: .onPlatform(platform), next: nil, rank: e.rank)
        s.movement = e.movement
        s.isNew = e.isNew
        return s
    }

    /// «México» (para «Esta semana en México»), en español como el resto de los datos de la consola.
    static func countryName(_ iso2: String) -> String {
        Locale(identifier: "es_MX").localizedString(forRegionCode: iso2.uppercased()) ?? iso2.uppercased()
    }

    private func platformItems(_ platform: (brand: String, name: String, aliases: [String]), kind: String) async throws -> [Suggestion] {
        guard let tmdb, let info = await platforms()[platform.brand] else { return [] }
        return try await remember("tmdb:\(platform.brand):\(kind)", ttl: Self.popularTTL) {
            let rows = try await tmdb.discover(kind: kind, providerID: info.id, region: self.region()).prefix(20)
            return try Self.kept(await Self.suggestions(Array(rows), kind: kind, reason: .onPlatform(platform.name), tmdb: tmdb), of: rows.count)
        }
    }

    /// «Nuevo en tus plataformas»: lo nuevo de cada plataforma que tienes en tu país (series con episodios recientes y
    /// películas recién estrenadas), alternando plataformas, con «En Netflix» como motivo. Sin TMDB: nada.
    public func newOnPlatforms(kind: String) async -> [Suggestion] {
        guard let tmdb, tmdb.configured else { return [] }
        let found = await platforms()
        let mine = Set(Taste.platforms(kv))   // las que elegiste en la guía; sin elegir, todas las de tu país
        let available = Tmdb.platforms.filter { found[$0.brand] != nil && (mine.isEmpty || mine.contains($0.brand)) }
        let region = region(), now = clock()
        let platforms = available.compactMap { p in found[p.brand].map { (name: p.name, id: $0.id) } }
        return (try? await remember("tmdb:new:\(kind):\(region):\(mine.sorted().joined(separator: ","))", ttl: Self.popularTTL) {
            let lists = await withTaskGroup(of: (Int, [Suggestion]).self) { group in
                for (i, p) in platforms.enumerated() {
                    group.addTask {
                        let rows = (try? await tmdb.fresh(kind: kind, providerID: p.id, region: region, now: now)) ?? []
                        return (i, await Self.suggestions(Array(rows.prefix(Self.freshPerPlatform)), kind: kind, reason: .onPlatform(p.name), tmdb: tmdb))
                    }
                }
                var out: [(Int, [Suggestion])] = []
                for await r in group { out.append(r) }
                return out.sorted { $0.0 < $1.0 }.map(\.1)
            }
            var mixed: [Suggestion] = [], seen = Set<String>()
            for i in 0..<(lists.map(\.count).max() ?? 0) {
                for list in lists where i < list.count && seen.insert(list[i].imdb).inserted { mixed.append(list[i]) }
            }
            return try Self.kept(mixed, of: 0)   // vacío (TMDB no contestó): no se guarda
        }) ?? []
    }

    static let freshPerPlatform = 10

    /// Lo más popular de un estudio (Colecciones › Estudios).
    public func studioItems(companyID: Int, name: String) async -> [Suggestion] {
        guard let tmdb, tmdb.configured else { return [] }
        return (try? await remember("tmdb:studio:\(companyID)", ttl: Self.slowTTL) {
            let rows = try await tmdb.studio(companyID: companyID).prefix(20)
            return try Self.kept(await Self.suggestions(Array(rows), kind: "movie", reason: .console(name), tmdb: tmdb), of: rows.count)
        }) ?? []
    }

    /// «Lo mejor del género»: el Top 10 del año (TMDB, por nota con piso de votos y sus respaldos), con su puesto y el año de
    /// verdad. Nil sin TMDB o si falló (no se guarda: la próxima vez se vuelve a pedir).
    public func genreChart(slug: String) async -> GenreChart? {
        guard let tmdb, tmdb.configured, let genre = Tmdb.genres.first(where: { $0.slug == slug }) else { return nil }
        let year = Calendar.current.component(.year, from: clock())
        return try? await remember("tmdb:genre:\(slug):\(year)", ttl: Self.slowTTL) {
            let chart = try await tmdb.genreTop(movie: genre.movie, tv: genre.tv, year: year)
            let found = await Self.suggestions(chart.rows, reason: .console(genre.title), tmdb: tmdb)
            var items = Array(found.prefix(Self.genreTopCount))
            for i in items.indices { items[i].rank = i + 1 }   // el puesto después de saltar los que no tienen IMDb (1…n seguidos)
            let result = GenreChart(items: items, asked: year, year: chart.year, basis: chart.basis)
            if found.isEmpty || found.count * 2 < chart.rows.count { throw Partial(value: result) }   // a medias: no se guarda
            return result
        }
    }

    static let genreTopCount = 10

    /// «Temporadas»: lo más popular con la palabra clave de esa temporada (hasta 20). La palabra clave se guarda en el iPhone
    /// (no cambia); los títulos, en la caché del día.
    public func seasonItems(slug: String) async -> [Suggestion] {
        guard let tmdb, tmdb.configured, let season = Tmdb.seasons.first(where: { $0.slug == slug }) else { return [] }
        let kv = kv
        return (try? await remember("tmdb:season:\(slug)", ttl: Self.slowTTL) {
            let saved = kv.data("tmdb-keyword.\(slug)").flatMap { String(data: $0, encoding: .utf8) }.flatMap { Int($0) }
            var keyword = saved
            if keyword == nil { keyword = try await tmdb.keywordID(season.queries) }
            guard let keyword else { throw Partial(value: [Suggestion]()) }   // sin palabra clave: no se guarda el vacío
            if saved == nil { kv.set("tmdb-keyword.\(slug)", data: String(keyword).data(using: .utf8)) }
            let rows = try await tmdb.seasonTitles(keywordID: keyword)
            return Array(try Self.kept(await Self.suggestions(rows, reason: .console(season.title), tmdb: tmdb), of: rows.count).prefix(Self.seasonCount))
        }) ?? []
    }

    static let seasonCount = 20

    // MARK: próximos estrenos
    /// Lo que sale hoy y los próximos 14 días de las series que sigues en Trakt, con la hora de aquí. Sin Trakt: nada.
    /// `skip` días después de hoy y los `days` siguientes (las semanas que siguen, al deslizar la tira de «Próximos estrenos»).
    public func calendar(skip: Int = 0, days: Int = calendarDays, calendar: Calendar = .current) async throws -> [Airing] {
        guard let trakt, trakt.linked else { return [] }
        let now = clock()
        // Trakt va en hora universal: se pide desde un día antes para no perder lo de hoy.
        let start = Self.dayString(calendar.date(byAdding: .day, value: skip - 1, to: calendar.startOfDay(for: now))!, calendar: calendar)
        let off = Self.unfollowed(kv).union(Self.hidden(kv))
        let rows = try await remember("trakt:calendar:\(start):\(days)", ttl: Self.recsTTL) { try await trakt.calendar(start: start, days: days + 2) }
        return Self.airings(rows, now: now, calendar: calendar, skip: skip, days: days).filter { !dismissed.contains($0.series.imdb) && !off.contains($0.series.imdb) }   // ni las que dejaste de seguir o escondiste
    }

    static func dayString(_ date: Date, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = calendar.timeZone
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// Agrupa por serie y día (en la hora de aquí), de hoy (más `skip`) a `days` días, en orden de hora y luego de nombre.
    public static func airings(_ rows: [TraktAiring], now: Date, calendar: Calendar, skip: Int = 0, days: Int = calendarDays) -> [Airing] {
        guard let today = calendar.date(byAdding: .day, value: skip, to: calendar.startOfDay(for: now)),
              let end = calendar.date(byAdding: .day, value: days, to: today) else { return [] }
        var groups: [Airing] = [], index: [String: Int] = [:]
        for row in rows {
            let day = calendar.startOfDay(for: row.aired)
            guard day >= today, day < end else { continue }
            // Por temporada también: un especial (T0) y un episodio de la T3 el mismo día decían «T0 E2–E5» (30 nov 2026).
            let key = "\(row.show.imdb)|\(row.season)|\(day.timeIntervalSince1970)"
            if let i = index[key] {
                groups[i].first = min(groups[i].first, row.episode)
                groups[i].last = max(groups[i].last, row.episode)
                groups[i].count += 1
                if row.season == groups[i].season { groups[i].episodeTimes[row.episode] = min(groups[i].episodeTimes[row.episode] ?? row.aired, row.aired) }
                continue
            }
            let e = row.show
            let series = Suggestion(kind: "series", imdb: e.imdb, title: e.title, year: e.year, runtime: e.runtime, overview: e.overview,
                                    poster: String(format: metahubPoster, e.imdb), wide: String(format: metahubBackground, e.imdb), reason: .watching)
            index[key] = groups.count
            groups.append(Airing(series: series, season: row.season, first: row.episode, last: row.episode, count: 1, episodeTitle: row.episodeTitle,
                                 aired: row.aired, day: day, network: row.network, atDawn: calendar.component(.hour, from: row.aired) < dawnHour,
                                 episodeTimes: [row.episode: row.aired]))
        }
        return groups.sorted { ($0.aired, $0.series.title) < ($1.aired, $1.series.title) }
    }

    // MARK: mosaico
    /// Lo tuyo mezclado: tus recomendaciones, tu watchlist, tus listas y lo que sigues. Sin Trakt conectado, lo que
    /// está en tendencia (o lo popular en tus plataformas). Solo películas y series.
    public func mosaic() async -> [Suggestion] {
        var sources: [(String, String)] = []
        if let trakt, trakt.linked {
            sources = [("recs", "series"), ("recs", "movie"), ("watchlist", "series"), ("mine", "series")]
            let own = (try? await remember("trakt:lists", ttl: Self.mineTTL) { try await trakt.lists() }) ?? []
            sources += own.prefix(3).map { ("list:\($0.id)", "series") }
        } else if let trakt, trakt.configured {
            sources = [("trend", "series"), ("trend", "movie")]
        } else {
            let brands = await platforms().keys.sorted()
            sources = brands.flatMap { [($0, "series"), ($0, "movie")] }
        }
        let batches = await withTaskGroup(of: (Int, [Suggestion]).self) { group in
            for (i, source) in sources.enumerated() {
                group.addTask { (i, Array(((try? await self.suggestions(listID: source.0, kind: source.1)) ?? []).prefix(Self.mosaicPerSource))) }
            }
            var out = [[Suggestion]](repeating: [], count: sources.count)
            for await (i, b) in group { out[i] = b }
            return out
        }
        let mosaic = Self.interleave(batches, limit: Self.mosaicSize)
        if !mosaic.isEmpty { kv.set(Self.mosaicKey, data: try? JSONEncoder().encode(mosaic.map(SavedSuggestion.init))) }
        return mosaic
    }

    /// El último mosaico, guardado en el teléfono: al abrir la app se pinta al instante mientras llega el nuevo (sin red,
    /// se queda ese). Sin lo que marcaste «No me interesa» desde entonces.
    /// Guarda un mosaico que llegó de otra fuente (tu Orbital): la próxima vez aparece al instante, como el del iPhone.
    public func saveMosaic(_ mosaic: [Suggestion]) {
        guard !mosaic.isEmpty else { return }
        kv.set(Self.mosaicKey, data: try? JSONEncoder().encode(mosaic.map(SavedSuggestion.init)))
    }

    public func cachedMosaic() -> [Suggestion] {
        guard let data = kv.data(Self.mosaicKey), let saved = try? JSONDecoder().decode([SavedSuggestion].self, from: data) else { return [] }
        return saved.map(\.suggestion).filter { !dismissed.contains($0.imdb) }
    }

    static let mosaicKey = "foryou-mosaic"

    /// Una lista de sugerencias para guardar en el teléfono (Inicio la enseña al abrir mientras llega la nueva).
    public static func encode(_ list: [Suggestion]) -> Data? { try? JSONEncoder().encode(list.map(SavedSuggestion.init)) }
    public static func decode(_ data: Data?) -> [Suggestion] {
        guard let data, let saved = try? JSONDecoder().decode([SavedSuggestion].self, from: data) else { return [] }
        return saved.map(\.suggestion)
    }

    /// Una de cada fuente por turno (así el mosaico no es solo recomendaciones), sin repetir.
    public static func interleave(_ batches: [[Suggestion]], limit: Int) -> [Suggestion] { Interleave.suggestions(batches, limit: limit) }

    /// Los títulos de tu watchlist (para la etiqueta «En tu lista» en cualquier póster).
    public func watchlistKeys() async -> Set<String> {
        guard let trakt, trakt.linked else { return [] }
        return Set(((try? await remember("trakt:watchlist", ttl: Self.mineTTL) { try await trakt.watchlist() }) ?? []).map(\.imdb))
    }

    /// Qué títulos (IMDb) están en alguna de tus listas de Trakt: la ficha dice «Guardado» sin abrir «Guardar en…». Se pide
    /// una vez y lo comparten todas las fichas (las mismas listas que ya pide Para ti).
    public func listKeys() async -> Set<String> {
        guard let trakt, trakt.linked else { return [] }
        return (try? await remember("trakt:listkeys", ttl: Self.mineTTL) {
            let lists = try await trakt.lists()
            return await withTaskGroup(of: Set<String>.self) { group in
                for list in lists.prefix(Self.listKeysMax) { group.addTask { (try? await trakt.listMembers(list.id)) ?? [] } }
                var all = Set<String>()
                for await ids in group { all.formUnion(ids) }
                return all
            }
        }) ?? []
    }

    static let listKeysMax = 12

    /// Tus favoritos de Trakt (el corazón de la ficha), aparte de tu watchlist y de Mi lista (Stremio).
    public static let favoritesList = "favorites"
    /// El nombre de la lista en el porqué de cada póster («En «Favoritos»»).
    public static let favoritesName = "Favoritos"

    /// Qué títulos (IMDb) están en tus favoritos de Trakt: el corazón lleno en la ficha. Vacío sin Trakt o sin respuesta.
    public func favoriteKeys() async -> Set<String> {
        guard let trakt, trakt.linked else { return [] }
        return Set(((try? await trakt.favorites()) ?? []).map(\.imdb))
    }
}

// MARK: RS-A · el Índice de relevancia

extension ForYou {
    /// Cuántos días se esconden en el examen y de cuántas semillas anteriores se recomienda.
    static let backtestDays = 30, backtestSeeds = 8

    /// El examen con tu historial de Trakt: lo que viste en los últimos 30 días se esconde; con lo de antes, «Porque viste»
    /// recomienda, y se cuenta qué tanto acertó con lo que viste o guardaste después. Nil sin Trakt o sin historial suficiente.
    public func relevanceBacktest() async -> Double? {
        guard let trakt, trakt.linked else { return nil }
        let cut = clock().addingTimeInterval(-Double(Self.backtestDays) * 86_400)
        var entries: [TraktHistoryEntry] = []
        for page in 1...3 {
            guard let found = try? await trakt.history(page: page, limit: 100) else { break }
            entries += found.entries
            if !found.full || (found.entries.last.map { $0.at < cut } ?? true) && entries.count > 50 { break }
        }
        let after = Set(entries.filter { $0.at >= cut }.map(\.target.imdb))
        let saved = Set(((try? await trakt.watchlist()) ?? []).filter { ($0.listedAt ?? .distantPast) >= cut }.map(\.imdb))
        let before = entries.filter { $0.at < cut }
        let watchedBefore = Set(before.map(\.target.imdb))
        var seeds: [TraktEntry] = [], picked: Set<String> = []
        for e in before where picked.insert(e.target.imdb).inserted {
            seeds.append(TraktEntry(kind: e.kind, imdb: e.target.imdb, title: e.title, year: e.year, overview: ""))
            if seeds.count == Self.backtestSeeds { break }
        }
        var lists: [[String]] = []
        for seed in seeds {
            let related = (try? await trakt.related(kind: seed.kind, imdb: seed.imdb)) ?? []
            lists.append(related.map(\.imdb).filter { !watchedBefore.contains($0) && !dismissed.contains($0) })
        }
        return RelevanceIndex.backtest(recommendations: lists, hits: after.union(saved).subtracting(watchedBefore))
    }

    /// El índice completo: el examen más lo que pasa en este aparato.
    public func relevance() async -> RelevanceIndex {
        let log = RelevanceLog.load(kv)
        return RelevanceIndex(backtest: await relevanceBacktest(), use: log.use, keep: log.keep, freshness: log.freshness)
    }

    /// Lo que ves y haces con las recomendaciones se cuenta aquí (no sale del aparato).
    public func noteRelevance(_ change: @Sendable (inout RelevanceLog) -> Void) {
        var log = RelevanceLog.load(kv)
        change(&log)
        log.save(kv)
    }
}
