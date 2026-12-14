import Foundation
import OrbitalCore

/// El cajón del filtro avanzado: lo que eliges (con cuántos saldrían en el botón, `preview`) y, al tocar «Ver resultados»,
/// la búsqueda en TMDB por páginas. Lo elegido se recuerda aunque cierres la app; lo que ya viste no sale.
@MainActor
public final class AdvancedFilterModel: ObservableModel {
    public var filter = AdvancedFilter() {
        didSet {
            guard filter != oldValue else { return }
            services.kv.set(Self.savedKey, data: try? JSONEncoder().encode(filter))
            if count != nil, filter.withoutClock != oldValue.withoutClock { count = nil }   // ya es otra búsqueda: el número viejo no aplica
            schedulePreview()
            changed()
        }
    }
    /// Tus plataformas en tu país (Netflix, Disney+, HBO Max…): su nombre, su id de TMDB y su logo.
    public struct Platform: Sendable, Equatable, Identifiable { public var brand: String; public var name: String; public var id: Int; public var logo: String? }
    public private(set) var platforms: [Platform] = [] { didSet { changed() } }
    static let savedKey = "advanced-filter"
    static let countKey = "advanced-filter.count"
    /// Cuántos títulos encontró la última búsqueda con este mismo filtro, películas y series por separado (la puerta de
    /// Buscar y los resultados lo dicen); nil: aún no se busca.
    public private(set) var count: FilterCount? {
        didSet {
            services.kv.set(Self.countKey, data: count.flatMap { try? JSONEncoder().encode($0) })
            changed()
        }
    }
    public var total: Int? { count?.total }
    private let watchedSource: (@MainActor () async -> Set<String>)?
    private var watched: Set<String> = []
    public private(set) var results: [Suggestion] = [] { didSet { changed() } }
    public private(set) var isLoading = false { didSet { changed() } }
    public private(set) var failed = false { didSet { changed() } }
    /// Letterboxd no contestó (ninguna película trajo su promedio): los resultados lo dicen en vez de «Nada con esos filtros».
    public private(set) var letterboxdDown = false { didSet { changed() } }
    /// Ya no hay más páginas.
    public private(set) var exhausted = false
    private var page = 0
    private var searched: AdvancedFilter?

    private let services: Services
    /// `watched`: lo que ya viste (Trakt), para «Ocultar lo que ya vi».
    public init(_ services: Services, watched: (@MainActor () async -> Set<String>)? = nil) {
        self.services = services; self.watchedSource = watched
        super.init()
        if let data = services.kv.data(Self.savedKey), var saved = try? JSONDecoder().decode(AdvancedFilter.self, from: data) {
            let fresh = AdvancedFilter()
            saved.today = fresh.today; saved.currentYear = fresh.currentYear   // lo guardado no trae el día de hoy viejo
            filter = saved
        }
        count = services.kv.data(Self.countKey).flatMap { try? JSONDecoder().decode(FilterCount.self, from: $0) }
    }

    /// Cuántos saldrían con el filtro de ahora, para el botón «Ver 1 240 resultados» del cajón (Fernando, 2 nov 2026): lo
    /// que dice TMDB de la primera página de cada búsqueda (el mismo número de arriba de los resultados). `upTo`: es un
    /// máximo, porque después se quitan las que no llegan a tus estrellas de Letterboxd o las series que no caben en tu
    /// tiempo. nil: aún no se sabe, sin clave de TMDB o TMDB no contestó (el botón dice «Ver resultados»).
    public struct Preview: Equatable, Sendable {
        public var count: FilterCount
        public var upTo: Bool
    }
    public private(set) var preview: Preview? { didSet { if preview != oldValue { changed() } } }
    /// Lo ya contado en esta sesión, por filtro (volver a uno que ya tenías no pregunta otra vez).
    private var previews: [AdvancedFilter: FilterCount] = [:]
    /// La primera página que trajo la cuenta del cajón: «Ver resultados» la enseña sin volver a pedirla (antes se tiraba y
    /// se pedía otra vez al tocar).
    private var previewPage: (filter: AdvancedFilter, page: FilterResultsPage)?
    /// Pide de antemano los pósters (la app le pone `ImagePipeline`): los de la primera pantalla ya están en memoria al tocar
    /// «Ver resultados» (Fer, 13 dic 2026: «mejorar el tiempo de carga de los pósters en búsqueda muchísimo»).
    public var prefetchPosters: (@MainActor ([String]) -> Void)?
    /// Cuántos pósters y fichas se piden de antemano desde el cajón: la primera pantalla y un poco más.
    static let warmCount = 18
    var previewTask: Task<Void, Never>?
    /// Cuánto se espera sin cambios antes de preguntar (mover el deslizador no manda una pregunta por paso).
    static var previewDelay: Duration = .milliseconds(500)

    /// Cuenta lo de ahora: al instante si ya se contó o son premios; si no, tras `previewDelay` sin cambios (lo anterior se
    /// cancela). Mientras llega, el botón se queda con el número de antes.
    public func schedulePreview() {
        previewTask?.cancel()
        let asked = filter
        let upTo = asked.activeLetterboxd != nil || asked.length != .any && asked.kinds.contains("series")
        if !asked.awards.isEmpty {
            previewTask = Task { [weak self] in
                guard let self else { return }
                if asked.hideWatched, self.watched.isEmpty, let source = self.watchedSource { self.watched = await source() }
                guard !Task.isCancelled, asked == self.filter else { return }
                self.preview = Preview(count: FilterCount(asked.awardWinners(hiding: asked.hideWatched ? self.watched : [])), upTo: false)
            }
            return
        }
        guard available else { preview = nil; return }
        if asked.kinds.isEmpty { preview = Preview(count: FilterCount(), upTo: false); return }   // «Series + Terror»: TMDB no tiene
        if let known = previews[asked] { preview = Preview(count: known, upTo: upTo); return }
        let tmdb = services.tmdb
        previewTask = Task { [weak self] in
            _ = await Task.nap(for: Self.previewDelay)
            guard !Task.isCancelled else { return }
            let page = try? await tmdb.discoverPage(asked)
            guard let self, !Task.isCancelled, asked == self.filter else { return }
            let found = page?.count
            if let found { self.previews[asked] = found; if self.previews.count > 40 { self.previews.removeAll() } }
            self.preview = found.map { Preview(count: $0, upTo: upTo) }
            if let page { self.previewPage = (asked, page); self.warm(page.rows) }
        }
    }

    /// Los pósters y las fichas de las primeras filas, de antemano (mientras sigues en el cajón).
    private func warm(_ rows: [FilterRow]) {
        let first = Array(rows.prefix(Self.warmCount))
        prefetchPosters?(first.compactMap(\.poster))
        let tmdb = services.tmdb
        Task.detached(priority: .utility) {
            await withTaskGroup(of: Void.self) { group in
                for r in first { group.addTask { _ = try? await tmdb.details(kind: r.row.kind, tmdbID: r.row.id) } }
            }
        }
    }

    /// Las plataformas que hay en tu país (una vez; ForYou las recuerda). También pone tu país en el filtro.
    public func loadPlatforms() async {
        guard platforms.isEmpty else { return }
        let found = await services.forYou.platforms()
        platforms = Tmdb.platforms.compactMap { p in found[p.brand].map { Platform(brand: p.brand, name: p.name, id: $0.id, logo: $0.logo) } }
        let region = services.forYou.watchRegion
        if filter.region != region { filter.region = region }
    }

    /// Sin la clave de TMDB no hay de dónde buscar (la pantalla lo dice y lleva a Ajustes).
    public var available: Bool { services.tmdb.configured }

    /// Busca desde la primera página con el filtro de ahora (si es el mismo de la última vez, no vuelve a pedir).
    public func search() async {
        guard searched != filter || results.isEmpty else { return }
        if searched == filter, loading != nil { return }   // ya va en camino (la pantalla y el cajón lo pidieron a la vez)
        generation += 1   // lo que aún llegue de la búsqueda anterior ya no entra (aunque el filtro vuelva a ser el mismo)
        loading?.cancel()
        searched = filter; page = 0; exhausted = false; results = []; failed = false; moreFailed = false; letterboxdDown = false
        // Lo visto se pide a la vez que la primera página (antes se esperaba a Trakt y luego se pedía TMDB): se usa al llegar.
        watchedTask = filter.hideWatched ? watchedSource.map { source in Task { await source() } } : nil
        await load()
    }

    /// Cuántos títulos nuevos trae cada «más» como mínimo: una pantalla llena.
    static let fillTarget = 20
    /// Al llegar al final de la cuadrícula mientras aún cargaba: se pide otra vez al terminar.
    private var wantsMore = false
    /// Cada búsqueda desde la primera página: una página que llega de otra búsqueda se descarta. Comparar el filtro no
    /// bastaba: con A→B→A rápido, la página de la primera A entraba en la segunda y se perdían las de antes.
    private var generation = 0
    /// La única carga de páginas en curso (antes podía haber dos a la vez: una de la búsqueda vieja que seguía pidiendo con
    /// el filtro nuevo, y salían títulos repetidos y se brincaba la página 2).
    private var loading: Task<Void, Never>?
    /// Lo que ya viste, en camino (se pidió junto con la primera página).
    private var watchedTask: Task<Set<String>, Never>?
    /// Una página siguiente no llegó (ya había resultados): la pantalla ofrece «Reintentar» al final.
    public private(set) var moreFailed = false { didSet { if oldValue != moreFailed { changed() } } }

    /// Las páginas que sigan hasta juntar una pantalla de títulos nuevos (hasta cinco). Antes paraba con uno solo: con
    /// «Sin lo que ya vi» la primera página quedaba en tres o cuatro y, si el último ya se veía, nunca pedía la segunda.
    public func more() async {
        if loading != nil { wantsMore = true; return }
        await load()
    }

    /// Una sola carga a la vez: la de la búsqueda de ahora. Si la cancela otra búsqueda, no toca nada de la nueva.
    private func load() async {
        let run = generation
        let task = Task { [weak self] in
            guard let self, run == self.generation else { return }
            self.isLoading = true
            repeat {
                self.wantsMore = false
                let before = self.results.count
                for _ in 0..<5 {
                    await self.nextPage(run)
                    guard run == self.generation, !Task.isCancelled else { return }
                    if self.results.count - before >= Self.fillTarget || self.exhausted || self.failed || self.moreFailed { break }
                }
            } while self.wantsMore && !self.exhausted && !self.failed && !self.moreFailed
            if run == self.generation { self.isLoading = false; self.loading = nil }
        }
        loading = task
        await task.value
    }

    private func nextPage(_ run: Int) async {
        // Los premios vienen con la app: no necesitan la clave de TMDB (sin ella, «Óscar» daba cero resultados).
        guard run == generation, !Task.isCancelled, !exhausted, available || !filter.awards.isEmpty else { return }   // una carga vieja ya no pide nada
        let asked = searched ?? filter   // lo que se buscó (si ya cambió, esta carga se descarta: viene otra)
        moreFailed = false
        do {
            // Premios: sus ganadores, que vienen con la app (una sola «página»).
            if !asked.awards.isEmpty {
                if asked.hideWatched, let watchedTask { watched = await watchedTask.value }
                guard run == generation else { return }
                let hidden = asked.hideWatched ? watched : []
                results = asked.awardWinners(hiding: hidden)
                count = FilterCount(results); page = 1; exhausted = true
                return
            }
            let found: FilterResultsPage
            if page == 0, let kept = previewPage, kept.filter.withoutClock == asked.withoutClock { found = kept.page }   // la del cajón
            else { found = try await services.tmdb.discoverPage(asked, page: page + 1) }
            guard run == generation, asked.withoutClock == filter.withoutClock else { return }   // cambiaste el filtro mientras llegaba: se descarta
            if page == 0 { count = found.count }
            page += 1
            if found.rows.isEmpty { exhausted = true; return }
            prefetchPosters?(found.rows.prefix(Self.warmCount).compactMap(\.poster))
            if asked.hideWatched, let watchedTask { watched = await watchedTask.value }
            guard run == generation else { return }
            // Cada título sale en cuanto llega su detalle (en orden), no cuando llegan los veinte (o los cientos de «Repartido
            // por décadas»): antes la pantalla esperaba a la última ficha para enseñar la primera.
            var have = Set(results.map(\.imdb))
            let hidden = asked.hideWatched ? watched : []
            // Con Letterboxd, la página se junta, se pregunta a Letterboxd y entra ya filtrada y en orden (si saliera de a uno,
            // los que no pasan aparecerían y se irían).
            var held: [Suggestion] = []
            _ = await ForYou.streamSuggestions(found.rows, reason: .popular, tmdb: services.tmdb, urgent: page == 1) { [weak self] batch in
                guard let self, run == self.generation, asked.withoutClock == self.filter.withoutClock else { return false }   // cambiaste el filtro: lo demás ya no sirve
                let fresh = batch.filter { !hidden.contains($0.imdb) && asked.fits(kind: $0.kind, runtime: $0.runtime) && have.insert($0.imdb).inserted }
                if asked.usesLetterboxd { held += fresh } else if !fresh.isEmpty { self.results += fresh }
                return true
            }
            if asked.usesLetterboxd, !held.isEmpty {
                let averages = await Letterboxd(http: services.http, kv: services.kv).averages(held.map(\.imdb))
                guard run == generation, asked.withoutClock == filter.withoutClock else { return }
                // Ni una con su promedio: Letterboxd no contestó (o pidió verificación). Se dice, en vez de tirarlas todas
                // como si fueran de 0 estrellas y decir «Nada con esos filtros».
                // Ya con resultados: esa página no se pierde en silencio; «Reintentar» al final la vuelve a pedir (revisión del
                // 30 nov 2026).
                if averages.isEmpty { letterboxdDown = true; failed = results.isEmpty; moreFailed = !results.isEmpty; page -= 1; return }
                let rated = held.map { s in var s = s; s.letterboxdRating = averages[s.imdb]; return s }
                    .filter { s in asked.activeLetterboxd.map { min in (s.letterboxdRating ?? 0) >= min } ?? true }
                // Cada página en orden de Letterboxd, abajo de lo que ya ves (reordenar todo movería lo que estás viendo).
                results += asked.letterboxdSort ? rated.sorted { ($0.letterboxdRating ?? 0) > ($1.letterboxdRating ?? 0) } : rated
            }
        } catch {
            guard run == generation else { return }
            failed = results.isEmpty; moreFailed = !results.isEmpty
        }
    }

    /// Quitar todo (el «Limpiar» del cajón).
    public func clear() {
        var fresh = AdvancedFilter()
        fresh.region = filter.region; fresh.hideWatched = filter.hideWatched   // tus preferencias se quedan
        // El orden también, salvo el de Letterboxd: ese deja solo películas y, escondido, parecía que faltaban las series.
        fresh.sort = filter.sort == .letterboxd ? .popular : filter.sort
        generation += 1; loading?.cancel(); loading = nil; isLoading = false   // lo que venía en camino ya no entra
        filter = fresh; results = []; searched = nil; count = nil
    }

    /// La hora de ahora en el filtro (al elegir «Que acabe antes de las…»), para que la cuenta de lo que cabe sea de hoy.
    public func refreshClock() { filter.nowMinute = AdvancedFilter.minuteOfDay(Date()) }
}
