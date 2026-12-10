import Foundation
import OrbitalCore

/// «¿Qué vemos?»: cuántas opciones quedan con los filtros puestos y de qué listas.
extension DecideModel {
    // MARK: cuántas quedan
    /// Cuántas opciones hay con lo elegido (o con un cambio: `change`), sin contar lo que ya viste ni lo apartado hoy. Lo
    /// que aún no se sabe (sin datos de Cinemeta) no cuenta todavía; el número sube solo cuando llegan.
    /// `strictTime`: que el tiempo filtre aunque no lo hayas elegido (los conteos del menú «Tiempo»).
    public func count(strictTime: Bool? = nil, anySource: Bool = false, _ change: (inout Filters) -> Void = { _ in }) -> Int {
        tally(strictTime: strictTime, anySource: anySource, change).known
    }

    /// Un conteo con lo que aún no se puede decidir aparte (13 nov 2026). `known`: las que cumplen y ya se sabe; `pending`:
    /// las que faltan por saber (Cinemeta, TMDB o Letterboxd aún no contestan). `shown`: lo que se enseña en una baldosa:
    /// nil mientras no se sabe nada (nunca un «0» que luego resulta 12).
    public struct Tally: Equatable, Sendable {
        public let known: Int, pending: Int
        public var shown: Int? { known == 0 && pending > 0 ? nil : known }
        /// Se puede tocar: deja algo, o aún no se sabe (no se apaga lo que tal vez sí tenga).
        public var open: Bool { known > 0 || pending > 0 }
    }

    /// Qué cuenta cada número de la hoja de filtros (regla «Un número dice lo de ahora», 13 nov 2026): la cuenta de arriba
    /// y «Ver N» son `tally(deck:)` con lo puesto; cada baldosa, cuántas quedarían **si eliges esa**, con todo lo demás puesto
    /// (en los de varias —géneros, épocas, premios— con esa sola en su grupo). La baldosa elegida dice lo mismo que arriba.
    /// `deck`: con lo que filtra el mazo (sin tiempo ni ánimo y con lo ya visto, como `deckPool`).
    /// `anySource`: de todo lo sugerido, como si no hubieras elegido listas (para «De todo lo sugerido»).
    public func tally(deck: Bool = false, strictTime: Bool? = nil, anySource: Bool = false, _ change: (inout Filters) -> Void = { _ in }) -> Tally {
        let strict = deck ? false : (strictTime ?? timeChosen)
        var f = filters
        change(&f)
        if deck { f.mood = nil }
        let skipped = notToday()
        let seen = deck || f.includeWatched ? [] : (watched ?? [])
        var known = 0, pending = 0
        for s in (anySource ? pool : candidatesPool) where !skipped.contains(s.imdb) && !seen.contains(s.imdb) && (f.kind == nil || s.kind == f.kind) {
            guard let v = verdict(s, f) else { pending += 1; continue }
            // El tiempo de la hora (no lo elegiste) ordena, no filtra: cuenta lo mismo que se puede proponer.
            if v.matches && (v.fits || !strict) { known += 1 }
        }
        return Tally(known: known, pending: pending)
    }

    /// Las listas elegidas, para decir de dónde salen («de «Terror de octubre»», «de 2 listas»).
    public var chosenSourceNames: [String] { sources.filter { sourceIDs.contains($0.id) }.map(\.name) }

    /// Cuántas candidatas aún no se pueden decidir con lo elegido (falta su género, año o calificación de Cinemeta).
    public func unknownCount() -> Int {
        let f = filters
        return candidatesPool.filter { verdict($0, f) == nil }.count
    }

    public func resolveUnknown() {
        let f = filters
        let unknown = candidatesPool.filter { verdict($0, f) == nil && details[$0.imdb]?.described != true }
        guard !unknown.isEmpty, resolving == nil else { return }
        resolving = Task { [weak self] in
            for start in stride(from: 0, to: unknown.count, by: Self.chunk) {
                guard !Task.isCancelled, let self else { return }
                await self.describe(Array(unknown[start..<min(start + Self.chunk, unknown.count)]))
            }
            self?.resolving = nil
        }
    }

    /// Nada cumple: qué quitar (o qué tiempo dar) y con cuántas quedarías; los dos que más abren.
    public func relaxations() -> [(relax: Relax, count: Int)] {
        var out: [(Relax, Int)] = []
        for g in genres { out.append((.genre(g), count { $0.genres.remove(g) })) }
        if mood != nil { out.append((.mood, count { $0.mood = nil })) }
        if kind != nil { out.append((.kind, count { $0.kind = nil })) }
        if !decades.isEmpty { out.append((.decades, count { $0.decades = [] })) }
        if minRating > 0 { out.append((.rating, count { $0.minRating = 0 })) }
        if minLetterboxd > 0 { out.append((.letterboxd, count { $0.minLetterboxd = 0 })) }
        if fame != .any { out.append((.fame, count { $0.fame = .any })) }
        if !awards.isEmpty { out.append((.awards, count { $0.awards = [] })) }
        if !sourceIDs.isEmpty { out.append((.lists, count(anySource: true))) }   // una lista sin nada: ofrecer salir de ella
        if timeChosen { for t in Time.allCases where t != time { out.append((.time(t), count(strictTime: true) { $0.time = t })) } }
        return Array(out.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(2))
    }

    public func relax(_ r: Relax) async {
        switch r {
        case .genre(let g): genres.remove(g)
        case .mood: mood = nil
        case .kind: kind = nil
        case .decades: decades = []
        case .rating: minRating = 0
        case .time(let t): setTime(t)
        case .lists: sourceIDs = []
        case .letterboxd: minLetterboxd = 0
        case .fame: fame = .any
        case .awards: awards = []
        }
        await apply()
    }

    /// «Limpiar» en «Más filtros»: géneros, época, qué tan conocida, premios, listas y lo visto (la calificación va aparte).
    public func clearMoreFilters() async {
        genres = []; decades = []; includeWatched = false; sourceIDs = []; fame = .any; awards = []
        await apply()
    }

    func prepare() async {
        dropUpcoming()
        shown = []
        exhausted = false
        if watched == nil, let trakt = services.trakt, trakt.linked {
            isLoading = true
            // Lo que ya viste, con tiempo máximo: si Trakt tarda, se decide sin eso (y se pide otra vez la próxima).
            let pending = watchedTask ?? Task { try? await trakt.watchedIDs() }
            let found = await withTaskGroup(of: Set<String>?.self) { group -> Set<String>? in
                group.addTask { await pending.value }
                group.addTask { _ = await Task.nap(nanoseconds: UInt64(Self.watchedWait * 1_000_000_000)); return nil }
                let first = await group.next() ?? nil
                group.cancelAll()
                return first
            }
            watched = found
        }
    }

    /// La siguiente que cabe. Lo que ya trae su género, duración, año y calificación se decide al momento; lo demás se le
    /// pregunta a Cinemeta, unas cuantas a la vez, con un tiempo máximo: si se acaba, la más cercana.
    ///
    /// Mientras busca, los tres de antes se quedan quietos (antes el nombre cambiaba con cada búsqueda y los carteles
    /// hasta el final); los nuevos llegan juntos, con sus datos y sus carteles.
    /// `waitForPosters`: solo al abrir los tres esperan sus carteles un momento; «Barajar» enseña los nuevos en cuanto se saben
    /// (F11, 13 nov 2026: sin un trío preparado tardaba ~2 s, la mitad esperando imágenes).
    public func next(waitForPosters: Bool = false) async {
        let key = filtersKey
        var found: [Suggestion] = []
        if let ready = upcoming.first, ready.key == key {
            upcoming.removeFirst()
            // Casi siempre ya está listo (se preparó mientras veías los de antes); si no, se espera solo a ese.
            isLoading = true
            let skipped = notToday()
            found = await ready.task.value.filter { !skipped.contains($0.imdb) }
        }
        if found.isEmpty {
            dropUpcoming()
            isLoading = true
            found = await trio(waitForPosters: true, briefly: waitForPosters)
        }
        // DL1 (25 nov 2026, «cuando te aparece un póster en la pantalla principal, tiene que aparecer cuando abras el feature»):
        // al abrir, el del frente de la tarjeta va primero y elegido.
        // Solo si aún cabe: «Hoy no», «No me interesa», ya vista o de otro tipo ya no regresa primero al reabrir (la tarjeta
        // de Explorar seguía con ese póster al frente; revisión del 28 nov 2026). Y cuenta como enseñada.
        if let lead {
            self.lead = nil
            let seen = includeWatched ? [] : (watched ?? [])
            if let s = pool.first(where: { $0.imdb == lead }), !notToday().contains(lead), !pendingDismissals.contains(lead),
               !seen.contains(lead), kind == nil || s.kind == kind,
               !timeChosen || Self.fits(s.runtime ?? details[lead]?.minutes, time) {   // RT-B: con el tiempo recordado, solo si cabe
                shown.insert(lead)
                found = [s] + found.filter { $0.imdb != lead }.prefix(max(0, found.count - 1))
            }
        }
        coalescing {   // los tres nuevos y la elegida en un solo aviso
            // Sin ninguna aún y con datos en camino (Letterboxd, la fama): «Buscando…», no «Nada con…»; al llegar se busca otra vez.
            let waiting = found.isEmpty && waitingOnData
            isLoading = waiting; starved = waiting   // ya se ven: «Barajar» responde otra vez (antes esperaba también la duración y la calificación)
            picks = found
            if let first = found.first { select(first) } else { pick = nil; exhausted = !waiting }
        }
        // La duración y la calificación llegan después, sin bloquear nada; los siguientes se preparan desde ya.
        fillUpcoming()
        enrichPicks(found)
    }

    /// La duración y la calificación de los tres que se ven, si faltan: llegan solas al renglón de datos.
    func enrichPicks(_ found: [Suggestion]) {
        enriching?.cancel()
        guard !stopped else { return }
        guard found.contains(where: { details[$0.imdb]?.described != true }) else { return }
        enriching = Task { [weak self] in
            await self?.describe(found)
            guard let self, !Task.isCancelled, let current = self.pick, found.contains(where: { $0.imdb == current.imdb }) else { return }
            self.select(current)
        }
    }

    /// Elige entre tres, con sus datos y sus carteles. `waitForPosters`: los de ahora esperan sus carteles un momento (si la
    /// red tarda, se enseñan igual); los que se preparan por adelantado los bajan completos, sin prisa.
    /// `briefly` en falso (Barajar sin trío preparado): los carteles bajan por su lado y los tres se enseñan ya.
    func trio(waitForPosters: Bool, briefly: Bool = true) async -> [Suggestion] {
        var found: [Suggestion] = []
        for n in 0..<Self.trio {
            guard !Task.isCancelled, let p = await search(slot: n), !found.contains(where: { $0.imdb == p.imdb }) else { break }
            found.append(p)
        }
        guard !Task.isCancelled, let warm = warmPosters else { return found }
        let posters = found.compactMap(\.poster)
        if !waitForPosters { await warm(posters); return found }
        if !briefly { Task { await warm(posters) }; return found }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await warm(posters) }
            group.addTask { _ = await Task.nap(nanoseconds: UInt64(Self.posterWait * 1_000_000_000)) }
            await group.next()
            group.cancelAll()
        }
        return found
    }

    /// Tocar uno de los tres carteles: esa es la propuesta.
    public func select(_ s: Suggestion) {
        coalescing {   // tres campos, un solo aviso
            pick = s
            minutes = s.runtime ?? details[s.imdb]?.minutes
            imdbRating = details[s.imdb]?.rating
        }
    }

    /// La siguiente candidata que cabe (y la marca como enseñada); nil: no hay ninguna.
    func search(retried: Bool = false, slot: Int = 0) async -> Suggestion? {
        let started = services.now()
        let skipped = notToday()
        let seen = includeWatched ? [] : (watched ?? [])
        func available() -> [Suggestion] {
            (order.isEmpty ? candidatesPool : order).filter {
                !shown.contains($0.imdb) && !skipped.contains($0.imdb) && !seen.contains($0.imdb) && (kind == nil || $0.kind == kind)
            }
        }
        var candidates = available()
        // Ya se enseñó todo lo que cabe: se da otra vuelta (antes se quedaba en «No encontré» sin botones).
        if candidates.isEmpty, !shown.isEmpty { shown = []; candidates = available() }
        let f = filters
        func verdict(_ s: Suggestion) -> (matches: Bool, fits: Bool)? { self.verdict(s, f) }
        func take(_ s: Suggestion) -> Suggestion {
            shown.insert(s.imdb)
            return s
        }
        // Las plataformas van DESPUÉS del tiempo (FR-5 A, 7 dic 2026; `Motor.decidePick`, `decide.pick` de la TV): de lo que
        // ya se sabe que cumple y cabe, la siguiente de `platformsFirst`, empezando en el lugar de esta vuelta (`slot`).
        func next(_ pool: [Suggestion]) -> Suggestion? {
            var fitting = pool.filter { verdict($0).map { $0.matches && $0.fits } == true }
            // LG-A (7 dic 2026, como la TV): con «Sin prisa», de lo más largo a lo más corto, antes de las plataformas.
            if f.time == .long { fitting = Motor.longestFirst(fitting, minutes: { $0.runtime ?? self.details[$0.imdb]?.minutes }) }
            return Motor.platformsFirst(fitting, away: away, from: slot).first
        }
        // 1) Lo que ya se sabe, sin red.
        if let s = next(candidates) { return take(s) }
        // 2) Lo demás, de 12 en 12, mientras haya tiempo.
        let unknown = candidates.filter { verdict($0) == nil }
        for chunk in stride(from: 0, to: unknown.count, by: Self.chunk).map({ Array(unknown[$0..<min($0 + Self.chunk, unknown.count)]) }) {
            if Task.isCancelled || services.now().timeIntervalSince(started) > Self.budget { break }
            await describe(chunk)
            if let s = next(candidates) { return take(s) }
        }
        // La más cercana (aunque dure más de lo que tienes), solo si el tiempo no lo elegiste tú: si dijiste «30 min», no se
        // propone una de dos horas. Lo que no cabe también baja lo de fuera y luego va de la más corta a la más larga
        // (`Motor.closestFirst`). Solo esa cuenta como enseñada, no todas las revisadas.
        if !timeChosen {
            let near = candidates.filter { verdict($0).map { $0.matches && !$0.fits } == true }
            if let closest = Motor.closestFirst(near, minutes: { $0.runtime ?? self.details[$0.imdb]?.minutes }, away: away).first {
                return take(closest)
            }
        }
        // Con un filtro, las que cumplen ya salieron todas: otra vuelta desde el principio (una vez), no «No encontré».
        if !retried, !shown.isEmpty { shown = []; return await search(retried: true, slot: slot) }
        return nil
    }

    /// ¿Cumple? (nil: falta preguntarle a Cinemeta o a TMDB). `fits`: cabe en el tiempo.
    func verdict(_ s: Suggestion, _ f: Filters) -> (matches: Bool, fits: Bool)? {
        let d = details[s.imdb]
        let genreList = s.genres.isEmpty ? (d?.described == true ? d?.genres : nil) : s.genres
        if (!f.genres.isEmpty || f.mood != nil) && genreList == nil { return nil }
        let year = s.year ?? d?.year
        if !f.decades.isEmpty && year == nil && d?.described != true { return nil }
        var ok = true
        if !f.genres.isEmpty { ok = Self.matches(genreList ?? [], picked: f.genres) }
        else if let mood = f.mood { ok = Self.matches(genreList ?? [], mood) }
        if ok, !f.decades.isEmpty { ok = year.map { Self.inDecades($0, f.decades) } ?? false }
        if ok, !f.awards.isEmpty { ok = f.awards.contains { Self.awardWinners[$0]?.contains(s.imdb) == true } }
        if ok, f.minLetterboxd > 0, f.kind != "series" {
            // Letterboxd califica películas: las series no salen (con «Series» no cuenta, arriba).
            guard s.kind == "movie" else { return (false, Self.fits(s.runtime ?? d?.minutes, f.time)) }
            guard d?.letterboxdChecked == true else { return nil }
            ok = (d?.letterboxd ?? 0) >= f.minLetterboxd
        }
        if ok, f.fame != .any {
            guard services.tmdb.configured else { return (false, Self.fits(s.runtime ?? d?.minutes, f.time)) }
            guard d?.statsChecked == true else { return nil }
            ok = f.fame.matches(average: d?.tmdbAverage ?? 0, votes: d?.tmdbVotes ?? 0, series: s.kind != "movie")
        }
        if ok, f.minRating > 0 {
            // Basta con que una de las elegidas llegue; si ninguna se sabe y falta preguntar, aún no se decide.
            var known: [Double] = []
            var pending = false
            for source in f.ratingSources {
                switch source {
                case .imdb: if let r = d?.rating { known.append(r) } else if d?.described != true { pending = true }
                case .trakt: if let r = s.traktRating { known.append(r) }
                case .tmdb: if let r = d?.tmdbRating { known.append(r) } else if d?.tmdbChecked != true && services.tmdb.configured { pending = true }
                }
            }
            if known.contains(where: { $0 >= f.minRating }) { ok = true }
            else if pending { return nil }
            else { ok = false }
        }
        return (ok, Self.fits(s.runtime ?? d?.minutes, f.time))
    }

    static let chunk = 12

    static let watchedWait: Double = 1.5

    /// Lo más que se busca antes de proponer la más cercana (segundos).
    static let budget: TimeInterval = 6

    /// Lo más que se espera a los carteles antes de enseñar los tres (segundos).
    static let posterWait: Double = 1.2

    /// Volver a las preguntas.
    public func reset() async { pick = nil; exhausted = false; dropUpcoming() }

    /// Al cerrar la hoja: lo que se preparaba en segundo plano ya no hace falta.
    public func stop() {
        stopped = true
        dropUpcoming(); enriching?.cancel(); describingAll?.cancel(); describingAll = nil; ratingTMDB?.cancel(); ratingTMDB = nil
        statsTMDB?.cancel(); statsTMDB = nil; ratingLetterboxd?.cancel(); ratingLetterboxd = nil
        resolving?.cancel(); resolving = nil
        Task { await commitDismissals() }   // lo que dijiste «No me interesa» ya no se deshace: ahora sí a la TV
    }

    /// «No me interesa» (lo mismo que en Para ti): ya no se sugiere en ningún lado y se cambia por otra. Se puede deshacer
    /// (`undoRemoval`): a la TV se le avisa hasta que ya no se puede (al quitar otra o al cerrar la hoja; F5, 13 nov 2026).
    public func notInterested() async {
        guard !removing else { return }
        guard let pick else { return await next() }
        removing = true
        defer { removing = false }
        await commitDismissals()
        await services.forYou.dismiss(pick.imdb)
        pendingDismissals.append(pick.imdb)
        await remove(pick, dismissed: true)
    }

    /// «Hoy no»: no vuelve a salir en 24 horas; y otra. También se puede deshacer.
    public func skipToday() async {
        guard !removing else { return }
        guard let pick else { return await next() }
        removing = true
        defer { removing = false }
        await commitDismissals()
        await remove(pick, dismissed: false)
    }

    /// Aparta la elegida (hoy no) y solo esa se cambia por otra; las otras dos se quedan. Recuerda cómo deshacerlo.
    func remove(_ current: Suggestion, dismissed: Bool) async {
        isLoading = true
        defer { isLoading = false }
        var skipped = notTodayRaw()
        skipped[current.imdb] = services.now().timeIntervalSince1970
        services.kv.set(Self.skipKey, data: try? JSONEncoder().encode(skipped))
        let index = picks.firstIndex { $0.imdb == current.imdb } ?? 0
        let others = picks.filter { $0.imdb != current.imdb }
        dropUpcoming()   // los preparados ya no cuentan (se piden otros abajo, sin esperar a los viejos)
        var replacement: String?
        if let fresh = await search(slot: index), !others.contains(where: { $0.imdb == fresh.imdb }) {
            await describe([fresh])
            if let warm = warmPosters {
                // El cartel nuevo tiene ~3 s; si la red tarda más, la carta entra igual y el cartel llega después.
                let posters = [fresh.poster].compactMap { $0 }
                await waitAtMost(nanoseconds: Self.removeWarmCap) { await warm(posters) }
            }
            picks = picks.map { $0.imdb == current.imdb ? fresh : $0 }
            replacement = fresh.imdb
            select(fresh)
        } else {
            picks = others
            if let first = others.first { select(first) } else { pick = nil; exhausted = true }
        }
        lastRemoval = Removal(suggestion: current, dismissed: dismissed, index: index, replacement: replacement)
        fillUpcoming()
    }

    static let removeWarmCap: UInt64 = 3_000_000_000

    func notTodayRaw() -> [String: Double] {
        services.kv.data(Self.skipKey).flatMap { try? JSONDecoder().decode([String: Double].self, from: $0) } ?? [:]
    }

    func notToday() -> Set<String> {
        let now = services.now().timeIntervalSince1970
        return Set(notTodayRaw().filter { now - $0.value < 24 * 3600 }.keys)
    }

    func describe(_ items: [Suggestion]) async {
        let cinemeta = services.cinemeta
        let missing = items.filter { details[$0.imdb]?.described != true }
        guard !missing.isEmpty else { return }
        let found = await withTaskGroup(of: (String, [String], Int?, Double?, Int?).self) { group in
            for s in missing {
                group.addTask {
                    guard let meta = try? await cinemeta.meta(kind: s.kind, id: s.imdb) else { return (s.imdb, [], nil, nil, nil) }
                    let minutes = CinemetaParsing.episodeMinutes(meta: meta, kind: s.kind)   // una serie: por episodio, nunca toda
                    let rating = (meta["imdbRating"]?.string).flatMap(Double.init) ?? meta["imdbRating"]?.doubleValue
                    let year = (meta["year"]?.string).flatMap { Int($0.prefix(4)) } ?? meta["year"]?.intValue
                    return (s.imdb, (meta["genres"]?.array ?? meta["genre"]?.array ?? []).compactMap(\.string), minutes, rating, year)
                }
            }
            var out: [(String, [String], Int?, Double?, Int?)] = []
            for await r in group { out.append(r) }
            return out
        }
        var learned = false
        for (id, genres, minutes, rating, year) in found {
            // Lo de TMDB y Letterboxd que ya estaba se queda (antes se perdía o, peor, tapaba a Cinemeta).
            var d = details[id] ?? Detail(genres: [], minutes: nil, rating: nil, year: nil)
            d.genres = genres; d.minutes = minutes; d.rating = rating; d.year = year; d.cinemeta = true
            details[id] = d
            learned = learned || !genres.isEmpty || minutes != nil || rating != nil || year != nil
        }
        // Un solo aviso por tanda (no uno por título): los conteos («34 opciones», «6+ · 12») suben solos, sin tormenta de
        // repintado. Aunque nada traiga datos se avisa: lo que estaba «por saber» ya se sabe y su baldosa deja de esperar.
        if learned { saveDetails() }
        if !found.isEmpty { changed() }
    }

    /// Se guardan solo los que trajeron algo (un fallo de red se vuelve a preguntar la próxima vez), hasta un tope.
    func saveDetails() {
        var keep = details.filter { $0.value.described && ($0.value.cinemeta != true || !$0.value.genres.isEmpty || $0.value.minutes != nil || $0.value.rating != nil || $0.value.year != nil) }
        if keep.count > Self.detailsLimit { keep = Dictionary(uniqueKeysWithValues: keep.prefix(Self.detailsLimit).map { ($0.key, $0.value) }) }
        services.kv.set(Self.detailsKey, data: try? JSONEncoder().encode(keep))
    }
}
