import OrbitalCore
import SwiftUI

/// Qué juego de la portada de Juegos está al frente.
@Observable
final class GamesHeroScroll {
    var slot: Int?
}

/// El botón de una portada de Juegos (la grande y la barra): «Jugar» si ya corre aquí, «Bajar» si se puede bajar, y si no, lo
/// que está pasando. Uno solo para las dos: la barra solo lo acorta (`compact`).
struct GamesHeroAction: View {
    let game: GameItem
    let art: String?
    /// En la barra: «Jugar» y «Bajar» a secas, sin el tamaño.
    let compact: Bool
    let open: (GameRoute) -> Void
    let play: (GameItem) -> Void
    @Environment(GamesCatalog.self) private var catalog

    var body: some View {
        let prefix = compact ? "games-hero-bar" : "games-hero"
        if game.place == .phone, game.playable {
            Group {
                Button { play(game) } label: { (compact ? Label("Jugar", systemImage: "play.fill") : Label("Jugar aquí", systemImage: "play.fill")).lineLimit(1).minimumScaleFactor(DS.Games.factShrink) }   // PJ-A: dice dónde
                    .dsPrimaryButton()
                    .accessibilityIdentifier("\(prefix)-play")
            }
        } else if game.shelf == .canDownload {   // la que falló no ofrece «Bajar» como si nunca se hubiera bajado
            // PJ4-A (Fernando, 30 nov 2026): lo que se puede bajar lo ofrece aquí mismo; si no cabe, la ficha lo dice con «Ver qué quitar».
            Group {
                Button { download() } label: {
                    (compact ? Label("Bajar", systemImage: "arrow.down.circle") : Label("Bajar de la TV · \(game.sizeText)", systemImage: "arrow.down.circle")).lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
                }
                .dsPrimaryButton()
                .accessibilityIdentifier("\(prefix)-download")
            }
        } else {
            // EJ-A: lo que está pasando, con las mismas palabras de su caja («En pausa · 42 %», no «Bajando»).
            state.recipe(.label, color: compact ? DS.textMuted : DS.onArtSecondary)
                .accessibilityIdentifier("\(prefix)-state")
        }
    }

    private func download() {
        // Sin lugar, o con datos (la ficha pregunta si esperar la wifi): a la ficha.
        if game.neededGigabytes > Double(catalog.freeGigabytes) || GameDownloads.onCellular { open(GameRoute(id: game.id)); return }
        catalog.perform(.bajar, game.id)
    }

    /// La línea cuando no hay botón: cómo va la bajada, que falló o que todavía no corre aquí.
    private var state: Label<Text, Image> {
        let state = game.shelf
        let n = Int((state.fraction ?? 0) * 100)
        return switch state {
        case .downloading: Label { Text("Bajando al iPhone · \(n)\u{00A0}%") } icon: { Image(systemName: "arrow.down.circle") }
        case .preparing: Label("La TV está preparando el juego", systemImage: "hourglass")
        case .paused: Label { Text("En pausa · \(n)\u{00A0}%") } icon: { Image(systemName: "pause.circle") }
        case .waitsWifi: Label { Text("Sigue al tener wifi · \(n)\u{00A0}%") } icon: { Image(systemName: "wifi") }
        case .offline: Label { Text("Sin red · \(n)\u{00A0}%") } icon: { Image(systemName: "wifi.slash") }
        case .failed: Label("No se pudo bajar · ve la ficha", systemImage: "exclamationmark.circle")
        case .notYet: Label("Todavía no corre en el iPhone", systemImage: "nosign")
        case .tvOnly, .canDownload, .ready, .saveNeedsLook: Label("Se juega en la TV", systemImage: "tv")
        }
    }
}
