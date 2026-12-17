import SwiftUI
import OrbitalModels

/// «Top 10 en …» de Inicio: el título con la pastilla de tipo, una pastilla por servicio y el riel con los diez. Aparte de
/// `HomeView` para que ningún archivo pase su tope (`FileBudgetTests`).
struct HomeTopTen: View {
    let model: HomeModel
    @Binding var topMovies: Bool
    @Environment(\.titleName) private var titleName
    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// A qué pastilla se ancla la fila: la elegida contra el margen (donde se detiene al deslizar), o el principio si es de las
    /// primeras (se ve completa sin mover nada).
    private func pillAnchor(_ brand: String) -> String {
        let all = HomeModel.topServices.map(\.brand)
        return (all.firstIndex(of: brand) ?? 0) <= 1 ? all[0] : brand
    }

    var body: some View {
        model.track()   // se vuelve a pintar con el modelo, como cuando vivía dentro de `HomeView`
        let service = model.topService
        let series = model.top(kind: "series"), films = model.top(kind: "movie")
        let pageKind = model.spotlightKind
        let hasSeries = !series.isEmpty || !model.gaps(kind: "series").isEmpty
        let hasFilms = !films.isEmpty || !model.gaps(kind: "movie").isEmpty
        let movies = pageKind.map { $0 == "movie" } ?? (topMovies && hasFilms || !hasSeries)
        let items = movies ? films : series
        let gaps = model.gaps(kind: movies ? "movie" : "series")
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            // Con letra de accesibilidad la pastilla baja bajo el título (al lado lo empujaba fuera de la pantalla).
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s2))
                                                      : AnyLayout(HStackLayout(alignment: .sectionTitle))
            layout {
                DSSectionHead(title: Text("Top 10 en \(service.name)"),
                              eyebrow: service.weekly ? Text("Lo más visto esta semana") : Text("Lo más visto hoy"), quiet: true)   // la misma frase en todos (23 nov 2026: «te cambia el texto»)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(DS.Size.titleShrink)
                if !typeSize.isAccessibilitySize { Spacer(minLength: DS.Space.s2) }
                // La pastilla junto al título, con ícono (Fernando, 31 oct 2026). Siempre ocupa su lugar (oculta si el servicio
                // solo tiene uno de los dos): al cambiar de servicio nada brinca.
                DSKindFilter(kind: Binding(get: { movies ? "movie" : "series" }, set: { topMovies = $0 == "movie" }), includeAll: false)
                    .opacity(pageKind == nil && hasSeries && hasFilms ? 1 : 0).disabled(pageKind != nil || !hasSeries || !hasFilms)
            }
            .padding(.horizontal, DS.Space.gutter)
            // De qué servicio: una pastilla por cada uno, con su logo (la elegida, con su color). Ancladas: al deslizar se
            // detienen en el borde de una pastilla (nunca a la mitad) y la elegida siempre queda a la vista.
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {   // sin flechas: pastillas de servicio
                    HStack(spacing: DS.Space.s2) {
                        ForEach(HomeModel.topServices) { s in
                            PlatformPill(name: s.name, logo: s.logo, brand: s.brand, selected: s.brand == service.brand) {
                                Task { await model.selectTop(s.brand) }
                            }
                            .id(s.brand)
                            .accessibilityIdentifier("top-\(s.brand)")
                        }
                    }
                    .padding(.vertical, DS.Stroke.selected)   // el anillo de la elegida no se recorta
                    .scrollTargetLayout()
                }
                .rowEdge(.bleeds)   // lo que crece al picarlo (o al dejarlo apretado) no se corta en la orilla del listón
                .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
                // Un riel: solo de lado. Antes la fila tenía unos puntos de más y se podía mover arriba y abajo.
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                .scrollTargetBehavior(.viewAligned)
                // Un riel fijo: tocar una pastilla no recorre la fila (antes saltaba para dejarla al borde). Solo al abrir, si la
                // guardada está lejos, se acerca.
                .onAppear { proxy.scrollTo(pillAnchor(service.brand), anchor: .leading) }
            }
            .dsFeedback(.selection, trigger: service.brand)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                    if items.isEmpty && gaps.isEmpty {
                        if model.loadingTop { ShelfSkeleton() }
                        else {
                            // P2 (sin callejones): dice qué pasó y ofrece el siguiente paso.
                            VStack(alignment: .leading, spacing: DS.Space.s2) {
                                Text("Hoy no hay ranking de este servicio.").recipe(.footnote)
                                Button { Task { await model.reloadTop() } } label: { Text("Reintentar").font(DS.TextRecipe.label.font) }
                                    .dsSecondaryButton().dsControlSize(.large).accessibilityIdentifier("top-retry")
                            }
                            .frame(width: DS.Size.cardMax, alignment: .leading)
                        }
                    }
                    // EN-6A (7 dic 2026): el puesto oficial, nunca renumerado (`officialRanks`); con un ranking mezclado, el
                    // puesto dentro de lo que ves (antes, al quitar las películas, brincaba del 4 al 6: Fernando, 16 nov 2026).
                    // T10-1 B: el puesto que la fuente publica pero no se encontró, con su nombre: tocarlo lo busca.
                    let ranks = HomeModel.officialRanks(items, perKind: service.weekly || !gaps.isEmpty)
                    ForEach(HomeModel.topSlots(items, gaps: gaps, perKind: service.weekly)) { slot in
                        Group {
                            switch slot {
                            case .title(let s, let i, _):
                                TitleNavigationLink(route: s.route) { RankedPosterCard(rank: ranks[i], title: titleName(s.title, id: s.imdb, kind: s.kind), poster: s.poster, fallback: s.posterFallback ?? s.wide, movement: s.movement, isNew: s.isNew, tint: DS.PlatformTint.color(service.brand), zoom: s.route) }
                            case .gap(let g):
                                Button { env.search(g.title) } label: {
                                    RankedPosterCard(rank: g.rank, title: g.title, poster: g.poster, tint: DS.PlatformTint.color(service.brand))   // no-es-título: el puesto sin ficha solo trae su nombre
                                }
                                    .accessibilityLabel(Text("\(g.rank). \(g.title). Buscar"))   // no-es-título: sin ficha
                                    .accessibilityIdentifier("top-gap-\(g.rank)")
                            }
                        }
                        .buttonStyle(.plain)
                        // El Duo abierto: dos puestos por mitad y el pliegue entre los dos (cada puesto, del ancho de una tarjeta de Seguir viendo).
                        .frame(width: DS.Fold.cardWidth(perHalf: 2), alignment: .leading)
                    }
                }
                .scrollTargetLayout()
            }
            .rowEdge(.bleeds)   // lo que crece al picarlo (o al dejarlo apretado) no se corta en la orilla del listón
            .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .pagingArrows()   // C4: ‹ › con el puntero
            .id("\(service.brand)-\(movies)")   // al cambiar, desde el n.º 1
            .transition(.opacity)
        }
        .animation(DS.Motion.base(reduceMotion), value: service.brand)
        .task(id: items.map(\.poster) + gaps.compactMap(\.poster)) {
            ImagePipeline.shared.prefetchPosters(items.map(\.poster) + gaps.compactMap(\.poster))
        }
    }
}
