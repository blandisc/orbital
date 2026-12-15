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

/// SG-A en Explorar (SG-E, Fer, 9 dic 2026: salió de Inicio): la saga, solo si te faltan una o dos (`Saga.pick`).
/// Sin saga no se dibuja nada: ni un bloque vacío, que en la pila de Explorar sumaba otro aire entre secciones (Fer, 14 dic
/// 2026: «encima de "Para hoy" hay mucho espacio»). La carga la pide la pantalla (`ExploreEntradas.load`).
struct HomeSaga: View {
    @Environment(AppEnvironment.self) private var env
    @State private var model = Self.shared
    @MainActor static let shared = ModelObserver(SagaModel(AppEnvironment.shared.services))
    @Environment(\.titleName) private var titleName
    let onOpen: (TitleRoute) -> Void
    /// «Ya no me interesa la saga» también con la de la demostración.
    @State private var dismissed = false

    var body: some View {
        if let saga = (dismissed ? nil : Self.demoSaga) ?? model.model.saga {
            SagaRow(saga: saga, open: { onOpen(route($0)) }, play: { p in Task { await env.play(suggestion(p)) } },
                    markWatched: { p in Task { if await env.markWatched(suggestion(p)) { model.model.markedWatched(p.imdb) } } },
                    dismiss: { dismissed = true; model.model.dismiss() }, wide: HomeBoard.duo)
                .onAppear { if !dismissed, Self.demoSaga == nil { model.model.noteShown() } }   // la saga se cansa (Motor.sagaTired)
        }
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

/// Las piezas de Explorar que se cargan solas y pueden quedar vacías (la saga, «Retoma tus series», «Llega pronto»): sin
/// contenido no existen en la pila (si existieran vacías, la pila les daría su aire y el hueco saldría doble), así que su carga
/// la pide la pantalla, no la pieza.
@MainActor enum ExploreEntradas {
    /// El turno para el que ya se cargaron: una vez por turno, no en cada regreso de una ficha (cada carga tardía empujaba lo
    /// que veías, 15 dic 2026). «Retoma» abre con su copia guardada.
    private static var loadedTurn: Int?

    static func load() async {
        let turn = AppEnvironment.shared.repisa.turn?.number ?? 0
        guard loadedTurn != turn else { return }
        loadedTurn = turn
        async let saga: Void = HomeSaga.shared.model.load()
        async let retoma: Void = HomeRetoma.shared.model.load()
        async let soon: Void = ComingSoonShelf.load()
        async let moment: Void = AppEnvironment.shared.moments.load()
        _ = await (saga, retoma, soon, moment)
    }

    /// Lo pone la pantalla: la carga (una vez por turno) y, con la pantalla abierta, el momento del turno nuevo (12:00 y 19:00).
    struct Loads: ViewModifier {
        @Environment(AppEnvironment.self) private var env
        func body(content: Content) -> some View {
            content
                .task { await ExploreEntradas.load() }
                .task(id: env.moments.turn?.number) {
                    guard env.moments.turn != nil else { return }
                    do { try await Task.sleep(for: .seconds(env.moments.secondsToTurnEnd + 1)) } catch { return }
                    await env.moments.turnOver()
                }
        }
    }
}
