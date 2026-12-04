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
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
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
    /// PM1: el sonido del juego (Fer, 2 dic 2026). Vale para todos los juegos dentro; el del iPhone no se toca.
    /// PM1 y UJ-3: el sonido es el de Orbital › Ajustes › Juegos › Ajustes para jugar; la tecla de la pausa lo cambia ahí mismo.
    @State private var sound = AjustesDeJuego.leer().sonido
    /// PM5: el aviso de «mantén Orbital para ir más rápido», solo la primera vez.
    @AppStorage("games.inside.holdHint") private var holdHintShown = false
    @State private var showsHoldHint = false
    /// HB-B: la velocidad mientras sostienes «Orbital» (nil: no lo estás sosteniendo).
    @State private var holdRate: Double?
    /// PX-B: el cuadro donde se quedó el juego, para verlo chico a un lado de la pausa (acostado).
    @State private var frozen: Image?
    /// MO-B: la colección completa, el momento a borrar (pide confirmarlo) y el aviso de lo que acaba de pasar.
    @State private var showsMoments = false
    @State private var notice: MomentNotice?

    /// Lo que se avisa al guardar (y si se borró el más viejo) y al volver a un momento. Se ve también con la pausa abierta.
    private enum MomentNotice: Hashable { case saved, returned, full }

    var body: some View {
        ZStack {
            DS.video.ignoresSafeArea()
            EngineScreen(controller: playing.open.pantalla).ignoresSafeArea()
            if paused { pause.gamePauseTransition() }
        }
        // Con la pausa abierta, arriba a la izquierda: sobre el juego, nunca sobre el panel (de lado va a la derecha).
        .overlay(alignment: paused ? .topLeading : .top) {
            if let notice {
                noticePill(notice).padding(.top, DS.Space.s8).padding(.leading, paused ? DS.Space.s4 : 0).transition(.opacity)
            } else if showsHoldHint && !paused {
                DSToastPill(text: "Mantén «Orbital» para ir más rápido", dark: true).padding(.top, DS.Space.s8).transition(.opacity)
            }
        }
        // HB-B: «⏩ ×3» solo mientras sostienes «Orbital», arriba a la derecha (al centro va la isla y los avisos).
        .overlay(alignment: .topTrailing) {
            if let holdRate, !paused {
                DSToastPill(text: "×\(Int(holdRate))", symbol: "forward.fill", dark: true)
                    .padding(.top, DS.Space.s16).padding(.trailing, DS.Space.s4)
                    .transition(.opacity)
                    .accessibilityIdentifier("hold-speed")
            }
        }
        .animation(DS.Motion.base(reduceMotion), value: holdRate)
        .animation(DS.Motion.base(reduceMotion), value: notice)
        .animation(DS.Motion.base(reduceMotion), value: paused)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear { Orientation.rotate(allowed: .allButUpsideDown, to: .portrait) }
        .onDisappear { Orientation.rotate(allowed: .portrait, to: .portrait) }
        .onChange(of: paused) { _, now in
            if now {
                playing.open.pausar()
                frozen = playing.open.foto().map { Image(uiImage: $0) }
                holdRate = nil
            } else {
                playing.open.seguir()
            }
        }
        // Pausa rápida: al mandar Orbital a segundo plano el juego se congela en ese instante (y lo guarda, por si iOS cierra
        // la app); al volver, la pausa espera a que sigas.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .background, !leaving else { return }
            paused = true
            playing.open.pausar()
            InsideLaunch.keepInstant(playing)
        }
        .task {
            loadMoments()
            if InsideCheatsModel.supported(playing.open) { cheats = InsideCheatsModel(session: playing.session, open: playing.open) }
            if InsideSkinsModel.supported(playing.open) { skins = InsideSkinsModel(console: playing.session.console, open: playing.open) }
            playing.open.alAcelerar? { rate in
                holdRate = rate > 1 ? rate : nil
                if rate > 1 { AccessibilityNotification.Announcement("Acelerando ×\(Int(rate))").post() }
            }
            if Demo.has("-demo-hold-speed") { holdRate = playing.session.maxSpeed }
            if Demo.has("-demo-cheats") { paused = true; showsCheats = true }
            if Demo.has("-demo-skins") { paused = true; showsSkins = true }
            if Demo.has("-demo-game-paused") { paused = true }
            if Demo.has("-demo-moments") { paused = true; showsMoments = true }
            if playing.open.responds(to: #selector(getter: OrbitalJuegoAbierto.acelerarAlSostener)), !holdHintShown {
                holdHintShown = true
                withAnimation(DS.Motion.base(reduceMotion)) { showsHoldHint = true }
                do { try await Task.sleep(for: DS.Games.holdHintFor) } catch { return }
                withAnimation(DS.Motion.base(reduceMotion)) { showsHoldHint = false }
            }
        }
        .task(id: notice) {
            guard let notice else { return }
            // Con VoiceOver, «Deshacer» no se va solo: hay que llegar a él (se anuncia al volver).
            if notice == .returned && voiceOver { return }
            do { try await Task.sleep(for: notice == .returned ? DS.Games.undoFor : DS.Games.momentNoticeFor) } catch { return }
            self.notice = nil
        }
        .appSheet(isPresented: $showsCheats) { if let cheats { GameCheatsSettings(model: cheats) } }
        .appSheet(isPresented: $showsSkins) { if let skins { GameSkinsSettings(model: skins) } }
        .appSheet(isPresented: $showsMoments) {
            GameMomentsGallery(title: game.title, moments: gameMoments, open: { m in showsMoments = false; loadMoment(m) },
                               delete: deleteMoment, save: { saveMoment() })
        }
    }

    @ViewBuilder private func noticePill(_ notice: MomentNotice) -> some View {
        switch notice {
        case .returned:
            DSToastPill(text: "Volviste a ese momento", symbol: "arrow.uturn.backward",
                        action: .init(title: "Deshacer") { undoReturn() }, dark: true)
        case .saved:
            DSToastPill(text: "Momento guardado", symbol: "bookmark.fill", dark: true)
        case .full:
            DSToastPill(text: "Momento guardado", detail: Text("Se borró el más viejo (caben \(InsideStates.keep))"),
                        symbol: "bookmark.fill", dark: true)
        }
    }

    /// La pausa de Orbital (la misma que la del juego de muestra, `GamePause`): seguir, tres teclas, tus momentos, lo de vez
    /// en cuando y salir guardando.
    private var pause: some View {
        GamePauseStage(frozen: frozen, resume: { if !leaving { paused = false } }) {
            GamePause(title: game.title, keys: keys, leaving: leaving,
                      resume: { paused = false }, back: goBack) {
                GameMomentStrip(moments: gameMoments, total: moments.count, open: loadMoment, delete: deleteMoment,
                                save: saveMoment, all: { showsMoments = true })
            } extras: {
                extraRows
            }
        }
    }

    private var keys: [GamePauseKey] {
        var keys: [GamePauseKey] = []
        if playing.open.responds(to: #selector(OrbitalJuegoAbierto.ponerSonido(_:))) {
            keys.append(GamePauseKey("sound", name: sound ? Text("Sonido") : Text("Sin sonido"),
                                     symbol: sound ? "speaker.wave.2.fill" : "speaker.slash.fill", active: sound,
                                     hint: Text("Solo el del juego")) {
                sound.toggle()
                playing.open.ponerSonido?(sound)
                var settings = AjustesDeJuego.leer()
                settings.sonido = sound
                do { try settings.guardar() } catch { Logger(subsystem: "mx.iracheta.orbital", category: "juegos").info("No se guardó el sonido: \(error.localizedDescription)") }
            })
        }
        let fast = playing.open.velocidad > 1
        keys.append(GamePauseKey("speed", name: fast ? Text("Velocidad normal") : Text("Acelerar ×\(Int(playing.session.maxSpeed))"),
                                 symbol: "forward.fill", active: fast, hint: Text("O mantén «Orbital» mientras juegas")) {
            playing.open.velocidad = fast ? 1 : playing.session.maxSpeed
        })
        // Llena, se avisa antes: guardar borra el más viejo.
        keys.append(GamePauseKey("save", name: Text("Guardar momento"), symbol: "bookmark",
                                 hint: InsideStates.full(moments) ? Text("Reemplaza el más viejo") : nil) { saveMoment() })
        return keys
    }

    @ViewBuilder private var extraRows: some View {
        if let cheats {
            DSRow(title: Text("Trucos"), detail: cheatsDetail(cheats), symbol: "wand.and.stars") { showsCheats = true }
        }
        if let skins {
            DSRow(title: Text("Piel"), detail: skins.chosenName.map { Text(verbatim: $0) } ?? Text(verbatim: "Orbital"),
                  symbol: "rectangle.on.rectangle") { showsSkins = true }
        }
    }

    private func goBack() {
        guard !leaving else { return }
        leaving = true
        Task { await leave() }
    }

    // MARK: Tus momentos (DL-3, MO-B): `estados/` junto al ROM, no van a la TV.

    private var gameMoments: [GameMoment] {
        moments.map { GameMoment(id: $0.state, photo: photos[$0.photo], date: $0.date) }
    }

    private func loadMoments() {
        let files = FileManager.default.enumerator(at: playing.session.states, includingPropertiesForKeys: nil,
                                                   options: [.skipsSubdirectoryDescendants])?.allObjects as? [URL] ?? []
        moments = InsideStates.slots(in: files)
        photos = Dictionary(uniqueKeysWithValues: moments.compactMap { slot in
            UIImage(contentsOfFile: slot.photo.path).map { (slot.photo, Image(uiImage: $0)) }
        })
    }

    private func saveMoment() {
        let wasFull = InsideStates.full(moments)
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
        notice = wasFull ? .full : .saved
    }

    /// Volver a un momento: antes, dónde ibas queda como «antes de volver», y «Deshacer» regresa ahí unos segundos.
    private func loadMoment(_ moment: GameMoment) {
        let before = playing.session.states.appendingPathComponent(InsideStates.beforeReturn).appendingPathExtension("state")
        let kept = playing.open.guardarEstado(en: before)
        guard playing.open.cargarEstado(de: moment.id) else { return Self.log.error("Juego dentro: no se pudo volver al momento") }
        paused = false
        if kept {
            notice = .returned
            AccessibilityNotification.Announcement("Volviste a ese momento. «Deshacer» está arriba.").post()
        }
    }

    private func undoReturn() {
        let before = playing.session.states.appendingPathComponent(InsideStates.beforeReturn).appendingPathExtension("state")
        if !playing.open.cargarEstado(de: before) { Self.log.error("Juego dentro: no se pudo deshacer la vuelta") }
        notice = nil
    }

    private func deleteMoment(_ moment: GameMoment) {
        remove(moment.id)
        remove(moment.id.deletingPathExtension().appendingPathExtension("jpg"))
        loadMoments()
    }

    private func remove(_ url: URL) {
        do { try FileManager.default.removeItem(at: url) } catch {
            Self.log.error("Juego dentro: no se borró un momento (\(error.localizedDescription, privacy: .public))")
        }
    }

    private static let log = Logger(subsystem: "mx.iracheta.orbital", category: "juegos")

    private func cheatsDetail(_ model: InsideCheatsModel) -> Text {
        switch model.activeCount { case 0: Text("Ninguno prendido"); case 1: Text("Uno prendido"); default: Text("\(model.activeCount) prendidos") }
    }

    private func leave() async {
        let s = playing.session
        if let foto = playing.open.foto()?.cgImage {
            _ = FotoDePartida.guardar(foto, partida: s.partida.id, motor: s.engine, juego: s.game)
        }
        let instant = InsideLaunch.keepInstant(playing, saving: false)   // pausa rápida: el instante, antes de parar
        playing.open.terminar()   // escribe el .sav junto al ROM y para el emulador
        if instant { InsideLaunch.stampInstant(s) }
        // DeltaCore deja la sesión de audio en «grabar y reproducir»; el reproductor de video espera la de siempre.
        do { try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback) } catch {
            Self.log.error("Juego dentro: no volvió el audio del reproductor (\(error.localizedDescription, privacy: .public))")
        }
        await s.partidas.alSalir()
        let note = s.partidas.ultimo[s.partida.id]
        s.partidas.detener()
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
            continueFromInstant(s, open: open)
            // UJ-3: los ajustes de jugar de Orbital, los mismos que leen las apps de consola.
            let settings = AjustesDeJuego.leer()
            open.ponerSonido?(settings.sonido)
            open.ponerBotones?(settings.botones, opacidad: settings.opacidad, vibrar: settings.vibracion)
            InsideCheatsModel.applySaved(folder: s.rom.deletingLastPathComponent(), to: open)
            InsideSkinsModel.applySaved(console: s.console, to: open)
        }
        return open
    }

    // MARK: Pausa rápida (pedido de Fer, 2 dic 2026): `estados/continuar.state`, el instante en que dejaste el juego.

    static func instant(_ s: InsideSession) -> URL {
        s.states.appendingPathComponent(InsideStates.resume).appendingPathExtension("state")
    }

    /// Guarda el instante (y, con `saving`, también la partida, como al ir a segundo plano). true si quedó.
    @discardableResult static func keepInstant(_ playing: InsideOpen, saving: Bool = true) -> Bool {
        let url = instant(playing.session)
        guard playing.open.responds(to: #selector(OrbitalJuegoAbierto.continuarDesde(_:))),
              playing.open.guardarEstado(en: url) else { return false }
        if saving { playing.open.guardar(); stampInstant(playing.session) }
        return true
    }

    /// Marca el instante con la fecha de la partida: así se sabe si la TV trajo otra más nueva (`InsideStates.resumes`).
    static func stampInstant(_ s: InsideSession) {
        guard let date = modified(s.save) else { return }
        do { try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: instant(s).path) } catch {
            Self.log.error("Pausa rápida: no se marcó el instante (\(error.localizedDescription, privacy: .public))")
        }
    }

    private static func continueFromInstant(_ s: InsideSession, open: OrbitalJuegoAbierto) {
        let url = instant(s)
        guard let date = modified(url) else { return }
        if InsideStates.resumes(saveDate: modified(s.save), resumeDate: date) {
            open.continuarDesde?(url)
        } else {   // la TV trajo una partida más nueva: manda ella
            do { try FileManager.default.removeItem(at: url) } catch {
                Self.log.error("Pausa rápida: no se borró un instante viejo (\(error.localizedDescription, privacy: .public))")
            }
        }
    }

    private static func modified(_ url: URL) -> Date? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do { return try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date } catch { return nil }
    }

    private static let log = Logger(subsystem: "mx.iracheta.orbital", category: "juegos")
}
