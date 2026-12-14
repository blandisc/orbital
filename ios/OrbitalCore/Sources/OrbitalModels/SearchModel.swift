import Foundation
import OrbitalCore

@MainActor
public final class SearchModel: ObservableModel {
    public struct Result: Equatable, Identifiable {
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
    public private(set) var art: [String: String] = [:]
    private var artAsked = Set<String>()
    /// De cuántos de los primeros se busca el fondo (el «Mejor resultado» sale de ahí casi siempre).
    public static let artLookups = 3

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
        super.init()
    }

    /// Busca películas y series; la última búsqueda manda (si escribes rápido, las viejas se descartan).
    /// Películas y series se ven cada una en cuanto llega (no se espera a la más lenta), con los nombres en tu idioma que ya
    /// se conocen; los que faltan (TMDB, uno por título) se ponen después. Lo ya buscado sale al instante de memoria.
    public func search(_ text: String) async {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        latest += 1
        let ticket = latest
        guard query.count >= 2 else { results = []; error = nil; isSearching = false; searchedQuery = nil; return }
        // Con el idioma de los títulos y si hay clave de TMDB: cambiarlos ya no deja los nombres de antes (revisión del 28 nov
        // 2026).
        let settings = services.appSettings
        let key = "\(settings.metadataLanguage ?? settings.uiLanguage)|\(services.tmdb.configured)|\(query.lowercased())"
        if let cached = memory[key] { results = cached; error = nil; searchedQuery = query; isSearching = false; return }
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
            // Solo se recuerda si contestaron todos y la traducción terminó (antes una búsqueda a medias, o vacía porque algo
            // falló, se quedaba guardada toda la sesión; cancelada por otra letra, se habrían guardado los nombres en inglés).
            if complete, !Task.isCancelled { remember(results: localized, for: key) }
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
                    lookUpArt(early.prefix(Self.artLookups))
                case .kind(let kind, nil): failed.insert(kind)
                }
                let cinemetaSettled = parts.count + failed.count == 2
                // Qué tan conocidas son las primeras de cada tipo (Trakt, en su ficha): se pregunta una vez, a la vez y con
                // tope (`fameLimit`). Ordena por parecido × fama (antes: solo entre exactas, S1-A, y esperando hasta 1.5 s).
                // Si tarda, se queda el orden de Cinemeta.
                if cinemetaSettled, popularity == nil {
                    let candidates = CinemetaParsing.fameCandidates(movies: parts["movie"] ?? [], series: parts["series"] ?? [])
                    popularity = candidates.isEmpty ? [:] : await Self.fame(of: candidates, cinemeta: cinemeta)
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

    /// El fondo de TMDB de cada uno, a la vez y una sola vez por título (sin clave de TMDB, se queda el de metahub).
    private func lookUpArt(_ items: ArraySlice<SearchResult>) {
        let tmdb = services.tmdb
        guard tmdb.configured else { return }
        for r in items where r.metaID.hasPrefix("tt") && artAsked.insert(r.metaID).inserted {
            Task { [weak self] in
                do {
                    guard let path = try await tmdb.backdropPath(imdb: r.metaID, kind: r.kind) else { self?.art[r.metaID] = ""; return }
                    let url = "\(Tmdb.images)/w1280\(path)"
                    self?.art[r.metaID] = url
                    self?.prefetchArt?([url])
                } catch { self?.artAsked.remove(r.metaID) }   // sin red: se vuelve a preguntar la próxima vez
            }
        }
    }

    /// Qué tan conocida es cada una (id → fama), pidiendo sus fichas a la vez; lo que no llega en `fameLimit`, sin dato.
    nonisolated static func fame(of items: [(kind: String, id: String)], cinemeta: Cinemeta) async -> [String: Double] {
        await withTaskGroup(of: (String, Double?).self) { group in
            for item in items {
                group.addTask { (item.id, (try? await cinemeta.meta(kind: item.kind, id: item.id)).flatMap(CinemetaParsing.fame)) }
            }
            group.addTask { _ = await Task.nap(nanoseconds: fameLimit); return ("", nil) }
            var found: [String: Double] = [:], answered = 0
            for await (id, value) in group {
                if id.isEmpty { group.cancelAll(); break }
                answered += 1
                if let value { found[id] = value }
                if answered == items.count { group.cancelAll(); break }
            }
            return found
        }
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
    /// Cuánto se espera a saber qué tan conocidas son antes de enseñar el orden (antes 1.5 s, y solo para las empatadas).
    static let fameLimit: UInt64 = 800_000_000

    /// Lo buscado en esta sesión (las últimas `memoryLimit` búsquedas), por texto en minúsculas.
    private var memory: [String: [Result]] = [:]
    private var memoryOrder: [String] = []
    private static let memoryLimit = 40

    private func remember(results: [Result], for key: String) {
        memory[key] = results
        memoryOrder.removeAll { $0 == key }
        memoryOrder.append(key)
        if memoryOrder.count > Self.memoryLimit { memory[memoryOrder.removeFirst()] = nil }
    }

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

    public func clearRecent() { recent = []; services.kv.set("recent-searches", data: nil) }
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
