import SwiftUI
import OrbitalCore
import OrbitalModels

extension ListsView {
    /// De dónde viene una fila general: lo de Trakt (recomendadas, tendencias, populares), un complemento (sus catálogos), o
    /// tu Orbital. Lo popular de Cinemeta que todavía manda la consola va sin sello.
    static func shelfSource(_ plan: ShelfPlan, console: Bool) -> ListSource? {
        switch plan.id {
        case "recs", "trend", "popular", "mine", "watchlist": return .trakt
        case "cinemeta": return nil
        default:
            if plan.id.hasPrefix("list:") { return .trakt }
            if plan.id.hasPrefix("addon:") || plan.list.source == ForYouList.addonSource { return .addon }
            if plan.list.source == ListSource.criticsOrigin { return .critics }   // «Aprobadas por la crítica», de la consola
            return console ? .orbital : nil
        }
    }

    /// NM-A (3 dic 2026): el nombre una sola vez, sobre el arte. Abajo, lo que sirve: el capítulo nuevo («T2 E6»). La plataforma
    /// («En Netflix») ya va en la placa sobre el arte: abajo no se repite (EX-3, Fer, 15 dic 2026: salía dos veces).
    static func newCaption(_ s: Suggestion) -> Text? {
        guard let next = s.next else { return nil }
        return Text("T\(next.season) E\(next.episode)")
    }

    /// Por año: cada año con cuatro de sus películas (las premiadas, y si faltan, lo más popular).
    var yearsSection: some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            DSChapterHead(label: Text("Años"), symbol: CollectionSection.years.symbol)
            CenteredCarousel(items: collections.model.years, id: \.self, cardWidth: DS.Collections.yearWidth) { year in
                NavigationLink(value: CollectionRoute(kind: .year, id: String(year))) {
                    YearCard(year: year, posters: collections.model.yearPosters[year] ?? [])
                }
                .buttonStyle(.plain)
                .task { await collections.model.loadYearPosters(year) }
            }
        }
    }

    /// Sin ninguna fuente tuya: lo que está en tendencia en Trakt y una invitación (un botón, no una tarjeta gris).
    @ViewBuilder var sourcesFallback: some View {
        if !observer.model.mosaic.isEmpty {
            Shelf(title: Text("En tendencia"), meta: Text("Lo más visto ahora en Trakt")) {
                ForEach(observer.model.mosaic) { s in
                    ShelfPoster(suggestion: s, style: .plain, inList: false) { dismissed in Task { await observer.model.dismiss(dismissed) } }
                }
            }
        }
        DSEmptyState(symbol: "link", title: Text("Conecta Trakt o tu Orbital"),
                     message: Text("Mi lista, tus recomendaciones y el Top 10 de tus plataformas aparecen aquí.")) {
            NavigationLink(value: SettingsRoute()) { Label("Abrir Ajustes", systemImage: "gearshape") }
        }
    }

    /// Las tres portadas de cada tarjeta de una fila, sin repetir las de las tarjetas de antes (`CoverSpread`).
    static func spread<Key: Hashable>(_ keys: [Key], from items: [Key: [Suggestion]]) -> [Key: [String?]] {
        let picked = CoverSpread.pick(keys.map { items[$0] ?? [] }, count: DS.Collections.coversPerCard, id: \.imdb)
        return Dictionary(zip(keys, picked.map { $0.map { Optional($0.poster) } }), uniquingKeysWith: { a, _ in a })
    }

    /// Sin repetir, en el mismo orden.
    static func distinct(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }
}
