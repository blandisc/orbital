import Foundation
import OrbitalCore

/// La repisa de Colecciones: los premios (al instante, vienen con la app) y las listas famosas (de MDBList, guardadas una
/// semana en el iPhone), con lo que ya viste para pintar cada póster. Marcar algo como visto se ve al momento.
@MainActor
public final class RepisaModel: ObservableModel {
    /// Las listas de «Hoy» (por ánimo y recetas): llevan un tope de títulos, no son listas cortas.
    public static let todayPrefix = "hoy-"
    public private(set) var collections: [CanonCollection] { didSet { changed() } }
    public private(set) var watched: Set<String> = [] { didSet { changed() } }
    public private(set) var loaded = false { didSet { changed() } }
    /// Las listas famosas que no llegaron (sin red, MDBList caído) y no hay copia guardada: la pantalla ofrece «Reintentar».
    public private(set) var failedLists: Set<String> = [] { didSet { changed() } }
    /// «Esta semana» en Explorar (`ExploreTable`): las listas que tocan hoy, en orden, y sus títulos.
    public private(set) var weekly: [CanonCollection] = [] { didSet { changed() } }
    public private(set) var weeklyLists: [ExploreList] = [] { didSet { changed() } }
    /// Mientras se piden las listas de temporada: la que le toca al turno y no ha llegado guarda su lugar (sin esto salía la
    /// Navidad de Los Simpson, escrita en la tabla, y al llegar «Las 100 de Navidad» se cambiaba por ella; Fer, 15 dic 2026).
    public private(set) var seasonLoading = false { didSet { if seasonLoading != oldValue { changed() } } }
    /// Los capítulos de las listas de capítulos que ya viste («tt0096697:7:11»), según tu avance en Trakt: cuentan como vistos.
    private var episodesSeen: Set<String> = []

    /// Cuánto se guarda una lista famosa antes de volver a pedirla (cambian poco).
    public nonisolated static let listTTL: TimeInterval = 7 * 86400
    static func cacheKey(_ id: String) -> String { "canon-list-\(id)" }
    private struct Cached: Codable { var at: Date; var rows: [[String]] }

    private let services: Services
    private let watchedSource: @MainActor () async -> Set<String>?
    private let clockOverride: (@Sendable () -> Date)?
    /// El reloj de la app (`services.now()`: con `-demo-turn-ends-in`, adelantado), salvo el de las pruebas.
    private func clock() -> Date { clockOverride?() ?? services.now() }

    /// `watched`: lo que ya viste (por IMDb), el mismo de toda la app (`CollectionsModel.knownWatchedIDs`); nil: Trakt no contestó.
    public init(_ services: Services, watched: @escaping @MainActor () async -> Set<String>?, clock: (@Sendable () -> Date)? = nil) {
        self.services = services; self.watchedSource = watched; self.clockOverride = clock
        collections = Canon.awards() + Canon.lists.map { CanonCollection(id: $0.id, family: .list, grouping: $0.grouping, items: [], total: $0.total) }
        super.init()
        for list in Canon.lists { if let items = cached(list.id, fresh: false) { replace(list.id, items) } }
        if let table = savedTable(fresh: false) { arrange(table) }
    }

    public func collection(_ id: String) -> CanonCollection? {
        collections.first { $0.id == id } ?? weekly.first { $0.id == id } ?? extra[id]
    }
    public func weeklyList(_ id: String) -> ExploreList? { weeklyLists.first { $0.id == id } ?? wheelLists.first { $0.id == id } }

    /// «Ver todas las listas» (LR-A): todas las que rotan, en el orden de la tabla.
    public private(set) var wheelLists: [ExploreList] = [] { didSet { changed() } }
    /// Las que abriste desde «Ver todas las listas» y no tocan en este turno.
    public private(set) var extra: [String: CanonCollection] = [:] { didSet { changed() } }

    // MARK: el turno (LR-A)

    /// El turno con el que se armó Descubre (mañana, tarde o noche, en tu zona).
    public private(set) var turn: Motor.Turn?
    func currentTurn() -> Motor.Turn { Motor.turn(of: clock().timeIntervalSince1970, zone: Motor.zone()) }
    /// Segundos para que acabe el turno de Descubre (la vista espera eso y llama a `turnOver`).
    public var secondsToTurnEnd: TimeInterval { max(0, (turn?.ends ?? 0) - clock().timeIntervalSince1970) }
    /// Acabó el turno con Explorar abierto: Descubre trae las listas del turno nuevo sin salir.
    public func turnOver() async {
        guard let turn, clock().timeIntervalSince1970 >= turn.ends else { return }
        weeklyAt = nil
        await loadWeekly()
    }
    static let listKey = "lista:"
    /// Lo que estuvo en pantalla de Descubre (cansa para el siguiente turno si no lo abres).
    public func noteListsShown(_ ids: [String]) {
        let ids = ids.filter { !$0.hasPrefix(Self.todayPrefix) }
        guard !ids.isEmpty, let turn else { return }
        let now = clock().timeIntervalSince1970
        services.forYou.impressions.shown("lists", ids: ids.map { Self.listKey + $0 }, at: now, turnStart: turn.start,
                                          day: Motor.dayNumber(now, offset: Motor.zone()(now)))
    }
    /// La abriste: ya no se cansa.
    public func noteListOpened(_ id: String) {
        guard !id.hasPrefix(Self.todayPrefix) else { return }
        services.forYou.impressions.opened(Self.listKey + id, at: clock().timeIntervalSince1970)
    }

    /// Los títulos de una lista de la tabla (los de Descubre, los guardados o, si no, se piden): para «Ver todas las listas» y
    /// los momentos de Inicio (Sight & Sound, Cahiers, 1001).
    public func listItems(_ id: String) async -> [CanonCollection.Item] {
        if let c = collection(id), !c.items.isEmpty { return c.items }
        if let items = cached(id, fresh: false), !items.isEmpty { return items }
        guard let table = savedTable(fresh: false), let list = table.lists.first(where: { $0.id == id }) else { return [] }
        if let written = list.written { return written }
        let parts = (list.mdblist ?? list.trakt ?? "").split(separator: "/").map(String.init)
        guard parts.count == 2 else { return [] }
        let items: [CanonCollection.Item]?
        if list.mdblist != nil { items = try? await Canon.list(http: services.http, user: parts[0], slug: parts[1]) }
        else if let trakt = services.trakt { items = try? await Canon.list(trakt: trakt, user: parts[0], slug: parts[1]) }
        else { items = nil }
        guard let items, !items.isEmpty else { return [] }
        save(id, items)
        return items
    }

    /// Abre una lista que no toca en este turno («Ver todas las listas»).
    public func loadList(_ id: String) async {
        guard collection(id)?.items.isEmpty ?? true else { return }
        let items = await listItems(id)
        if !items.isEmpty, weekly.first(where: { $0.id == id }) == nil {
            extra[id] = CanonCollection(id: id, family: .list, grouping: .rank, items: items)
        }
    }

    /// Cuánto vale la tabla de «Esta semana» antes de volver a pedirla.
    public nonisolated static let tableTTL: TimeInterval = 86400
    static let tableKey = "explore-table"
    private struct SavedTable: Codable { var at: Date; var table: ExploreTable }

    /// Cuánto vale lo de «Esta semana» ya armado antes de volver a revisarlo al regresar a Explorar.
    public nonisolated static let weeklyMaxAge: TimeInterval = 600
    private var weeklyAt: Date?
    /// Cuántas de Descubre salen por turno (`rotate` de la tabla).
    private var rotate = Motor.listsPerTurn

    /// La tabla (guardada un día; sin red, la última que llegó) y las listas que tocan esta semana, con sus títulos.
    /// Con lo de hace menos de diez minutos no hace nada: antes cada visita a Explorar volvía a leer la tabla y cada lista del
    /// disco en el hilo de la pantalla, las volvía a poner (repintando Explorar) y le pedía a Trakt tu avance (~0.2 s de
    /// pantalla congelada en cada visita en la Mac, 23 nov 2026).
    public func loadWeekly() async {
        if let weeklyAt, clock().timeIntervalSince(weeklyAt) < Self.weeklyMaxAge, !weekly.isEmpty, turn?.number == currentTurn().number { return }
        var table = savedTable(fresh: true)
        if table == nil, let response = try? await services.http.send(HTTPRequest(url: ExploreTable.url, headers: ["User-Agent": "Orbital"], timeout: 15)),
           response.status == 200, let fetched = ExploreTable.parse(response.data) {
            table = fetched
            let saved = SavedTable(at: clock(), table: fetched)
            services.caches.set(Self.tableKey) { try? JSONEncoder().encode(saved) }
        }
        guard let table = table ?? savedTable(fresh: false) else { return }
        seasonLoading = true
        defer { seasonLoading = false }
        arrange(table)
        await withTaskGroup(of: (String, [CanonCollection.Item]?).self) { group in
            for list in weeklyLists where list.items == nil && cached(list.id, fresh: true) == nil {
                group.addTask { [http = services.http, trakt = services.trakt] in
                    let parts = (list.mdblist ?? list.trakt ?? "").split(separator: "/").map(String.init)
                    guard parts.count == 2 else { return (list.id, nil) }
                    if list.mdblist != nil { return (list.id, try? await Canon.list(http: http, user: parts[0], slug: parts[1])) }
                    guard let trakt else { return (list.id, nil) }
                    return (list.id, try? await Canon.list(trakt: trakt, user: parts[0], slug: parts[1]))
                }
            }
            for await (id, items) in group {
                guard let items, !items.isEmpty else { continue }
                save(id, items)
                if let i = weekly.firstIndex(where: { $0.id == id }) { weekly[i].items = items; weekly[i].total = items.count }
            }
        }
        // NS-A: las de temporada que se arman solas (Temporadas de TMDB: «christmas», «halloween»), guardadas un día.
        for list in weeklyLists where list.season != nil && list.items == nil && cached(list.id, fresh: true, ttl: 86400) == nil {
            let found = await services.forYou.seasonItems(slug: list.season ?? "")
            let items = found.enumerated().map { n, s in CanonCollection.Item(imdb: s.imdb, kind: s.kind, title: s.title, year: s.year, rank: n + 1) }
            guard !items.isEmpty else { continue }
            save(list.id, items)
            if let i = weekly.firstIndex(where: { $0.id == list.id }) { weekly[i].items = items; weekly[i].total = items.count }
        }
        seasonLoading = false   // ya llegó (o no) todo lo de temporada: «Esta temporada» elige con lo que hay
        // Nunca una tarjeta vacía: la que no llegó y no tiene copia guardada no sale.
        await loadToday(table)
        weekly.removeAll { $0.items.isEmpty }
        weeklyAt = clock()
        await loadEpisodesSeen()
    }

    /// Tu avance en cada serie de las listas de capítulos (una llamada por serie): lo visto se pinta y cuenta como en una película.
    private func loadEpisodesSeen() async {
        guard let trakt = services.trakt else { return }
        let shows = Set(weekly.flatMap(\.items).compactMap { $0.episode?.show })
        guard !shows.isEmpty else { return }
        var seen = Set<String>()
        await withTaskGroup(of: [String].self) { group in
            for show in shows {
                group.addTask { (try? await trakt.showProgress(show, imdb: show)).map { p in p.completed.map(p.videoID) } ?? [] }
            }
            for await ids in group { seen.formUnion(ids) }
        }
        episodesSeen = seen
        watched.formUnion(seen)
    }

    /// Cuántos títulos lleva una lista de «Hoy».
    public nonisolated static let todayCount = 20
    /// Cuántas filas de más se piden para «Hoy» (lo que ya viste se quita después).
    nonisolated static let todayMargin = 10

    /// «Hoy» (LD-C y LV-A, Fernando, 25 nov 2026: «no sé qué ver»): las recetas del día, antes de las listas famosas. Sin
    /// «Porque viste…» (Fernando, 26 nov 2026: ya vive en Inicio; aquí van grupos hechos por ánimo, «MOOD» en la tabla). Sin lo que ya viste. Se guardan el día: mañana salen otras.
    private func loadToday(_ table: ExploreTable) async {
        // Lo visto aún no llega si Explorar abrió hace un momento (lo trae `load()`, más abajo): se pide aquí.
        if watched.isEmpty { watched = (await watchedSource() ?? []).union(episodesSeen) }
        let watchedNow = watched
        let hide: ([CanonCollection.Item]) -> [CanonCollection.Item] = { items in
            Array(items.filter { !watchedNow.contains($0.imdb) }.prefix(Self.todayCount)).enumerated().map { i, it in var x = it; x.rank = i + 1; return x }
        }
        // OE-A (8 dic 2026): «Para hoy» son las de ánimo, dos por turno con el motor. Se piden todas: `exploreEntries` elige dos
        // que traigan algo (una vacía cede su lugar, Fer, 8 dic 2026).
        let recipes = table.moodRecipes
        let want = Self.todayCount + Self.todayMargin
        let tmdb = services.tmdb
        // Primero lo de la primera vuelta de cada una (se enseña ya); lo que falta para llegar a `want` se pide después, sin
        // detener lo que ya se puede ver (revisión 3 del 14 dic 2026).
        var pending: [(id: String, cursor: FilterCursor, rows: [FilterRow], items: [CanonCollection.Item])] = []
        await withTaskGroup(of: (String, [CanonCollection.Item]?, FilterCursor?, [FilterRow]).self) { group in
            for recipe in recipes where cached(recipe.list.id, fresh: true, ttl: 86400) == nil {
                group.addTask {
                    let cursor = FilterCursor(recipe.filter, tmdb: tmdb, count: FilterCount())   // un estante no necesita el número
                    guard let rows = try? await cursor.next(want) else { return (recipe.list.id, nil, nil, []) }
                    return (recipe.list.id, await Self.items(rows, tmdb: tmdb), cursor, rows)
                }
            }
            for await (id, items, cursor, rows) in group {
                // A medias no queda como fresco: si la segunda vuelta no llega, la próxima vez se vuelve a pedir.
                let partial = cursor.map { rows.count < want && !$0.exhausted } ?? false
                if let items, !items.isEmpty { save(id, items, fresh: !partial) }
                if let cursor, partial { pending.append((id, cursor, rows, items ?? [])) }
            }
        }
        showToday(recipes, hide)
        guard !pending.isEmpty else { return }
        await withTaskGroup(of: (String, [CanonCollection.Item]?, Bool).self) { group in
            for p in pending {
                group.addTask {
                    // Falló: queda lo de la primera vuelta, vencido. Fresco solo si quedó completo: llegó a `want` o se acabó
                    // (vacío o corto porque una búsqueda falló no es «todo»; revisión 6 del 14 dic 2026).
                    guard let more = try? await p.cursor.next(want - p.rows.count, fill: true) else { return (p.id, nil, false) }
                    let complete = p.rows.count + more.count >= want || p.cursor.exhausted
                    if more.isEmpty { return (p.id, complete ? p.items : nil, complete) }
                    return (p.id, await Self.items(p.rows + more, tmdb: tmdb), complete)
                }
            }
            for await (id, items, complete) in group { if let items, !items.isEmpty { save(id, items, fresh: complete) } }
        }
        showToday(recipes, hide)
    }

    /// Las filas de un estante de «Hoy», ya como títulos (con su IMDb).
    nonisolated static func items(_ rows: [FilterRow], tmdb: Tmdb) async -> [CanonCollection.Item]? {
        await ForYou.suggestions(rows.map(\.row), reason: .popular, tmdb: tmdb).map { .init(imdb: $0.imdb, kind: $0.kind, title: $0.title, year: $0.year) }
    }

    /// Pone los estantes de «Hoy» con lo que ya se tiene.
    private func showToday(_ recipes: [ExploreRecipe], _ hide: ([CanonCollection.Item]) -> [CanonCollection.Item]) {
        let today: [(ExploreList, [CanonCollection.Item])] = recipes.compactMap { r in
            let items = hide(cached(r.list.id, fresh: false) ?? [])
            return items.isEmpty ? nil : (r.list, items)
        }
        weeklyLists.removeAll { $0.id.hasPrefix(Self.todayPrefix) }
        weekly.removeAll { $0.id.hasPrefix(Self.todayPrefix) }
        let at = weeklyLists.firstIndex { !$0.dated } ?? weeklyLists.count
        weeklyLists.insert(contentsOf: today.map(\.0), at: at)
        weekly.insert(contentsOf: today.map { CanonCollection(id: $0.0.id, family: .list, grouping: .rank, items: $0.1) }, at: at)
    }

    /// Las de esta semana con lo que ya se tiene (escritas en la tabla o guardadas).
    /// Las de «Hoy» que ya estaban se quedan mientras se vuelven a pedir (antes desaparecían y regresaban en cada recarga).
    private func arrange(_ table: ExploreTable) {
        let todayLists = weeklyLists.filter { $0.id.hasPrefix(Self.todayPrefix) }
        let todayItems = weekly.filter { $0.id.hasPrefix(Self.todayPrefix) }
        let now = currentTurn()
        let previousStart = Motor.turn(of: now.start - 1, zone: Motor.zone()).start
        // La memoria del turno: lo mostrado dentro de él cuenta con su vez anterior, así no se reacomoda a media franja.
        // Las candidatas (las de temporada en su orden y toda la rueda): `exploreEntries` elige las que traen algo sin ver.
        weeklyLists = table.candidates(clock(), turn: now, previousStart: previousStart,
                                       records: services.forYou.impressions.records(prefix: Self.listKey))
        rotate = table.rotate
        wheelLists = table.wheel
        turn = now
        weekly = weeklyLists.map { list in
            let items = list.written ?? cached(list.id, fresh: false) ?? []
            return CanonCollection(id: list.id, family: .list, grouping: .rank, items: items)
        }
        let at = weeklyLists.firstIndex { !$0.dated } ?? weeklyLists.count
        weeklyLists.insert(contentsOf: todayLists, at: at)
        weekly.insert(contentsOf: todayItems, at: min(at, weekly.count))
    }

    // MARK: Explorar (OE-A, 8 dic 2026)

    /// Dónde va una entrada en Explorar: Temporada, Para hoy o Descubre.
    public enum ExploreSection: Sendable { case season, today, discover }
    /// Una entrada de lista: su lista, su lugar y las ~6 sin ver que eligió el motor (nunca una que ya enseñó otra de arriba).
    public struct ExploreEntry: Identifiable, Sendable {
        public let list: ExploreList, section: ExploreSection, picks: [CanonCollection.Item], total: Int
        public var id: String { list.id }
    }
    private var exploreMemo: (key: [String], entries: [ExploreEntry])?
    static func section(of list: ExploreList) -> ExploreSection {
        list.dated ? .season : list.id.hasPrefix(todayPrefix) ? .today : .discover
    }
    static func order(_ s: ExploreSection) -> Int { switch s { case .season: 0; case .today: 1; case .discover: 2 } }

    /// Las entradas de Explorar de arriba abajo con sus películas (`Motor.explorePicks`: lo visto no sale y ninguna película
    /// se repite en la pantalla; el cansancio y el revuelto del turno eligen cuáles).
    /// Cuántas sin ver por entrada. La Mac pide más (`Motor.entryCountWide`): con 6, la fila de pósters dejaba media ventana
    /// vacía (10 dic 2026). La regla no cambia: ninguna se repite en la pantalla.
    public var entryCount = Motor.entryCount
    public var exploreEntries: [ExploreEntry] {
        var lists = weeklyLists.compactMap { l in weekly.first { $0.id == l.id }.map { (l, $0) } }.filter { !$0.1.items.isEmpty }
        let key = lists.map { "\($0.0.id):\($0.1.items.count)" } + ["w\(watched.count)", "t\(turn?.number ?? 0)", "c\(entryCount)", "s\(seasonLoading)"]
        if let exploreMemo, exploreMemo.key == key { return exploreMemo.entries }
        let start = turn?.start ?? 0
        // Regla de Explorar (Fer, 8 dic 2026: en diciembre no salía ninguna de Navidad): cada parte elige en el orden del motor
        // entre las que traen algo sin ver. Una que llegó vacía (sin red, sin Trakt) o que ya viste toda cede su lugar a la
        // siguiente; nunca queda una parte vacía mientras alguna candidata traiga algo. Temporada una (`pickSeason`), Para hoy
        // dos y Descubre `rotate` (`pickLists`), con `filled`. La misma cuenta que la TV (`ForYou._explore_entries`).
        let seen = Set(watched.map { Motor.titleID(key: $0) })
        let filled = Set(lists.filter { $0.1.items.contains { !seen.contains(Motor.titleID(key: $0.imdb)) } }.map(\.0.id))
        let now = turn ?? currentTurn()
        let previousStart = Motor.turn(of: now.start - 1, zone: Motor.zone()).start
        let records = services.forYou.impressions.records(prefix: Self.listKey)
        func ids(_ s: ExploreSection) -> [String] { lists.filter { Self.section(of: $0.0) == s }.map(\.0.id) }
        // Las de temporada que aún no llegan cuentan como llenas mientras se piden: si le toca a una de ellas, la parte espera
        // en lugar de enseñar otra que luego se cambia (Fer, 15 dic 2026). Las que siguen vacías al terminar ceden su lugar.
        let seasonAll = weeklyLists.filter { Self.section(of: $0) == .season }.map(\.id)
        let waiting = seasonLoading ? Set(seasonAll).subtracting(ids(.season)) : []
        // Al terminar, la misma cuenta de siempre (y la de la TV): solo las que trajeron algo.
        var keep = Set(Motor.pickSeason(seasonLoading ? seasonAll : ids(.season), turn: now.number, turnStart: now.start, previousStart: previousStart,
                                        records: records, filled: filled.union(waiting)))
        keep.formUnion(Motor.pickLists(ids(.today), turn: now.number, turnStart: now.start, previousStart: previousStart,
                                       records: records, count: Motor.todayPerTurn, filled: filled))
        keep.formUnion(Motor.pickLists(ids(.discover), turn: now.number, turnStart: now.start, previousStart: previousStart,
                                       records: records, count: rotate, filled: filled))
        lists = lists.filter { keep.contains($0.0.id) }.sorted { Self.order(Self.section(of: $0.0)) < Self.order(Self.section(of: $1.0)) }
        let picks = Motor.explorePicks(lists.map { (id: $0.0.id, items: $0.1.items.map(\.imdb)) }, watched: watched,
                                       turn: turn?.number ?? 0, fatigue: services.forYou.impressions.fatigue(turnStart: start), count: entryCount)
        let entries = zip(lists, picks).map { pair, ids in
            let (list, collection) = pair
            let section = Self.section(of: list)
            let byID = Dictionary(collection.items.map { ($0.imdb, $0) }, uniquingKeysWith: { a, _ in a })
            return ExploreEntry(list: list, section: section, picks: ids.compactMap { byID[$0] }, total: collection.total)
        }.filter { !$0.picks.isEmpty }
        exploreMemo = (key, entries)
        return entries
    }

    /// Lo que ya enseñan las entradas: el momento, que va abajo, elige de lo demás (nunca la misma película dos veces).
    public var exploreTaken: Set<String> { Set(exploreEntries.flatMap { $0.picks.map(\.imdb) }) }

    private func savedTable(fresh: Bool) -> ExploreTable? {
        guard let data = services.caches.data(Self.tableKey), let saved = try? JSONDecoder().decode(SavedTable.self, from: data) else { return nil }
        if fresh, clock().timeIntervalSince(saved.at) > Self.tableTTL { return nil }
        return saved.table
    }

    /// Cuántos títulos distintos del canon ya viste (uno que está en tres colecciones cuenta una vez).
    public var seenTotal: Int { Set(collections.flatMap(\.items).map(\.imdb)).intersection(watched).count }

    /// Lo que viste y las listas (las que no estén guardadas o ya caducaron).
    public func load() async {
        await withTaskGroup(of: (String, [CanonCollection.Item]?).self) { group in
            for list in Canon.lists where cached(list.id, fresh: true) == nil {
                group.addTask { [http = services.http, trakt = services.trakt] in
                    switch list.source {
                    case .mdblist: return (list.id, try? await Canon.list(http: http, user: list.user, slug: list.slug))
                    case .trakt:
                        guard let trakt else { return (list.id, nil) }
                        return (list.id, try? await Canon.list(trakt: trakt, user: list.user, slug: list.slug))
                    case .mine:
                        // Una de tus listas, por su nombre: se copia en orden y ya no se vuelve a pedir (ver `cached`).
                        guard let trakt, let own = try? await trakt.ownLists().first(where: { Canon.matches($0.name, list.source) }),
                              let entries = try? await trakt.listItems(own.id) else { return (list.id, nil) }
                        var seen = Set<String>()
                        return (list.id, entries.filter { $0.imdb.hasPrefix("tt") && seen.insert($0.imdb).inserted }.enumerated()
                            .map { i, e in .init(imdb: e.imdb, kind: e.kind, title: e.title, year: e.year, rank: i + 1) })
                    }
                }
            }
            for await (id, items) in group {
                guard let items, !items.isEmpty else {
                    // Sin copia guardada, falló de verdad; con copia (aunque vieja), se sigue mostrando esa.
                    if collection(id)?.items.isEmpty ?? true { failedLists.insert(id) }
                    continue
                }
                failedLists.remove(id)
                replace(id, items)
                save(id, items)
            }
        }
        // Sin red Trakt no contesta: «no sé» no es «no has visto nada» (antes todo quedaba en gris y en 0, 30 nov 2026).
        if let fresh = await watchedSource() { watched = fresh.union(episodesSeen) } else { watched.formUnion(episodesSeen) }
        loaded = true
    }

    /// Lo acabas de ver (o lo marcaste): se pinta ya, sin esperar a Trakt.
    public func markSeen(_ imdb: String) { watched.insert(imdb) }

    /// En qué otras colecciones está un título (la ficha rápida: «También en Criterion»).
    public func others(_ imdb: String, besides id: String) -> [String] {
        collections.filter { $0.id != id && $0.items.contains { $0.imdb == imdb } }.map(\.id)
    }

    private func replace(_ id: String, _ items: [CanonCollection.Item]) {
        guard let i = collections.firstIndex(where: { $0.id == id }) else { return }
        collections[i].items = items
        // Ya cargada, cuenta lo que trae: con el número fijo (Criterion 1000, NYT 100) y menos títulos usables (sin IMDb,
        // repetidos, tu lista con 98), la barra se quedaba en «98/100» con todo visto (revisión del 30 nov 2026).
        collections[i].total = items.count
    }

    private func cached(_ id: String, fresh: Bool, ttl: TimeInterval = RepisaModel.listTTL) -> [CanonCollection.Item]? {
        guard let data = services.caches.data(Self.cacheKey(id)), let saved = try? JSONDecoder().decode(Cached.self, from: data) else { return nil }
        // Las que vienen de tus listas se quedan fijas: no caducan.
        let fixed = Canon.lists.first { $0.id == id }.map { if case .mine = $0.source { true } else { false } } ?? false
        if fresh, !fixed, clock().timeIntervalSince(saved.at) > ttl { return nil }
        return saved.rows.compactMap { r in
            guard r.count == 5 else { return nil }
            return .init(imdb: r[0], kind: r[1], title: r[2], year: Int(r[3]), rank: Int(r[4]))
        }
    }

    /// `fresh: false` guarda para enseñarse ya, pero como vencido: la próxima carga lo vuelve a pedir.
    private func save(_ id: String, _ items: [CanonCollection.Item], fresh: Bool = true) {
        let rows = items.map { [$0.imdb, $0.kind, $0.title, $0.year.map(String.init) ?? "", $0.rank.map(String.init) ?? ""] }
        let cached = Cached(at: fresh ? clock() : .distantPast, rows: rows)
        services.caches.set(Self.cacheKey(id)) { try? JSONEncoder().encode(cached) }
    }
}
