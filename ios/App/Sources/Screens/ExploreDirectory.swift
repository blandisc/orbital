import SwiftUI
import OrbitalCore
import OrbitalModels

/// P12. Cada muestra se toma de la misma fuente que su destino.
/// Abrir el directorio no carga los catálogos de las siete secciones.
struct ExploreDirectory<Rows: View>: View {
    let observer: ModelObserver<ParaTiModel>
    let collections: ModelObserver<CollectionsModel>
    @Environment(\.dynamicTypeSize) private var type

    @Environment(AppEnvironment.self) private var env
    let sections: [CollectionSection]
    @Binding var rowsMode: Bool
    @ViewBuilder let rows: Rows
    @State private var currentYear: [Suggestion] = []
    var body: some View {
        let entries = sections
        let columns = type.isAccessibilitySize ? 1 : DS.Saved.listColumns(forWidth: WindowMetrics.column.width)
        if !entries.isEmpty || collections.model.traktLinked {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                DSChapterHead(label: Text("Explorar por")) {
                    Button { rowsMode.toggle() } label: {
                        Label {
                            if rowsMode { Text("Ver cuadrícula") } else { Text("Ver carruseles") }
                        } icon: {
                            Image(systemName: rowsMode ? "square.grid.2x2" : "rectangle.stack")
                        }
                        .font(DS.TextRecipe.label.font)
                        .frame(minHeight: DS.Size.touchTarget)
                    }
                    .dsSecondaryButton()
                    .accessibilityIdentifier("explore-layout")
                }
                .onScrollVisibilityChange(threshold: 0.75) { visible in
                    if visible, env.ui.ratingReminderHeight > 0 { env.ui.ratingTuckRequest += 1 }
                }
                if rowsMode { rows }
                else { covers(entries, columns: columns) }
            }
        }
    }

    private func covers(_ entries: [CollectionSection], columns: Int) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            LazyVGrid(columns: DS.Fold.grid(columns, spacing: DS.Space.s4), spacing: DS.Space.s4) {
                ForEach(entries.filter { $0 != .collections }, id: \.self) { section in
                    NavigationLink(value: ExploreDestination(section: section)) {
                        ExploreCover(label: section.title, tint: tint(section), posters: curtain(section),
                                     panorama: section == .years && currentYear.count == 1 ? currentYear.first?.wide : nil) { art(section) }
                    }
                    .buttonStyle(DSPressStyle())
                    .accessibilityIdentifier("explore-\(section)")
                    .task(id: section) { await prepare(section) }
                }
            }
            if entries.contains(.collections) {
                NavigationLink(value: ExploreDestination(section: .collections)) {
                    ExploreCover(label: CollectionSection.collections.title, tint: DS.Collections.gold,   // no-es-título: la sección
                                 posters: canonPosters, horizontal: !type.isAccessibilitySize) {
                        DiscoveryArt(slug: "latas", size: DS.ExploreCover.height)
                    }
                }
                .buttonStyle(DSPressStyle())
                .accessibilityIdentifier("explore-collections")
            }
        }
        .padding(.horizontal, DS.Space.gutter)
    }

    private var canonPosters: [String] {
        let shelf = env.repisa
        shelf.track()
        let groups = shelf.collections.sorted { $0.family == .list && $1.family != .list }
        let posters = groups.flatMap { group in
            group.items.lazy.filter { $0.kind == "movie" && !$0.poster.isEmpty }.prefix(2).map(\.poster)
        }
        return Array(ListsView.distinct(posters).prefix(DS.ExploreCover.posterSamples))
    }

    /// Una sola temporada y tres muestras de género. Las páginas piden el resto al pasar.
    private func prepare(_ section: CollectionSection) async {
        let model = collections.model
        switch section {
        case .genres:
            for slug in ["accion", "animacion", "romance"] where !Task.isCancelled {
                await model.loadGenre(slug)
            }
        case .studios:
            if let first = model.studios.first { await model.loadStudio(first.id) }
        case .seasons:
            if let season = model.seasons.first { await model.loadSeason(season.slug) }
        case .years:
            if currentYear.isEmpty, let year = model.years.first {
                currentYear = await model.items(year: year, kind: "movie")
            }
        default: break
        }
    }

    /// Cada entrada usa únicamente su propio catálogo. Sin resultados conserva el emblema.
    private func curtain(_ section: CollectionSection) -> [String] {
        let model = collections.model
        let choices: [Suggestion]
        switch section {
        case .platforms:
            let hubs = observer.model.platformHubs
            choices = hubs.flatMap { Array(observer.model.cover(of: $0).prefix(2)) }
        case .genres:
            let charts = model.genreCharts
            choices = ["accion", "animacion", "romance"].flatMap { Array((charts[$0]?.items ?? []).prefix(2)) }
        case .studios:
            choices = model.studios.first.flatMap { model.studioItems[$0.id] } ?? []
        case .awards:
            choices = model.awards.compactMap { $0.suggestions.first }
        case .years:
            choices = currentYear
        case .seasons:
            choices = model.seasons.first.flatMap { model.seasonItems[$0.slug] } ?? []
        default: return []
        }
        return Array(ListsView.distinct(choices.map(\.poster).filter { !$0.isEmpty }).prefix(8))
    }

    private func tint(_ section: CollectionSection) -> Color {
        switch section {
        case .platforms: DS.Collections.orbital
        case .genres: DS.Collections.genre("ciencia-ficcion")
        case .studios: DS.Collections.studio
        case .awards: DS.Collections.gold
        case .years: DS.Collections.critics
        case .seasons: DS.Collections.season(collections.model.seasons.first?.slug ?? "verano")
        default: DS.Collections.orbital
        }
    }

    @ViewBuilder private func art(_ section: CollectionSection) -> some View {
        switch section {
        case .platforms:
            let sample = observer.model.platformHubs.prefix(3)
            HStack(spacing: -DS.Space.s1) {
                ForEach(sample) { hub in
                    let main = hub.id == sample.dropFirst(sample.count / 2).first?.id
                    PlatformLogoTile(url: hub.logo, name: hub.name, size: main ? DS.ExploreCover.height : DS.Collections.stackPoster,
                                     radius: DS.Radius.card, tint: DS.PlatformTint.color(hub.brand), glow: 0)
                        .shadow(DS.Elevation.low)
                        .zIndex(main ? 1 : 0)
                }
            }
        case .genres:
            HStack(spacing: 0) {
                ForEach(["accion", "animacion", "romance"], id: \.self) { slug in
                    DiscoveryArt(slug: slug, size: slug == "animacion" ? DS.ExploreCover.height : DS.Collections.iconEmblem)
                        .shadow(DS.Elevation.low)
                }
            }
        case .studios:
            if let studio = collections.model.studios.first {
                StudioBrand(id: studio.id, name: studio.name, logo: collections.model.studioLogos[studio.id])
                    .frame(width: DS.Collections.studioLogoWidth, height: DS.Collections.iconEmblem)
                    .task { await collections.model.loadStudioLogo(studio.id) }
            }
        case .awards:
            HStack(spacing: DS.Space.s1) {
                ForEach(Canon.awardOrder.prefix(3), id: \.self) { id in
                    AwardEmblem(id: id, height: id == "oscar" ? DS.Repisa.header : DS.Size.touchTarget)
                }
            }
        case .years:
            if let year = collections.model.years.first {
                Text(verbatim: String(year)).font(DS.TextRecipe.stat.font).fontDesign(.rounded)
                    .foregroundStyle(DS.paper).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
            }
        case .seasons:
            if let season = collections.model.seasons.first { DiscoveryArt(slug: season.slug, size: DS.ExploreCover.height) }
        default: EmptyView()
        }
    }

}

struct ExploreDestination: Hashable {
    let section: CollectionSection
}

struct ExploreDirectoryHeading: View {
    let title: Text
    var body: some View { title.recipe(.display).accessibilityAddTraits(.isHeader) }
}

/// Mismos enlaces que los estantes. Solo se piden las portadas visibles.
struct ExploreDirectoryPage: View {
    let section: CollectionSection
    let observer: ModelObserver<ParaTiModel>
    let collections: ModelObserver<CollectionsModel>
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dynamicTypeSize) private var type
    @State private var decade: Int?
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var scrolled = false
    @State private var previews: [String: [Suggestion]] = [:]
    @State private var yearMovies: [Int: [Suggestion]] = [:]
    private var model: CollectionsModel { collections.model }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.betweenSubsections) {
                ExploreDirectoryHeading(title: section.title)
                if section == .years { decades }
                LazyVGrid(columns: DS.Fold.grid(columns, spacing: DS.Space.s4), spacing: DS.Space.s4) {
                    content
                }
                .buttonStyle(DSPressStyle())
            }
            .padding(.horizontal, DS.Space.gutter)
            .padding(.top, DS.Space.s2)
            .padding(.bottom, DS.Layout.screenBottom)
        }
        .mask {
            VStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [DS.paper, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: DS.Space.s6)
            }
        }
        .padding(.bottom, DS.Space.s4)
        .background(Backdrop())
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > DS.ExploreCover.height } action: { _, moved in scrolled = moved }
        .dsInlineTitle(section.title, shown: scrolled)
    }

    private var columns: Int {
        if section == .years || section == .seasons || type.isAccessibilitySize { return 1 }
        return DS.Saved.listColumns(forWidth: WindowMetrics.column.width)
    }

    private var decades: some View {
        let starts = Set(model.years.map { $0 / 10 * 10 }).sorted(by: >)
        return ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Space.s2) {
                    ForEach(starts, id: \.self) { start in
                        let selected = (decade ?? starts.first) == start
                        let button = Button { decade = start } label: {
                            Text(verbatim: "\(start)–\(String(start + 9).suffix(2))").font(DS.TextRecipe.cardTitle.font).monospacedDigit()
                        }
                        Group {
                            if selected { button.dsPrimaryButton(size: .regular) }
                            else { button.dsSecondaryButton() }
                        }
                        .accessibilityLabel(Text(verbatim: "\(start)–\(start + 9)"))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("explore-decade-\(start)")
                        .id(start)
                    }
                }
            }
            .rowEdge(.inCard)
            .pagingArrows()
            .onChange(of: decade) { _, next in
                if let next { withAnimation(DS.Motion.base(still)) { scroll.scrollTo(next, anchor: .center) } }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .platforms:
            ForEach(observer.model.platformHubs) { hub in
                let model = observer.model
                let movies = hub.rankings.flatMap { model.items(for: $0) }
                let tint = DS.PlatformTint.color(hub.brand)
                ExploreReel(kind: .platform, route: PlatformRoute(brand: hub.brand),
                            identifier: "directory-platform-\(hub.brand)", name: hub.name,
                            items: movies.isEmpty ? model.cover(of: hub) : movies, tint: tint, directory: true) {
                    PlatformLogoTile(url: hub.logo, name: hub.name, size: DS.ExploreCover.height, radius: DS.Radius.lg,
                                     tint: tint, glow: DS.PlatformFan.headerGlow)
                        .shadow(DS.Elevation.low)
                }
                .task(id: hub.id) { await observer.model.loadRankings(hub) }
            }
        case .genres: genres
        case .studios: studios
        case .awards:
            ForEach(Canon.awardOrder, id: \.self) { id in
                if let award = model.awards.first(where: { $0.id == id }) {
                    ExploreReel(kind: .insignia, route: CollectionRoute(kind: .award, id: id),
                                identifier: "directory-award-\(id)", name: id, items: award.suggestions,
                                tint: DS.Collections.tint(id), awardID: id) {
                        AwardEmblem(id: award.id, height: id == "palm" ? DS.Collections.emblem : DS.ExploreCover.feature)
                            .background {
                                if id == "ariel" {
                                    Circle().fill(DS.Collections.gold.opacity(DS.Collections.weightTint)).blur(radius: DS.Space.s6)
                                }
                            }
                    }
                }
            }
        case .years:
            let start = decade ?? (model.years.first ?? 0) / 10 * 10
            ForEach(model.years.filter { $0 / 10 * 10 == start }, id: \.self) { year in
                ExploreYear(year: year, items: yearMovies[year] ?? [])
                .task(id: year) {
                    guard yearMovies[year] == nil else { return }
                    let items = await model.items(year: year, kind: "movie")
                    if !Task.isCancelled, !items.isEmpty { yearMovies[year] = items }
                }
            }
        case .seasons: seasons
        default: EmptyView()
        }
    }

    private var studios: some View {
        ForEach(model.studios.map { ListsView.StudioItem(id: $0.id, name: $0.name) }, id: \.id) { studio in
            ExploreReel(kind: .insignia, route: CollectionRoute(kind: .studio, id: String(studio.id)),
                        identifier: "directory-studio-\(studio.id)", name: studio.name,
                        items: model.studioItems[studio.id] ?? [], tint: DS.Collections.studio, directory: true) {
                StudioBrand(id: studio.id, name: studio.name, logo: model.studioLogos[studio.id], showsNameFallback: false)
                    .frame(maxWidth: [10342, 90733].contains(studio.id) ? DS.ExploreCover.plaque : DS.Collections.studioLogoWidth, maxHeight: DS.Collections.emblem)
            }
            .task { await model.loadStudio(studio.id) }
        }
    }

    private var genres: some View {
        ForEach(model.genres, id: \.slug) { genre in
            let name = Strings.tr(genre.title, language: env.services.appSettings.uiLanguage)
            ExploreGenre(slug: genre.slug, name: name, items: previews[genre.slug] ?? model.genreCharts[genre.slug]?.items ?? [])
            .task(id: genre.slug) {
                await model.loadGenre(genre.slug)
                previews[genre.slug] = model.genreCharts[genre.slug]?.items
            }
        }
    }

    private var seasons: some View {
        let countdown = model.seasonCountdown
        return ForEach(countdown, id: \.season.slug) { entry in
            let season = entry.season
            let language = env.services.appSettings.uiLanguage
            let first = season.slug == countdown.first?.season.slug
            ExploreSeason(season: season, name: Strings.tr(season.title, language: language),
                          blurb: Strings.tr(season.blurb, language: language), days: entry.days, featured: first,
                          items: previews[season.slug] ?? model.seasonItems[season.slug] ?? [])
            .task(id: season.slug) {
                await model.loadSeason(season.slug)
                previews[season.slug] = model.seasonItems[season.slug]
            }
        }
    }
}
