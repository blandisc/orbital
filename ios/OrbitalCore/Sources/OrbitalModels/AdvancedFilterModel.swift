import Foundation
import os
import OrbitalCore

/// El cajón del filtro avanzado: lo que eliges (con cuántos saldrían en el botón, `preview`) y, al tocar «Ver resultados»,
/// la búsqueda en TMDB por páginas. Lo elegido se recuerda aunque cierres la app; lo que ya viste no sale.
@MainActor
public final class AdvancedFilterModel: ObservableModel {
    public var filter = AdvancedFilter() {
        didSet {
            guard filter != oldValue else { return }
            services.kv.set(Self.savedKey, data: try? JSONEncoder().encode(filter))
            // Ya es otra búsqueda: el número viejo no aplica; si es una que ya se contó (A → B → A), vuelve el suyo.
            if Self.countKey(filter) != Self.countKey(oldValue) { setCount(previews[Self.countKey(filter)], for: filter); countExact = false }
            // La salida con cero era del filtro de antes: tocarla deshacía lo último que elegiste (revisión del 14 dic 2026). Si
            // solo cambió el orden (o el de los géneros), el número es el mismo: la salida se queda y no se vuelve a contar.
            if Self.countKey(filter) != Self.countKey(oldValue) { rescueTask?.cancel(); rescueTask = nil }   // `rescue` solo enseña la de este filtro
            schedulePreview()
            changed()
        }
    }
    /// Tus plataformas en tu país (Netflix, Disney+, HBO Max…): su nombre, su id de TMDB y su logo.
    public struct Platform: Sendable, Equatable, Identifiable { public var brand: String; public var name: String; public var id: Int; public var logo: String? }
    public private(set) var platforms: [Platform] = [] { didSet { changed() } }
    static let savedKey = "advanced-filter"
    static let countKey = "advanced-filter.count"
    static let countForKey = "advanced-filter.count-for"
    /// Cuántos títulos encontró la última búsqueda con este mismo filtro, películas y series por separado (la puerta de
    /// Buscar y los resultados lo dicen); nil: aún no se busca.
    public private(set) var count: FilterCount? {
        didSet {
            services.kv.set(Self.countKey, data: count.flatMap { try? JSONEncoder().encode($0) })
            changed()
        }
    }
    /// De qué filtro es `count` (su llave, sin el orden): un número guardado de otro filtro u otro día no se enseña al buscar
    /// (revisión 8 del 14 dic 2026). También se guarda.
    private(set) var countFor: AdvancedFilter? {
        didSet { services.kv.set(Self.countForKey, data: countFor.flatMap { try? JSONEncoder().encode($0) }) }
    }
    /// Pone el número y de qué filtro es.
    private func setCount(_ c: FilterCount?, for f: AdvancedFilter) {
        count = c; countFor = c == nil ? nil : Self.countKey(f)
    }
    public var total: Int? { count?.total }
    /// El número es un máximo (dice «hasta»): Letterboxd o la duración de las series se quitan después, o las filas son
    /// solo las que muchos calificaron. Cuando ya se vieron todas, es el de verdad (`countExact`).
    public var countUpTo: Bool { !countExact && Self.upTo(searched ?? filter) }
    nonisolated static func upTo(_ f: AdvancedFilter) -> Bool {
        // Con premios, el número es el de los ganadores de verdad: nunca «hasta».
        f.awards.isEmpty && (f.activeLetterboxd != nil || f.length != .any && f.kinds.contains("series") || f.ratedRows)
    }
    /// Ya llegaron todas: `count` es cuántas salieron de verdad.
    public private(set) var countExact = false { didSet { if oldValue != countExact { changed() } } }
    /// Filas que llegaron mientras cambiabas el filtro con el cajón abierto: se usan al volver a él (antes se tiraban y se
    /// brincaba una página).
    private var pendingRows: (filter: AdvancedFilter, rows: [FilterRow])?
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
        // Al leerlo vuelve con la hora de ahora: se normaliza como la llave.
        countFor = services.kv.data(Self.countForKey).flatMap { try? JSONDecoder().decode(AdvancedFilter.self, from: $0) }.map(Self.countKey)
    }

    /// Cuántos saldrían con el filtro de ahora, para el botón «Ver 1 240 resultados» del cajón (Fernando, 2 nov 2026): lo
    /// que dice TMDB de la primera página de cada búsqueda (el mismo número de arriba de los resultados). `upTo`: es un
    /// máximo, porque después se quitan las que no llegan a tus estrellas de Letterboxd o las series que no caben en tu
    /// tiempo. nil: aún no se sabe, sin clave de TMDB o TMDB no contestó (el botón dice «Ver resultados»).
    public struct Preview: Equatable, Sendable {
        public var count: FilterCount
        public var upTo: Bool
    }
    public private(set) var preview: Preview? {
        didSet {
            // Cada cero de un filtro nuevo busca su salida (también cero tras cero: antes el segundo no se volvía a calcular).
            if preview?.count.total == 0 { if !rescueIsCurrent, rescueTask == nil { scheduleRescue() } }
            // Con resultados, la salida guardada se queda (`rescue` solo la enseña para su filtro): quitar un género y volver a
            // ponerlo (cambiar el orden en la app) no vuelve a contar las cinco salidas.
            else { rescueTask?.cancel(); rescueTask = nil }
            if preview != oldValue { changed() }
        }
    }
    /// C7 con cero (BA-G, como la TV): la salida que devuelve más de las primeras `AdvancedFilter.rescueLimit` («Cambiar a
    /// «Cualquiera»», quitar un género, quitar otro filtro), con su número. nil: no hay, aún no se sabe o es de otro filtro.
    public var rescue: AdvancedFilter.Rescue? {
        guard rescueIsCurrent, let r = found?.rescue else { return nil }
        // Con otro orden, la salida lo conserva (tocarla no regresa al orden de antes) y su «hasta» va con él.
        var out = r.keeping(filter); out.upTo = Self.upTo(out.filter); return out
    }
    /// La salida guardada es de este filtro (salvo el orden).
    private var rescueIsCurrent: Bool { found.map { Self.countKey($0.filter) == Self.countKey(filter) } ?? false }
    /// La salida y el filtro para el que se buscó.
    private var found: (filter: AdvancedFilter, rescue: AdvancedFilter.Rescue?)? { didSet { changed() } }
    var rescueTask: Task<Void, Never>?

    func scheduleRescue() {
        rescueTask?.cancel(); rescueTask = nil
        let asked = filter, tries = asked.rescueTries
        guard available, asked.awards.isEmpty, !tries.isEmpty else { found = (asked, nil); return }
        let tmdb = services.tmdb
        // «Series + Terror»: no se pregunta. Lo que ya se contó (la vista previa, o una salida que sí contestó la vez pasada)
        // no se vuelve a pedir: si TMDB falló con una, el reintento pide solo esa (revisión 4 del 14 dic 2026).
        let asking = tries.filter { !($0.filter.kinds.isEmpty && $0.filter.awards.isEmpty) }
        let known = asking.map { previews[Self.countKey($0.filter)] }
        rescueTask = Task { [weak self] in
            _ = await Task.nap(for: Self.previewDelay)   // cambiar el filtro enseguida no lanza cinco cuentas
            guard !Task.isCancelled else { return }
            var counted: [AdvancedFilter.Rescue] = []
            // Un solo tope para las cinco cuentas juntas (antes, cada una con el suyo: hasta 40 pedidos a TMDB a la vez, y con
            // 429 una se quedaba sin reintentos y tiraba toda la salida).
            let gate = RequestGate()
            await withTaskGroup(of: AdvancedFilter.Rescue?.self) { group in
                for (i, t) in asking.enumerated() {
                    group.addTask {
                        // Cancelar la salida suelta las cuentas que van (como la vista previa): no se sigue pidiendo a TMDB.
                        let n: FilterCount?
                        if let had = known[i] { n = had } else {
                            let cursor = FilterCursor(t.filter, tmdb: tmdb, gate: gate)
                            n = await withTaskCancellationHandler { () async -> FilterCount? in
                                // TMDB no contestó: esta salida falta, no se elige ninguna y el reintento pide solo esta.
                                do { return try await cursor.countOnly() } catch { return nil }
                            } onCancel: { cursor.cancel() }
                        }
                        guard let n else { return nil }
                        var out = t; out.count = n; out.upTo = Self.upTo(t.filter); return out   // como «Ver N resultados»: lo que ya viste no lo vuelve «hasta»
                    }
                }
                for await r in group { if let r { counted.append(r) } }
            }
            guard let self else { return }
            // Lo que sí llegó se guarda por filtro (aunque falte otra o ya cambiaras el filtro): no se vuelve a pedir.
            for r in counted { self.previews[Self.countKey(r.filter)] = r.count }
            guard !Task.isCancelled, Self.countKey(asked) == Self.countKey(self.filter) else { return }
            // Si TMDB no contestó alguna, no se elige: la próxima vista previa en cero (o los resultados vacíos) la vuelve a
            // pedir, solo la que falta (antes se guardaba «sin salida» o la de las que sí contestaron, y ya no se volvía a pedir).
            guard counted.count == asking.count else { self.rescueTask = nil; return }
            // La que devuelve más; con empate, la primera en el orden de la TV.
            let order = { (r: AdvancedFilter.Rescue) in tries.firstIndex { $0.way == r.way } ?? tries.count }
            self.found = (asked, counted.filter { $0.total > 0 }.min { a, b in a.total != b.total ? a.total > b.total : order(a) < order(b) })
            self.rescueTask = nil
        }
    }
    /// Lo ya contado en esta sesión, por filtro sin el orden (ordenar no cambia el número: cambiarlo no pregunta otra vez).
    private(set) var previews: [AdvancedFilter: FilterCount] = [:]
    /// Con «Que acabe antes de las…» la hora sí cuenta (a las 11 caben menos que a las 9).
    static func countKey(_ f: AdvancedFilter) -> AdvancedFilter {
        var k = f.withoutClock.withCatalogOrder; k.sort = .popular   // ni el orden ni el de los géneros cambian el número
        if f.length == .before { k.nowMinute = f.nowMinute / 10 * 10 }   // de 10 en 10 minutos (no se vuelve a pedir cada minuto)
        return k
    }
    /// La primera página que trajo la cuenta del cajón, con su cursor: «Ver resultados» la enseña sin volver a pedirla y la
    /// página 2 sigue de donde se quedó.
    /// Su dueño es el modelo: el que se reemplaza sin que la búsqueda lo haya adoptado se cancela aquí (revisión 8).
    private(set) var previewCursor: (filter: AdvancedFilter, cursor: FilterCursor, rows: [FilterRow])? {
        didSet { if let old = oldValue?.cursor, old !== previewCursor?.cursor, old !== cursor { old.cancel() } }
    }
    /// Las páginas de la búsqueda de ahora (lo que sobra de cada búsqueda de TMDB se guarda ahí).
    private var cursor: FilterCursor?
    /// La página que Letterboxd no contestó: «Reintentar» la vuelve a usar.
    private var retryRows: [FilterRow]?
    /// El cajón está abierto: solo entonces se piden pósters y fichas de antemano (la app lo pone).
    public var warming = false { didSet { if warming, !oldValue { schedulePreview() } } }
    /// Datos caros (celular o «Datos reducidos»): se piden de antemano solo los de la primera pantalla.
    public var saveData: @MainActor () -> Bool = { false }
    /// Pide de antemano los pósters (la app le pone `ImagePipeline`): los de la primera pantalla ya están en memoria al tocar
    /// «Ver resultados» (Fer, 13 dic 2026: «mejorar el tiempo de carga de los pósters en búsqueda muchísimo»).
    public var prefetchPosters: (@MainActor ([String]) -> Void)?
    /// Cuántos pósters y fichas se piden de antemano desde el cajón: la primera pantalla y un poco más (con datos caros,
    /// solo la primera pantalla).
    static let warmCount = 18
    public static let warmCountSaving = 6
    var previewTask: Task<Void, Never>?
    /// Cuánto se espera sin cambios antes de preguntar (mover el deslizador no manda una pregunta por paso).
    static var previewDelay: Duration = .milliseconds(500)

    /// Cuenta lo de ahora: al instante si ya se contó o son premios; si no, tras `previewDelay` sin cambios (lo anterior se
    /// cancela). Mientras llega, el botón se queda con el número de antes.
    public func schedulePreview() {
        previewTask?.cancel()
        let asked = filter
        // «Hasta»: lo de Letterboxd y la duración de las series se quita después; ordenando por calificación, las filas son
        // solo las que muchos calificaron.
        let upTo = Self.upTo(asked)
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
        let known = previews[Self.countKey(asked)]
        if let known { preview = Preview(count: known, upTo: upTo) }
        // Ya contado y sin el cajón abierto: no se pide nada (antes se pedía la primera página aunque no la fueras a ver).
        if known != nil, !warming { return }
        let tmdb = services.tmdb, open = warming
        previewTask = Task { [weak self] in
            _ = await Task.nap(for: Self.previewDelay)   // también al volver a uno ya contado (A → B → A rápido no pide tres veces)
            guard !Task.isCancelled else { return }
            let cursor = FilterCursor(asked, tmdb: tmdb, count: known)
            // Con el cajón cerrado, solo el número; abierto, también la primera página (para «Ver resultados»). Si esta vista
            // previa se cancela (cambiaste el filtro), el número que se contaba aparte se suelta.
            // Hasta entregarlo a `previewCursor` el cursor es de esta tarea (cancelarla lo cancela); ya entregado, es del modelo.
            let handed = Handed()
            let (rows, found): ([FilterRow]?, FilterCount?) = await withTaskCancellationHandler {
                let rows: [FilterRow]?
                if open { rows = try? await cursor.next() } else { _ = try? await cursor.countOnly(); rows = nil }
                if let rows, let self, !Task.isCancelled, asked == self.filter {
                    handed.set(); self.previewCursor = (asked.withoutClock, cursor, rows); self.warm(rows)
                }
                return (rows, await cursor.settledCount())   // el número llega después de las filas (los pósters no lo esperan)
            } onCancel: { if !handed.value { cursor.cancel() } }
            _ = rows
            guard let self, !Task.isCancelled, asked == self.filter else { return }
            if let found { self.previews[Self.countKey(asked)] = found; if self.previews.count > 40 { self.previews.removeAll() } }
            if known == nil { self.preview = found.map { Preview(count: $0, upTo: upTo) } }
        }
    }

    /// Los pósters y las fichas de las primeras filas, de antemano (mientras sigues en el cajón).
    /// Y las celdas ya armadas: al tocar «Ver resultados» salen sin esperar nada (antes ~185 ms entre abrir la pantalla y ver
    /// la primera celda). Lo visto también se pide aquí, si «Sin lo que ya viste» está puesto.
    private func warm(_ rows: [FilterRow]) {
        guard warming else { return }   // solo con el cajón abierto: es cuando vas a tocar «Ver resultados»
        let first = Array(rows.prefix(saveData() ? Self.warmCountSaving : Self.warmCount))
        prefetchPosters?(first.compactMap(\.poster))
        let asked = filter
        if asked.hideWatched, earlyWatched == nil || Date().timeIntervalSince(earlyWatched!.at) > Self.watchedFresh,
           let source = watchedSource {
            earlyWatched = (Date(), Task { await source() })
        }
        let tmdb = services.tmdb
        Task { [weak self] in
            var built: [Suggestion] = []
            _ = await ForYou.streamSuggestions(first, reason: .popular, tmdb: tmdb) { batch in built += batch; return true }
            guard let self, self.filter.withoutClock == asked.withoutClock else { return }
            self.warmed = (asked.withoutClock, built)
        }
    }
    /// Las celdas de la primera página, armadas mientras seguías en el cajón (del filtro que dice).
    private var warmed: (filter: AdvancedFilter, cells: [Suggestion])?
    /// Lo visto, pedido desde el cajón; sirve un rato.
    private var earlyWatched: (at: Date, task: Task<Set<String>, Never>)?
    static let watchedFresh: TimeInterval = 60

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
        // El orden de los géneros no cambia lo que sale (GO-B): desmarcar y volver a marcar uno no recarga desde la página 1.
        let same = searched?.withCatalogOrder == filter.withCatalogOrder
        guard !same || results.isEmpty else { return }
        if same, loading != nil { return }   // ya va en camino (la pantalla y el cajón lo pidieron a la vez)
        generation += 1   // lo que aún llegue de la búsqueda anterior ya no entra (aunque el filtro vuelva a ser el mismo)
        loading?.cancel()
        searched = filter; page = 0; exhausted = false; results = []; failed = false; moreFailed = false; letterboxdDown = false
        cursor?.cancel(); cursor = nil; retryRows = nil; countExact = false; pendingRows = nil
        // El de esta búsqueda, si ya se contó; el de otro filtro (o de otro día) no se queda mientras llega el suyo.
        let key = Self.countKey(filter)
        if let known = previews[key] { setCount(known, for: filter) } else if countFor != key { setCount(nil, for: filter) }
        // Lo visto se pide a la vez que la primera página (antes se esperaba a Trakt y luego se pedía TMDB): se usa al llegar.
        if filter.hideWatched, let early = earlyWatched, Date().timeIntervalSince(early.at) < Self.watchedFresh { watchedTask = early.task }
        else { watchedTask = filter.hideWatched ? watchedSource.map { source in Task { await source() } } : nil }
        await load()
        // «Nada con esos filtros»: si su salida no está (TMDB falló con ella en el cajón), se vuelve a pedir aquí. Antes el estado
        // vacío esperaba una vista previa en cero que ya no llegaba (revisión 4 del 14 dic 2026).
        // Solo si TMDB dice cero (o no lo dijo): con «Sin lo que ya vi» y todo visto, o con Letterboxd o la duración quitándolo
        // todo, TMDB sí tiene títulos y una salida volvería a dar vacío (como el cajón, que solo la pide con cero).
        // Con «Letterboxd» o «Mejor calificadas» el número llega aparte: se espera (si no, sin número parecía cero).
        guard results.isEmpty, !failed, !isLoading else { return }
        let asked = searched, run = generation
        var total = count?.total
        if total == nil, let cursor { total = await cursor.settledCount()?.total }
        guard run == generation, searched == asked, results.isEmpty, !failed else { return }
        if (total ?? 0) == 0, !rescueIsCurrent, rescueTask == nil, Self.countKey(searched ?? filter) == Self.countKey(filter) { scheduleRescue() }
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
                    // El filtro cambió (el cajón está abierto encima): no se sigue pidiendo lo viejo; al cerrarlo se busca.
                    guard self.searched?.withoutClock.withCatalogOrder == self.filter.withoutClock.withCatalogOrder else { break }
                    if self.results.count - before >= Self.fillTarget || self.exhausted || self.failed || self.moreFailed { break }
                }
            } while self.wantsMore && !self.exhausted && !self.failed && !self.moreFailed
            if run == self.generation { self.isLoading = false; self.loading = nil }
        }
        loading = task
        await task.value
    }

    /// El número que se cuenta aparte (con «Mejor calificadas»): las filas ya se pintaron; el número se pone al llegar, si
    /// sigue siendo esta búsqueda (revisión 5 del 14 dic 2026).
    private func listen(_ cursor: FilterCursor, _ run: Int) {
        cursor.onCount = { [weak self, weak cursor] c in
            Task { @MainActor in
                guard let self, let cursor, run == self.generation, self.cursor === cursor else { return }
                self.previews[Self.countKey(cursor.filter)] = c
                // Solo si sigues en este filtro: cambiarlo sin buscar ya puso el número del otro (o ninguno).
                guard !self.countExact, Self.countKey(cursor.filter) == Self.countKey(self.filter) else { return }
                self.setCount(c, for: cursor.filter); self.countExact = false
            }
        }
        if let c = cursor.count, count == nil, run == generation, Self.countKey(cursor.filter) == Self.countKey(filter) { setCount(c, for: cursor.filter); previews[Self.countKey(cursor.filter)] = c }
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
                guard run == generation, asked.withoutClock.withCatalogOrder == filter.withoutClock.withCatalogOrder else { return }
                let hidden = asked.hideWatched ? watched : []
                results = asked.awardWinners(hiding: hidden)
                setCount(FilterCount(results), for: asked); page = 1; exhausted = true
                return
            }
            let rows: [FilterRow]
            if let again = retryRows { rows = again; retryRows = nil }   // la que Letterboxd no contestó
            else if let kept = pendingRows, kept.filter == asked.withoutClock, page > 0 { rows = kept.rows; pendingRows = nil }
            else if page == 0, let kept = previewCursor, kept.filter == asked.withoutClock {   // la del cajón, y su cursor
                if cursor !== kept.cursor { cursor?.cancel() }
                cursor = kept.cursor; rows = kept.rows; previewCursor = nil
                listen(kept.cursor, run)
            } else {
                if page == 0 || cursor?.filter.withoutClock != asked.withoutClock {
                    cursor?.cancel()
                    let made = FilterCursor(asked, tmdb: services.tmdb, count: previews[Self.countKey(asked)])
                    listen(made, run)
                    cursor = made
                }
                rows = try await cursor!.next()
            }
            // Cambiaste el filtro mientras llegaba: se guarda para cuando vuelvas a este (no se brinca la página).
            guard run == generation, asked.withoutClock.withCatalogOrder == filter.withoutClock.withCatalogOrder else { if !rows.isEmpty, page > 0 { pendingRows = (asked.withoutClock, rows) }; return }
            // El número llega con la primera página, o en la que siga si una búsqueda no contestó la primera.
            if let c = cursor?.count, page == 0 || count == nil { setCount(c, for: asked); countExact = false; previews[Self.countKey(asked)] = c }
            page += 1
            if let c = cursor, c.exhausted, retryRows == nil {
                exhausted = true
                // Ya llegaron todas: el número es el de verdad (antes «1,758» seguía aunque solo salieran 300).
                if asked.ratedRows, !asked.usesLetterboxd, !(asked.length != .any && asked.kinds.contains("series")) { setCount(c.delivered, for: asked); countExact = true }
            }
            if rows.isEmpty { exhausted = cursor?.exhausted ?? true; return }   // solo repetidas: la que sigue, en otra vuelta
            prefetchPosters?(rows.prefix(saveData() ? Self.warmCountSaving : Self.warmCount).compactMap(\.poster))
            let found = FilterResultsPage(rows: rows, count: count ?? FilterCount())
            if asked.hideWatched, let watchedTask {
                // Las fichas ya salen mientras llega lo visto (Trakt); la entrega de abajo se junta con ellas. Antes esperaban a
                // Trakt para empezar (revisión de rapidez del 15 dic 2026).
                let ahead = found.rows.map(\.row), tmdb = services.tmdb
                Task { await withTaskGroup(of: Void.self) { g in
                    for r in ahead { g.addTask { _ = try? await tmdb.details(kind: r.kind, tmdbID: r.id, urgent: true) } }
                } }
                watched = await watchedTask.value
            }
            guard run == generation else { return }
            // Cada título sale en cuanto llega su detalle (en orden), no cuando llegan los veinte (o los cientos de «Repartido
            // por décadas»): antes la pantalla esperaba a la última ficha para enseñar la primera.
            var have = Set(results.map(\.imdb))
            let hidden = asked.hideWatched ? watched : []
            // Con Letterboxd, la página se junta, se pregunta a Letterboxd y entra ya filtrada y en orden (si saliera de a uno,
            // los que no pasan aparecerían y se irían).
            var held: [Suggestion] = []
            // La primera página con sus celdas ya armadas desde el cajón: salen de una vez, y lo demás sigue llegando.
            if page == 1, !asked.usesLetterboxd, let ready = warmed, ready.filter == asked.withoutClock {
                let fresh = ready.cells.filter { !hidden.contains($0.imdb) && asked.fits(kind: $0.kind, runtime: $0.runtime) && have.insert($0.imdb).inserted }
                if !fresh.isEmpty { results += fresh }
            }
            var cut = false
            _ = await ForYou.streamSuggestions(found.rows, reason: .popular, tmdb: services.tmdb, urgent: true) { [weak self] batch in   // todas las páginas: al bajar no hacen fila detrás de Explorar
                // Cambiaste el filtro: lo que falta de la página se guarda para cuando vuelvas (lo que ya salió no se repite).
                guard let self, run == self.generation, asked.withoutClock.withCatalogOrder == self.filter.withoutClock.withCatalogOrder else { cut = true; return false }
                let fresh = batch.filter { !hidden.contains($0.imdb) && asked.fits(kind: $0.kind, runtime: $0.runtime) && have.insert($0.imdb).inserted }
                if asked.usesLetterboxd { held += fresh } else if !fresh.isEmpty { self.results += fresh }
                return true
            }
            if cut { pendingRows = (asked.withoutClock, found.rows); return }
            if asked.usesLetterboxd, !held.isEmpty {
                let averages = await Letterboxd(http: services.http, kv: services.kv).averages(held.map(\.imdb))
                guard run == generation, asked.withoutClock.withCatalogOrder == filter.withoutClock.withCatalogOrder else { return }
                // Ni una con su promedio: Letterboxd no contestó (o pidió verificación). Se dice, en vez de tirarlas todas
                // como si fueran de 0 estrellas y decir «Nada con esos filtros».
                // Ya con resultados: esa página no se pierde en silencio; «Reintentar» al final la vuelve a pedir (revisión del
                // 30 nov 2026).
                if averages.isEmpty { letterboxdDown = true; failed = results.isEmpty; moreFailed = !results.isEmpty; page -= 1; retryRows = rows; exhausted = false; return }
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
        filter = fresh; results = []; searched = nil; setCount(nil, for: fresh)
    }

    /// La hora de ahora en el filtro (al elegir «Que acabe antes de las…»), para que la cuenta de lo que cabe sea de hoy.
    public func refreshClock() { filter.nowMinute = AdvancedFilter.minuteOfDay(Date()) }
}

/// Si la vista previa ya entregó su cursor al modelo (desde otra tarea).
private final class Handed: Sendable {
    private let handed = OSAllocatedUnfairLock(initialState: false)
    var value: Bool { handed.withLock { $0 } }
    func set() { handed.withLock { $0 = true } }
}
