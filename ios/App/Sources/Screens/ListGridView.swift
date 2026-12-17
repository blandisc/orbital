import SwiftUI
import OrbitalCore
import OrbitalModels

/// Una lista abierta completa (cuadrícula), «Próximos estrenos» y los rankings de una plataforma.

/// La lista completa de un estante, en cuadrícula (el mismo título y logo del encabezado que se tocó).
struct ListGridView: View {
    var observer: ModelObserver<ParaTiModel>
    var collections: ModelObserver<CollectionsModel>
    let shelfID: String
    @Environment(AppEnvironment.self) private var env
    /// «Editar»: cada póster con su «−» (solo en tus listas: Mi lista y las tuyas de Trakt).
    @State private var editing = false
    @State private var adding = false
    private var model: ParaTiModel { observer.model }
    private var personal: Bool { ["watchlist", "mine", ForYou.favoritesList].contains(shelfID) || shelfID.hasPrefix("list:") || shelfID.hasPrefix("lb:") }
    private var editable: Bool { TitleActions.isEditable(listID: shelfID) && env.services.trakt?.linked == true }

    private func poster(_ s: Suggestion, _ plan: ShelfPlan, width: CGFloat) -> some View {
        PlanPoster(suggestion: s, plan: plan, model: model, style: plan.style == .top10 ? .platform : plan.style, width: width)
            .listEditable(editing: editing, listName: shelfTitle(plan), menu: false, remove: editable ? { remove(s, plan) } : nil)
    }

    private func remove(_ s: Suggestion, _ plan: ShelfPlan) {
        let model = model
        Task { await env.edit(s, list: plan.id, name: plan.title, add: false) { shown in model.setShown(s, inList: plan.id, shown: shown) } }
    }

    /// «Agregar a …»: agrega (o quita, si ya estaba) y la cuadrícula cambia al instante.
    private func addSheet(_ plan: ShelfPlan) -> some View {
        let model = model, env = env
        return AddToListSheet(listName: shelfTitle(plan), search: { await env.titles.searchTitles($0) },
                              contains: { id in model.items(for: plan).contains { $0.imdb == id } }, online: { env.isOnline }) { r in
            let s = TitleActions.suggestion(r, listID: plan.id)
            let add = !model.items(for: plan).contains { $0.imdb == s.imdb }
            await env.edit(s, list: plan.id, name: plan.title, add: add) { shown in model.setShown(s, inList: plan.id, shown: shown) }
        }
    }

    var body: some View {
        ScrollView {
            if let plan = model.shelves.first(where: { $0.id == shelfID }) {
                VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                    // LI-A: el logo de su plataforma (si lo tiene) grande, su nombre en letra de título y su renglón.
                    if plan.style != .plain, let logo = plan.list.logo {
                        DSPageHeader(style: .inside(plan.title), title: shelfTitle(plan), detail: shelfMeta(plan)) { DSPlatformLogo(url: logo) }
                    } else {
                        let detail = personal ? Text(verbatim: shelfID.hasPrefix("lb:") ? "Letterboxd" : "Trakt") : shelfMeta(plan)
                        DSPageHeader(style: personal ? .inside(long: true) : .inside(plan.title), title: shelfTitle(plan), detail: detail) { EmptyView() }
                    }
                    let items = model.items(for: plan)
                    if items.isEmpty && !model.isLoading(shelf: plan) && !env.isOnline {
                        // Sin conexión nunca se ve como vacío (GD2): lo dice y ofrece «Reintentar».
                        DSErrorState(offline: true) { Task { await model.load() } }
                    } else if items.isEmpty && !model.isLoading(shelf: plan) {
                        DSEmptyState(symbol: "tray", title: Text("Nada por aquí por ahora"))
                    } else if plan.style == .top10 {
                        // Un ranking se lee en su orden: sin ordenar, pero sí se filtra (cada uno guarda su puesto).
                        FilteredRanking(items: items, collections: collections.model) { shown in
                            DSPosterGrid(items: shown) { s, width in poster(s, plan, width: width) }
                        }
                    } else {
                        SortableGrid(listID: plan.id, items: items, collections: collections.model, watched: { await collections.model.watchedIDs() },
                             imdbRatings: { items in await collections.model.imdbRatings(items.map { ($0.kind, $0.imdb) }) },
                                     loading: model.isLoading(shelf: plan)) { s, width in poster(s, plan, width: width) }
                    }
                }
                .padding(.bottom, DS.Layout.screenBottom)
                .toolbar { if editable { ListEditToolbar(editing: $editing) { adding = true } } }
                .appSheet(isPresented: $adding) { addSheet(plan) }
            }
        }
        .scrollEdgeEffectStyle(.hard, for: .top)   // el título flota: lo de debajo se tapa (en la Mac el borde suave no se nota)
        .listInside(title: shelf.map(shelfTitle) ?? Text(verbatim: ""), art: personal ? nil : shelf.flatMap { ListInsideArt.pick(model.items(for: $0)) })   // LI-A, como la TV
    }

    private var shelf: ShelfPlan? { model.shelves.first { $0.id == shelfID } }
}

/// A dónde lleva una tarjeta de «Tus plataformas».
struct PlatformRoute: Hashable { var brand: String }

/// Los rankings de una plataforma: su logo con su brillo arriba y, por ranking (Top 10 de Netflix, tendencia de JustWatch;
/// series y películas), los pósters con su número grande en el color de la plataforma. Tocar uno abre su ficha.
struct PlatformRankingsView: View {
    @Environment(\.titleName) var titleName
    @Environment(AppEnvironment.self) private var env
    var observer: ModelObserver<ParaTiModel>
    let hub: PlatformHub
    private var model: ParaTiModel { observer.model }
    /// «Series» o «Películas» (pestañas grandes) y cuál de sus listas (pestañas de texto con el subrayado de la marca).
    @State private var kind: String?
    @State private var source: PlatformRanking.Source?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var kinds: [String] { ["series", "movie"].filter { k in hub.rankings.contains { $0.kind == k } } }
    private var currentKind: String { kind ?? kinds.first ?? "series" }
    private var sources: [PlatformRanking.Source] {
        var seen = Set<String>()
        return hub.rankings.filter { $0.kind == currentKind }.map(\.source).filter { seen.insert($0.rawValue).inserted }
    }
    private var current: PlatformRanking? {
        let wanted = source.flatMap { s in sources.contains(s) ? s : nil } ?? sources.first
        return hub.rankings.first { $0.kind == currentKind && $0.source == wanted }
    }

    var body: some View {
        let tint = DS.PlatformTint.color(hub.brand)
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                // LI-A: su logo grande con su brillo, su nombre en letra de título y de dónde sale el ranking.
                DSPageHeader(style: .row, title: Text(verbatim: hub.name), detail: current.map { rankingSource($0) }) {
                    PlatformLogoTile(url: hub.logo, name: hub.name, size: DS.PlatformFan.headerLogo, radius: DS.Radius.lg, tint: tint,
                                     glow: DS.PlatformFan.headerGlow)
                }
                .padding(.horizontal, DS.Space.gutter)
                .padding(.top, DS.Layout.screenTop)
                .exploreHeader(.ranking, film: nil)
                // Películas · Series: el filtro de toda la app.
                if kinds.count > 1 {
                    DSKindFilter(kind: Binding(get: { currentKind }, set: { new in withAnimation(DS.Motion.base(reduceMotion)) { kind = new } }), includeAll: false)
                        .padding(.horizontal, DS.Space.gutter)
                }
                // Sus listas, como pestañas de texto con el subrayado en el color de la plataforma.
                if sources.count > 1, let current {
                    HStack(spacing: DS.Space.s6) {
                        ForEach(sources, id: \.rawValue) { src in
                            Button { withAnimation(DS.Motion.base(reduceMotion)) { source = src } } label: {
                                VStack(spacing: DS.Space.s2) {
                                    sourceName(src).recipe(.labelLarge, color: src == current.source ? DS.text : DS.textMuted)
                                    Capsule().fill(src == current.source ? tint : .clear).frame(height: DS.PlatformFan.tabUnderline)
                                }
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(minHeight: DS.Size.touchTarget)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(src == current.source ? .isSelected : [])
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, DS.Space.gutter)
                }
                if let current { grid(current, tint: tint) }
            }
            .padding(.bottom, DS.Layout.screenBottom)
        }
        .scrollEdgeEffectStyle(.hard, for: .top)   // el título flota: lo de debajo se tapa (en la Mac el borde suave no se nota)
        .listInside(title: Text(verbatim: hub.name), art: current.flatMap { ListInsideArt.pick(model.items(for: $0)) }, tint: tint)
        .task { await model.loadRankings(hub) }
    }

    /// La lista en cuadrícula de dos, con el número grande en el color de la plataforma y su brillo (como hoy).
    @ViewBuilder private func grid(_ ranking: PlatformRanking, tint: Color) -> some View {
        let items = model.items(for: ranking)
        // Ya terminó y no trajo nada: lo dice (antes la página se quedaba en blanco).
        if items.isEmpty && !model.isLoading(ranking: ranking) {
            DSEmptyState(symbol: "tray", title: Text("Hoy no hay ranking de este servicio."))
        }
        FilteredRanking(items: items, collections: env.collections, showsKindFilter: false) { shown in
        if let first = shown.first {
            let name = titleName(first.title, id: first.imdb, kind: first.kind)
            TitleNavigationLink(route: first.route) {
                GenreSpotlight(item: first, name: name, tint: tint)
            }
            .buttonStyle(DSPressStyle(media: true))
            .accessibilityLabel(Text(verbatim: name))
            .accessibilityValue(first.rank.map { Text("Puesto \($0)") } ?? Text(verbatim: ""))
            .accessibilityIdentifier("platform-spotlight")
            .padding(.horizontal, DS.Space.gutter)
            .padding(.vertical, DS.Space.s2)
            if first.isNew || (first.movement ?? 0) != 0 {
                MovementBadge(movement: first.movement, isNew: first.isNew).padding(.horizontal, DS.Space.gutter)
            }
        }
        LazyVGrid(columns: DS.Poster.rankedColumns(spacing: DS.Space.s2), spacing: DS.Space.s6) {
            if items.isEmpty && model.isLoading(ranking: ranking) { ShelfSkeleton() }
            ForEach(Array(shown.enumerated().dropFirst()), id: \.element.id) { index, s in
                TitleNavigationLink(route: s.route) {
                    RankedPosterCard(rank: s.rank ?? index + 1, title: titleName(s.title, id: s.imdb, kind: s.kind), poster: s.poster, fallback: s.posterFallback, movement: s.movement, isNew: s.isNew, tint: tint, zoom: s.route)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, DS.Space.gutter)
        }
        .id(ranking.id)
        .transition(.opacity)
    }

    private func sourceName(_ source: PlatformRanking.Source) -> Text {
        switch source { case .netflixTop10: Text("Top 10"); case .justWatch: Text("Tendencia"); case .popular: Text("Lo más popular") }
    }

    private func rankingSource(_ ranking: PlatformRanking) -> Text {
        switch ranking.source {
        case .netflixTop10: Text("Esta semana")
        case .justWatch: Text("JustWatch · hoy")
        case .popular: Text("TMDB")
        }
    }
}
