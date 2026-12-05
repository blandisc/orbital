import OrbitalCore
import SwiftUI

/// Lo que la portada de Juegos necesita saber del desplazamiento (JH-B). Es una clase observable aparte para que solo la barra lo
/// lea: la pantalla no se repinta en cada cuadro del deslizar.
@Observable
final class GamesHeroScroll {
    /// Cuánto se ha desplazado la página (0 arriba).
    var distance: CGFloat = 0
    /// Lo que mide la portada grande.
    var heroHeight: CGFloat = 0
    /// Qué juego de la portada está al frente.
    var slot: Int?

    /// De 0 (portada grande a la vista) a 1 (solo la barra), atado al dedo.
    var progress: CGFloat {
        let height = max(heroHeight, 1)
        let start = height * DS.Games.heroBarStart, end = height * DS.Games.heroBarEnd
        return min(max((distance - start) / max(end - start, 1), 0), 1)
    }
}

/// JH-B (Fer, 5 dic 2026: «que no desaparezca cuando le des para abajo»): la portada de Juegos nunca sale de la pantalla. Al
/// bajar, queda una barra fija arriba con la miniatura del juego, su nombre y el mismo botón; al volver arriba, regresa la
/// portada grande. Sale atada al dedo, como el encabezado de un álbum en Música o de Apple TV; con «Reducir movimiento» solo se
/// funde, sin encogerse.
struct GamesHeroBar: View {
    let games: [GameItem]
    let scroll: GamesHeroScroll
    let open: (GameRoute) -> Void
    let play: (GameItem) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let progress = scroll.progress
        if progress > 0 { bar(progress) }   // arriba, ni existe: lo grande es lo único que se ve (y lo único que lee VoiceOver)
    }

    @ViewBuilder private func bar(_ progress: CGFloat) -> some View {
        let game = games[min(scroll.slot ?? 0, games.count - 1)]
        let art = (game.art.hero ?? game.art.cover)?.absoluteString
        HStack(spacing: DS.Space.s2) {
            GameArt(title: game.title, url: game.art.cover ?? game.art.hero, showsTitle: false, whole: true, maxPoints: DS.Games.heroBarArtWidth * 3)
                .aspectRatio(DS.Games.boxAspect, contentMode: .fit)
                .frame(width: DS.Games.heroBarArtWidth)
                .clipShape(.rect(cornerRadius: DS.Radius.sm, style: .continuous))
                .accessibilityHidden(true)
            Text(game.title).recipe(.label, color: DS.text).lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
                .frame(maxWidth: .infinity, alignment: .leading)
            GamesHeroAction(game: game, art: art, compact: true, open: open, play: play)
        }
        .padding(.horizontal, DS.Space.s4).padding(.vertical, DS.Space.s2)
        .background(DS.backdropDeep, in: RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))   // lo que pasa por debajo no se lee a través
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
        .padding(.horizontal, DS.Space.gutter)
        .contentShape(.rect)
        .onTapGesture { open(GameRoute(id: game.id)) }
        .opacity(progress)
        .scaleEffect(reduceMotion ? 1 : DS.Games.heroBarScale + (1 - DS.Games.heroBarScale) * progress, anchor: .top)
        .allowsHitTesting(progress > 0.5)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("games-hero-bar")
        .accessibilityHidden(progress <= 0.5)
    }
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
            WithArtColors(url: art) { colors in
                Button { play(game) } label: { (compact ? Label("Jugar", systemImage: "play.fill") : Label("Jugar aquí", systemImage: "play.fill")).lineLimit(1).minimumScaleFactor(DS.Games.factShrink) }   // PJ-A: dice dónde
                    .dsArtButton(colors)
                    .accessibilityIdentifier("\(prefix)-play")
            }
        } else if game.shelf == .canDownload {   // la que falló no ofrece «Bajar» como si nunca se hubiera bajado
            // PJ4-A (Fernando, 30 nov 2026): lo que se puede bajar lo ofrece aquí mismo; si no cabe, la ficha lo dice con «Ver qué quitar».
            WithArtColors(url: art) { colors in
                Button { download() } label: {
                    (compact ? Label("Bajar", systemImage: "arrow.down.circle") : Label("Bajar de la TV · \(game.sizeText)", systemImage: "arrow.down.circle")).lineLimit(1).minimumScaleFactor(DS.Games.factShrink)
                }
                .dsArtButton(colors)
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
