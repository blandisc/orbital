import SwiftUI
import OrbitalCore
import OrbitalModels

/// P12. La portada usa recursos locales y los logos que ya conoce el perfil.
/// Abrir el directorio no carga los catálogos de las siete secciones.
struct ExploreDirectory: View {
    let observer: ModelObserver<ParaTiModel>
    let collections: ModelObserver<CollectionsModel>
    @Environment(\.dynamicTypeSize) private var type

    private var sections: [CollectionSection] {
        let model = collections.model
        var result = [CollectionSection]()
        if !observer.model.platformHubs.isEmpty { result.append(.platforms) }
        if model.tmdbReady { result += [.genres, .studios] }
        if !model.awards.isEmpty { result.append(.awards) }
        if model.traktLinked { result.append(.years) }
        if model.tmdbReady { result.append(.seasons) }
        return result
    }

    var body: some View {
        let entries = sections
        let columns = type.isAccessibilitySize ? 1 : DS.Saved.listColumns(forWidth: WindowMetrics.column.width)
        if !entries.isEmpty { covers(entries, columns: columns) }
    }

    private func covers(_ entries: [CollectionSection], columns: Int) -> some View {
        VStack(alignment: .leading, spacing: DS.Layout.betweenSubsections) {
            DSChapterHead(label: Text("Explorar por"))
            LazyVGrid(columns: DS.Fold.grid(columns, spacing: DS.Space.s4), spacing: DS.Space.s4) {
                ForEach(entries, id: \.self) { section in
                    NavigationLink(value: ExploreDestination(section: section)) {
                        ExploreCover(label: section.title, tint: tint(section)) { art(section) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("explore-\(section)")
                }
            }
            .padding(.horizontal, DS.Space.gutter)
            if collections.model.traktLinked {
                NavigationLink(value: RepisaRoute()) {
                    ExploreCover(label: Text("Colecciones"), tint: DS.Collections.gold, horizontal: !type.isAccessibilitySize) {
                        DiscoveryArt(slug: "latas", size: DS.ExploreCover.height)
                    }
                }
                .buttonStyle(.plain).padding(.horizontal, DS.Space.gutter)
                .accessibilityIdentifier("explore-collections")
            }
        }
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
            HStack(spacing: DS.Space.s1) {
                ForEach(observer.model.platformHubs.prefix(3)) { hub in
                    PlatformLogoTile(url: hub.logo, name: hub.name, size: DS.Collections.stripEmblem,
                                     radius: DS.Radius.tag, tint: DS.PlatformTint.color(hub.brand), glow: DS.Collections.glow)
                }
            }
        case .genres:
            DiscoveryArt(slug: "ciencia-ficcion", size: DS.ExploreCover.height)
        case .studios:
            if let studio = collections.model.studios.first {
                StudioBrand(id: studio.id, name: studio.name, logo: collections.model.studioLogos[studio.id])
                    .frame(width: DS.Collections.studioLogoWidth, height: DS.Collections.stripEmblem)
                    .task { await collections.model.loadStudioLogo(studio.id) }
            }
        case .awards:
            AwardEmblem(id: "oscar", height: DS.ExploreCover.height)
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

/// Mismos enlaces que los estantes. Solo se piden las portadas visibles.
struct ExploreDirectoryPage: View {
    let section: CollectionSection
    let observer: ModelObserver<ParaTiModel>
    let collections: ModelObserver<CollectionsModel>
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dynamicTypeSize) private var type
    @State private var decade: Int?
    private var model: CollectionsModel { collections.model }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.betweenSubsections) {
                if section == .years { decades }
                LazyVGrid(columns: DS.Fold.grid(columns, spacing: DS.Space.s4), spacing: rowSpacing) {
                    content
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, DS.Space.gutter)
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Layout.screenBottom + DS.Space.s12)
        }
        .background(Backdrop())
        .dsInlineTitle(section.title)
    }

    private var columns: Int {
        if section == .years || section == .seasons || type.isAccessibilitySize { return 1 }
        return DS.Saved.listColumns(forWidth: WindowMetrics.column.width)
    }

    private var rowSpacing: CGFloat {
        switch section {
        case .years, .seasons: DS.Space.s2
        case .awards, .platforms: DS.Space.s6
        default: DS.Space.s4
        }
    }

    private var decades: some View {
        let starts = Set(model.years.map { $0 / 10 * 10 }).sorted(by: >)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Space.s2) {
                ForEach(starts, id: \.self) { start in
                    let selected = (decade ?? starts.first) == start
                    let button = Button { decade = start } label: {
                        Text(verbatim: String(start)).font(DS.TextRecipe.cardTitle.font)
                    }
                    Group {
                        if selected { button.dsPrimaryButton(size: .regular) }
                        else { button.dsSecondaryButton() }
                    }
                    .accessibilityLabel(Text(verbatim: "\(start)–\(start + 9)"))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("explore-decade-\(start)")
                }
            }
        }
        .rowEdge(.inCard)
        .pagingArrows()
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .platforms:
            ForEach(observer.model.platformHubs) { hub in
                NavigationLink(value: PlatformRoute(brand: hub.brand)) {
                    PlatformFanCard(name: hub.name, logo: hub.logo, posters: observer.model.cover(of: hub).map { Optional($0.poster) },
                                    tint: DS.PlatformTint.color(hub.brand))
                }
                .accessibilityIdentifier("directory-platform-\(hub.brand)")
                .task(id: hub.id) { if observer.model.cover(of: hub).isEmpty { await observer.model.loadRankings(hub) } }
            }
        case .genres: genres
        case .studios: studios
        case .awards:
            ForEach(Canon.awardOrder, id: \.self) { id in
                if let award = model.awards.first(where: { $0.id == id }) {
                    NavigationLink(value: CollectionRoute(kind: .award, id: id)) {
                        VStack(spacing: DS.Space.s2) {
                            AwardEmblem(id: award.id, height: DS.ExploreCover.feature)
                                .padding(.bottom, DS.Space.s2)
                            AwardNames.title(id).recipe(.cardTitle)
                            AwardNames.category(id).recipe(.footnote, color: DS.textMuted)
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .combine)
                    }
                        .accessibilityIdentifier("directory-award-\(id)")
                }
            }
        case .years:
            let start = decade ?? (model.years.first ?? 0) / 10 * 10
            ForEach(model.years.filter { $0 / 10 * 10 == start }, id: \.self) { year in
                NavigationLink(value: CollectionRoute(kind: .year, id: String(year))) {
                    ExploreYear(year: year, posters: model.yearPosters[year] ?? [])
                }
                .accessibilityIdentifier("directory-year-\(year)")
                .task { await model.loadYearPosters(year) }
                .overlay(alignment: .bottom) { Divider() }
            }
        case .seasons: seasons
        default: EmptyView()
        }
    }

    private var studios: some View {
        ForEach(model.studios.map { ListsView.StudioItem(id: $0.id, name: $0.name) }, id: \.id) { studio in
            NavigationLink(value: CollectionRoute(kind: .studio, id: String(studio.id))) {
                StudioBrand(id: studio.id, name: studio.name, logo: model.studioLogos[studio.id])
                    .frame(maxWidth: DS.Collections.studioLogoWidth, maxHeight: DS.Collections.emblem)
                    .frame(maxWidth: .infinity)
                    .frame(height: DS.ExploreCover.plaque)
                    .dsCard(.card, fill: DS.backdropDeep)
                    .overlay(RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous).strokeBorder(DS.hairline, lineWidth: DS.Stroke.hairline))
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: studio.name))
            .accessibilityIdentifier("directory-studio-\(studio.id)")
            .task { await model.loadStudioLogo(studio.id) }
        }
    }

    private var genres: some View {
        ForEach(model.genres, id: \.slug) { genre in
            let name = Strings.tr(genre.title, language: env.services.appSettings.uiLanguage)
            NavigationLink(value: CollectionRoute(kind: .genre, id: genre.slug)) {
                ExploreGenre(slug: genre.slug, name: name)
            }
            .accessibilityIdentifier("directory-genre-\(genre.slug)")
        }
    }

    private var seasons: some View {
        let countdown = model.seasonCountdown
        return ForEach(countdown, id: \.season.slug) { entry in
            let season = entry.season
            let language = env.services.appSettings.uiLanguage
            let first = season.slug == countdown.first?.season.slug
            NavigationLink(value: CollectionRoute(kind: .season, id: season.slug)) {
                ExploreSeason(season: season, name: Strings.tr(season.title, language: language),
                              blurb: Strings.tr(season.blurb, language: language), days: entry.days, featured: first)
            }
            .accessibilityIdentifier("directory-season-\(season.slug)")
            .overlay(alignment: .bottom) { if !first { Divider() } }
        }
    }
}
