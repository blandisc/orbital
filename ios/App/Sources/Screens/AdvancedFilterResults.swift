import SwiftUI
import OrbitalCore
import OrbitalModels

/// Los resultados del filtro avanzado, en su propia pantalla dentro de Buscar (a pantalla completa, y una ficha se abre
/// encima sin cerrar nada): arriba lo filtrado en cuadritos con ícono (tocar uno reabre el cajón en ese filtro; mantenerlo
/// presionado lo quita) y «＋ Filtro»; abajo, el renglón de toda lista (el orden a la vista y el botón de filtros); la
/// cuadrícula de pósters con su calificación, año y duración, por páginas al bajar.
struct FilterResultsView: View {
    @Environment(\.titleName) var titleName
    let model: AdvancedFilterModel
    /// El cajón está abierto encima: lo que cambies ahí se busca al cerrarlo, no con cada toque (antes cada mosaico lanzaba
    /// una búsqueda que competía con la cuenta del cajón).
    var editing = false
    /// Reabre el cajón (en ese filtro, o sin nada abierto).
    let edit: (FilterPage?) -> Void
    @Environment(AppEnvironment.self) private var env
    @State private var openTitle: TitleRoute?

    var body: some View {
        let _ = model.track()
        let language = env.services.appSettings.uiLanguage
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                // RS-B (Fer, 14 dic 2026): como una colección abierta de la TV, «Con tu filtro» en grande y debajo la cifra («24
                // títulos», «… antes de quitar las que ya viste»); lo filtrado, en los cuadritos. Para VoiceOver, un solo encabezado.
                DSPageHeader(style: .inside(long: false), title: Text("Con tu filtro"),
                             detail: ResultCountHeader.line(count: model.count, upTo: model.countUpTo,
                                                            beforeWatched: model.filter.hideWatched && model.filter.awards.isEmpty, language: language)) { EmptyView() }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("filter-total")
                ScrollView(.horizontal, showsIndicators: false) {   // sin flechas: cuadros del filtro
                    HStack(spacing: DS.Space.s2) {
                        ForEach(squares(language), id: \.id) { s in
                            FilterSummarySquare(symbol: s.symbol, title: s.title, hue: s.hue, edit: { edit(s.page) }, remove: s.remove)   // no-es-título: el resumen de un filtro
                                .accessibilityIdentifier("filter-square-\(s.id)")
                        }
                        FilterSummarySquare(symbol: "plus", title: Text("Filtro"), edit: { edit(nil) }).accessibilityIdentifier("filter-edit")
                    }
                    .padding(.horizontal, DS.Space.gutter)
                }
                .rowEdge(.bleeds)
                sortRow
                if !model.filter.awards.isEmpty {
                    Text("Con premios cuentan el formato, la época y lo que ya viste.").recipe(.caption, color: DS.textMuted)
                        .padding(.horizontal, DS.Space.gutter)
                }
                LazyVGrid(columns: DS.Fold.columns(minimum: DS.Filter.resultWidth, spacing: DS.Space.s2) ?? [GridItem(.adaptive(minimum: DS.Filter.resultWidth), spacing: DS.Space.s2)], spacing: DS.Space.s4) {
                    ForEach(model.results) { s in
                        Button { openTitle = s.route } label: { cell(s).perfTag("filter.grid") }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("filter-result")
                            .onAppear { if s.id == model.results.last?.id { Task { await model.more() } } }
                    }
                }
                .padding(.horizontal, DS.Space.gutter)
                if model.isLoading { DSLoadingState() }
                // La página siguiente no llegó: se dice y se puede pedir otra vez (antes la cuadrícula acababa sin más).
                else if model.moreFailed { DSErrorState(offline: !env.isOnline, fills: false) { Task { await model.more() } } }
            }
            .padding(.bottom, DS.Space.s4)
        }
        .overlay {
            // Los premios vienen con la app: sin la clave de TMDB sí cargan, y el aviso de la clave ya no los tapa.
            if !model.available, model.filter.awards.isEmpty {
                DSEmptyState(symbol: "key", title: Text("Falta la clave de TMDB"), message: Text("Agrégala en Ajustes › Cuentas para buscar con filtros."))
            } else if model.letterboxdDown, model.results.isEmpty {
                // OI-3: un error trae su arreglo a la mano (antes solo decía «intenta de nuevo»).
                DSEmptyState(symbol: "wifi.slash", title: Text("Letterboxd no contestó. Intenta de nuevo en un momento."), message: Text("Quita las estrellas de Letterboxd para ver los resultados de TMDB.")) {
                    Button("Reintentar", systemImage: "arrow.clockwise") { Task { await model.search() } }
                }
            } else if model.failed {
                DSErrorState(offline: !env.isOnline) { Task { await model.search() } }
            } else if let nothing = model.filter.nothing {
                // No se buscó nada, y se dice por qué (antes, «Nada con esos filtros»).
                switch nothing {
                case .noMovieFits:
                    DSEmptyState(symbol: "clock", title: Text("No cabe ninguna película antes de esa hora"), message: Text("Elige una hora más tarde o busca series."))
                case .seriesGenres(let titles):
                    DSEmptyState(symbol: DS.Symbol.sortFilter, title: Text("TMDB no tiene \(ListFormatter.localizedString(byJoining: titles.map { FilterCatalog.genreTitle($0, language: language) })) en series"),
                                 message: Text("Busca películas o elige otro género.")) {
                        // C7 aquí también: con «Todos», «Cambiar a «Cualquiera»» trae las series de los géneros que sí existen.
                        if let rescue = model.rescue {
                            FilterRescueLine(rescue: rescue, context: FilterContext(filter: model.filter, platforms: model.platforms, language: language)) { model.filter = rescue.filter }
                        }
                    }
                }
            } else if model.results.isEmpty, !model.isLoading {
                DSEmptyState(symbol: DS.Symbol.sortFilter, title: Text("Nada con esos filtros"), message: Text("Quita alguno de arriba para ver más opciones.")) {
                    // C7 (BA-G, como la TV): la salida que devuelve más, con su número.
                    if let rescue = model.rescue {
                        FilterRescueLine(rescue: rescue, context: FilterContext(filter: model.filter, platforms: model.platforms, language: language)) { model.filter = rescue.filter }
                    }
                }
            }
        }
        .listInside(title: Text("Con tu filtro"), art: ListInsideArt.pick(model.results))   // RS-B: el fondo y la barra de toda lista abierta
        .openingTitles(item: $openTitle)
        // Quitaste un filtro, cambiaste el orden o cerraste el cajón: otra vez desde la primera página (si cambió algo). El orden
        // de los géneros no vuelve a buscar.
        .task(id: SearchKey(filter: model.filter.withoutClock.withCatalogOrder, editing: editing)) {
            guard !editing else { return }
            Perf.mark("filter.task")
            await model.search()
        }
        .onChange(of: model.results.isEmpty) { _, empty in if !empty { Perf.mark("filter.rows") } }   // con `-perf`: llegaron las celdas
        .onAppear { Perf.begin("filter"); Perf.mark("filter.shown") }   // con `-perf`: de abrir los resultados a ver los pósters
    }

    private func cell(_ s: Suggestion) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            PosterView(url: s.poster, title: titleName(s.title, id: s.imdb, kind: s.kind))
                .overlay(alignment: .bottomLeading) {
                    // Con Letterboxd, su promedio (en su verde); si no, el de TMDB.
                    if let r = s.letterboxdRating ?? s.tmdbRating {
                        Label { Text(verbatim: FilterText.number((r * 10).rounded() / 10)) } icon: { Image(systemName: "star.fill") }
                            .recipe(.badge, color: s.letterboxdRating != nil ? DS.Letterboxd.leaf : DS.paper)
                            .padding(.horizontal, DS.Space.s2).padding(.vertical, DS.Space.s1 / 2)
                            .background(DS.badgeBackground, in: Capsule())
                            .padding(DS.Space.s1)
                    }
                }
            // El pie de LI-A (como `TitleLink` en una lista): el nombre y «2018 · 2 h 7 min» en letra de dato, un renglón cada uno
            // (sin año, el renglón se queda: los de la fila quedan a la misma altura).
            Text(verbatim: titleName(s.title, id: s.imdb, kind: s.kind)).recipe(.data, color: DS.text).lineLimit(1)
                .dsClamp("el nombre de un póster: el ancho es el del póster")
            facts(s).recipe(.data, color: DS.textMuted).lineLimit(1).minimumScaleFactor(DS.ListInside.titleMinScale)
        }
    }

    /// «2018 · 2 h 7 min» (lo que falte, no se dice).
    private func facts(_ s: Suggestion) -> Text {
        var parts: [String] = []
        if let y = s.year { parts.append(String(y)) }
        if let m = s.runtime, m > 0 { parts.append(Strings.duration(m)) }
        return Text(verbatim: parts.isEmpty ? " " : parts.joined(separator: " · "))
    }

    private struct SearchKey: Equatable { let filter: AdvancedFilter; let editing: Bool }

    /// El orden a la vista, a la izquierda, y el botón de filtros a la derecha: el renglón de toda lista (`ListControlsRow`).
    /// Antes el orden vivía escondido en la barra, con el ícono de «Ordenar y filtrar» (Fer no lo encontró, 13 dic 2026).
    /// Ordenar no cambia cuántos salen (`AdvancedFilterRuleTests`).
    private var sortRow: some View {
        let f = model.filter
        return ListControlsRow {
            DSSortMenu(selection: Binding(get: { f.letterboxdSort || f.sort != .letterboxd ? f.sort : .rating }, set: { model.filter.sort = $0 }),
                       options: f.sorts, name: Self.sortName)
                .accessibilityIdentifier("filter-sort")
        } kind: {
            EmptyView()
        } trailing: {
            DSFiltersButton(count: f.activeCount) { edit(nil) }
                .accessibilityLabel(Text("Filtros"))
                .accessibilityIdentifier("filter-edit-all")
        }
        .padding(.horizontal, DS.Space.gutter)
    }

    /// Cómo se llama cada orden (con las palabras de las demás listas, `ListSort.label`).
    static func sortName(_ sort: AdvancedFilter.Sort) -> Text {
        switch sort {
        case .popular: Text("Más populares")
        case .rating: Text("Mejor calificadas")
        case .votes: Text("Más votadas")
        case .newest: Text("Año: más nuevas")
        case .oldest: Text("Año: más viejas")
        case .letterboxd: Text("Mejor calificadas en Letterboxd")
        }
    }

    private struct Square { let id: String; let page: FilterPage?; let symbol: String; let title: Text; let remove: () -> Void; var hue: Color { page?.hue ?? DS.text } }

    /// Lo puesto, un cuadrito por filtro, con cómo quitarlo.
    private func squares(_ language: String) -> [Square] {
        let f = model.filter
        let context = FilterContext(filter: f, platforms: model.platforms, language: language)
        var out: [Square] = []
        if let t = FilterText.format(f) {
            out.append(Square(id: "format", page: nil, symbol: KindGlyph.symbol(f.format == .movie ? "movie" : "series"), title: t) {
                model.filter.format = .all; model.filter.seriesStatus = .any
            })
        }
        for page in FilterPage.main + FilterPage.more {
            guard let t = FilterText.value(page, context) else { continue }
            out.append(Square(id: page.rawValue, page: page, symbol: page.symbol, title: t) { remove(page) })
        }
        if f.hideWatched {
            out.append(Square(id: "hide-watched", page: nil, symbol: "eye.slash", title: Text("Sin lo que ya viste")) { model.filter.hideWatched = false })
        }
        return out
    }

    private func remove(_ page: FilterPage) {
        switch page {
        case .genre: model.filter.genres = []; model.filter.excluded = []; model.filter.genreMatch = .all
        case .era: model.filter.years = nil; model.filter.spread = false
        case .length: model.filter.length = .any
        case .rating: model.filter.minRating = nil; model.filter.minLetterboxd = nil
        case .fame: model.filter.fame = .any
        case .place: model.filter.providers = []
        case .origin: model.filter.countries = []
        case .awards: model.filter.awards = []
        case .studio: model.filter.studios = []
        }
    }
}
