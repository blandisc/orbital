import OrbitalCore
import OrbitalPartidas
import SwiftUI

/// La pausa de un juego que sigue abierto en su app de consola (Fer, 13 dic 2026: «que le piques y te lleva a Orbital y te
/// saque el menú de pausa»). El botoncito casi invisible de la app de consola (`BotonOrbital`) y el botón de inicio del
/// mando abren `orbital-ios://pausa`: Orbital te recibe con la misma pausa de los juegos de dentro, sobre la foto de donde
/// te quedaste. «Seguir» te regresa al juego, que nunca se cerró; «Volver a Orbital» te deja aquí.
struct GameAwayPause: View {
    let game: GameItem
    let resume: () -> Void
    let stay: () -> Void
    /// D2-C: «Terminar y volver» (la app de la consola cierra el juego y manda tu avance). nil con una app de antes.
    var finish: (() -> Void)?
    @State private var photo: Image?

    var body: some View {
        ZStack {
            DS.video.ignoresSafeArea()
            if let photo {
                photo.resizable().scaledToFit().ignoresSafeArea()
            } else {
                GameArt(title: game.title, url: game.art.hero ?? game.art.cover, showsTitle: false).ignoresSafeArea()
            }
            GamePauseStage(frozen: photo, resume: resume) {
                if let finish {
                    GamePause(title: game.title, keys: [], resume: resume, back: finish, backWord: "Terminar y volver",
                              backHint: Text("Cierra el juego allá y guarda tu avance para la TV"), backSymbol: "stop.circle",
                              resumeWord: "Seguir jugando") { EmptyView() }
                } else {
                    GamePause(title: game.title, keys: [], resume: resume, back: stay) { EmptyView() }
                }
            }
            .playerSheetTint(art: game.colorArt)   // CL-C: la pausa, del color del juego
        }
        .statusBarHidden()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("game-away-pause")
        // PM-A: B también sigue jugando (al soltarla).
        .onAppear { MandoDePausa.tomar { resume() } }
        .onDisappear { MandoDePausa.soltar() }
        .task {
            // La foto que dejó la app al irse (es de este juego si la partida la comparten varios, como el disco de Xbox).
            guard let phone = game.phoneGame, let partida = phone.partida,
                  FotoDePartida.leer(partida: partida)?.es(de: phone.id) == true,
                  let url = FotoDePartida.imagen(partida: partida),
                  let image = await ImagePipeline.thumbnail(file: url, maxPixel: Int(DS.Games.curtainArtPixels)) else { return }
            photo = Image(uiImage: image)
        }
    }
}
