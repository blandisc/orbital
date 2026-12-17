import SwiftUI
import OrbitalCore

extension DS {
    enum ExploreCover {
        static let height: CGFloat = 52
        static let vignette: Double = 0.16
        static let artSaturation: Double = 1
        static let feature: CGFloat = 96
        static let posterSamples = 8
        static let ribbonWidth: CGFloat = 64
        static let ribbonSpeed: Double = 7
        static let ribbonLight: Double = 0.42
        static let ribbonBehindLabel: Double = 0.28
        static let yearStart: CGFloat = 0.34
        static let yearClear: CGFloat = 0.44
        static let genreClear: CGFloat = 0.38
        static let plaque: CGFloat = 128
    }
}

/// Arte contenido en el fondo de Orbital. Los rótulos van fuera de la imagen.
struct DiscoveryArt: View {
    let slug: String
    let size: CGFloat
    var body: some View {
        let asset = "cine-" + slug
        Image("Discovery/" + asset).resizable().scaledToFit()
            .frame(width: size, height: size)
            .saturation(DS.ExploreCover.artSaturation)
            .accessibilityHidden(true)
    }
}

/// Un ciclo termina justo cuando entra la primera portada de la segunda copia.
/// Se detiene fuera del área visible, en segundo plano o con movimiento reducido.
struct ExploreRibbon: View {
    let urls: [String]
    var fillsWidth = false
    private let width = DS.ExploreCover.ribbonWidth
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var visible = false

    private var ribbon: some View {
        HStack(spacing: DS.Space.s1) {
            ForEach(urls, id: \.self) { url in
                PosterView(url: url, title: "", decorative: true).frame(width: width)
            }
        }
        .padding(.trailing, DS.Space.s1)
        .fixedSize()
    }

    var body: some View {
        GeometryReader { box in
            let span = (width + DS.Space.s1) * CGFloat(urls.count)
            let copies = span > 0 ? max(1, Int(ceil(box.size.width / span))) : 1
            let animate = visible && scene == .active && !still && !voiceOver && ThisDevice.ambientMotion && urls.count > 1
                && (fillsWidth || span > box.size.width)
            if animate {
                ribbons(copies + 1)
                    .keyframeAnimator(initialValue: CGFloat.zero, repeating: true) { view, x in
                        view.offset(x: x)
                    } keyframes: { _ in
                        LinearKeyframe(-span, duration: Double(span) / DS.ExploreCover.ribbonSpeed)
                    }
            } else {
                ribbons(fillsWidth ? copies : 1)
                    .frame(width: box.size.width, alignment: fillsWidth || span > box.size.width ? .leading : .center)
            }
        }
        .clipped()
        .onScrollVisibilityChange(threshold: DS.ParaTiB.coverVisibleFrom) { visible = $0 }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func ribbons(_ count: Int) -> some View {
        HStack(spacing: 0) { ForEach(0..<count, id: \.self) { _ in ribbon } }
            .fixedSize()
    }
}

struct ExploreCover<Art: View>: View {
    let label: Text
    let tint: Color
    var posters: [String] = []
    var panorama: String? = nil
    var horizontal = false
    @ViewBuilder var art: Art

    var body: some View {
        let layout = horizontal ? AnyLayout(HStackLayout(spacing: DS.Space.s4)) : AnyLayout(VStackLayout(spacing: DS.Space.s4))
        layout {
            art.frame(maxWidth: horizontal ? nil : .infinity, alignment: .center)
                .frame(height: horizontal ? DS.ExploreCover.height : DS.Collections.emblem, alignment: .center)
                .accessibilityHidden(true)
            HStack(spacing: DS.Space.s1) {
                label.recipe(.cardTitle, color: DS.paper).fixedSize(horizontal: false, vertical: true)
                if !horizontal { Spacer(minLength: 0) }
                Image(systemName: "chevron.forward").font(DS.TextRecipe.caption.font).foregroundStyle(DS.onArtSecondary)
            }
        }
        // El emblema y la flecha viajan juntos entre los dos botones flotantes.
        .padding(.horizontal, horizontal ? DS.ExploreCover.height : 0)
        .padding(DS.Space.s4)
        .frame(maxWidth: .infinity, alignment: .center)
        .background(LinearGradient(colors: [tint.opacity(DS.ExploreCover.vignette), .clear],
                                   startPoint: .top, endPoint: .bottom))
        .background {
            if let panorama, let fallback = posters.first {
                PosterView(url: panorama, title: "", aspect: nil, bleed: true, fallback: fallback)
                    .accessibilityHidden(true)
                    .opacity(DS.ExploreCover.ribbonLight)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
            } else if !posters.isEmpty {
                ExploreRibbon(urls: posters, fillsWidth: horizontal)
                    .opacity(DS.ExploreCover.ribbonLight)
                    .mask {
                        if horizontal {
                            let middle = Color.black.opacity(DS.ExploreCover.ribbonBehindLabel)
                            LinearGradient(colors: [.black, middle, middle, .black], startPoint: .leading, endPoint: .trailing)
                        } else {
                            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .clear, location: DS.ExploreCover.titleFade)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                    }
                    .accessibilityHidden(true)
            }
        }
        .background(DS.backdropDeep)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous).strokeBorder(DS.hairline, lineWidth: DS.Stroke.hairline))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .pointerHover(.lift)
    }
}

extension DS.ExploreCover {
    static let driftTime: Double = 8
    static let driftDelay: Double = 2
    static let spotlightHeight: CGFloat = 224
    static let spotlightLogoScale: CGFloat = 0.69
    static let rowHeight: CGFloat = 112
    static let heroHeight: CGFloat = 148
    static let genreHeight: CGFloat = 162
    static let posterFade: CGFloat = 0.40
    static let titleFade: CGFloat = 0.78
    static let genreLight: Double = 0.90
    static let yearLight: Double = 0.96
    static let seasonLight: Double = 0.82
}

/// El texto queda anclado. El gesto horizontal desplaza los carteles de la misma lista que se abre al tocar.
struct ExploreReel<Route: Hashable, Label: View>: View {
    typealias Style = DS.ExploreCover
    enum Kind { case hero, season, genre, year, platform, insignia }
    let kind: Kind
    let route: Route
    let identifier: String
    let name: String
    let items: [Suggestion]
    let tint: Color
    var awardID: String? = nil
    var directory = false
    @ViewBuilder var label: Label
    @Environment(\.dynamicTypeSize) private var type
    @State private var leading: String?
    @State private var visible = false
    @State private var manual = false
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private var drifting: Bool {
        visible && !manual && !still && !voiceOver && scene == .active && ThisDevice.ambientMotion
    }

    private var height: CGFloat {
        if directory { return Style.rowHeight }
        return switch kind {
        case .insignia: Style.plaque
        case .hero: Style.heroHeight
        case .season, .year: Style.rowHeight
        case .genre, .platform: Style.genreHeight
        }
    }

    private var light: Double {
        switch kind {
        case .genre, .platform: Style.genreLight
        case .insignia: Style.ribbonLight
        case .year: Style.yearLight
        default: Style.seasonLight
        }
    }

    private var movies: [Suggestion] {
        var seen = Set<String>()
        return items.filter { !$0.poster.isEmpty && seen.insert($0.motorID).inserted }
    }

    var body: some View {
        let films = movies
        let index = films.firstIndex(where: { $0.imdb == leading }) ?? 0
        NavigationLink(value: route) {
            VStack(spacing: DS.Space.s2) {
                tile(films)
                if directory {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                        Text(verbatim: name).recipe(.cardTitle).lineLimit(2, reservesSpace: true)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(DS.TextRecipe.caption.font)
                            .foregroundStyle(DS.textMuted).accessibilityHidden(true)
                    }
                    .padding(.horizontal, DS.Space.s2)
                } else if let awardID {
                    VStack(spacing: DS.Space.s1) {
                        AwardNames.title(awardID).recipe(.cardTitle)
                        AwardNames.category(awardID).recipe(.footnote, color: DS.textMuted)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                }
            }
            .contentShape(Rectangle())
        }
            .buttonStyle(DSPressStyle())
            .accessibilityLabel(awardID.map { AwardNames.title($0) } ?? Text(verbatim: name))
            .accessibilityValue(Text(verbatim: films.isEmpty ? "" : films[index].title))
            .accessibilityIdentifier(identifier)
            .onScrollVisibilityChange(threshold: DS.ParaTiB.coverVisibleFrom) { visible = $0 }
            .accessibilityAdjustableAction { direction in
                manual = true
                guard !films.isEmpty else { return }
                let next = direction == .increment ? index + 1 : index - 1
                if films.indices.contains(next) { leading = films[next].imdb }
            }
    }

    private func tile(_ films: [Suggestion]) -> some View {
        let wideText = type.isAccessibilitySize && !directory
        let shape = RoundedRectangle(cornerRadius: DS.Radius.xl, style: .continuous)
        return VStack(spacing: 0) {
            if wideText, !films.isEmpty {
                reel(films, separated: true).frame(height: Style.rowHeight)
            }
            label
                .padding(DS.Space.s4)
                .frame(maxWidth: .infinity, minHeight: wideText ? nil : height, alignment: directory || kind == .insignia || kind == .platform ? .center : kind == .genre ? .bottomLeading : .leading)
                .allowsHitTesting(false)
                .background {
                    if !wideText, kind == .year, films.count == 1, let film = films.first {
                        PosterView(url: film.wide, title: "", aspect: nil, bleed: true, fallback: film.poster)
                            .overlay(ArtVeil(kind: .leading, until: Style.yearStart, strength: .deep))
                            .accessibilityHidden(true)
                    } else if !wideText, !films.isEmpty {
                        // En el directorio toda la tarjeta abre el catálogo; la cinta animada solo es el fondo.
                        reel(films, separated: false).allowsHitTesting(!directory)
                    }
                }
        }
        .background(LinearGradient(colors: [tint.opacity(DS.Collections.weightTint), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
        .background(DS.backdropDeep)
        .clipShape(shape)
        .overlay(shape.strokeBorder(DS.hairline, lineWidth: DS.Stroke.hairline).allowsHitTesting(false))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .pointerHover(.lift)
    }

    private func reel(_ films: [Suggestion], separated: Bool) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let posterHeight = min(proxy.size.height, height)
            let posterWidth = posterHeight * DS.Poster.aspect
            let vertical = (kind == .genre || kind == .platform || directory) && !separated
            let space = kind == .insignia || vertical || separated ? 0 : width * (kind == .year ? Style.yearStart : DS.ExploreCover.posterFade)
            let step = posterWidth + DS.Space.s1
            let fits = max(1, Int((width - space + DS.Space.s1) / step))
            let last = max(0, films.count - fits)
            let phase = identifier.utf8.reduce(0) { $0 + Int($1) } % 6
            let delay = Style.driftDelay + Double(phase) * Style.posterOffset
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: DS.Space.s1) {
                    ForEach(films, id: \.imdb) { film in
                        PosterView(url: film.poster, title: "", decorative: true)
                            .frame(width: posterWidth, height: posterHeight)
                    }
                }
                .scrollTargetLayout()
            }
            .rowEdge(.inCard)
            .contentMargins(.leading, max(space, width - (posterWidth + DS.Space.s1) * CGFloat(films.count)), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $leading, anchor: .leading)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .pagingArrows()
            .onScrollPhaseChange { _, phase in
                if phase == .tracking || phase == .interacting { manual = true }
            }
            .task(id: drifting ? last : 0) {
                guard drifting, last > 0, await Task.nap(for: .seconds(delay)) else { return }
                var next = min(last, films.firstIndex { $0.imdb == leading } ?? 0)
                var forward = next < last
                while !Task.isCancelled {
                    next += forward ? 1 : -1
                    withAnimation(DS.Marquee.travel(Style.driftTime)) { leading = films[next].imdb }
                    if next == last || next == 0 { forward.toggle() }
                    guard await Task.nap(for: .seconds(Style.driftTime)) else { break }
                }
            }
            .opacity(light)
            .mask {
                if separated { Rectangle() }
                else if kind == .insignia {
                    LinearGradient(colors: [.black, .black.opacity(Style.vignette), .black.opacity(Style.vignette), .black],
                                   startPoint: .leading, endPoint: .trailing)
                } else if vertical {
                    LinearGradient(stops: [.init(color: .black, location: Style.genreClear), .init(color: .clear, location: Style.titleFade)],
                                   startPoint: .top, endPoint: .bottom)
                } else {
                    LinearGradient(stops: [.init(color: .clear, location: kind == .year ? Style.yearStart : Style.posterFade),
                                           .init(color: .black, location: kind == .year ? Style.yearClear : Style.titleFade)],
                                   startPoint: .leading, endPoint: .trailing)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

struct ExploreSeason: View {
    let season: TmdbSeason
    let name: String
    let blurb: String
    let days: Int
    let featured: Bool
    let items: [Suggestion]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        ExploreReel(kind: featured ? .hero : .season, route: CollectionRoute(kind: .season, id: season.slug), identifier: "directory-season-\(season.slug)", name: name, items: items, tint: DS.Collections.season(season.slug)) {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                HStack(spacing: DS.Space.s2) {
                    DiscoveryArt(slug: season.slug, size: featured ? DS.ExploreCover.height : DS.Collections.stripEmblem)
                    if featured { when.recipe(.caption, color: DS.brandMoon) }
                }
                Text(verbatim: name).recipe(featured ? .title : .cardTitle, color: DS.paper)
                Text(verbatim: blurb).recipe(.footnote, color: DS.onArtSecondary)
            }
            .frame(maxWidth: type.isAccessibilitySize ? .infinity : DS.Collections.yearWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var when: Text {
        switch days {
        case 0: Text("Ahora")
        case 1: Text("mañana")
        default: Text("en \(days) días")
        }
    }
}

struct ExploreYear: View {
    let year: Int
    let items: [Suggestion]

    var body: some View {
        ExploreReel(kind: .year, route: CollectionRoute(kind: .year, id: String(year)), identifier: "directory-year-\(year)", name: String(year), items: items, tint: DS.Collections.orbital) {
            Text(verbatim: String(year)).font(DS.TextRecipe.stat.font).fontDesign(.rounded).monospacedDigit()
                .foregroundStyle(DS.paper).lineLimit(1).minimumScaleFactor(DS.Size.statScale)
        }
    }
}

struct ExploreGenre: View {
    let slug: String
    let name: String
    let items: [Suggestion]

    var body: some View {
        ExploreReel(kind: .genre, route: CollectionRoute(kind: .genre, id: slug), identifier: "directory-genre-\(slug)",
                    name: name, items: items, tint: DS.Collections.genre(slug), directory: true) {
            DiscoveryArt(slug: slug, size: DS.Collections.iconEmblem)
                .shadow(DS.Elevation.high.drop(0))
        }
    }
}

/// La primera obra visible conserva su puesto original al filtrar y abre su ficha como las demás.
struct GenreSpotlight: View {
    @Environment(\.titleName) private var titleName
    let item: Suggestion
    let name: String
    let tint: Color

    var body: some View {
        BleedArt(url: item.wide, title: name, minHeight: DS.ExploreCover.spotlightHeight, fallback: item.poster,
                 fadesTop: false, tile: true) {
            HStack(alignment: .bottom, spacing: DS.Space.s4) {
                if let rank = item.rank {
                    RankNumber(rank: rank, tint: tint)
                        .accessibilityHidden(true)
                }
                SceneMark(item: item, name: name)
                    .frame(maxWidth: DS.Size.cardMax * DS.ExploreCover.spotlightLogoScale,
                           maxHeight: DS.Size.logoHero * DS.ExploreCover.spotlightLogoScale, alignment: .bottomLeading)
                    .id(item.imdb + name)
            }
        }
        .contentShape(Rectangle())
        .pointerHover(.lift)
    }
}
