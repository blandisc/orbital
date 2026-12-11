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
