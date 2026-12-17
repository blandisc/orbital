import SwiftUI
import OrbitalCore
import OrbitalModels

/// Los grupos de Para ti › Listas, en orden (el menú «Ir a una sección» los lista así).
enum CollectionSection: CaseIterable, Hashable {
    case forYou, weekly, platforms, genres, studios, awards, years, seasons, collections, yourYear, trakt, addons

    static let directory: [Self] = [.platforms, .genres, .studios, .awards, .years, .seasons, .collections]
    static let allCases: [Self] = [.forYou, .weekly] + directory + [.yourYear, .trakt, .addons]
    var title: Text {
        switch self {
        case .forYou: Text("Lo que se ve hoy"); case .weekly: Text("Descubre"); case .trakt: Text("Tus listas"); case .addons: Text("Complementos")  // edición: la sección solo sale con complementos (instantStreams)
        case .platforms: Text("Plataformas"); case .awards: Text("Premios"); case .studios: Text("Estudios"); case .years: Text("Años")
        case .seasons: Text("Temporadas"); case .genres: Text("Géneros")
        case .collections: Text("Colecciones"); case .yourYear: Text("Lo que ves")
        }
    }


    /// Un ícono por sección en el índice de arriba (más fácil de encontrar de un vistazo).
    var symbol: String {
        switch self {
        case .forYou: "flame.fill"; case .weekly: "sparkles.rectangle.stack"; case .platforms: "play.tv"; case .studios: "film.stack"; case .awards: "trophy"
        case .collections: "books.vertical"; case .seasons: "leaf"; case .genres: "theatermasks"
        case .years: "calendar"; case .trakt: "list.bullet.rectangle"; case .addons: "puzzlepiece.extension"
        case .yourYear: DS.Symbol.whatYouWatch
        }
    }
}

/// Marca el grupo que cruza la parte de arriba de la pantalla (el menú lo palomea) y le da su id para saltar a él.
struct SectionSpy: ViewModifier {
    let section: CollectionSection
    let tracker: SectionTracker

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: Bool.self) { proxy in
                let frame = proxy.frame(in: .scrollView)
                return frame.minY <= DS.Collections.spyLine && frame.maxY > DS.Collections.spyLine
            } action: { inside in if inside, tracker.active != section { tracker.active = section } }
            .onScrollVisibilityChange(threshold: DS.Explore.seenShare) { seen in
                if seen { tracker.onScreen.insert(section) } else { tracker.onScreen.remove(section) }
            }
            .id(section)   // por fuera de todo: una lista perezosa solo encuentra (para saltar) el `id` de afuera
    }
}

/// Una colección abierta: un premio, un año, Mi lista de Stremio, un estudio, una temporada o un género (su slug).
struct CollectionRoute: Hashable {
    enum Kind: Hashable { case award, year, myList, studio, season, genre }
    let kind: Kind
    let id: String
}

/// Una colección en cuadrícula de pósters (con ordenar y filtrar): los ganadores de un premio (con el año del premio), Mi
/// lista de Stremio, o lo más popular de un año (películas o series).
struct CollectionGridView: View {
    @Environment(\.titleName) var titleName
    var collections: ModelObserver<CollectionsModel>
    let route: CollectionRoute
    @Environment(AppEnvironment.self) private var env
    @State private var kind = "movie"
    @State private var yearItems: [Suggestion] = []
    @State private var loading = false
    @State private var loadedOnce = false
    @State private var settled = false
    /// «Marcar como vista» (mantener el dedo): pregunta cuándo, como Trakt.
    @State private var asking: Suggestion?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                header
                if route.kind == .year {
                    DSKindFilter(kind: $kind, includeAll: false).padding(.horizontal, DS.Space.gutter)
                }
                if route.kind == .genre {
                    rankedGrid   // un Top: en su orden, con el puesto (como la TV), sin ordenar pero con filtro
                } else {
                    // Un año ya trae su Películas · Series arriba: el menú no repite ese filtro.
                    SortableGrid(listID: "\(route.kind):\(route.id)", items: items, collections: collections.model, watched: { await collections.model.watchedIDs() },
                                 imdbRatings: { items in await collections.model.imdbRatings(items.map { ($0.kind, $0.imdb) }) },
                                 showsKindFilter: route.kind != .year, loading: isLoading) { s, width in
                        TitleLink(route: s.route, width: width, detail: detail(s), titleLines: route.kind == .myList ? 1 : 2)
                            .contextMenu {
                                Button("Marcar como vista", systemImage: "checkmark.circle") { asking = s }
                            }
                    }
                }
            }
            .padding(.bottom, DS.Layout.screenBottom)
        }
        .scrollEdgeEffectStyle(.hard, for: .top)   // el título flota: lo de debajo se tapa (en la Mac el borde suave no se nota)
        .listInside(title: title, art: ListInsideArt.pick(items), tint: tint)   // LI-A: como la TV
        .askingWhenWatched($asking) { s, date in Task { _ = await env.markWatched(s, at: date) } }
        .task {
            // Un estudio se pide aquí; un premio llega con las colecciones. Si al final no hay nada (falló o tardó
            // demasiado), el vacío en lugar de la ruedita para siempre.
            if route.kind == .studio, let id = Int(route.id) { await collections.model.loadStudio(id) }
            else if route.kind == .season { await collections.model.loadSeason(route.id) }
            else if route.kind == .genre { await collections.model.loadGenre(route.id) }
            else { _ = await Task.nap(nanoseconds: DS.Timing.listGiveUp) }
            settled = true
        }
        .task(id: kind) {
            guard route.kind == .year, let year = Int(route.id) else { return }
            loading = true
            yearItems = []   // al cambiar de tipo, la cuadrícula carga en vez de enseñar los del otro bajo la etiqueta nueva
            let found = await collections.model.items(year: year, kind: kind)
            guard !Task.isCancelled else { return }   // cambiaste de Películas a Series: no se pinta lo del otro
            yearItems = found
            loading = false
            loadedOnce = true
        }
    }

    /// LI-A: el emblema grande (la estatuilla de un premio, el ícono de una temporada o un género), el nombre en letra de
    /// título y su renglón; la marca de un estudio. Un año o Mi lista, solo su nombre.
    @ViewBuilder private var header: some View {
        if route.kind == .award, let award {
            DSPageHeader(style: .inside(long: false), title: AwardNames.title(award.id), detail: AwardNames.category(award.id)) { AwardEmblem(id: award.id, height: DS.ListInside.emblem) }
                .exploreHeader(.landscape, film: items.first)
        } else if route.kind == .genre, let heading {
            DSPageHeader(style: .row, title: heading.title, detail: heading.meta) {   // no-es-título: nombre del género y año
                DiscoveryArt(slug: route.id, size: DS.ExploreCover.height)
            }
            .padding(.horizontal, DS.Space.gutter)
            .exploreHeader(.ranking, film: nil)
        } else if let heading {
            DSPageHeader(style: .inside(long: false), title: heading.title, detail: heading.meta) {   // no-es-título: el nombre de la lista
                DiscoveryArt(slug: route.id, size: DS.ListInside.emblem)
            }
            .exploreHeader(.landscape, film: items.first)
        } else if route.kind == .studio, let id = Int(route.id) {
            DSPageHeader(style: .row, title: title) {
                StudioBrand(id: id, name: titleText, logo: collections.model.studioLogos[id], showsNameFallback: false)
                    .frame(width: DS.ExploreCover.plaque, height: DS.ExploreCover.height)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, DS.Space.gutter)
            .padding(.top, DS.Layout.screenTop)
            .exploreHeader(.brand, film: items.first)
        } else if route.kind == .year {
            DSPageHeader(style: .inside(titleText), title: title) { EmptyView() }
                .exploreHeader(.year, film: items.first)
        } else {
            DSPageHeader(style: .inside(titleText), title: title) { EmptyView() }
        }
    }

    /// El color de la lista: el dorado de un premio, el de su temporada o su género; los demás, el de Orbital.
    private var tint: Color {
        switch route.kind {
        case .award: DS.Collections.tint(route.id)
        case .season: DS.Collections.season(route.id)
        case .genre: DS.Collections.genre(route.id)
        case .studio: DS.Collections.studio
        case .year, .myList: DS.ListInside.orbital
        }
    }

    private var language: String { AppEnvironment.shared.services.appSettings.uiLanguage }

    /// El encabezado de una temporada (su nombre y su frase) o de un género: «Lo mejor de Terror en 2026» con el año de verdad
    /// y, abajo, si alcanzó la nota o de dónde salió (`_genre_heading` de la TV).
    private var heading: (title: Text, meta: Text?, tint: Color)? {
        switch route.kind {
        case .season:
            guard let season = Tmdb.seasons.first(where: { $0.slug == route.id }) else { return nil }
            return (Text(verbatim: Strings.tr(season.title, language: language)), Text(verbatim: Strings.tr(season.blurb, language: language)),
                    DS.Collections.season(season.slug))
        case .genre:
            guard let genre = Tmdb.genres.first(where: { $0.slug == route.id }) else { return nil }
            let name = Strings.tr(genre.title, language: language)
            #if DEBUG
            if Demo.isOn { return (Text(verbatim: name), Text("Una lista para ti"), DS.Collections.genre(genre.slug)) }
            #endif
            guard let chart = collections.model.genreCharts[genre.slug] else { return (Text(verbatim: name), nil, DS.Collections.genre(genre.slug)) }
            let asked = String(chart.asked), used = String(chart.year)
            let meta: Text = switch chart.basis {
            case .votes: Text("Las mejor calificadas del año")
            case .popular: Text("Las más populares de \(used)")
            case .previous: Text("Pocas de \(asked): las mejor calificadas de \(used)")
            case .previousPopular: Text("Pocas de \(asked): lo más visto en \(used)")
            }
            return (Text("Lo mejor de \(name) en \(used)"), meta, DS.Collections.genre(genre.slug))
        default: return nil
        }
    }

    /// El Top de un género: de dos en dos, con la cifra grande detrás del póster (como los rankings de una plataforma).
    @ViewBuilder private var rankedGrid: some View {
        if items.isEmpty {
            if isLoading { DSLoadingState() }
            else { DSEmptyState(symbol: "tray", title: Text("Nada por aquí por ahora"), message: Text("Esta lista todavía no tiene títulos.")) }
        } else {
            FilteredRanking(items: items, collections: collections.model) { shown in
                VStack(alignment: .leading, spacing: DS.Layout.betweenSubsections) {
                    if let first = shown.first {
                        let name = titleName(first.title, id: first.imdb, kind: first.kind)
                        TitleNavigationLink(route: first.route) {
                            GenreSpotlight(item: first, name: name, tint: tint)
                        }
                        .buttonStyle(DSPressStyle())
                        .accessibilityLabel(Text(verbatim: name))
                        .accessibilityValue(first.rank.map { Text("Puesto \($0)") } ?? Text(verbatim: ""))
                        .accessibilityIdentifier("genre-spotlight")
                    }
                    LazyVGrid(columns: DS.Poster.rankedColumns(spacing: DS.Space.s2), spacing: DS.Space.s6) {
                        ForEach(shown.dropFirst()) { s in
                            TitleNavigationLink(route: s.route) {
                                RankedPosterCard(rank: s.rank ?? 1, title: titleName(s.title, id: s.imdb, kind: s.kind),
                                                 poster: s.poster, tint: tint, zoom: s.route)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, DS.Space.gutter)
            }
        }
    }

    /// Todavía viene en camino (un año que se pide, un estudio o un premio sin cargar).
    private var isLoading: Bool {
        switch route.kind {
        case .year: loading || yearItems.isEmpty && !loadedOnce
        case .studio: !settled && Int(route.id).flatMap { collections.model.studioItems[$0] } == nil
        case .season: !settled && collections.model.seasonItems[route.id] == nil
        case .genre: !settled && collections.model.genreCharts[route.id] == nil
        case .award: !settled && award == nil
        case .myList: false
        }
    }

    private var award: AwardCollection? { collections.model.awards.first { $0.id == route.id } }

    private var items: [Suggestion] {
        switch route.kind {
        case .award: award?.suggestions ?? []
        case .year: yearItems
        case .myList: collections.model.myList
        case .studio: Int(route.id).flatMap { collections.model.studioItems[$0] } ?? []
        case .season: collections.model.seasonItems[route.id] ?? []
        case .genre: collections.model.genreCharts[route.id]?.items ?? []
        }
    }

    private var title: Text {
        switch route.kind {
        case .award: award.map { AwardNames.title($0.id) } ?? Text("Premios")
        case .myList: Text("Mi lista")
        default: Text(verbatim: titleText)
        }
    }

    /// El nombre de un año, un estudio, una temporada o un género, tal cual.
    private var titleText: String {
        switch route.kind {
        case .year: route.id
        case .studio: collections.model.studios.first { String($0.id) == route.id }?.name ?? ""
        case .season: Tmdb.seasons.first { $0.slug == route.id }.map { Strings.tr($0.title, language: language) } ?? ""
        case .genre: Tmdb.genres.first { $0.slug == route.id }.map { Strings.tr($0.title, language: language) } ?? ""
        case .award, .myList: ""
        }
    }

    /// Bajo cada póster: el año del premio (en un premio) o el año del título.
    private func detail(_ s: Suggestion) -> Text? {
        if route.kind == .award, case .console(let year) = s.reason { return Text("Premio · \(year)") }
        if route.kind == .year, s.year.map(String.init) == route.id { return nil }
        return s.year.map { Text(verbatim: String($0)) }
    }
}
