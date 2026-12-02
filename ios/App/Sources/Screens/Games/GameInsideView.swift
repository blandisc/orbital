import AVFoundation
import OrbitalCore
import OrbitalPartidas
import OSLog
import SwiftUI
import UIKit

/// Jugando dentro de Orbital (DL-A): la pantalla y la piel de Delta (táctil o con mando) a pantalla completa, con la pausa
/// de Orbital encima. La abre el telón cuando el motor viene en la app (`InsideEngines`); si no, se abre la app Delta.
/// Al salir: la foto de dónde te quedaste, guarda la partida junto al ROM, detiene el emulador, devuelve el audio del
/// reproductor y junta la partida con la TV (DL-2).
struct GameInsideView: View {
    let game: GameItem
    let playing: InsideOpen
    let exit: (GameExit) -> Void
    @Binding var paused: Bool
    @State private var leaving = false
    /// Los guardados rápidos (DL-3), el más nuevo primero, con su foto ya leída.
    @State private var moments: [InsideStates.Slot] = []
    @State private var photos: [URL: Image] = [:]
    /// Los trucos (DL-4): solo si el motor sabe de ellos.
    @State private var cheats: InsideCheatsModel?
    @State private var showsCheats = false
    /// Las pieles (DL-5): solo si el motor sabe de ellas.
    @State private var skins: InsideSkinsModel?
    @State private var showsSkins = false

    var body: some View {
        ZStack {
            DS.video.ignoresSafeArea()
            EngineScreen(controller: playing.open.pantalla).ignoresSafeArea()
            if paused { pause }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { Orientation.rotate(allowed: .allButUpsideDown, to: .portrait) }
        .onDisappear { Orientation.rotate(allowed: .portrait, to: .portrait) }
        .onChange(of: paused) { _, now in now ? playing.open.pausar() : playing.open.seguir() }
        .task {
            loadMoments()
            if InsideCheatsModel.supported(playing.open) { cheats = InsideCheatsModel(session: playing.session, open: playing.open) }
            if InsideSkinsModel.supported(playing.open) { skins = InsideSkinsModel(console: playing.session.console, open: playing.open) }
            if Demo.has("-demo-cheats") { paused = true; showsCheats = true }
            if Demo.has("-demo-skins") { paused = true; showsSkins = true }
        }
        .appSheet(isPresented: $showsCheats) { if let cheats { GameCheatsSettings(model: cheats) } }
        .appSheet(isPresented: $showsSkins) { if let skins { GameSkinsSettings(model: skins) } }
    }

    /// La pausa de Orbital (la misma que la del juego de muestra): seguir, acelerar, guardar este momento o volver a uno, y
    /// salir guardando. Acostado (poco alto) se desliza.
    private var pause: some View {
        ZStack {
            DS.scrim.ignoresSafeArea().onTapGesture { if !leaving { paused = false } }
            ViewThatFits(in: .vertical) {
                pauseCard
                ScrollView { pauseCard }.scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private var pauseCard: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            Text("\(game.title) · en pausa").recipe(.cardTitle)
            DSRow(title: Text("Seguir"), symbol: "play.fill") { paused = false }
            DSRow(title: Text("Acelerar"), detail: speedDetail, symbol: "forward.fill") {
                playing.open.velocidad = playing.open.velocidad > 1 ? 1 : playing.session.maxSpeed
                paused = false
            }
            DSRow(title: Text("Guardar este momento"), detail: Text("Se quedan los últimos \(String(InsideStates.keep))"),
                  symbol: "bookmark") { saveMoment() }
            if let cheats {
                DSRow(title: Text("Trucos"), detail: cheatsDetail(cheats), symbol: "wand.and.stars") { showsCheats = true }
            }
            if let skins {
                DSRow(title: Text("Piel"), detail: skins.chosenName.map { Text(verbatim: $0) } ?? Text("Estándar"),
                      symbol: "rectangle.on.rectangle") { showsSkins = true }
            }
            ForEach(moments) { slot in
                DSRow(title: Text("Volver a este momento"),
                      detail: Text(slot.date.formatted(.relative(presentation: .named))).monospacedDigit(),
                      photo: photos[slot.photo]) { loadMoment(slot) }
            }
            DSRow(title: Text("Guardar y salir"), detail: Text("Va a la TV"), symbol: "arrow.up.forward.app") {
                guard !leaving else { return }
                leaving = true
                Task { await leave() }
            }
            if leaving { DSInlineProgress(text: Text("Subiendo tu avance a la TV…")) }
        }
        .padding(DS.Space.s4)
        .frame(maxWidth: DS.Games.pauseWidth)
        .glassEffect(.regular, in: .rect(cornerRadius: DS.Radius.xl, style: .continuous))
        .padding(DS.Space.s4)
    }

    // MARK: Guardados rápidos (DL-3): `estados/` junto al ROM, no van a la TV.

    private func loadMoments() {
        let files = FileManager.default.enumerator(at: playing.session.states, includingPropertiesForKeys: nil,
                                                   options: [.skipsSubdirectoryDescendants])?.allObjects as? [URL] ?? []
        moments = InsideStates.slots(in: files)
        photos = Dictionary(uniqueKeysWithValues: moments.compactMap { slot in
            UIImage(contentsOfFile: slot.photo.path).map { (slot.photo, Image(uiImage: $0)) }
        })
    }

    private func saveMoment() {
        let name = InsideStates.name(at: .now)
        let state = playing.session.states.appendingPathComponent(name).appendingPathExtension("state")
        guard playing.open.guardarEstado(en: state) else { return Self.log.error("Juego dentro: no se guardó el momento") }
        if let jpg = playing.open.foto()?.jpegData(compressionQuality: DS.Games.momentQuality) {
            do { try jpg.write(to: state.deletingPathExtension().appendingPathExtension("jpg"), options: .atomic) } catch {
                Self.log.error("Juego dentro: sin foto del momento (\(error.localizedDescription, privacy: .public))")
            }
        }
        loadMoments()
        for old in InsideStates.extra(moments) { remove(old.state); remove(old.photo) }
        loadMoments()
    }

    private func loadMoment(_ slot: InsideStates.Slot) {
        guard playing.open.cargarEstado(de: slot.state) else { return Self.log.error("Juego dentro: no se pudo volver al momento") }
        paused = false
    }

    private func remove(_ url: URL) {
        do { try FileManager.default.removeItem(at: url) } catch {
            Self.log.error("Juego dentro: no se borró un momento viejo (\(error.localizedDescription, privacy: .public))")
        }
    }

    private static let log = Logger(subsystem: "mx.iracheta.orbital", category: "juegos")

    private var speedDetail: Text {
        playing.open.velocidad > 1 ? Text("Normal") : Text(verbatim: "×\(Int(playing.session.maxSpeed))")
    }

    private func cheatsDetail(_ model: InsideCheatsModel) -> Text {
        switch model.activeCount { case 0: Text("Ninguno prendido"); case 1: Text("Uno prendido"); default: Text("\(model.activeCount) prendidos") }
    }

    private func leave() async {
        let s = playing.session
        if let foto = playing.open.foto()?.cgImage {
            _ = FotoDePartida.guardar(foto, partida: s.partida.id, motor: s.engine, juego: s.game)
        }
        playing.open.terminar()   // escribe el .sav junto al ROM y para el emulador
        // DeltaCore deja la sesión de audio en «grabar y reproducir»; el reproductor de video espera la de siempre.
        do { try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback) } catch {
            Self.log.error("Juego dentro: no volvió el audio del reproductor (\(error.localizedDescription, privacy: .public))")
        }
        await s.partidas.alSalir()
        let note = s.partidas.ultimo[s.partida.id]
        s.partidas.detener()
        GamePlayingActivity.end()
        exit(.saved(GameItem.Save(rawValue: InsideGame.saveOutcome(note: note)) ?? .notYet))
    }
}

/// La pantalla del motor (un UIViewController de DeltaCore) dentro de SwiftUI.
private struct EngineScreen: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

/// Un juego abierto dentro, con lo que hace falta para cerrarlo bien.
struct InsideOpen {
    let open: OrbitalJuegoAbierto
    let session: InsideSession
}

/// Lo que se prepara antes de abrir: el ROM ya bajado, la partida junto a él y su juntar con la TV.
struct InsideSession {
    let engine: String
    let game: String
    let console: String
    let rom: URL
    let save: URL
    let partida: Partida
    let partidas: OrbitalPartidas
    var maxSpeed: Double { InsideGame.maxSpeed(console: console) }
    /// Los guardados rápidos de este juego (DL-3), junto al ROM.
    var states: URL { rom.deletingLastPathComponent().appendingPathComponent(InsideStates.folder, isDirectory: true) }
}

@MainActor enum InsideLaunch {
    /// El ROM de este juego en la carpeta compartida, si el motor lo puede abrir aquí.
    static func rom(_ phone: PhoneGame, console: String) -> URL? {
        guard InsideEngines.plays(phone, console: console),
              let folder = CarpetaCompartida.de(motor: phone.engine.id)?.appendingPathComponent(phone.id, isDirectory: true),
              let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil,
                                                         options: [.skipsSubdirectoryDescendants])?.allObjects as? [URL]
        else { return nil }
        return InsideGame.rom(in: files, console: console)
    }

    /// ¿Se juega dentro? (motor en la app y juego bajado). Si no, la app de la consola, como antes.
    static func ready(_ phone: PhoneGame, console: String) -> Bool { rom(phone, console: console) != nil }

    /// Arranca el juntar con la TV de este juego: `<ROM>.sav` en la TV es el mismo archivo junto al ROM aquí (mGBA).
    static func session(_ phone: PhoneGame, console: String) -> InsideSession? {
        guard let rom = rom(phone, console: console) else { return nil }
        let console = InsideGame.console(of: rom, fallback: console)   // un .gbc en «Game Boy Advance» se abre como GBC
        let save = InsideGame.save(for: rom, console: console)
        let partida = Partida(id: InsideGame.partidaID(phone), root: rom.deletingLastPathComponent(),
                              folders: [.init(tv: save.lastPathComponent, here: save.lastPathComponent)])
        return InsideSession(engine: phone.engine.id, game: phone.id, console: console, rom: rom, save: save,
                             partida: partida, partidas: OrbitalPartidas.start([partida]))
    }

    static func open(_ s: InsideSession, onPause: @escaping @MainActor () -> Void) -> OrbitalJuegoAbierto? {
        let open = InsideEngines.delta?.jugar(rom: s.rom, consola: s.console, partida: s.save, alPausar: onPause)
        if let open {
            InsideCheatsModel.applySaved(folder: s.rom.deletingLastPathComponent(), to: open)
            InsideSkinsModel.applySaved(console: s.console, to: open)
        }
        return open
    }
}
