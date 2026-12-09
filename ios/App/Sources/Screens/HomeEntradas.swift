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

/// SG-A en Inicio, justo después de «Seguir viendo» (SG-D1, Fernando, 7 dic 2026): la saga, solo si te faltan una o dos
/// (`Saga.pick`).
struct HomeSaga: View {
    @Environment(AppEnvironment.self) private var env
    @State private var model = ModelObserver(SagaModel(AppEnvironment.shared.services))
    @Environment(\.titleName) private var titleName
    /// El aire sobre la saga (`DS.Layout.betweenSections`, o 0 si no hay nada arriba): va en un bloque sin aire propio.
    var lead: CGFloat = DS.Layout.betweenSections
    let onOpen: (TitleRoute) -> Void
    /// «Ya no me interesa la saga» también con la de la demostración.
    @State private var dismissed = false

    var body: some View {
        // Un VStack (no un Group): vacío sigue existiendo y su `.task` corre.
        VStack(spacing: 0) {
            if let saga = (dismissed ? nil : Self.demoSaga) ?? model.model.saga {
                SagaRow(saga: saga, open: { onOpen(route($0)) }, play: { p in Task { await env.play(suggestion(p)) } },
                        markWatched: { p in Task { if await env.markWatched(suggestion(p)) { model.model.markedWatched(p.imdb) } } },
                        dismiss: { dismissed = true; model.model.dismiss() }, wide: HomeBoard.duo)
                    .padding(.top, lead)
                    .onAppear { if !dismissed, Self.demoSaga == nil { model.model.noteShown() } }   // la saga se cansa (Motor.sagaTired)
            }
            // Sin saga no hay nada: el bloque que la contiene no tiene aire propio, así que no queda un hueco doble.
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

    private func suggestion(_ p: SagaPart) -> Suggestion {
        Suggestion(kind: "movie", imdb: p.imdb, title: p.title, year: p.year, runtime: p.runtime,
                   poster: String(format: ForYou.metahubPoster, p.imdb), wide: String(format: ForYou.metahubBackground, p.imdb), reason: .watching)
    }

    private func route(_ p: SagaPart) -> TitleRoute {
        TitleRoute(kind: "movie", metaID: p.imdb, title: p.title, poster: String(format: ForYou.metahubPoster, p.imdb))
    }
}

/// «Decide por mí» en Inicio (DE2, 13 nov 2026): a lo ancho en el iPhone y el Duo abierto (partida en el pliegue, `DecideDoor`);
/// con espacio (C6), una tarjeta. Va un lugar después de la saga (`HomeView.lowerRows`), nunca pegada a ella.
struct HomeDecideSlot: View {
    let open: (TitleRoute) -> Void
    var body: some View {
        DecideHomeRow(compact: WindowMetrics.roomy && !HomeBoard.duo, open: open)
            .frame(maxWidth: HomeBoard.duo ? nil : WindowMetrics.roomy ? DS.HomeBoard.decideWidth + 2 * DS.Space.gutter : nil, alignment: .leading)
            .padding(.horizontal, WindowMetrics.roomy && !HomeBoard.duo ? DS.Space.gutter : 0)
    }
}
