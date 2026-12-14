import Foundation

/// Una de las búsquedas de /discover con que se arma el filtro avanzado: un tipo, unos años, unos países y su piso de votos.
/// Regla (Fer, 13 dic 2026: «pones un filtro más, querían ser menos resultados y te dan más resultados»): agregar un filtro
/// nunca baja el piso de votos de lo que ya salía. Los descuentos del piso (un país donde casi nadie vota, lo recién
/// estrenado) son de esos títulos y van en su propia búsqueda; antes elegir México bajaba el piso también para Estados Unidos
/// y elegir «Estrenos» lo bajaba para toda la época. `AdvancedFilterTests.testAgregarCualquierFiltroNuncaAgranda` lo vigila.
public struct FilterAsk: Sendable, Hashable {
    public var kind: String
    /// Los años, inclusivos (nil de un lado: sin tope; arriba nunca pasa de hoy).
    public var from: Int?, to: Int?
    /// Los países de esta búsqueda (vacío: cualquiera) y si son de los que votan poco en TMDB.
    public var countries: Set<String> = [], small = false
    /// Solo lo del año pasado y este: aún tiene pocos votos.
    public var recent = false
}

/// Una fila de /discover con lo que ya trae (nombre en tu idioma, póster, fecha, votos): la cuadrícula y la precarga de
/// pósters no esperan la ficha de cada título.
public struct FilterRow: Sendable, Hashable {
    public var row: TmdbRow
    public var title: String
    /// «/abc.jpg» de TMDB (nil: no tiene).
    public var posterPath: String?
    /// «2026-05-01» (vacío: sin fecha).
    public var date: String
    public var votes: Int
    public var key: String { "\(row.kind):\(row.id)" }
    /// El póster del tamaño de una celda (w342: la celda mide ~115 pt; el w500 pesaba el doble y se veía igual).
    public var poster: String? { posterPath.map { "\(Tmdb.images)/w342\($0)" } }
}

extension AdvancedFilter {
    /// Donde se vota mucho en TMDB: ahí manda el piso de siempre.
    static let bigMarkets: Set<String> = ["US", "GB"]
    /// Cuánto baja el piso para un país donde casi nadie vota (México, Corea…) y para lo recién estrenado.
    static let smallScale = 0.2, recentScale = 0.3

    /// Las búsquedas de una página: por década (con «Repartido»), por lo reciente y lo de antes, por tipo y por grupo de
    /// países. Los pedazos no se enciman (salvo un título de dos países, que se cuenta en los dos).
    public var asks: [FilterAsk] {
        let spans: [(Int?, Int?)] = spread ? decades.map { ($0.lowerBound, $0.upperBound) } : [(years?.lowerBound, years?.upperBound)]
        let big = countries.intersection(Self.bigMarkets), small = countries.subtracting(Self.bigMarkets)
        let groups: [(Set<String>, Bool)] = countries.isEmpty ? [([], false)] : [(big, false), (small, true)].filter { !$0.0.isEmpty }
        var out: [FilterAsk] = []
        for span in spans {
            for piece in recencySplit(span) {
                for kind in kinds {
                    for group in groups {
                        out.append(FilterAsk(kind: kind, from: piece.from, to: piece.to, countries: group.0, small: group.1, recent: piece.recent))
                    }
                }
            }
        }
        return out
    }

    /// Un rango de años partido en lo de antes y lo del año pasado y este (cada uno con su piso).
    func recencySplit(_ span: (Int?, Int?)) -> [(from: Int?, to: Int?, recent: Bool)] {
        let start = currentYear - 1
        if (span.1 ?? currentYear) < start { return [(span.0, span.1, false)] }
        if let lo = span.0, lo >= start { return [(span.0, span.1, true)] }
        return [(span.0, start - 1, false), (start, span.1, true)]
    }

    /// El piso de calificación de TMDB que va con un mínimo de Letterboxd (Fer, 13 dic 2026: «el filtro de IMDb te da
    /// poquitos resultados y el de Letterboxd te da muchos»). Letterboxd no se puede pedir a TMDB: antes se pedían todas las
    /// películas y el botón decía «más de 20 000» con ★3.5, contra 6 699 con 7 del público. Ahora se piden solo las que
    /// pueden llegar: un poco abajo de lo que suele equivaler (★3.5 ≈ 7, ★4.2 ≈ 7.6 en TMDB), para no tirar ninguna buena.
    public static func tmdbFloor(letterboxd: Double) -> Double {
        max(5, (((letterboxd - 3.5) * 1.2 + 6.6) * 10).rounded() / 10)
    }

    /// Los parámetros de /discover de la primera búsqueda de un tipo (la de antes de lo reciente; en las pruebas).
    public func params(kind: String) -> [(String, String)] {
        params(asks.first { $0.kind == kind } ?? FilterAsk(kind: kind, from: years?.lowerBound, to: years?.upperBound))
    }

    /// Los parámetros de /discover de una búsqueda.
    public func params(_ ask: FilterAsk) -> [(String, String)] {
        let series = ask.kind == "series"
        var p: [(String, String)] = []
        let wanted = Tmdb.filterGenres.filter { genres.contains($0.slug) }.compactMap { series ? $0.tv : $0.movie }
        var unwanted = Tmdb.filterGenres.filter { excluded.contains($0.slug) }.compactMap { series ? $0.tv : $0.movie }
        if series {
            // En series Acción y Aventura son un solo género (10759), y Ciencia ficción y Fantasía otro (10765): quitar uno de la
            // pareja quitaba también el que pediste y salían cero series.
            unwanted.removeAll { wanted.contains($0) }
            unwanted += Self.tvFiller
            if !genres.contains("familia"), !genres.contains("animacion") { unwanted.append(Self.tvKids) }
        }
        // «,» = todos los géneros (cada uno que agregas acota); antes «|» = cualquiera, y cada género sumaba resultados.
        if !wanted.isEmpty { p.append(("with_genres", Set(wanted).sorted().map(String.init).joined(separator: ","))) }
        if !unwanted.isEmpty { p.append(("without_genres", Set(unwanted).sorted().map(String.init).joined(separator: ","))) }
        // Nunca lo que aún no se estrena (antes solo con «Más nuevas»): con o sin años, hasta hoy.
        let field = series ? "first_air_date" : "primary_release_date"
        if let from = ask.from { p.append(("\(field).gte", "\(from)-01-01")) }
        let end = ask.to.map { "\($0)-12-31" } ?? today
        p.append(("\(field).lte", min(end, today)))
        // En series TMDB mide el capítulo con un dato que casi ninguna trae: filtrar ahí dejaba fuera casi todo. El largo de
        // una serie se revisa después, con su ficha (`AdvancedFilterModel`).
        if !series {
            let minutes = runtime(series: false)
            if let m = minutes.min { p.append(("with_runtime.gte", String(m))) }
            if let m = minutes.max { p.append(("with_runtime.lte", String(m))) }
        }
        if series, format == .series {
            switch seriesStatus {
            case .airing: p.append(("with_status", "0|2"))     // en emisión o en producción
            case .ended: p.append(("with_status", "3|4"))      // terminada o cancelada
            case .any: break
            }
        }
        if !ask.countries.isEmpty { p.append(("with_origin_country", ask.countries.sorted().joined(separator: "|"))) }
        // También en series (TMDB las filtra igual por productora): antes con «Todo» o «Series» salían series de cualquier estudio.
        if !studios.isEmpty { p.append(("with_companies", studios.sorted().map(String.init).joined(separator: "|"))) }
        // El piso de votos separa lo que la gente ve de las rarezas: 100 (series 50). Solo baja para los títulos de un país
        // donde se vota poco o recién estrenados, en su propia búsqueda; el orden ya no lo sube (antes «Mejor calificadas»
        // pedía 300 y el número cambiaba al ordenar).
        let market = ask.small ? Self.smallScale : 1
        let scale = market * (ask.recent ? Self.recentScale : 1)
        func floor(_ movie: Int, _ tv: Int) -> Int { max(10, Int((Double(series ? tv : movie) * scale).rounded())) }
        var rating = minRating
        if let lb = activeLetterboxd { rating = max(rating ?? 0, Self.tmdbFloor(letterboxd: lb)) }
        var votes: (min: Int?, max: Int?) = (floor(100, 50), nil)
        var order = "popularity.desc"
        // Cada «Qué tan conocida» va por popularidad dentro de su rango: así salen las joyas que sí se reconocen, no la de
        // 9.8 que vieron 40 personas. Cada una acota lo de «cualquiera» (De nicho ya no baja el piso: subía el número).
        switch fame {
        case .any: break
        case .gems: rating = max(rating ?? 0, 7.2); votes = (floor(300, 200), Int(3000 * market))
        case .classics: rating = max(rating ?? 0, 7.5); votes = (floor(3000, 800), nil)
        case .niche: rating = max(rating ?? 0, 6.5); votes = (floor(100, 50), Int(500 * market))
        case .blockbusters: votes = (floor(3000, 1000), nil); order = series ? "popularity.desc" : "revenue.desc"
        }
        if !providers.isEmpty {
            p.append(("with_watch_providers", providers.sorted().map(String.init).joined(separator: "|")))
            p.append(("watch_region", region))
            p.append(("with_watch_monetization_types", "flatrate|free|ads"))   // también lo gratis (ViX, Pluto TV)
        }
        // El orden que elegiste manda sobre el de «Qué tan conocida»; solo cambia el orden, nunca qué sale.
        switch sort {
        case .popular: break
        case .rating, .letterboxd: order = "vote_average.desc"   // Letterboxd ordena después
        case .votes: order = "vote_count.desc"
        case .newest: order = "\(field).desc"
        case .oldest: order = "\(field).asc"
        }
        if let rating { p.append(("vote_average.gte", String(format: "%.1f", rating))) }
        if let v = votes.min { p.append(("vote_count.gte", String(v))) }
        if let v = votes.max { p.append(("vote_count.lte", String(v))) }
        p.append(("sort_by", order))
        p.append(("include_adult", "false"))
        return p
    }
}

/// Una página de resultados del filtro avanzado: las filas en el orden del filtro y cuántos hay.
public struct FilterResultsPage: Sendable, Equatable {
    public var rows: [FilterRow]
    public var count: FilterCount
    public init(rows: [FilterRow], count: FilterCount) { self.rows = rows; self.count = count }
}

extension Tmdb {
    /// Resultados del filtro avanzado: una página de /discover por búsqueda, unidas en el orden del filtro (películas y
    /// series juntas). Cada fila trae su IMDb después (`ForYou.suggestions`).
    public func discover(_ filter: AdvancedFilter, page: Int = 1) async throws -> [TmdbRow] {
        try await discoverPage(filter, page: page).rows.map(\.row)
    }

    /// Lo mismo, con cuántos títulos hay (la suma de lo que TMDB dice de cada búsqueda), en total y por tipo.
    public func discoverCounting(_ filter: AdvancedFilter, page: Int = 1) async throws -> (rows: [TmdbRow], total: Int, count: FilterCount) {
        let found = try await discoverPage(filter, page: page)
        return (found.rows.map(\.row), found.count.total, found.count)
    }

    /// Una página del filtro, con lo que /discover ya trae de cada fila (nombre, póster, fecha y votos).
    public func discoverPage(_ filter: AdvancedFilter, page: Int = 1) async throws -> FilterResultsPage {
        let asks = filter.asks
        let lists = try await withThrowingTaskGroup(of: (Int, [FilterRow], Int).self) { group in
            for (i, ask) in asks.enumerated() {
                group.addTask {
                    let data = try await get("/discover/\(Tmdb.kinds[ask.kind] ?? "movie")", filter.params(ask) + [("page", String(page))])
                    let rows = (data["results"]?.array ?? []).compactMap { r in Self.filterRow(r, kind: ask.kind) }
                    return (i, rows, data["total_results"]?.intValue ?? rows.count)
                }
            }
            var out = [(rows: [FilterRow], total: Int)](repeating: ([], 0), count: asks.count)
            for try await (i, rows, total) in group { out[i] = (rows, total) }
            return out
        }
        var count = FilterCount()
        for (i, list) in lists.enumerated() { if asks[i].kind == "movie" { count.movies += list.total } else { count.series += list.total } }
        return FilterResultsPage(rows: Self.merged(lists.map(\.rows), filter: filter), count: count)
    }

    static func filterRow(_ r: JSON, kind: String) -> FilterRow? {
        guard let id = r["id"]?.intValue else { return nil }
        return FilterRow(row: TmdbRow(kind: kind, id: id, voteAverage: r["vote_average"]?.doubleValue ?? 0, popularity: r["popularity"]?.doubleValue ?? 0),
                         title: (r["title"]?.nonEmptyString ?? r["name"]?.nonEmptyString ?? "").trimmingCharacters(in: .whitespaces),
                         posterPath: r["poster_path"]?.string.flatMap { $0.hasPrefix("/") ? $0 : nil },
                         date: r["release_date"]?.string ?? r["first_air_date"]?.string ?? "", votes: r["vote_count"]?.intValue ?? 0)
    }

    /// Las listas de cada búsqueda en una, sin repetir. Cada una ya viene en el orden del filtro: se unen por ese mismo dato
    /// (antes «Más nuevas» con «Todo» intercalaba una película y una serie aunque la serie fuera de hace diez años). Por
    /// décadas, o por taquilla (TMDB no manda cuánto ganó cada una), se intercalan: una de cada lista.
    static func merged(_ lists: [[FilterRow]], filter: AdvancedFilter) -> [FilterRow] {
        var seen = Set<String>(), out: [FilterRow] = []
        let before: ((FilterRow, FilterRow) -> Bool)? = {
            if filter.spread { return nil }
            switch filter.sort {
            case .popular: return filter.fame == .blockbusters ? nil : { $0.row.popularity > $1.row.popularity }
            case .rating, .letterboxd: return { $0.row.voteAverage > $1.row.voteAverage }
            case .votes: return { $0.votes > $1.votes }
            case .newest: return { $0.date > $1.date }
            case .oldest: return { ($0.date.isEmpty ? "9" : $0.date) < ($1.date.isEmpty ? "9" : $1.date) }
            }
        }()
        var heads = [Int](repeating: 0, count: lists.count)
        while true {
            let open = lists.indices.filter { heads[$0] < lists[$0].count }
            guard !open.isEmpty else { break }
            if let before {
                // La que va primero entre las cabezas de cada lista (en empate, la de la lista de antes).
                let pick = open.min { a, b in before(lists[a][heads[a]], lists[b][heads[b]]) || (!before(lists[b][heads[b]], lists[a][heads[a]]) && a < b) }!
                let row = lists[pick][heads[pick]]; heads[pick] += 1
                if seen.insert(row.key).inserted { out.append(row) }
            } else {
                for i in open { let row = lists[i][heads[i]]; heads[i] += 1; if seen.insert(row.key).inserted { out.append(row) } }
            }
        }
        return out
    }
}
