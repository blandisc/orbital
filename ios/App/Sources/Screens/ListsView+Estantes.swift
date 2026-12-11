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

    /// NM-A (3 dic 2026): el nombre una sola vez, sobre el arte. Abajo, lo que sirve: «T2 E6 · Episodio nuevo».
    static func newCaption(_ s: Suggestion, reason: Text) -> Text {
        guard let next = s.next else { return reason }
        return Text("T\(next.season) E\(next.episode) · \(reason)")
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
}
