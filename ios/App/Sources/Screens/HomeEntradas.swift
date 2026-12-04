import SwiftUI
import OrbitalCore
import OrbitalModels

/// Lo que las entradas de Inicio (EN3, EN6) necesitan de un título, aparte de `HomeView` (tope de `FileBudgetTests`).
extension HomeItem {
    /// EN3: el fotograma del capítulo (metahub, arte oficial); sin capítulo, el fondo de la serie o la película.
    var still: String? {
        if kind != "movie", metaID.hasPrefix("tt"), let season, let episode {
            return "https://episodes.metahub.space/\(metaID)/\(season)/\(episode)/w780.jpg"
        }
        return background ?? poster
    }
    /// «T4 E4»: el que sigue después de este capítulo.
    func after(_ label: (Int, Int) -> String) -> String? {
        guard kind != "movie", let season, let episode else { return nil }
        return label(season, episode + 1)
    }
}

/// EN6 en Inicio: la saga en mosaico, solo si te faltan una o dos (`Saga.pick`).
struct HomeSaga: View {
    @State private var model = ModelObserver(SagaModel(AppEnvironment.shared.services))
    @Environment(\.titleName) private var titleName
    let onOpen: (TitleRoute) -> Void

    var body: some View {
        // Un VStack (no un Group): vacío sigue existiendo y su `.task` corre.
        VStack(spacing: 0) {
            if let saga = Self.demoSaga ?? model.model.saga { SagaMosaic(saga: saga, open: { onOpen(route($0)) }) }
        }
        .task { await model.model.load() }
    }

    /// La saga de `-demo-saga N` (títulos reales de la demostración).
    static var demoSaga: Saga? {
        guard let n = Demo.sagaSize else { return nil }
        let pool = DemoHTTPClient.demoIMDb
        let watched = Demo.sagaHalf ? n / 2 : n - 1
        let parts = (0..<min(max(n, 2), pool.count)).map { i in
            SagaPart(imdb: pool[i].0, title: pool[i].1, year: 2000 + i, watched: i < watched)
        }
        return Saga(name: "\(pool[0].1) - Colección", parts: parts, next: parts[min(watched, parts.count - 1)])
    }

    private func route(_ p: SagaPart) -> TitleRoute {
        TitleRoute(kind: "movie", metaID: p.imdb, title: p.title, poster: String(format: ForYou.metahubPoster, p.imdb))
    }
}
