import Foundation
import OrbitalCore

/// Cada estante abre con algo nuevo (3 dic 2026, prueba del motor en el iPhone: Separación y Duna abrían casi todas las filas
/// de Explorar, porque «En tendencia», «Aprobadas por la crítica» y «Nuevo en tus plataformas» se cruzan mucho). Un título que
/// ya abrió un estante de arriba baja al final del siguiente: sigue ahí, pero no lo ves dos veces al primer vistazo. Los
/// rankings (`.top10`) no se tocan: su orden es el puesto.
extension ParaTiModel {
    /// Cuántos de cada estante cuentan como «lo que abre» (los que se ven sin deslizar en el iPhone).
    nonisolated public static let freshLead = 3

    /// Lo que enseña un estante: lo suyo, con lo que ya abrió un estante de arriba al final.
    /// Todos los estantes a la vista se calculan juntos una vez y se guardan hasta que el modelo vuelva a cambiar (`revision`):
    /// cada estante recorría los de arriba, y Explorar lo pedía varias veces por estante en cada pasada (~130 ms de trabas al
    /// armarse escondida al abrir la app en la Mac, 11 dic 2026).
    public func items(for shelf: ShelfPlan) -> [Suggestion] {
        if freshMemo.revision != revision {
            var shown = Set<String>(), all: [String: [Suggestion]] = [:]
            for other in visibleShelves {
                let list = Self.fresh(ownItems(for: other), shown: shown, ranked: other.style == .top10)
                if all[other.id] == nil { all[other.id] = list }
                shown.formUnion(list.prefix(Self.freshLead).map(\.imdb))
            }
            freshMemo = (revision, all)
        }
        return freshMemo.items[shelf.id] ?? ownItems(for: shelf)   // un estante que no está a la vista (Mac, «Ver todo»): tal cual
    }

    /// Sube lo que no se ha visto y baja lo que ya abrió otro estante, sin cambiar el orden dentro de cada grupo.
    nonisolated static func fresh(_ items: [Suggestion], shown: Set<String>, ranked: Bool) -> [Suggestion] {
        guard !ranked, !shown.isEmpty else { return items }
        let new = items.filter { !shown.contains($0.imdb) }
        return new + items.filter { shown.contains($0.imdb) }
    }
}
