import Foundation
import OrbitalCore

@MainActor
public final class SearchModel: ObservableModel {
    public struct Result: Equatable, Identifiable, Codable, Sendable {
        public var id: String { "\(kind):\(metaID)" }
        public var kind: String, metaID: String, title: String, originalTitle: String, poster: String?, year: String
        /// El póster de TMDB, si metahub no tiene el suyo (uno de cada cuatro resultados salía gris, Fernando 5 nov).
        public var fallbackPoster: String? = nil
    }

    // Solo se avisa si cambió de verdad (antes, cada letra mandaba cuatro avisos aunque nada cambiara).
    public private(set) var results: [Result] = [] { didSet { if results != oldValue { changed() } } }
    public private(set) var isSearching = false { didSet { if isSearching != oldValue { changed() } } }
    public private(set) var error: String? { didSet { if error != oldValue { changed() } } }
    /// Lo que se buscó para los `results` de ahora: hasta que la búsqueda nueva contesta, la pantalla no dice «Sin resultados».
    public private(set) var searchedQuery: String? { didSet { if searchedQuery != oldValue { changed() } } }
    public private(set) var recent: [String] { didSet { changed() } }
    private let services: Services
    private var latest = 0
    /// Cuánto se espera a que alguien conteste antes de decir que no se pudo (revisión del 11 nov: tras 45 s seguía el
    /// esqueleto). Las pruebas lo acortan.
    public var timeout: UInt64 = 10_000_000_000
    /// Pide de antemano los pósters y el arte de lo que va llegando (la app le pone `ImagePipeline`): en cuanto contesta
    /// Cinemeta, antes de esperar la fama y los nombres en tu idioma, así al enseñarse ya están (Fer, 13 dic 2026: «mejorar
    /// el tiempo de carga de los pósters en búsqueda muchísimo»).
    public var prefetch: (@MainActor ([SearchResult]) -> Void)?
    /// Llegó el fondo de TMDB de uno de los primeros: la app lo pide de antemano.
    public var prefetchArt: (@MainActor ([String]) -> Void)?
    /// El fondo de TMDB de los primeros resultados (id de IMDb → URL; vacío: TMDB no lo tiene). El «Mejor resultado» lo usa
    /// en vez del de metahub, que tardaba más de un segundo.
    /// Se elige una vez por título (nil: aún se decide, y la portada deja el marco quieto, sin «sin imagen»; vacío: el de
    /// metahub). Antes salía el de metahub y luego cambiaba al de TMDB: parpadeaba.
    public private(set) var art: [String: String] = [:] { didSet { changed() } }
    private var artAsked = Set<String>()
    /// La última búsqueda de antes de «Borrar búsquedas recientes»: lo que aún llegue de ella o de antes no se guarda.
    private var clearedAt = 0
    private var artTasks: [Task<Void, Never>] = []
    /// De cuántos de los primeros se busca el fondo: uno (el que va arriba al llegar Cinemeta; si la fama pone otro arriba,
    /// se busca el de ese). Antes tres, y en datos móviles eran tres fondos de 1280 por búsqueda.
    public static let artLookups = 1
    /// Cuánto espera el «Mejor resultado» al fondo de TMDB (contesta en 100–300 ms); después, el de metahub.
    nonisolated(unsafe) static var artWait: UInt64 = 450_000_000   // las pruebas lo alargan

    /// Qué enseña la pantalla para lo que está escrito. Vive aquí (no en la vista) para que una búsqueda siempre termine:
    /// con resultados, sin resultados o con un error que se puede reintentar.
    public enum Status: Equatable {
        /// Menos de dos letras: las sugerencias, no resultados.
        case idle
        /// Esperando la primera respuesta de lo escrito: el esqueleto.
        case waiting
        /// Hay resultados (aunque falten los nombres en tu idioma o la otra fuente).
        case found
        /// Contestaron y no hay nada con ese nombre.
        case empty
        /// Nadie contestó o tardaron demasiado: aviso con «Reintentar».
        case failed(String)
    }

    /// El estado para el texto del campo (puede ir una letra adelante de la última búsqueda).
    public func status(for text: String) -> Status {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2 else { return .idle }
        guard searchedQuery == query else { return .waiting }
        if let error, !isSearching { return .failed(error) }
        if !results.isEmpty { return .found }
        return isSearching ? .waiting : .empty
    }

    public init(_ services: Services) {
        self.services = services
        recent = services.kv.data("recent-searches").flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
        memory = SearchMemory(store: services.caches, legacy: services.kv)
        super.init()
    }

    /// Busca películas y series; la última búsqueda manda (si escribes rápido, las viejas se descartan).
    /// Películas y series se ven cada una en cuanto llega (no se espera a la más lenta), con los nombres en tu idioma que ya
    /// se conocen; los que faltan (TMDB, uno por título) se ponen después. Lo ya buscado sale al instante de memoria.
    public func search(_ text: String) async {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        latest += 1
        let ticket = latest
        cancelArt()   // los fondos de lo que ya no buscas no se piden
        races.forEach { $0.cancel() }; races = []         // ni sus fichas de fama
        guard query.count >= 2 else { results = []; error = nil; isSearching = false; searchedQuery = nil; return }
        // Con el idioma de los títulos y si hay clave de TMDB: cambiarlos ya no deja los nombres de antes (revisión del 28 nov
        // 2026).
        let key = memoryKey(query)
        if showRemembered(query) { return }
        isSearching = true
        error = nil   // un error de la búsqueda anterior no tapa lo que está cargando
        defer { if ticket == latest { isSearching = false } }
        shownPartial = []
        do {
            let answer = try await within(timeout) { [weak self] in
                guard let self else { throw CancellationError() }
                return try await self.find(query) { [weak self] partial in
                guard let self, ticket == self.latest else { return }
                let known = await self.knownNames(partial)
                guard ticket == self.latest else { return }
                self.shownPartial = partial
                if let top = partial.first { self.lookUpArt([(top.kind, top.metaID)]) }   // si la fama puso arriba otro, su fondo
                self.touched = false
                self.results = partial.map { Result(kind: $0.kind, metaID: $0.metaID, title: known[$0.metaID] ?? $0.title, originalTitle: $0.title,
                                                    poster: $0.poster, year: $0.year) }
                self.error = nil
                self.searchedQuery = query
                }
            }
            guard ticket == latest else { return }
            isSearching = false
            // Tardaron demasiado: lo que ya llegó se queda (sin recordarse); si no llegó nada, se dice y se puede reintentar.
            // Si la respuesta llega después, igual se pone (la búsqueda sigue siendo esta).
            guard let (found, complete) = answer else {
                if searchedQuery != query || results.isEmpty { results = []; error = SearchFailure(slow: true).description; searchedQuery = query; return }
                // Lo que ya se ve se traduce igual (30 nov 2026: con Trakt colgado ganaba el reloj y los nombres se quedaban en
                // inglés hasta otra búsqueda). No se recuerda: no contestaron todos.
                let localized = await localize(shownPartial)
                if ticket == latest, localized != results { results = localized }
                return
            }
            let localized = await localize(found)
            if let late = lateFame.removeValue(forKey: query) { reorderWhenFameArrives(late, query: query, key: key, ticket: ticket) }
            // Solo se recuerda si contestaron todos y la traducción terminó (antes una búsqueda a medias, o vacía porque algo
            // falló, se quedaba guardada toda la sesión; cancelada por otra letra, se habrían guardado los nombres en inglés).
            if complete, !Task.isCancelled, ticket > clearedAt { remember(results: localized, for: key) }
            guard ticket == latest else { return }
            if localized != results { results = localized }
            // Contestaron y no trajeron nada: también es una respuesta (antes la pantalla esperaba para siempre).
            searchedQuery = query
        } catch {
            // Escribir otra letra cancela la búsqueda en vuelo: eso no es un error de red (ni vacía lo que ya se veía).
            guard !Task.isCancelled, ticket == latest else { return }
            results = []; self.error = "\(error)"; searchedQuery = query
        }
    }

    /// Lo ya buscado, ya: sin esperar a la red ni a TMDB (Fer, 13 dic 2026: los pósters de una búsqueda en «no más de 10 % del
    /// tiempo»). La pantalla lo llama en el mismo cambio del texto, antes de pintar; `search` también. Con el fondo del «Mejor
    /// resultado» que ya se sabía (antes se le volvía a preguntar a TMDB y la portada esperaba). false: no está guardado.
    @discardableResult public func showRemembered(_ text: String) -> Bool {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= 2, let cached = memory.results(memoryKey(query)) else { return false }
        // Ya está en pantalla: no se cancela nada, pero el fondo de arriba se vuelve a pedir si quedó sin decidir (lo canceló
        // `search` al entrar; antes la portada se quedaba vacía para siempre, revisión de 254254214). Pedirlo otra vez no
        // repite lo que ya va en camino (`artAsked`).
        if searchedQuery == query, results == cached, error == nil, !isSearching {
            if let top = cached.first { lookUpArt([(top.kind, top.metaID)]) }
            return true
        }
        latest += 1
        cancelArt(); races.forEach { $0.cancel() }; races = []
        results = cached; error = nil; searchedQuery = query; isSearching = false; touched = false
        if let top = cached.first { lookUpArt([(top.kind, top.metaID)]) }   // el fondo del «Mejor resultado» (antes salía sin él)
        return true
    }

    /// Lo que la búsqueda en curso ya enseñó (si el reloj gana, se traduce igual).
    private var shownPartial: [SearchResult] = []

    /// Los nombres en tu idioma, a la vez (películas y series). El póster que ya se ve se queda (Fernando, 26 nov 2026:
    /// «muchísimo más rápido al cargar imágenes»): antes, al llegar los nombres en español, cada póster cambiaba al de TMDB, se
    /// borraba y se bajaba otra vez. El de TMDB queda de reserva si el de Cinemeta no carga (el de un programa coreano en «Star
    /// Wars: Clone Wars», 8 nov, se ve y se reporta; ya no se paga en cada búsqueda).
    private func localize(_ found: [SearchResult]) async -> [Result] {
        async let movieNames = names(found, kind: "movie")
        async let seriesNames = names(found, kind: "series")
        let (movies, series) = await (movieNames, seriesNames)
        let names = movies.names.merging(series.names) { a, _ in a }, posters = movies.posters.merging(series.posters) { a, _ in a }
        return found.map { r in Result(kind: r.kind, metaID: r.metaID, title: names[r.metaID] ?? r.title, originalTitle: r.title,
                                       poster: r.poster ?? posters[r.metaID], year: r.year,
                                       fallbackPoster: r.poster == nil ? nil : posters[r.metaID]) }
    }

    /// Una pieza de la búsqueda: lo que contestó Trakt (nil = falló), un tipo de Cinemeta (nil = falló dos veces), o la
    /// señal de que Cinemeta tarda y ya se puede enseñar lo de Trakt solo.
    private enum Piece: Sendable { case trakt([SearchResult]?), kind(String, [JSON]?), hedge }

    /// Cinemeta y Trakt a la vez (Fernando, 2 nov 2026: desde que Trakt iba primero salían menos y menos conocidas, porque
    /// Trakt ordena por parecido del texto y, si traía algo, lo de Cinemeta se tiraba). Manda el orden de Cinemeta (lo más
    /// conocido primero, lo exacto arriba) y Trakt suma lo que Cinemeta no trajo. Lo de Trakt solo se enseña antes si
    /// Cinemeta tarda `hedgeDelay`. `complete`: contestaron todos (si no, la búsqueda no se recuerda). Solo si nadie
    /// contesta se dice que no se pudo.
    private func find(_ query: String, show: @escaping @MainActor ([SearchResult]) async -> Void) async throws -> (results: [SearchResult], complete: Bool) {
        let cinemeta = services.cinemeta, trakt = services.trakt.flatMap { $0.configured ? $0 : nil }
        let ticket = latest
        var parts: [String: [JSON]] = [:], failed = Set<String>(), fromTrakt: [SearchResult]?, traktSettled = trakt == nil
        var waited = false, shown: [SearchResult] = [], popularity: [String: Double]?
        await withTaskGroup(of: Piece.self) { group in
            for kind in ["movie", "series"] {
                group.addTask {
                    for attempt in 0..<2 {
                        if attempt > 0 { _ = await Task.nap(nanoseconds: Self.retryDelay) }
                        if Task.isCancelled { break }
                        if let found = try? await cinemeta.search(kind, query: query) { return .kind(kind, found) }
                    }
                    return .kind(kind, nil)
                }
            }
            if let trakt {
                group.addTask {
                    guard let found = try? await trakt.search(query, limit: Self.traktLimit) else { return .trakt(nil) }
                    return .trakt(found.map { SearchResult(kind: $0.kind, metaID: $0.imdb, title: $0.title,
                                                           poster: String(format: ForYou.metahubPoster, $0.imdb), year: $0.year.map(String.init) ?? "") })
                }
            }
            // Si un tipo de Cinemeta tarda, lo que ya llegó se enseña pasado este rato (con o sin Trakt).
            group.addTask { _ = await Task.nap(nanoseconds: Self.hedgeDelay); return .hedge }
            for await piece in group {
                switch piece {
                case .trakt(let found): traktSettled = true; fromTrakt = found
                case .hedge: waited = true
                case .kind(let kind, let found?):
                    parts[kind] = found
                    let early = CinemetaParsing.searchResults(query: query, movies: parts["movie"] ?? [], series: parts["series"] ?? [],
                                                              limit: Self.resultLimit, fame: [:])
                    prefetch?(early)
                    lookUpArt(early.prefix(Self.artLookups).map { ($0.kind, $0.metaID) })
                case .kind(let kind, nil): failed.insert(kind)
                }
                let cinemetaSettled = parts.count + failed.count == 2
                // Qué tan conocidas son las primeras de cada tipo (Trakt, en su ficha): se pregunta una vez, a la vez y con
                // tope (`fameLimit`). Ordena por parecido × fama (antes: solo entre exactas, S1-A, y esperando hasta 1.5 s).
                // Si tarda, se queda el orden de Cinemeta.
                // La fama ya sabida de otras búsquedas no se pregunta; la que falta se espera poco (`fameQuick`) y lo que llegue
                // después reordena solo lo que aún no ves (`reorderWhenFameArrives`).
                if cinemetaSettled, popularity == nil {
                    let candidates = CinemetaParsing.fameCandidates(movies: parts["movie"] ?? [], series: parts["series"] ?? [])
                    let missing = candidates.filter { memory.fame($0.id) == nil }
                    let got = missing.isEmpty ? [:] : await Self.fame(of: missing, cinemeta: cinemeta, limit: Self.fameQuick, race: { [weak self] in self?.races.append($0) })
                    if ticket > clearedAt { memory.rememberFame(got, recent: Self.thisYear(parts)) }
                    popularity = Dictionary(uniqueKeysWithValues: candidates.compactMap { c in memory.fame(c.id).map { (c.id, $0) } })
                    let late = missing.filter { got[$0.id] == nil }
                    lateFame[query] = late.isEmpty ? nil : LateFame(missing: late, movies: parts["movie"] ?? [], series: parts["series"] ?? [])
                }
                // Nada se enseña a medias (Fer, 27 nov 2026: «el Chavo del 8» ponía un resultado y luego otro): ni las
                // películas antes que las series ni el orden antes de la fama; todo junto en cuanto contesta Cinemeta, o lo
                // que haya si tarda `hedgeDelay`.
                guard cinemetaSettled || waited else { continue }
                let fromCinemeta = parts.isEmpty ? [] : CinemetaParsing.searchResults(query: query, movies: parts["movie"] ?? [], series: parts["series"] ?? [],
                                                                                         limit: Self.resultLimit, fame: popularity ?? [:])
                // Lo de Trakt entra cuando ya está Cinemeta (o tardó): así no salta el orden al llegar.
                let now = Self.merged(cinemeta: fromCinemeta, trakt: cinemetaSettled || waited ? fromTrakt ?? [] : [])
                if !now.isEmpty, now != shown { shown = now; await show(now) }
                if traktSettled && cinemetaSettled { group.cancelAll(); break }
            }
        }
        if Task.isCancelled { throw CancellationError() }
        // Sin nada y sin que contestaran todos: no se pudo, no «Revisa cómo se escribe». Antes, con Cinemeta caído y Trakt sin
        // nada, culpaba a lo que escribiste (revisión del 30 nov 2026).
        if shown.isEmpty && (parts.isEmpty || !failed.isEmpty || (trakt != nil && fromTrakt == nil)) { throw SearchFailure() }
        return (shown, failed.isEmpty && (trakt == nil || fromTrakt != nil))
    }

    /// Cancela los fondos en camino. Los que aún no se decidían se pueden volver a pedir (y siguen sin fondo, no con uno que
    /// después se quite: antes salía metahub → nada → TMDB al escribir letra por letra; revisión 4 del 14 dic 2026).
    private func cancelArt() {
        artTasks.forEach { $0.cancel() }; artTasks = []
        for id in artAsked where art[id] == nil { artAsked.remove(id) }
    }

    /// El fondo de un título se decide una vez: lo que llega después de enseñarlo con otro no lo cambia.
    private func decideArt(_ id: String, _ url: String) { if art[id] == nil { art[id] = url } }

    /// El fondo de TMDB de cada uno, a la vez y una sola vez por título (sin clave de TMDB, se queda el de metahub).
    private func lookUpArt(_ items: [(kind: String, metaID: String)]) {
        let tmdb = services.tmdb
        // Sin clave de TMDB: el de metahub, ya.
        guard tmdb.configured else { for r in items { decideArt(r.metaID, "") }; return }
        for r in items where !r.metaID.hasPrefix("tt") { decideArt(r.metaID, "") }   // sin IMDb TMDB no lo busca: el de metahub, ya
        for r in items { if let known = memory.art(r.metaID) { decideArt(r.metaID, known) } }   // ya se sabía: sin preguntar
        for r in items where r.metaID.hasPrefix("tt") && art[r.metaID] == nil && artAsked.insert(r.metaID).inserted {
            let task = Task { [weak self] in
                do {
                    guard let path = try await tmdb.backdropPath(imdb: r.metaID, kind: r.kind) else {
                        self?.memory.rememberArt(r.metaID, ""); self?.decideArt(r.metaID, ""); return
                    }
                    let url = "\(Tmdb.images)/w1280\(path)"
                    self?.memory.rememberArt(r.metaID, url)   // la próxima vez, sin preguntar (aunque esta vez ya no se vea)
                    guard !Task.isCancelled else { self?.artAsked.remove(r.metaID); return }
                    self?.prefetchArt?([url])
                    self?.decideArt(r.metaID, url)
                } catch { self?.artAsked.remove(r.metaID) }   // sin red o cancelado: se vuelve a preguntar la próxima vez
            }
            artTasks.append(task)
            // Si TMDB tarda más que `artWait`, se queda el de metahub (y ya no cambia).
            artTasks.append(Task { [weak self] in
                _ = await Task.nap(nanoseconds: Self.artWait)
                // Vencido o cancelado (otra búsqueda): el de metahub, y se puede volver a preguntar.
                guard !Task.isCancelled else { return }   // cancelado: `cancelArt` ya lo dejó para volver a pedirse
                self?.decideArt(r.metaID, "")
            })
        }
    }

    /// Qué tan conocida es cada una (id → fama), pidiendo sus fichas a la vez; lo que no llega en `fameLimit`, sin dato.
    /// Con tope de verdad: al vencer `limit` se entrega lo que ya contestó, sin esperar a las fichas que siguen bajando
    /// (antes el grupo esperaba a la última aunque se cancelara: una serie de 130 KB detenía la pantalla 1 s más).
    nonisolated static func fame(of items: [(kind: String, id: String)], cinemeta: Cinemeta, limit: UInt64 = fameLimit,
                                 race register: (@MainActor @Sendable (FameRace) -> Void)? = nil) async -> [String: Double] {
        guard !items.isEmpty else { return [:] }
        let race = FameRace(expected: items.count)
        if let register { await register(race) }
        return await withCheckedContinuation { continuation in
            race.start(continuation)
            for item in items {
                race.hold(Task.detached { race.add(item.id, (try? await cinemeta.meta(kind: item.kind, id: item.id)).flatMap(CinemetaParsing.fame)) })
            }
            race.hold(Task.detached { _ = await Task.nap(nanoseconds: limit); race.finish() })
        }
    }

    /// Los de este año (su fama se guarda un día, no siete).
    nonisolated static func thisYear(_ parts: [String: [JSON]]) -> Set<String> {
        let year = String(Calendar.current.component(.year, from: Date()))
        return Set(parts.values.joined().compactMap { j in
            ((j["releaseInfo"]?.string ?? j["year"]?.string ?? "").hasPrefix(year)) ? j["id"]?.string : nil
        })
    }

    /// Lo de Cinemeta en su orden y, después, lo que solo trajo Trakt (en el suyo), sin repetir; lo de otro alfabeto al final.
    nonisolated static func merged(cinemeta: [SearchResult], trakt: [SearchResult]) -> [SearchResult] {
        var seen = Set(cinemeta.map(\.metaID))
        // Lo escrito en otro alfabeto («Бархан») al final: no se esconde, pero no se mezcla con lo que lees (11 nov).
        return OtherScript.readableFirst(cinemeta + trakt.filter { seen.insert($0.metaID).inserted }) { $0.title }
    }

    /// `work` o nil si pasa `limit` antes. No espera a que `work` se rinda (la red no siempre atiende la cancelación): sigue
    /// por su cuenta y lo que traiga se pone si la búsqueda sigue siendo la misma. Si cancelan la búsqueda, se cancela también.
    private func within<T: Sendable>(_ limit: UInt64, _ work: @escaping @MainActor @Sendable () async throws -> T) async throws -> T? {
        let gate = Gate<T?>()
        let job = Task { @MainActor in
            do { gate.open(.success(try await work())) } catch { gate.open(.failure(error)) }
        }
        let clock = Task { _ = await Task.nap(nanoseconds: limit); gate.open(.success(nil)) }
        return try await withTaskCancellationHandler {
            let value = try await gate.wait()
            clock.cancel()
            return value
        } onCancel: {
            job.cancel(); clock.cancel(); gate.open(.failure(CancellationError()))
        }
    }

    /// Ni Trakt ni Cinemeta contestaron.
    struct SearchFailure: Error, CustomStringConvertible {
        var slow = false
        var description: String { slow ? "La búsqueda tardó demasiado. Revisa tu conexión." : "No pude buscar. Revisa tu conexión." }
    }

    /// Los nombres en tu idioma que ya se conocen (sin pedir nada).
    private func knownNames(_ found: [SearchResult]) async -> [String: String] {
        var names: [String: String] = [:]
        for kind in ["movie", "series"] {
            let ids = found.filter { $0.kind == kind }.map(\.metaID)
            if !ids.isEmpty { names.merge(await services.localizer.knownTitles(kind: kind, ids: ids)) { a, _ in a } }
        }
        return names
    }

    static let retryDelay: UInt64 = 600_000_000
    /// Todo lo que contesta Cinemeta (hoy, hasta 20 por tipo) más lo de Trakt. Antes eran 18 en total, alternando tipos:
    /// el filtro decía siempre «Películas 9 · Series 9» aunque hubiera más de uno y menos del otro.
    static let resultLimit = 200
    /// Cuántos resultados se le piden a Trakt (películas y series juntas).
    static let traktLimit = 50
    /// Si Cinemeta no ha contestado en este tiempo, se enseña lo de Trakt solo (y Cinemeta, al llegar, pone su orden).
    static let hedgeDelay: UInt64 = 1_200_000_000
    /// Cuánto se espera, como mucho, a saber qué tan conocidas son (antes 1.5 s, y solo para las empatadas).
    nonisolated static let fameLimit: UInt64 = 800_000_000
    /// Cuánto se espera antes de enseñar los resultados (Fer, 13 dic 2026: «mejorar el tiempo de carga… muchísimo»): casi
    /// todas las fichas contestan en 100–200 ms; la que tarda más (hasta 0.8 s) ya no detiene la pantalla.
    nonisolated static let fameQuick: UInt64 = 350_000_000
    /// Lo que se ve en la primera pantalla (el «Mejor resultado» y los dos primeros renglones de tres), contado en lo que se
    /// ve con el tipo elegido: la fama que llega tarde no lo mueve.
    static let stableHead = 7
    /// Tocaste o moviste la pantalla desde que salieron los resultados: la fama tardía ya no reordena nada a la vista (el
    /// orden nuevo queda para la próxima vez). La pantalla lo pone.
    public var touched = false
    /// El tipo que estás viendo («» todo, «movie», «series»): lo de arriba se cuenta ahí. La pantalla lo pone.
    public var shownKind = ""
    private var races: [FameRace] = []

    /// La fama que no llegó a tiempo: se sigue esperando y, al llegar, reordena lo de abajo.
    struct LateFame { var missing: [(kind: String, id: String)]; var movies: [JSON], series: [JSON] }
    private var lateFame: [String: LateFame] = [:]

    private func reorderWhenFameArrives(_ late: LateFame, query: String, key: String, ticket: Int) {
        let cinemeta = services.cinemeta
        Task { [weak self] in
            let got = await Self.fame(of: late.missing, cinemeta: cinemeta, limit: Self.fameLimit - Self.fameQuick, race: { [weak self] in self?.races.append($0) })
            guard let self, !got.isEmpty, ticket > self.clearedAt else { return }
            self.memory.rememberFame(got, recent: Self.thisYear(["movie": late.movies, "series": late.series]))
            guard ticket == self.latest else { return }
            let candidates = CinemetaParsing.fameCandidates(movies: late.movies, series: late.series)
            let fame = Dictionary(uniqueKeysWithValues: candidates.compactMap { c in self.memory.fame(c.id).map { (c.id, $0) } })
            let order = CinemetaParsing.searchResults(query: query, movies: late.movies, series: late.series, limit: Self.resultLimit, fame: fame).map(\.metaID)
            let now = Self.reordered(self.results, by: order, keepingFirst: Self.stableHead, kind: self.shownKind)
            guard now != self.results else { return }
            // Ya tocaste la pantalla: no se mueve nada; el orden nuevo sale la próxima vez que busques esto.
            if !self.touched { self.results = now }
            self.memory.remember(now, for: key)
        }
    }

    /// Los primeros `head` de lo que se ve (con el tipo `kind`) se quedan en su lugar; los demás toman los lugares que quedan
    /// en el orden de `order` (lo que no está ahí, al final y en su orden), con lo de otro alfabeto al final.
    nonisolated static func reordered(_ results: [Result], by order: [String], keepingFirst head: Int, kind: String = "") -> [Result] {
        let shown = results.filter { kind.isEmpty || $0.kind == kind }
        // Todo hasta el último de lo que se ve arriba se queda quieto (también lo del otro tipo que va entre ellos).
        guard let last = shown.prefix(head).last, let cut = results.firstIndex(where: { $0.id == last.id }), cut + 1 < results.count else { return results }
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        let tail = results.dropFirst(cut + 1).enumerated()
            .sorted { a, b in (rank[a.element.metaID] ?? Int.max, a.offset) < (rank[b.element.metaID] ?? Int.max, b.offset) }
            .map(\.element)
        return Array(results.prefix(cut + 1)) + OtherScript.readableFirst(tail) { $0.title }
    }

    /// Lo buscado y la fama (últimas 40 búsquedas, un día), en un archivo de Caches.
    private let memory: SearchMemory

    /// La llave de una búsqueda: el idioma de los títulos, si hay TMDB y si hay sesión de Trakt (otra cuenta no ve lo tuyo).
    private func memoryKey(_ query: String) -> String {
        let settings = services.appSettings
        return "\(settings.metadataLanguage ?? settings.uiLanguage)|\(services.tmdb.configured)|\(services.trakt?.linked ?? false)|\(query.lowercased())"
    }

    /// ¿Se espera a que termines de escribir? Lo no buscado, siempre (no se lanza una búsqueda por cada letra). Lo ya buscado
    /// sale sin esperar (Fer, 13 dic 2026: «no más de 10 % del tiempo»): al borrar, al tocar una búsqueda reciente o con la
    /// letra que llega después de una pausa. Solo dentro de una ráfaga (la letra anterior hace menos de `typingBurst`) se
    /// espera, como antes: si no, al teclear rápido «batman» sobre búsquedas guardadas la pantalla cambiaba con cada letra
    /// (revisión del 14 dic 2026). `sinceLastKey`: segundos desde el cambio anterior del texto.
    public nonisolated static func waits(deleting: Bool, remembered: Bool, sinceLastKey: TimeInterval) -> Bool {
        guard remembered else { return true }
        return !deleting && sinceLastKey < typingBurst
    }

    /// Cuánto se espera a que el texto quede quieto, y lo que separa dos letras de una misma ráfaga.
    public nonisolated static let typingBurst: TimeInterval = DesignTokens.Timing.searchDebounce / 2

    /// ¿Esto ya se buscó y se tiene a la mano? (la pantalla no espera a que termines de escribir para enseñarlo)
    public func isRemembered(_ text: String) -> Bool {
        memory.results(memoryKey(text.trimmingCharacters(in: .whitespacesAndNewlines))) != nil
    }

    private func remember(results: [Result], for key: String) { memory.remember(results, for: key) }

    /// Los nombres en tu idioma y, de reserva, los pósters de TMDB (la misma consulta).
    private func names(_ found: [SearchResult], kind: String) async -> (names: [String: String], posters: [String: String]) {
        let metas = found.filter { $0.kind == kind }.map { JSON.object(["id": .string($0.metaID), "name": .string($0.title)]) }
        guard !metas.isEmpty else { return ([:], [:]) }
        var names: [String: String] = [:], posters: [String: String] = [:]
        for meta in await services.localizer.catalog(kind: kind, metas: metas) {
            guard let id = meta["id"]?.string else { continue }
            if let name = meta["name"]?.string { names[id] = name }
            if let poster = meta[Localizer.posterKey]?.nonEmptyString { posters[id] = poster }
        }
        return (names, posters)
    }

    /// Recuerda lo que buscaste (solo cuando abres un resultado).
    public func remember(_ text: String) {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        // «Amélie» y «amelie» son la misma búsqueda (30 nov 2026: salían las dos cápsulas juntas).
        func same(_ a: String) -> Bool { a.compare(query, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        recent = Array(([query] + recent.filter { !same($0) }).prefix(8))
        services.kv.set("recent-searches", data: try? JSONEncoder().encode(recent))
    }

    /// Al abrir un resultado (o irte de ellos): se recuerda la búsqueda que tuvo respuesta, con su texto, no lo que dice el
    /// campo en ese momento (puede ir letras adelante o atrás: borrando quedaba «D»). Si borraste hasta menos de dos letras,
    /// nada: ya no buscas eso (revisión del 29 nov 2026).
    public func rememberAnswered(stillTyped text: String) {
        guard text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2, let answered = searchedQuery, !results.isEmpty, error == nil else { return }
        remember(answered)
    }

    /// Borra también lo que se guardó de esas búsquedas (resultados y fama), no solo la lista.
    public func clearRecent() {
        // Lo que aún va en camino de una búsqueda no vuelve a guardar lo que se acaba de borrar.
        latest += 1; clearedAt = latest
        races.forEach { $0.cancel() }; races = []
        cancelArt()
        isSearching = false
        recent = []; services.kv.set("recent-searches", data: nil); memory.clear()
    }
}

/// Una respuesta que se da una sola vez: la primera que llega (el trabajo, el reloj o la cancelación) gana.
private final class Gate<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<T, Error>?
    private var waiter: CheckedContinuation<T, Error>?

    func open(_ value: Result<T, Error>) {
        let resume: CheckedContinuation<T, Error>? = lock.withLock {
            guard result == nil else { return nil }
            result = value
            defer { waiter = nil }
            return waiter
        }
        resume?.resume(with: value)
    }

    func wait() async throws -> T {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<T, Error>) in
            let ready: Result<T, Error>? = lock.withLock {
                if let result { return result }
                waiter = c
                return nil
            }
            if let ready { c.resume(with: ready) }
        }
    }
}

/// Lo que llegó de la fama, con tope: lo primero entre «contestaron todas» y «se acabó el tiempo» entrega una sola vez.
final class FameRace: @unchecked Sendable {
    private let lock = NSLock()
    private var found: [String: Double] = [:], answered = 0, continuation: CheckedContinuation<[String: Double], Never>?
    private let expected: Int
    init(expected: Int) { self.expected = expected }
    private var ended = false
    func start(_ c: CheckedContinuation<[String: Double], Never>) {
        let now: Bool = lock.withLock { if ended { return true }; continuation = c; return false }
        if now { c.resume(returning: [:]) }   // se canceló antes de empezar
    }
    func add(_ id: String, _ value: Double?) {
        let done: Bool = lock.withLock { if let value { found[id] = value }; answered += 1; return answered >= expected }
        if done { finish() }
    }
    private var tasks: [Task<Void, Never>] = []
    func hold(_ t: Task<Void, Never>) { if lock.withLock({ tasks.append(t); return ended }) { t.cancel() } }
    /// Otra búsqueda: las fichas que siguen bajando se cancelan y se entrega lo que haya.
    func cancel() { lock.withLock { ended = true; return tasks }.forEach { $0.cancel() }; finish() }
    func finish() {
        let (c, result) = lock.withLock { () -> (CheckedContinuation<[String: Double], Never>?, [String: Double]) in
            let c = continuation; continuation = nil; return (c, found)
        }
        c?.resume(returning: result)
    }
}
