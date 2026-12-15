import SwiftUI
import OrbitalCore

struct GamesTVRoute: Hashable {}

/// Todos tus juegos que viven en la TV, separados por consola (Fer, 15 dic 2026: «si ves que en tu iPhone tiene una flechita
/// que te muestra a todos, en la TV también debería estar una flechita que te muestra en todos separado por consola»). La
/// abre el encabezado de «En la TV» en Juegos, como «En tu iPhone» abre los suyos. Cada consola en su tira, la más jugada
/// primero (`consolesByPlay`); su encabezado abre la página de esa consola.
struct GamesTVView: View {
    @Environment(GamesCatalog.self) private var catalog

    var body: some View {
        let consoles = catalog.consolesByPlay.filter { !Self.onTV(catalog.games(of: $0)).isEmpty }
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Layout.betweenSections) {
                ForEach(consoles) { console in
                    let games = GameOrder.recent.apply(Self.onTV(catalog.games(of: console)))
                    VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                        NavigationLink(value: GameConsoleRoute(console: console)) {
                            DSSectionHead(title: Text(console.name), count: games.count, chevron: true)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, DS.Space.gutter)
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                                ForEach(games) { game in
                                    NavigationLink(value: GameRoute(id: game.id)) { GameBox(game: game, slot: GameBox.slot(games)).frame(width: DS.Games.boxWidth) }
                                        .buttonStyle(.plain)
                                }
                            }
                            .scrollTargetLayout()
                        }
                        .rowEdge(.bleeds)
                        .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
                        .scrollTargetBehavior(.viewAligned)
                        .pagingArrows()
                        .edgeBump()
                    }
                }
            }
            .padding(.top, DS.Layout.screenTop)
            .padding(.bottom, DS.Layout.screenBottom)
        }
        .background(Backdrop())
        .dsInlineTitle(Text("En la TV"))
    }

    /// Lo que vive en la TV (lo bajado o bajando está en «En tu iPhone»).
    static func onTV(_ games: [GameItem]) -> [GameItem] { games.filter { $0.place == .tv } }
}

extension View {
    /// La página de «En la TV» entera, junto a las demás de Juegos (vive aquí para que `GamesView` no crezca).
    func gamesTVDestination() -> some View { navigationDestination(for: GamesTVRoute.self) { _ in GamesTVView() } }
}
