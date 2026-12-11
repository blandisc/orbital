import Foundation
import OrbitalCore

/// «Para ti»: el mosaico y las listas (Trakt y plataformas). Solo películas y series.
///
/// Con tu Orbital conectada, la curaduría se calcula una vez allá y aquí solo se enseña (mismas listas y
/// caché que la TV, por `RemoteForYou`); sin ella, o si no contesta, se calcula aquí mismo con `ForYou` local
/// (lo de siempre, sin aviso de error: la persona ni se entera de que falló el salto a la consola).
/// El porqué en un póster: sale pronto (ese día) o su puesto en una plataforma.
public enum PosterBadge: Sendable, Equatable {
    case airs(Date)
    case rank(Int, platform: String)
}

@MainActor
public final class ParaTiModel: ObservableModel {
    public enum Mode: Equatable { case mosaic, lists }
    /// De dónde salió lo que ves: la consola (misma curaduría que la TV) o este iPhone (lógica local).
    public enum Source: Equatable, Sendable { case console, phone }

    /// Abre en Listas (lo que más se usa); el mosaico, con el botón de arriba.
    public var mode: Mode = .lists { didSet { if mode != oldValue { modeChanged() } } }
    public private(set) var mosaic: [Suggestion] = [] { didSet { if mosaic != oldValue { changed() } } }
    public private(set) var lists: [ForYouList] = [] { didSet { if lists != oldValue { hubsMemo = nil; changed() } } }
    /// Los estantes del feed de Listas, en su orden (`ShelfPlanner`). Los vacíos se descartan al terminar de cargar.
    public private(set) var shelves: [ShelfPlan] = [] { didSet { if shelves != oldValue { visibleMemo = nil; changed() } } }
    /// «Todo», «Series» o «Películas» (`all`, `series`, `movie`): los estantes con `split` enseñan eso; «Todo» alterna ambos.
    public private(set) var kind = "all" { didSet { if kind != oldValue { visibleMemo = nil; changed() } } }
    /// Las listas que aún se están pidiendo (su estante enseña esqueletos, no un hueco).
    public private(set) var loadingKeys = Set<String>() { didSet { if loadingKeys != oldValue { visibleMemo = nil; changed() } } }
    public private(set) var railItems: [String: [Suggestion]] = [:] { didSet { visibleMemo = nil; changed() } }   // se escribe con `put` (por llave) o comparando antes
    public private(set) var watchlistKeys = Set<String>() { didSet { if watchlistKeys != oldValue { changed() } } }
    public private(set) var traktLinked = false { didSet { if traktLinked != oldValue { changed() } } }
    public private(set) var isLoading = false { didSet { if isLoading != oldValue { visibleMemo = nil; changed() } } }
    /// Los episodios que salen de las series que sigues (Trakt), hoy y los próximos 14 días.
    public private(set) var airings: [Airing] = [] { didSet { if airings != oldValue { changed() } } }
    /// «Porque viste X» para «Decide por mí»: lo último que viste y lo que Trakt relaciona con él (nil sin Trakt o sin
    /// relacionados). «Por lo que viste», con su mazo para elegir, vive en Inicio (`BecauseModel`).
    public private(set) var because: (seed: TraktEntry, items: [Suggestion])? { didSet { if because?.seed.imdb != oldValue?.seed.imdb || because?.items != oldValue?.items { changed() } } }
    /// «Nuevo en tus plataformas» (TMDB): series con episodios recientes y películas recién llegadas, de tus plataformas.
    var motor: MotorState { didSet { if motor != oldValue { changed() } } }   // motor fresco (ParaTiModel+Motor.swift)
    public private(set) var newOnPlatforms: [Suggestion] = [] { didSet { if newOnPlatforms != oldValue { changed() } } }
    /// El porqué de cada título en un póster (lo más fuerte: que sale pronto, o su puesto en una plataforma), por IMDb.
    public private(set) var badges: [String: PosterBadge] = [:] { didSet { if oldValue != badges { changed() } } }
    public private(set) var error: String? { didSet { if error != oldValue { changed() } } }
    /// El mosaico es lo que está en tendencia en Trakt (nada tuyo todavía): la pantalla invita a conectar tus fuentes.
    public private(set) var isGeneric = false { didSet { if isGeneric != oldValue { changed() } } }
    /// De dónde vino lo que se ve ahora: la pantalla lo enseña en un pie discreto.
    public private(set) var source: Source = .phone { didSet { if source != oldValue { changed() } } }
    let services: Services

    public init(_ services: Services) {
        self.services = services
        motor = MotorState(turn: ForYou.localTurn(services.now()))   // un solo reloj: el de la app
        super.init()
        account = currentAccount
        restoreSnapshot()
        // El corazón de una ficha (o «Quitar de favoritos» en «Tuyo»): la lista de Favoritos cambia al momento, sin recargar.
        notifications.observe(FavoriteChange.name) { [weak self] note in
            guard let change = FavoriteChange.read(note) else { return }
            MainActor.assumeIsolated { self?.setFavorite(change.suggestion, shown: change.add) }
        }
        listenToMyList()
    }
    /// Se dejan de escuchar al irse el modelo.
    let notifications = NotificationTokens()
    /// El muro de la portada de la última vez (mismo muro al volver del mosaico o de otra pestaña).
    public let coverWall = CoverWallMemory()
    private var hiddenFavorites: [String: (Int, Suggestion)] = [:]

    /// Un título que entra o sale de tus favoritos («Tuyo › Favoritos»): sale al instante y, con «Deshacer», vuelve a su lugar.
    public func setFavorite(_ s: Suggestion, shown: Bool) {
        let k = key(listID: ForYou.favoritesList, splits: false)
        var items = railItems[k] ?? []
        if shown {
            guard !items.contains(where: { $0.imdb == s.imdb }) else { return }
            let (i, saved) = hiddenFavorites.removeValue(forKey: s.imdb) ?? (0, s)
            items.insert(saved, at: min(i, items.count))
        } else if let i = items.firstIndex(where: { $0.imdb == s.imdb }) {
            hiddenFavorites[s.imdb] = (i, items.remove(at: i))
        } else { return }
        put(&railItems, k, items)
    }

    /// Pruebas: lo que trae un estante sin pasar por la red.
    func seedRailForTesting(listID: String, splits: Bool, _ items: [Suggestion]) { railItems[key(listID: listID, splits: splits)] = items }
    func seedForTesting(source: Source, newOnPlatforms: [Suggestion]) { self.source = source; self.newOnPlatforms = newOnPlatforms }

    // MARK: lo de la última vez
    /// Los estantes de la última vez (sus listas y lo que traían), guardados en el teléfono: Para ti abre con ellos al instante
    /// y cada uno se cambia por el nuevo en cuanto llega (antes, la pestaña abría vacía hasta que contestaba la red).
    static let snapshotKey = "paraTi-snapshot"
    private struct Snapshot: Codable { var console: Bool; var kind: String; var lists: [ForYouList]; var rails: [String: Data] }

    private func restoreSnapshot() {
        guard let data = services.caches.data(Self.snapshotKey), let saved = try? JSONDecoder().decode(Snapshot.self, from: data),
              saved.kind == kind else { return }
        source = saved.console ? .console : .phone
        lists = saved.lists
        shelves = ShelfPlanner.plan(saved.lists)
        railItems = saved.rails.mapValues { ForYou.decode($0) }.filter { !$0.value.isEmpty }
        staleKeys = Set(railItems.keys)   // se ven, pero se piden de nuevo
    }

    /// Solo con «Todo», que es como abre Explorar: con Películas o Series guardaba una que al abrir se tiraba (y abría en blanco).
    private func saveSnapshot() {
        guard !Task.isCancelled, !lists.isEmpty, kind == "all" else { return }
        // Una vuelta que no trajo nada (sin red) no reemplaza la copia buena de la vez pasada.
        guard railItems.values.contains(where: { !$0.isEmpty }) || !mosaic.isEmpty else { return }
        let rails = railItems.mapValues { Array($0.prefix(Self.snapshotRowLimit)) }
        let console = source == .console, kind = kind, lists = lists
        services.caches.set(Self.snapshotKey) {   // se codifica fuera del hilo principal
            try? JSONEncoder().encode(Snapshot(console: console, kind: kind, lists: lists, rails: rails.compactMapValues { ForYou.encode($0) }))
        }
    }
    static let snapshotRowLimit = 20

    public var traktLists: [ForYouList] { lists.filter { $0.group != .platforms } }
    public var platformLists: [ForYouList] { lists.filter { $0.group == .platforms } }

    /// Los estantes que se pintan: con algo dentro, o todavía cargando (con esqueleto). Vacío o fallido: no se pinta.
    public var visibleShelves: [ShelfPlan] {
        if let visibleMemo { return visibleMemo }
        let shown = shelves.filter { isLoading(shelf: $0) || !ownItems(for: $0).isEmpty }
        // El respaldo de una marca se esconde si su lista con puesto sí trajo algo (o aún carga): la misma plataforma, una vez.
        let covered = Set(shown.filter { !$0.isFallback && $0.style == .top10 }.compactMap(\.list.brand))
        let visible = shown.filter { !$0.isFallback || !covered.contains($0.list.brand ?? "") }
        visibleMemo = visible
        return visible
    }
    /// `visibleShelves` y `platformHubs` guardados hasta que cambie de lo que salen (estantes, lo cargado, el tipo, las
    /// listas): Para ti los leía varias veces en cada pasada y los volvía a calcular todos (auditoría del 31 oct 2026, C6).
    private var visibleMemo: [ShelfPlan]?
    private var hubsMemo: [PlatformHub]?
    /// Ninguna fuente dio estantes: el feed cae a lo que está en tendencia y a la invitación a conectar fuentes.
    /// Vacío de verdad: ya terminó una carga y no hay nada. Antes de la primera carga no está vacío, está por llegar (revisión 2 del
    /// 11 nov: Explorar se veía en blanco o invitaba a sumar fuentes un instante antes de que llegara lo primero).
    public var feedIsEmpty: Bool { hasLoaded && !isLoading && visibleShelves.isEmpty }
    /// Lo que se ve antes de que llegue algo: el esqueleto desde el primer cuadro, no un hueco.
    public var showsFirstSkeleton: Bool { !hasLoaded || isLoading }
    /// Mostrar «Conecta Trakt o tu Orbital»: no hay ninguna fuente tuya (solo lo que está en tendencia).
    public var needsSources: Bool { feedIsEmpty || isGeneric }
    /// «Series · Películas» solo tiene sentido si algún estante lo respeta.
    public var hasKindSplit: Bool { shelves.contains(where: \.splitsKinds) }

    public func isLoading(shelf: ShelfPlan) -> Bool {
        shelf.listIDs.contains { id in
            let k = key(listID: id, splits: shelf.splitsKinds)
            return loadingKeys.contains(k) || (isLoading && railItems[k] == nil)
        }
    }

    /// Las listas que forman un estante, sin repetir títulos (antes de mirar los demás estantes: `items(for:)`).
    func ownItems(for shelf: ShelfPlan) -> [Suggestion] {
        var seen = Set<String>()
        return shelf.listIDs.flatMap { railItems[key(listID: $0, splits: shelf.splitsKinds)] ?? [] }.filter { seen.insert($0.imdb).inserted }
    }

    private static func platformName(_ list: ForYouList) -> String {
        guard let brand = list.brand else { return list.title }
        // «Prime Video», no «Prime»: el nombre de JustWatch si TMDB no la tiene (la píldora la reconoce por ese nombre).
        return Tmdb.platforms.first { $0.brand == brand }?.name ?? Charts.justWatchPlatforms.first { $0.brand == brand }?.name ?? brand.capitalized
    }

    /// Al volver a la pestaña: solo si la última carga ya tiene un rato (antes se volvía a pedir y a pintar todo cada vez que
    /// entrabas, justo mientras la barra de abajo animaba el salto, y el cambio de pestaña se sentía lento).
    /// Diez minutos (antes dos): al volver a Explorar se recargaba todo casi siempre y la pantalla se redibujaba entera; al
    /// regresar a la app se refresca igual (`returnedToApp`). Fernando, 22 nov 2026: «se tarda muchísimo, debería ser instantáneo».
    public func loadIfStale(maxAge: TimeInterval = 600) async {
        forgetIfAnotherAccount()
        if let lastLoad, services.now().timeIntervalSince(lastLoad) < maxAge, !lists.isEmpty || !mosaic.isEmpty { return }
        await load()
    }
    private var lastLoad: Date?
    /// Ya terminó al menos una carga (con o sin resultado).
    public private(set) var hasLoaded = false

    /// La cuenta de Trakt de lo que se ve (nil: sin Trakt). Si cambia, lo de la anterior no se queda a la vista: «Mi lista»,
    /// Favoritos y las recomendaciones usan las mismas llaves y no se volvían a pedir (30 nov 2026).
    private var account: String?
    private var currentAccount: String? {
        services.trakt?.linked == true ? (services.kv.data(SettingsModel.accountKey).flatMap { String(data: $0, encoding: .utf8) } ?? "") : nil
    }
    private func forgetIfAnotherAccount() {
        let now = currentAccount
        guard now != account else { return }
        account = now
        railItems = [:]; rankingItems = [:]; staleKeys = []; staleRankings = []
        mosaic = []; lists = []; shelves = []; lastLoad = nil
        services.caches.set(Self.snapshotKey, data: nil)
    }

    public func load() async {
        forgetIfAnotherAccount()
        isLoading = true
        defer { if !Task.isCancelled { lastLoad = services.now() }; hasLoaded = true; isLoading = false }
        triedThisLoad = []
        // Lo que ya se ve se queda mientras se refresca (antes los estantes se vaciaban cada vez que volvías a la pestaña);
        // `loadShelves` solo pide lo que falta y «Actualizar» sí limpia.
        if services.forYouFromConsole, services.orbital.isConfigured {
            if await loadFromConsole() { return }
            // Cancelada (cambiaste de pestaña a media carga): no es que la consola no conteste; no se cae a las listas del
            // iPhone (sin Top 10 ni plataformas) ni se borran los estantes.
            guard !Task.isCancelled else { return }
            // Sin red, lo de tu Orbital que ya se ve se queda: el iPhone tampoco traería nada y borraba los estantes (30 nov 2026).
            if !services.isOnline(), source == .console, !railItems.isEmpty { return }
        }
        await loadFromPhone()
    }

    /// Intenta traer «Para ti» de tu Orbital. `false` sin tocar nada: quien llama cae a la lógica local.
    /// Todo se pide a la vez: el mosaico y los estantes aparecen en cuanto llegan, sin esperar al calendario.
    private func loadFromConsole() async -> Bool {
        let remote = services.forYouRemote, forYou = services.forYou
        // Mientras contesta la consola, el mosaico de la última vez (guardado en el teléfono) aparece al instante.
        var showedSaved = false
        if mosaic.isEmpty {
            let saved = await forYou.cachedMosaic(turn: currentTurn().number)   // el de otro turno no: se arma el de este
            if !saved.isEmpty { mosaic = saved; showedSaved = true }
        }
        async let fetchedLists = try? remote.lists()
        async let fetchedMosaic = try? remote.mosaic()
        // Si la consola no contesta, se cae a la lógica local. Con sus listas basta para empezar: los estantes ya no esperan
        // al mosaico (antes sí, y el destacado tardaba lo que tardara el mosaico).
        guard let consoleLists = await fetchedLists else { return false }
        // Tus listas de Letterboxd las lee el iPhone (la consola no las conoce): van con las de la consola.
        let newLists = consoleLists + (await forYou.letterboxdLists())
        async let fetchedKeys = try? remote.watchlistKeys()
        async let fetchedBecause = consoleBecause(remote, forYou)
        async let fetchedAirings = try? forYou.calendar()   // el calendario sale de tu Trakt (la consola trae la lista «estrenos», que aquí no se pinta como estante)
        if source != .console, !railItems.isEmpty { railItems = [:] }   // venía del iPhone: los estantes de la otra fuente no se mezclan
        source = .console
        traktLinked = newLists.contains { $0.id == "watchlist" || $0.id == "mine" }
        lists = newLists
        shelves = ShelfPlanner.plan(newLists)
        isGeneric = false
        async let shelvesLoaded: Void = loadShelves()
        async let platformsLoaded: Void = loadNewOnPlatforms()
        // El mosaico, cuando llegue: se guarda para la próxima vez; si ya se veía el guardado, no se cambia bajo tu dedo.
        if let newMosaic = await fetchedMosaic {
            await forYou.saveMosaic(newMosaic, turn: currentTurn().number)
            if !showedSaved || mosaic.isEmpty { mosaic = newMosaic }
        }
        error = mosaic.isEmpty && lists.isEmpty ? "Tu Orbital no tiene sugerencias todavía." : nil
        let keys = await fetchedKeys   // en su línea (compilador de la CI, 31 oct 2026)
        watchlistKeys = keys ?? []
        if let fetched = await fetchedAirings, !Task.isCancelled {
            airings = fetched
            services.publishWidget(airings: airings)   // el widget mediano enseña «Próximo estreno» también con la consola
        }
        because = await fetchedBecause
        await shelvesLoaded
        await platformsLoaded
        rebuildBadges()
        await topUpMosaic()
        saveSnapshot()
        return true
    }

    /// Todo a la vez: los estantes empiezan en cuanto llegan las listas (antes esperaban al mosaico, que son varias
    /// peticiones a Trakt) y «Porque viste», lo nuevo en tus plataformas y el calendario aparecen cada uno al llegar.
    private func loadFromPhone() async {
        if source != .phone, !railItems.isEmpty { railItems = [:] }
        source = .phone
        let forYou = services.forYou
        // Al abrir la app, el de la última vez (guardado en el teléfono): el mosaico aparece al instante. El nuevo no lo
        // reemplaza en ese momento (lo movería bajo tu dedo): queda guardado para la próxima vez; «Actualizar» lo trae ya.
        var showedSaved = false
        if mosaic.isEmpty {
            let saved = await forYou.cachedMosaic(turn: currentTurn().number)   // el de otro turno no: se arma el de este
            if !saved.isEmpty { mosaic = saved; showedSaved = true }
        }
        let keepSaved = showedSaved
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.phoneShelves(forYou) }
            group.addTask { await self.phoneMosaic(forYou, keepSaved: keepSaved) }
            group.addTask { await self.phoneTrakt(forYou) }
            group.addTask { await self.phoneBecause(forYou) }
            group.addTask { await self.loadNewOnPlatforms() }
        }
        rebuildBadges()
        // El aviso, solo si de verdad no hay nada que enseñar (las listas con puesto existen siempre, pero sin red llegan vacías).
        if mosaic.isEmpty && shelves.allSatisfy({ ownItems(for: $0).isEmpty }) { error = services.trakt?.linked == true ? nil : "Conecta Trakt o agrega una clave de TMDB en Ajustes para ver sugerencias." }
        else { error = nil }
        await topUpMosaic()
        saveSnapshot()
    }

    private func phoneShelves(_ forYou: ForYou) async {
        async let all = forYou.lists()
        // La primera vez, lo general sin esperar tus listas de Trakt (tardan una petición más y van al final, en «Tuyo»):
        // los estantes de arriba empiezan a pedirse ya (Fernando, 31 oct 2026: Para ti tardaba ~5 s en verse). Con estantes
        // ya en pantalla no se arma a medias (tus listas desaparecerían un momento).
        if lists.isEmpty {
            let general = await forYou.lists(includeOwn: false)
            if lists.isEmpty, !general.isEmpty {
                lists = general
                shelves = ShelfPlanner.plan(general)
                async let first: Void = loadShelves()
                await plan(await all)
                await first
                return
            }
        }
        await plan(await all)
    }

    /// Pone estas listas (si cambiaron) y pide lo que falte de sus estantes.
    private func plan(_ found: [ForYouList]) async {
        if found != lists {
            lists = found
            shelves = ShelfPlanner.plan(found)
        }
        await loadShelves()
    }

    private func phoneMosaic(_ forYou: ForYou, keepSaved: Bool) async {
        let fresh = await forYou.mosaic()
        if !keepSaved, !fresh.isEmpty || mosaic.isEmpty { mosaic = fresh }
        // Sin nada tuyo el mosaico no quedaría vacío: lo que está en tendencia en Trakt (no pide tu sesión).
        isGeneric = mosaic.isEmpty
        if isGeneric { mosaic = await popular() }
    }

    private func phoneTrakt(_ forYou: ForYou) async {
        async let linked = forYou.traktLinked
        async let keys = forYou.watchlistKeys()
        async let newAirings = try? forYou.calendar()
        traktLinked = await linked
        watchlistKeys = await keys
        if let fetched = await newAirings, !Task.isCancelled {   // sin respuesta (o cancelado), el widget conserva lo que tenía
            airings = fetched
            services.publishWidget(airings: airings)   // el widget mediano enseña «Próximo estreno»
        }
    }

    private func phoneBecause(_ forYou: ForYou) async { await refreshMotor(forYou, console: nil); because = await forYou.becauseYouWatched() }

    /// Con pocas sugerencias el mosaico repetía la misma portada en toda la pantalla: se completa con lo que ya
    /// trajeron los estantes (alternados, sin repetir) y, si aún faltan, con lo que está en tendencia en Trakt.
    private func topUpMosaic() async {
        guard mosaic.count < MosaicPool.minimumVariety else { return }
        let fromShelves = visibleShelves.map { items(for: $0) }
        var filled = MosaicPool.toppedUp(mosaic, with: fromShelves)
        if filled.count < MosaicPool.minimumVariety { filled = MosaicPool.toppedUp(filled, with: [await popular()]) }
        mosaic = filled
    }

    /// Una etiqueta por título: que sale pronto (calendario) gana a su puesto en una plataforma (Top 10 de Netflix, JustWatch).
    func rebuildBadges() {
        var out: [String: PosterBadge] = [:]
        for shelf in shelves where shelf.style == .top10 {
            let platform = Self.platformName(shelf.list)
            for item in items(for: shelf) { if let rank = item.rank, out[item.imdb] == nil { out[item.imdb] = .rank(rank, platform: platform) } }
        }
        let horizon = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
        for airing in airings where airing.day < horizon { out[airing.series.imdb] = .airs(airing.day) }
        badges = out
    }

    /// «Series · Películas»: solo cambia los estantes con `split`; el resto sigue igual.
    public func setKind(_ kind: String) async {
        self.kind = ["movie", "series"].contains(kind) ? kind : "all"
        triedThisLoad = []
        await loadShelves()
        await loadNewOnPlatforms()
        rebuildBadges()
    }

    /// Lo nuevo de tus plataformas, del tipo elegido (con «Todo», series y películas alternadas).
    private func loadNewOnPlatforms() async {
        let forYou = services.forYou
        let asked = kind
        if kind == "all" {
            async let series = forYou.newOnPlatforms(kind: "series")
            async let movies = forYou.newOnPlatforms(kind: "movie")
            let a = await series, b = await movies   // cada espera en su línea (compilador de la CI, 31 oct 2026)
            let mixed = Interleave.suggestions([a, b])
            if kind == asked { newOnPlatforms = mixed }   // cambiaste de tipo mientras llegaba: gana el que pediste al último
        } else {
            let found = await forYou.newOnPlatforms(kind: asked)
            if kind == asked { newOnPlatforms = found }
        }
    }

    /// Lo que «Actualizar» marcó como viejo: se vuelve a pedir la próxima vez que haga falta (lo de antes se queda a la vista).
    private var staleKeys: Set<String> = [], staleRankings: Set<String> = []
    /// Los estantes ya pedidos en esta carga: uno que falló no se vuelve a pedir cuando llegan tus listas de Trakt y se
    /// arma otra vez el plan (se reintenta en la siguiente carga, como siempre).
    private var triedThisLoad: Set<String> = []

    public func key(_ list: ForYouList) -> String { key(listID: list.id, splits: list.splitsKinds) }
    func key(listID: String, splits: Bool) -> String { "\(listID):\(splits ? kind : "-")" }

    /// Pide el contenido de todos los estantes a la vez (cada uno aparece cuando llega; el orden no cambia).
    /// Los pósters de cada estante se piden en cuanto llega su lista, no cuando su fila aparece en pantalla (Fer, 11 dic 2026:
    /// «que los pósters carguen por lo menos el doble de rápido»). La app enchufa aquí `ImagePipeline.prefetchPosters`.
    public var prefetchPosters: @MainActor ([String]) -> Void = { _ in }
    /// Cuántos por estante: los que caben en la primera vista de una fila, y uno más.
    public static let prefetchPerShelf = 8

    private func loadShelves() async {
        var wanted: [(key: String, listID: String)] = []
        for shelf in shelves {
            for id in shelf.listIDs {
                let k = key(listID: id, splits: shelf.splitsKinds)
                // Lo que ya se está pidiendo (la primera vuelta, sin tus listas de Trakt) no se pide dos veces.
                if id != "estrenos", (railItems[k] == nil && !loadingKeys.contains(k) && !triedThisLoad.contains(k)) || staleKeys.contains(k),
                   !wanted.contains(where: { $0.key == k }) { wanted.append((k, id)) }
            }
        }
        guard !wanted.isEmpty else { return }
        loadingKeys.formUnion(wanted.map(\.key))
        triedThisLoad.formUnion(wanted.map(\.key))
        let fetcher = shelfFetcher, kind = kind
        await withTaskGroup(of: (String, [Suggestion]?).self) { group in
            for entry in wanted {
                group.addTask {
                    // Un estante que tarda (la consola refrescando JustWatch) tiene una segunda oportunidad.
                    @Sendable func fetch(_ kind: String) async -> [Suggestion]? { await fetcher.items(listID: entry.listID, kind: kind, retry: true) }
                    guard kind == "all" else { return (entry.key, await fetch(kind)) }
                    // «Todo»: series y películas a la vez, alternadas (un estante que no separa trae lo mismo en ambas: sin repetir).
                    async let series = fetch("series")
                    async let movies = fetch("movie")
                    let (s, m) = await (series, movies)
                    if s == nil && m == nil { return (entry.key, nil) }
                    return (entry.key, Self.interleaved(s ?? [], m ?? []))
                }
            }
            for await (k, found) in group {
                loadingKeys.remove(k)
                // Si falló o se canceló (te fuiste a mitad de la carga), no se guarda vacío: la próxima carga lo vuelve a pedir.
                if let found, !Task.isCancelled {
                    put(&railItems, k, found); staleKeys.remove(k)
                    prefetchPosters(found.prefix(Self.prefetchPerShelf).map(\.poster))   // antes de que la fila se pinte
                }
            }
        }
    }

    /// Una y una (serie, película…), sin repetir títulos: lo que queda de la más larga va al final.
    nonisolated static func interleaved(_ a: [Suggestion], _ b: [Suggestion]) -> [Suggestion] { Interleave.suggestions([a, b]) }

    /// De dónde salen los estantes ahora (tu Orbital o el iPhone): una sola forma de pedirlos para estantes, rankings y
    /// «¿Qué vemos?» (antes la misma elección estaba copiada cuatro veces).
    struct ShelfFetcher: Sendable {
        let remote: RemoteForYou, local: ForYou, source: Source
        static func isChart(_ listID: String) -> Bool { listID.hasPrefix("jw:") || listID.hasPrefix("chart:") }
        /// nil: falló o no contestó (no es «vacío»). `retry`: con la consola, una segunda oportunidad.
        func items(listID: String, kind: String, retry: Bool = false) async -> [Suggestion]? {
            if listID.hasPrefix("lb:") { return try? await local.items(listID: listID, kind: kind) }   // Letterboxd: siempre del iPhone
            switch source {
            case .console:
                if let found = try? await remote.items(listID: listID, kind: kind), !found.isEmpty || !Self.isChart(listID) { return found }
                // Un ranking (Top 10, tendencias de JustWatch) que la consola no trae: el iPhone lo pide él mismo. Prime Video
                // llegaba vacío de la consola y su tarjeta salía en blanco (Fernando, 16 nov 2026).
                if Self.isChart(listID), let own = try? await local.items(listID: listID, kind: kind), !own.isEmpty { return own }
                guard retry, !Task.isCancelled else { return nil }
                return try? await remote.items(listID: listID, kind: kind)
            case .phone: return try? await local.items(listID: listID, kind: kind)
            }
        }
    }
    private var shelfFetcher: ShelfFetcher { ShelfFetcher(remote: services.forYouRemote, local: services.forYou, source: source) }

    public func items(for list: ForYouList) -> [Suggestion] { railItems[key(list)] ?? [] }

    /// «¿Qué vemos?» › De qué listas: lo de una lista que aún no se abrió, pedido solo si la eliges (series y películas,
    /// alternadas). Tienes muchas listas: no se piden todas al abrir la hoja.
    public func decideLoader(for list: ForYouList) -> @Sendable () async -> [Suggestion] {
        let fetcher = shelfFetcher, id = list.id
        return {
            @Sendable func fetch(_ kind: String) async -> [Suggestion] { await fetcher.items(listID: id, kind: kind) ?? [] }
            async let series = fetch("series")
            async let movies = fetch("movie")
            return await ParaTiModel.interleaved(series, movies)
        }
    }

    // MARK: tus plataformas
    /// Las plataformas con sus rankings (la fila en abanico de «Tus plataformas» y su página).
    public var platformHubs: [PlatformHub] {
        if let hubsMemo { return hubsMemo }
        let hubs = PlatformPlanner.hubs(lists)
        hubsMemo = hubs
        return hubs
    }
    public private(set) var rankingItems: [String: [Suggestion]] = [:] { didSet { changed() } }   // se escribe con `put`
    /// Avisa al cambiar: si un ranking no llega, el esqueleto da paso a «Hoy no hay ranking» (antes se quedaba cargando para
    /// siempre; revisión del 30 nov 2026).
    private var rankingLoading: Set<String> = [] { didSet { if rankingLoading != oldValue { changed() } } }

    /// Un ranking ya cargado: lo pedido en la página o, si es del tipo que enseñan los estantes, lo de su estante.
    public func items(for ranking: PlatformRanking) -> [Suggestion] {
        rankingItems[ranking.id] ?? railItems["\(ranking.listID):\(ranking.kind)"] ?? []
    }

    public func isLoading(ranking: PlatformRanking) -> Bool { rankingLoading.contains(ranking.id) || (isLoading && items(for: ranking).isEmpty) }

    /// Los tres primeros de la plataforma (su tarjeta en abanico): del primer ranking que ya tenga algo.
    public func cover(of hub: PlatformHub) -> [Suggestion] {
        for ranking in hub.rankings {
            let found = items(for: ranking)
            if !found.isEmpty { return Array(found.prefix(3)) }
        }
        let fromShelves = railItems.filter { key, _ in hub.rankings.contains { key.hasPrefix($0.listID + ":") } }.values.first { !$0.isEmpty } ?? []
        return Array(fromShelves.prefix(3))
    }

    /// Pide todos los rankings de la plataforma que falten (series y películas), a la vez.
    public func loadRankings(_ hub: PlatformHub) async {
        let wanted = hub.rankings.filter { (rankingItems[$0.id] == nil || staleRankings.contains($0.id)) && !rankingLoading.contains($0.id) }
        guard !wanted.isEmpty else { return }
        rankingLoading.formUnion(wanted.map(\.id))
        let fetcher = shelfFetcher
        await withTaskGroup(of: (String, [Suggestion]?).self) { group in
            for ranking in wanted {
                group.addTask { (ranking.id, await fetcher.items(listID: ranking.listID, kind: ranking.kind)) }
            }
            for await (id, found) in group {
                rankingLoading.remove(id)
                if let found, !Task.isCancelled { put(&rankingItems, id, found); staleRankings.remove(id) }
            }
        }
    }

    /// Lo que más se está viendo ahora en Trakt («En tendencia»), series y películas alternadas, en tu idioma.
    private func popular() async -> [Suggestion] {
        async let series = popular("series"), movies = popular("movie")
        let dismissed = await services.forYou.dismissedIDs()
        let a = await series, b = await movies   // cada espera en su línea (compilador de la CI, 31 oct 2026)
        return ForYou.interleave([a, b], limit: ForYou.mosaicSize).filter { !dismissed.contains($0.imdb) }
    }

    private func popular(_ kind: String) async -> [Suggestion] {
        guard let found = try? await services.forYou.items(listID: "trend", kind: kind) else { return [] }
        let top = Array(found.prefix(ForYou.mosaicSize / 2))
        let metas = top.map { JSON.object(["id": .string($0.imdb), "name": .string($0.title)]) }
        let localized = await services.localizer.catalog(kind: kind, metas: metas)
        return zip(top, localized).map { s, translated in
            var s = s
            if let name = translated["name"]?.string, !name.isEmpty { s.title = name }
            if let overview = translated["description"]?.string, !overview.isEmpty { s.overview = overview }
            return s
        }
    }

    /// Un título que sale (o regresa, con «Deshacer») de una de tus listas desde su estante: cambia aquí al instante, en su
    /// mismo lugar. Mi lista también mueve el marcador de los demás pósters.
    public func setShown(_ s: Suggestion, inList listID: String, shown: Bool) {
        if listID == "watchlist" { setInWatchlist(s.imdb, shown) }
        let keys = railItems.keys.filter { $0.hasPrefix("\(listID):") }
        var rails = railItems
        for key in keys {
            var items = rails[key] ?? []
            if !shown, let i = items.firstIndex(where: { $0.imdb == s.imdb }) {
                hiddenInLists["\(key)|\(s.imdb)"] = (i, items.remove(at: i))
            } else if shown, !items.contains(where: { $0.imdb == s.imdb }) {
                if let (i, saved) = hiddenInLists.removeValue(forKey: "\(key)|\(s.imdb)") { items.insert(saved, at: min(i, items.count)) }
                else if key == "\(listID):-" || key == "\(listID):\(s.kind)" { items.insert(s, at: 0) }   // nuevo (de «Agregar»): al principio
            }
            rails[key] = items
        }
        if rails != railItems { railItems = rails }
    }
    private var hiddenInLists: [String: (Int, Suggestion)] = [:]

    /// El marcador de Mi lista en los pósters: al quitar o agregar desde un póster, al instante.
    public func setInWatchlist(_ imdb: String, _ inList: Bool) {
        if inList { watchlistKeys.insert(imdb) } else { watchlistKeys.remove(imdb) }
    }

    /// «No me interesa»: sale de todo Explorar al momento y se recuerda en el iPhone aunque las sugerencias vengan de la TV (si
    /// la TV no contestaba, antes regresaba al abrir otra vez). Los rankings de las plataformas no cambian: son la lista real.
    public func dismiss(_ s: Suggestion) async {
        mosaic.removeAll { $0.imdb == s.imdb }
        newOnPlatforms.removeAll { $0.imdb == s.imdb }
        let without = railItems.mapValues { $0.filter { $0.imdb != s.imdb } }
        if without != railItems { railItems = without }
        airings.removeAll { $0.series.imdb == s.imdb }
        if let current = because { because = (current.seed, current.items.filter { $0.imdb != s.imdb }) }
        await services.forYou.dismiss(s.imdb)
        // La TV también deja de sugerirlo (si tu Orbital contesta; si no, queda en el iPhone).
        if source == .console || services.orbital.isConfigured { await services.forYouRemote.dismiss(s.imdb) }
    }

    /// «Crear una lista» al final de Tus listas: una lista nueva (privada) en tu Trakt, que sale ya en Tus listas (se
    /// vuelven a pedir). Devuelve el motivo si no se pudo.
    public func createTraktList(named name: String) async -> String? {
        guard let trakt = services.trakt, trakt.linked else { return "Conecta Trakt para crear listas" }
        do { _ = try await trakt.createList(name: name) } catch { return "No pude crear la lista: \(error)" }
        await refresh()
        return nil
    }

    /// El botón «Actualizar»: limpia la caché (de la consola o local, según de dónde viniera) y vuelve a cargar.
    public func refresh() async {
        switch source {
        case .console: await services.forYouRemote.clearCache()
        case .phone: await services.forYou.clearCache()
        }
        // Lo de antes se queda a la vista hasta que llega lo nuevo.
        // Todo lo que hay se marca viejo: se vuelve a pedir (aquí, al cambiar de tipo o al abrir una plataforma) y mientras
        // tanto se queda a la vista.
        staleKeys = Set(railItems.keys)
        staleRankings = Set(rankingItems.keys)
        await load()
    }
}
