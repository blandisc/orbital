import AVFoundation
import OrbitalCore
import OrbitalPartidas
import OSLog
import SwiftUI
import UIKit

/// Jugando dentro de Orbital (DL-A): la pantalla y la piel de Delta (táctil o con mando) a pantalla completa, con la pausa
/// de Orbital encima. La abre el telón cuando el motor viene en la app (`InsideEngines`); si no, se abre la app Delta.
/// Al salir: guarda la partida junto al ROM, detiene el emulador y devuelve el audio a como lo deja el reproductor.
struct GameInsideView: View {
    let game: GameItem
    let open: OrbitalJuegoAbierto
    let maxSpeed: Double
    let exit: (GameExit) -> Void
    @Binding var paused: Bool

    var body: some View {
        ZStack {
            DS.video.ignoresSafeArea()
            EngineScreen(controller: open.pantalla).ignoresSafeArea()
            if paused { pause }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { Orientation.rotate(allowed: .allButUpsideDown, to: .portrait) }
        .onDisappear { Orientation.rotate(allowed: .portrait, to: .portrait) }
        .onChange(of: paused) { _, now in now ? open.pausar() : open.seguir() }
    }

    /// La pausa de Orbital (la misma que la del juego de muestra): seguir, acelerar y salir guardando.
    private var pause: some View {
        ZStack {
            DS.scrim.ignoresSafeArea().onTapGesture { paused = false }
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                Text("\(game.title) · en pausa").recipe(.cardTitle)
                DSRow(title: Text("Seguir"), symbol: "play.fill") { paused = false }
                DSRow(title: Text("Acelerar"), detail: speedDetail, symbol: "forward.fill") {
                    open.velocidad = open.velocidad > 1 ? 1 : maxSpeed
                    paused = false
                }
                DSRow(title: Text("Guardar y salir"), detail: Text("Guardado en este iPhone"), symbol: "arrow.up.forward.app") { leave() }
            }
            .padding(DS.Space.s4)
            .frame(maxWidth: DS.Games.pauseWidth)
            .glassEffect(.regular, in: .rect(cornerRadius: DS.Radius.xl, style: .continuous))
            .padding(DS.Space.s4)
        }
    }

    private var speedDetail: Text {
        open.velocidad > 1 ? Text("Normal") : Text(verbatim: "×\(Int(maxSpeed))")
    }

    private func leave() {
        open.terminar()
        // DeltaCore deja la sesión de audio en «grabar y reproducir»; el reproductor de video espera la de siempre.
        do { try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback) } catch {
            Logger(subsystem: "mx.iracheta.orbital", category: "juegos").error("Juego dentro: no volvió el audio del reproductor (\(error.localizedDescription, privacy: .public))")
        }
        GamePlayingActivity.end()
        exit(.saved(.notShared))
    }
}

/// La pantalla del motor (un UIViewController de DeltaCore) dentro de SwiftUI.
private struct EngineScreen: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

/// Lo que el telón necesita para abrir un juego dentro: el ROM ya bajado y la partida junto a él.
@MainActor enum InsideLaunch {
    /// Nil si el motor no está o el juego no está bajado (entonces se abre la app Delta, como antes).
    static func open(_ phone: PhoneGame, console: String, onPause: @escaping @MainActor () -> Void) -> (OrbitalJuegoAbierto, Double)? {
        guard InsideEngines.plays(phone, console: console), let motor = InsideEngines.delta,
              let folder = CarpetaCompartida.de(motor: phone.engine.id)?.appendingPathComponent(phone.id, isDirectory: true),
              let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil,
                                                         options: [.skipsSubdirectoryDescendants])?.allObjects as? [URL],
              let rom = InsideGame.rom(in: files, console: console),
              let open = motor.jugar(rom: rom, consola: console, partida: InsideGame.save(for: rom, console: console), alPausar: onPause)
        else { return nil }
        return (open, InsideGame.maxSpeed(console: console))
    }
}
