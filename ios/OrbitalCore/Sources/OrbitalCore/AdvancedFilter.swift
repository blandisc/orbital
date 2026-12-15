import Foundation

/// El filtro avanzado de Buscar (docs/producto/muvy-busqueda-premios/filtro-a.md): el formato arriba, seis principales
/// (género, época, tiempo, calificación, qué tan conocida y dónde verla) y, en «Ver más», origen, premios y estudios. Todo
/// se traduce a búsquedas de TMDB (/discover) por tipo, salvo los premios, que salen de los ganadores que trae la app; sin
/// conteos en vivo: los resultados salen al tocar «Ver resultados».
public struct AdvancedFilter: Sendable, Equatable, Hashable, Codable {
    public enum Format: String, Sendable, CaseIterable, Codable { case all, movie, series }
    /// En qué orden salen. Ordenar nunca cambia cuántos salen (Fer, 13 dic 2026): solo el orden.
    public enum Sort: String, Sendable, CaseIterable, Codable { case popular, rating, votes, newest, oldest, letterboxd }
    /// Solo con «Series»: en emisión o terminadas.
    public enum SeriesStatus: String, Sendable, CaseIterable, Codable { case any, airing, ended }
    /// El tiempo que tienes: corta, normal o larga (en series, lo que dura un capítulo), o que acabe antes de una hora.
    public enum Length: String, Sendable, CaseIterable, Codable { case any, short, regular, long, before }
    /// «Qué tan conocida»: el cuadro fama × calificación.
    public enum Fame: String, Sendable, CaseIterable, Codable { case any, gems, classics, niche, blockbusters }
    /// BA-G (Fer, 14 dic 2026): con varios géneros, salen las que los tienen todos (Y, `with_genres` con «,») o las que tienen
    /// cualquiera de ellos (O, con «|»). Como en la TV.
    public enum GenreMatch: String, Sendable, CaseIterable, Codable { case all, any }
    /// Con los dos puntajes puestos: que pase en los dos o en cualquiera (Fer, 15 dic 2026: «que tenga un puntaje arriba de
    /// esto en los dos servicios o en cualquiera de los dos»).
    public enum RatingMatch: String, Sendable, CaseIterable, Codable { case all, any }

    public var format: Format = .all
    public var seriesStatus: SeriesStatus = .any
    /// Slugs de `Tmdb.filterGenres`: los que quieres (todos o cualquiera, según `genreMatch`) y los que no.
    public var genres: Set<String> = [] { didSet { genreOrder = Self.ordered(genres, after: genreOrder) } }
    /// GO-B (Fer, 14 dic 2026): los géneros en el orden en que los marcaste, como la TV («Terror y Comedia» si marcaste Terror
    /// primero). Lo sigue `genres` solo; la búsqueda no lo usa (TMDB no distingue el orden), el resumen y los cuadritos sí.
    public private(set) var genreOrder: [String] = []
    public var genreMatch: GenreMatch = .all
    public var excluded: Set<String> = [] { didSet { excludedOrder = Self.ordered(excluded, after: excludedOrder) } }
    /// Los «No quiero», también en el orden en que los marcaste (GO-B).
    public private(set) var excludedOrder: [String] = []
    /// Años de estreno, inclusivos (nil: cualquiera).
    public var years: ClosedRange<Int>?
    public var length: Length = .any
    /// Con «Que acabe antes de las…»: la hora, 0–24 (23.5 son las 11:30 pm).
    public var endsBy: Double = 23.5
    /// El minuto del día de ahora (lo pone el cajón al elegir la hora): con él se calcula cuánto cabe.
    public var nowMinute = AdvancedFilter.minuteOfDay(Date())
    /// «Repartido por décadas»: una de cada década del rango, para no caer siempre en lo reciente.
    public var spread = false
    /// Calificación mínima, 0–10 (la de TMDB; nil: cualquiera).
    public var minRating: Double?
    /// Calificación mínima en Letterboxd, 0.5–5 (nil: cualquiera). Letterboxd es de películas: con ella solo salen películas.
    public var minLetterboxd: Double?
    public var ratingMatch: RatingMatch = .all
    public var fame: Fame = .any
    /// Países de origen (ISO 3166, «MX») y estudios (ids de TMDB).
    public var countries: Set<String> = []
    public var studios: Set<Int> = []
    /// Premios (ids de `Awards.all`: oscar, palm, globe, bafta, ariel, emmy): los resultados son sus ganadores.
    public var awards: Set<String> = []
    /// Dónde verla: plataformas de TMDB (ids de proveedor) en tu país (`region`); vacío: en cualquiera.
    public var providers: Set<Int> = []
    public var region = "MX"
    /// Lo que ya viste (de Trakt) no sale; encendido de entrada.
    public var hideWatched = true
    public var sort: Sort = .popular
    /// Hoy, «2026-10-30»: «Más nuevas» no trae lo que aún no se estrena.
    public var today = AdvancedFilter.day(Date())
    /// El año de hoy: con «desde este año» el piso de votos baja (lo recién estrenado aún tiene pocos).
    public var currentYear = Calendar.current.component(.year, from: Date())

    public init() {}

    /// Las épocas rápidas de la regla.
    public static let firstYear = 1950
    public static let classics = 1900...1989
    public var releases: ClosedRange<Int> { (currentYear - 1)...currentYear }

    /// El filtro sin la hora de ahora (la hora cambia sola; la búsqueda no).
    public var withoutClock: AdvancedFilter { var f = self; f.nowMinute = 0; return f }

    public static func minuteOfDay(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// Los minutos que faltan para `endsBy` desde `nowMinute` (si la hora ya pasó, es la de mañana).
    public var minutesLeft: Int {
        let end = Int((endsBy * 60).rounded())
        let left = (end - nowMinute + 24 * 60) % (24 * 60)
        return left == 0 ? 24 * 60 : left
    }

    static func day(_ date: Date) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// Los géneros marcados, en el orden en que se marcaron (`genreOrder`).
    public var chosenGenres: [TmdbGenre] { Self.catalog(genreOrder) }
    /// Los «No quiero», en el orden en que se marcaron.
    public var chosenExcluded: [TmdbGenre] { Self.catalog(excludedOrder) }
    static func catalog(_ slugs: [String]) -> [TmdbGenre] { slugs.compactMap { slug in Tmdb.filterGenres.first { $0.slug == slug } } }
    /// El mismo filtro con los géneros en el orden del catálogo: para lo que no depende del orden (la cuenta, la búsqueda).
    /// Desmarcar y volver a marcar un género no vuelve a pedir nada.
    public var withCatalogOrder: AdvancedFilter {
        var f = self; f.genreOrder = Self.ordered(genres, after: []); f.excludedOrder = Self.ordered(excluded, after: []); return f
    }

    /// El orden de `set`: primero lo que ya estaba en `prior` (en su orden) y luego lo nuevo, en el orden del catálogo (lo de
    /// fuera del catálogo, al final y por nombre).
    static func ordered(_ set: Set<String>, after prior: [String]) -> [String] {
        let kept = prior.filter(set.contains)
        let fresh = set.subtracting(kept)
        let catalog = Tmdb.filterGenres.map(\.slug)
        return kept + catalog.filter(fresh.contains) + fresh.subtracting(catalog).sorted()
    }

    /// Los géneros elegidos que TMDB no tiene para series (Terror, Romance, Suspenso, Aventura): solo filtran películas. En el
    /// orden en que los marcaste: el aviso dice lo mismo que el encabezado.
    public var moviesOnlyGenres: [TmdbGenre] { chosenGenres.filter { $0.tv == nil } }

    /// Los géneros apagan las series: con «Todos», si alguno no existe en series (ninguna serie los tiene todos); con
    /// «Cualquiera», solo si ninguno existe (las series se piden con los que sí existen). BA-G, como en la TV.
    public var genresRuleOutSeries: Bool {
        let only = moviesOnlyGenres
        guard !only.isEmpty else { return false }
        switch genreMatch {
        case .all: return true
        case .any: return chosenGenres.allSatisfy { $0.tv == nil }
        }
    }

    /// En series, el género que quitaste y el que pediste son uno solo en TMDB (Acción y Aventura, Ciencia ficción y
    /// Fantasía): quitarlo no se puede sin quitar lo que pediste, y el cajón lo dice (revisión del 14 dic 2026).
    public var seriesPairs: [(wanted: String, unwanted: String)] {
        guard format != .movie else { return [] }
        let chosen = chosenGenres
        return chosenExcluded.compactMap { out in
            chosen.first { $0.tv != nil && $0.tv == out.tv }.map { ($0.title, out.title) }
        }
    }
    /// En series, con Familia o Animación entra también lo infantil (que de entrada se quita).
    public var seriesKidsBack: Bool { format != .movie && (genres.contains("familia") || genres.contains("animacion")) }

    /// Cuántos filtros están puestos (el «Ver resultados · 3» y el punto en la puerta).
    public var activeCount: Int {
        [format != .all, seriesStatus != .any && format == .series, !genres.isEmpty || !excluded.isEmpty, years != nil || spread,
         length != .any, minRating != nil || activeLetterboxd != nil, fame != .any, !countries.isEmpty, !studios.isEmpty, !providers.isEmpty, !awards.isEmpty].filter { $0 }.count
    }
    public var isEmpty: Bool { activeCount == 0 }

    /// Qué tipos se buscan: los dos, o solo uno. «Taquilleras» son de películas.
    public var kinds: [String] {
        // Los géneros se piden todos a la vez: si alguno no existe en series (Terror, Romance…), ninguna serie los tiene todos
        // y no se buscan series. Antes bastaba uno de series para encenderlas y «Terror + Comedia» pasaba de 3 668 a 13 828
        // (Fer, 13 dic 2026: «pones un filtro más, querían ser menos resultados y te dan más»).
        // Con «Cualquiera» (BA-G) basta un género de series para buscarlas: se piden solo con los que existen ahí.
        let onlyMovieGenres = genresRuleOutSeries
        // «Que acabe antes de las…» con menos de una hora: no cabe ninguna película (antes se pedían películas de 60 minutos
        // o más y de 40 o menos a la vez, y salía «Nada con esos filtros» sin decir por qué).
        // Solo el mínimo de Letterboxd deja solo películas (Letterboxd no califica series); su orden no (ordenar no quita nada).
        // Con «Cualquiera» (los dos puestos) una serie entra por el puntaje del público.
        let onlyMovies = activeLetterboxd != nil && !ratingEither
        if noMovieFits { return format == .movie || onlyMovies || fame == .blockbusters || onlyMovieGenres ? [] : ["series"] }
        if onlyMovies { return ["movie"] }
        switch format {
        case .movie: return ["movie"]
        case .series: return onlyMovieGenres ? [] : ["series"]
        case .all:
            // Taquilleras son películas.
            return fame == .blockbusters || onlyMovieGenres ? ["movie"] : ["movie", "series"]
        }
    }

    /// C7 con cero (BA-G, como la TV `rescueTries`): las salidas que se prueban, en orden. Con varios géneros en «Todos», pasar a
    /// «Cualquiera»; quitar cada género por separado; y quitar cada uno de los demás filtros puestos. Se prueban las primeras
    /// `rescueLimit` y se ofrece la que devuelve más.
    public struct Rescue: Equatable, Sendable {
        public enum Way: Equatable, Sendable {
            case anyGenre
            case dropGenre(String)
            /// Un filtro del cajón, por su nombre (`FilterPage` en la app: era, length, rating, fame, where, origin, awards, studio).
            case drop(String)
        }
        public let way: Way
        public let filter: AdvancedFilter
        /// Cuántos salen con esta salida (contado con TMDB): topado, se dice «más de 20,000».
        public var count = FilterCount()
        /// Es un máximo: después se quitan las que no llegan a Letterboxd, las series que no caben o lo que ya viste («hasta»).
        public var upTo = false
        public var total: Int { count.total }
        /// La misma salida sobre `current` cuando solo cambió el orden de los resultados o de los géneros: se queda con los
        /// de ahora (tocarla no regresa a los de antes).
        public func keeping(_ current: AdvancedFilter) -> Rescue {
            var f = filter
            f.sort = current.sort
            f.nowMinute = current.nowMinute; f.today = current.today; f.currentYear = current.currentYear   // el reloj de ahora
            f.genreOrder = AdvancedFilter.ordered(f.genres, after: current.genreOrder)
            f.excludedOrder = AdvancedFilter.ordered(f.excluded, after: current.excludedOrder)
            return Rescue(way: way, filter: f, count: count, upTo: upTo)
        }
    }
    public static let rescueLimit = 5
    public var rescueTries: [Rescue] {
        var tries: [Rescue] = []
        func add(_ way: Rescue.Way, _ change: (inout AdvancedFilter) -> Void) { var f = self; change(&f); tries.append(Rescue(way: way, filter: f)) }
        if genres.count > 1, genreMatch == .all { add(.anyGenre) { $0.genreMatch = .any } }
        // Con «Cualquiera», quitar un género nunca da más (cada uno suma): no se gastan lugares en eso.
        if genreMatch == .all || genres.count < 2 {
            for g in chosenGenres { add(.dropGenre(g.slug)) { $0.genres.remove(g.slug) } }   // GO-B: en el orden en que los marcaste, como la TV
        }
        if years != nil || spread { add(.drop("era")) { $0.years = nil; $0.spread = false } }
        if length != .any { add(.drop("length")) { $0.length = .any } }
        if minRating != nil || activeLetterboxd != nil { add(.drop("rating")) { $0.minRating = nil; $0.minLetterboxd = nil } }
        if fame != .any { add(.drop("fame")) { $0.fame = .any } }
        if !providers.isEmpty { add(.drop("where")) { $0.providers = [] } }
        if !countries.isEmpty { add(.drop("origin")) { $0.countries = [] } }
        if !studios.isEmpty { add(.drop("studio")) { $0.studios = [] } }
        return Array(tries.prefix(Self.rescueLimit))
    }

    /// Con «Que acabe antes de las…», ya no cabe ninguna película (falta menos de una hora).
    public var noMovieFits: Bool { length == .before && minutesLeft < Self.featureMinutes }

    /// Por qué no se busca nada (los resultados lo dicen en vez de «Nada con esos filtros»).
    public enum Nothing: Equatable, Sendable {
        /// «Series» con géneros que TMDB no tiene en series (Terror, Romance…).
        case seriesGenres([String])
        /// No cabe ninguna película antes de esa hora.
        case noMovieFits
    }
    public var nothing: Nothing? {
        guard kinds.isEmpty, awards.isEmpty else { return nil }
        if noMovieFits { return .noMovieFits }
        let titles = moviesOnlyGenres.map(\.title)
        return titles.isEmpty ? nil : .seriesGenres(titles)
    }

    /// Los minutos de cada largo (en series se mide el capítulo).
    func runtime(series: Bool) -> (min: Int?, max: Int?) {
        if length == .before { return (series ? nil : Self.featureMinutes, max(minutesLeft, 20)) }
        return Self.runtime(length, series: series)
    }

    /// ¿Cabe en el tiempo que elegiste? Solo se revisa en series (con la duración del capítulo de su ficha): en películas
    /// ya lo filtró TMDB. Sin duración conocida, sí (no se tira por falta de dato).
    public func fits(kind: String, runtime minutes: Int?) -> Bool {
        guard kind == "series", length != .any, let minutes else { return true }
        let range = runtime(series: true)
        return (range.min.map { minutes >= $0 } ?? true) && (range.max.map { minutes <= $0 } ?? true)
    }

    /// Se ordena o se filtra por Letterboxd: cada resultado se pregunta ahí (de pocos en pocos) antes de enseñarse. Con
    /// «Series» no cuenta (Letterboxd solo califica películas): antes «Series» con Letterboxd no buscaba nada y salía
    /// «Nada con esos filtros» aunque hubiera cientos (Fernando, 1 nov 2026). Ahí manda la calificación de TMDB y
    /// «Mejor calificadas en Letterboxd» ordena como «Mejor calificadas».
    public var usesLetterboxd: Bool { activeLetterboxd != nil || letterboxdSort }
    /// «Mejor calificadas en Letterboxd» solo ordena cuando todo lo que sale son películas; con series también, ordena como
    /// «Mejor calificadas» (antes dejaba solo películas y el número bajaba al ordenar, 13 dic 2026).
    public var letterboxdSort: Bool { sort == .letterboxd && kinds == ["movie"] }
    /// Los órdenes que se ofrecen con este filtro (el de Letterboxd, solo si todo son películas).
    public var sorts: [Sort] { Sort.allCases.filter { $0 != .letterboxd || kinds == ["movie"] } }
    /// El mínimo de Letterboxd que de verdad filtra: con «Series» no cuenta (Letterboxd no califica series), así que ni se
    /// enseña puesto ni suma al «Filtros · N». Una sola fuente para el mosaico, el resumen y la cuenta.
    public var activeLetterboxd: Double? { format == .series ? nil : minLetterboxd }
    /// Los dos puntajes puestos y basta uno (`ratingMatch`).
    public var ratingEither: Bool { ratingMatch == .any && minRating != nil && activeLetterboxd != nil }
    /// Si un resultado pasa los puntajes que se revisan después de pedirlo (Letterboxd; con «Cualquiera», también el del público).
    public func passesRatings(_ s: Suggestion) -> Bool {
        guard let lb = activeLetterboxd else { return true }
        let byLetterboxd = (s.letterboxdRating ?? 0) >= lb
        guard ratingEither, let t = minRating else { return byLetterboxd }
        return byLetterboxd || (s.tmdbRating ?? 0) >= t
    }

    /// Lo menos que dura una película (sin esto «Corta» traía cortometrajes de 5 minutos).
    static let featureMinutes = 60

    static func runtime(_ length: Length, series: Bool) -> (min: Int?, max: Int?) {
        switch (length, series) {
        case (.before, _): return (nil, nil)
        case (.any, _): return (nil, nil)
        case (.short, false): return (featureMinutes, 95)
        case (.regular, false): return (96, 130)
        case (.long, false): return (131, nil)
        case (.short, true): return (nil, 30)
        case (.regular, true): return (30, 50)
        case (.long, true): return (50, nil)
        }
    }

    /// Las décadas de «Repartido por décadas»: las del rango (o de 1950 a hoy), cada una recortada al rango.
    public var decades: [ClosedRange<Int>] {
        // Con años elegidos se empieza en el primero aunque sea antes de 1950 (antes «Clásicos», 1900–1989, se brincaba lo
        // de antes de 1950); sin años, de 1950 a hoy.
        let range = years ?? Self.firstYear...currentYear
        let lo = range.lowerBound, hi = range.upperBound
        guard lo <= hi else { return [range] }
        return stride(from: lo / 10 * 10, through: hi, by: 10).map { max($0, lo)...min($0 + 9, hi) }
    }

    /// Lo que TMDB llama series pero no lo son para ver aquí: noticieros, realities, telenovelas diarias y programas de
    /// entrevistas (y lo infantil, salvo que pidas Familia o Animación). Antes llenaban «Series» de relleno.
    static let tvFiller = [10763, 10764, 10766, 10767], tvKids = 10762
}

extension AdvancedFilter {
    private enum Keys: String, CodingKey {
        case format, seriesStatus, genres, genreOrder, genreMatch, excluded, excludedOrder, years, length, endsBy, spread, minRating, minLetterboxd, ratingMatch, fame, countries, studios, awards,
             providers, region, hideWatched, sort
    }

    /// Lo guardado de una versión anterior (sin los campos nuevos) se lee igual: lo que falta queda de entrada.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        self.init()
        format = try c.decodeIfPresent(Format.self, forKey: .format) ?? format
        seriesStatus = try c.decodeIfPresent(SeriesStatus.self, forKey: .seriesStatus) ?? seriesStatus
        genres = try c.decodeIfPresent(Set<String>.self, forKey: .genres) ?? genres
        // GO-B: lo guardado antes no trae el orden; queda el del catálogo (lo que se decía hasta hoy).
        genreOrder = Self.ordered(genres, after: c.saved([String].self, .genreOrder) ?? [])
        genreMatch = c.saved(GenreMatch.self, .genreMatch) ?? genreMatch
        excluded = try c.decodeIfPresent(Set<String>.self, forKey: .excluded) ?? excluded
        excludedOrder = Self.ordered(excluded, after: c.saved([String].self, .excludedOrder) ?? [])
        years = try c.decodeIfPresent(ClosedRange<Int>.self, forKey: .years)
        length = c.saved(Length.self, .length) ?? length
        endsBy = try c.decodeIfPresent(Double.self, forKey: .endsBy) ?? endsBy
        spread = try c.decodeIfPresent(Bool.self, forKey: .spread) ?? spread
        minRating = try c.decodeIfPresent(Double.self, forKey: .minRating)
        minLetterboxd = try c.decodeIfPresent(Double.self, forKey: .minLetterboxd)
        ratingMatch = c.saved(RatingMatch.self, .ratingMatch) ?? ratingMatch
        fame = c.saved(Fame.self, .fame) ?? fame
        countries = try c.decodeIfPresent(Set<String>.self, forKey: .countries) ?? countries
        studios = try c.decodeIfPresent(Set<Int>.self, forKey: .studios) ?? studios
        awards = try c.decodeIfPresent(Set<String>.self, forKey: .awards) ?? awards
        providers = try c.decodeIfPresent(Set<Int>.self, forKey: .providers) ?? providers
        region = try c.decodeIfPresent(String.self, forKey: .region) ?? region
        hideWatched = try c.decodeIfPresent(Bool.self, forKey: .hideWatched) ?? hideWatched
        sort = c.saved(Sort.self, .sort) ?? sort
    }

    /// El día, el año y la hora de ahora no se guardan: al leerlo valen los de hoy.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(format, forKey: .format); try c.encode(seriesStatus, forKey: .seriesStatus)
        try c.encode(genres, forKey: .genres); try c.encode(genreOrder, forKey: .genreOrder); try c.encode(genreMatch, forKey: .genreMatch); try c.encode(excluded, forKey: .excluded); try c.encode(excludedOrder, forKey: .excludedOrder); try c.encodeIfPresent(years, forKey: .years)
        try c.encode(length, forKey: .length); try c.encode(endsBy, forKey: .endsBy); try c.encode(spread, forKey: .spread)
        try c.encodeIfPresent(minRating, forKey: .minRating); try c.encodeIfPresent(minLetterboxd, forKey: .minLetterboxd); try c.encode(ratingMatch, forKey: .ratingMatch); try c.encode(fame, forKey: .fame)
        try c.encode(countries, forKey: .countries); try c.encode(studios, forKey: .studios); try c.encode(awards, forKey: .awards)
        try c.encode(providers, forKey: .providers); try c.encode(region, forKey: .region)
        try c.encode(hideWatched, forKey: .hideWatched); try c.encode(sort, forKey: .sort)
    }

    /// Los ganadores de los premios elegidos que cumplen el formato, la época y lo que ya viste (los demás filtros no
    /// aplican: los premios no traen género ni calificación). Del premio más reciente al más viejo; con «Más nuevas», por
    /// año de estreno (y con «Más viejas», al revés).
    public func awardWinners(_ all: [AwardCollection] = Awards.all, hiding watched: Set<String> = []) -> [Suggestion] {
        var seen = Set<String>()
        var picked: [(kind: String, winner: AwardCollection.Winner)] = []
        for award in all where awards.contains(award.id) {
            if format == .movie, award.kind != "movie" { continue }
            if format == .series, award.kind == "movie" { continue }
            for w in award.winners {
                if let years, !years.contains(w.year) { continue }
                if hideWatched, watched.contains(w.imdb) { continue }
                picked.append((award.kind, w))
            }
        }
        switch sort {
        case .newest: picked.sort { $0.winner.year > $1.winner.year }
        case .oldest: picked.sort { $0.winner.year < $1.winner.year }
        default: picked.sort { $0.winner.awardYear > $1.winner.awardYear }
        }
        let winners = picked.filter { seen.insert($0.winner.imdb).inserted }
        return winners.map { kind, w in Suggestion(art: w.imdb, kind: kind, title: w.title, year: w.year, reason: .console(String(w.awardYear))) }
    }
}

/// Cuántos títulos encontró el filtro avanzado, películas y series por separado («1 240 títulos · 860 películas · 380
/// series»). Es lo que dice TMDB antes de quitar lo que ya viste (y lo que no cabe en tu tiempo o tus estrellas).
public struct FilterCount: Sendable, Equatable, Codable {
    public var movies = 0, series = 0
    public var total: Int { movies + series }
    /// TMDB no cuenta más allá de 20 001 por tipo: con eso, el número de verdad no se sabe y se dice «Más de 20 000» (antes
    /// «Todo» sin filtros decía 26 215, una suma inventada).
    public static let cap = 20_000
    public var capped: Bool { movies > Self.cap || series > Self.cap }
    public init(movies: Int = 0, series: Int = 0) { self.movies = movies; self.series = series }
    /// Los resultados ya hechos (premios): cuántas películas y cuántas series.
    public init(_ items: [Suggestion]) {
        self.init(movies: items.filter { $0.kind == "movie" }.count, series: items.filter { $0.kind != "movie" }.count)
    }
}

extension FilterCount {
    /// La cifra de los resultados en palabras (claves de Localizable, con `%@` para el número ya escrito): «Más de 20,000
    /// títulos», «Hasta 1 título», «24 títulos»; singular o plural en cada caso. Con lo que ya viste puesto, la nota va pegada a
    /// la cifra (`beforeWatched`, «24 títulos antes de quitar lo que ya viste»): el número es de antes de quitarlo.
    public struct Words: Equatable, Sendable {
        public let key: String
        public let shown: Int
        public let beforeWatched: Bool
        public static let beforeWatchedKey = "%@ antes de quitar lo que ya viste"
    }
    public func words(upTo: Bool, beforeWatched: Bool) -> Words {
        let one = total == 1
        let key = capped ? "Más de %@ títulos" : upTo ? (one ? "Hasta %@ título" : "Hasta %@ títulos") : (one ? "%@ título" : "%@ títulos")
        return Words(key: key, shown: capped ? Self.cap : total, beforeWatched: beforeWatched && total > 0)   // «0 títulos antes de quitar…» no dice nada
    }
}

extension KeyedDecodingContainer {
    /// Un campo guardado por otra versión de la app (un valor que esta ya no conoce, o de otro tipo): se toma el de siempre en
    /// vez de perder todo el filtro que tenías. Los demás campos sí fallan si vienen mal.
    func saved<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        do { return try decodeIfPresent(type, forKey: key) } catch { return nil }
    }
}
