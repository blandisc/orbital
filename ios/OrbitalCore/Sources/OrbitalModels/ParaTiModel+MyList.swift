import Foundation
import OrbitalCore

extension ParaTiModel {
    /// Mi lista cambió en otra pantalla (la ficha, Inicio, Guardado): su estante y el widget del mosaico lo reflejan ya
    /// (30 nov 2026; antes hasta recargar). `ParaTiFavoritesTests.testMiListaCambiadaEnOtraPantallaSeVeAlMomento`.
    func listenToMyList() {
        notifications.observe(WatchService.myListChanged) { [weak self] note in
            guard let info = note.userInfo, let id = info["metaID"] as? String, let add = info["add"] as? Bool else { return }
            let kind = info["kind"] as? String ?? "movie", poster = info["poster"] as? String ?? ""
            let s = Suggestion(kind: kind, imdb: id, title: info["title"] as? String ?? "",
                               poster: poster.isEmpty ? String(format: ForYou.metahubPoster, id) : poster,
                               wide: String(format: ForYou.metahubBackground, id), reason: .inWatchlist)
            MainActor.assumeIsolated { self?.setShown(s, inList: "watchlist", shown: add) }
        }
    }
}
