import GameController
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
    /// El color del arte del juego (el del telón): tiñe la pausa.
    var accent: Color = DS.brandMoon
    let exit: (GameExit) -> Void
    @Binding var paused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var leaving = false
    /// La entrada y la salida (11 dic 2026): el juego se asienta al aparecer y se aleja al volver a Orbital.
    @State private var shown = false
    @State private var closing = false
    /// Los guardados rápidos (DL-3), el más nuevo primero, con su foto ya leída.
    @State private var moments: [InsideStates.Slot] = []
    @State private var photos: [URL: Image] = [:]
    @State private var thumbs: Task<Void, Never>?
    /// Los trucos (DL-4): solo si el motor sabe de ellos.
    @State private var cheats: InsideCheatsModel?
    @State private var showsCheats = false
    /// Las pieles (DL-5): solo si el motor sabe de ellas.
    @State private var skins: InsideSkinsModel?
    @State private var showsSkins = false
    /// PM1: el sonido del juego (Fer, 2 dic 2026). Vale para todos los juegos dentro; el del iPhone no se toca.
    /// PM1 y UJ-3: el sonido es el de Orbital › Ajustes › Juegos › Ajustes para jugar; la tecla de la pausa lo cambia ahí mismo.
    @State private var sound = AjustesDeJuego.leer().sonido
    /// «Botones» de Ajustes para jugar: apagados, la piel no se ve y el botón de Orbital sale aunque no haya mando.
    @State private var buttonsOnScreen = AjustesDeJuego.leer().botones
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
    /// El dedo o el puntero sobre el aviso: su tiempo no corre (`noticeInUse`; «Deshacer» no se va mientras lo buscas).
    @State private var inUse = false
    /// Con mando la piel se esconde y no queda botón «Orbital» en la pantalla.
    @State private var pads = GamePads()

    /// Lo que se avisa al guardar (y si se borró el más viejo) y al volver a un momento. Se ve también con la pausa abierta.
    private enum MomentNotice: Hashable { case saved, returned, full, gameSaved, pad(String, Int, home: String?) }
    /// Cuándo guardó el juego su partida por última vez de verdad (la de su menú, la que va a la TV): la pausa lo dice.
    @State private var gameSavedAt: Date?
    /// Si hay partida del juego aunque no se sepa cuándo se guardó (la que trajo la TV): «Guardada en el juego», sin hora.
    @State private var gameHasSave = false
    /// Dónde quedó la pausa: los avisos se acomodan para no quedar debajo de su vidrio.
    @State private var pauseSpot = GamePauseSpot()
    /// Un momento escribiéndose por detrás: Seguir, Guardar y Volver esperan (revisión del 14 dic 2026).
    @State private var writingMoment = false

    var body: some View {
        ZStack {
            DS.video.ignoresSafeArea()
            ZStack {
                EngineScreen(controller: playing.open.pantalla).ignoresSafeArea()
                if paused { pause.gamePauseTransition() }
            }
            .opacity(shown && !closing ? 1 : 0)
            .scaleEffect(reduceMotion ? 1 : closing ? DS.Games.leaveToScale : shown ? 1 : DS.Games.enterFromScale)
        }
        .onAppear { withAnimation(DS.Motion.enter(reduceMotion)) { shown = true } }
        // Con la pausa abierta, sobre el juego y nunca bajo su vidrio: de pie, justo debajo de la franja; de lado, arriba del
        // lado del juego.
        .overlay(alignment: noticeSpot) {
            if let notice {
                // `.id(paused)`: al abrir o cerrar la pausa cambia de esquina sin deslizarse (con «Reducir movimiento» tampoco).
                noticePill(notice).id(paused)
                    .padding(.top, paused ? (pauseSpot.form.deLado || pauseSpot.above != nil ? 0 : pauseSpot.below) : DS.Space.s8)
                    .padding(.bottom, paused && !pauseSpot.form.deLado ? (pauseSpot.above ?? 0) : 0)
                    .padding(.horizontal, paused ? DS.Space.s4 : 0).transition(.opacity)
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
        // El botón de Orbital (Fer, 14 dic 2026: «que siempre aparezca … un botón muy pequeño, elegante, minimalista,
        // transparente … para quitarle acceso directo en el control»): siempre que la piel no enseña su «Orbital» (con mando
        // o con «Botones» apagado), abajo a la derecha, en las cinco consolas; las apps de consola tienen el mismo
        // (`BotonOrbital`), que vuelve aquí con la pausa abierta. El botón de inicio del mando queda de respaldo.
        .overlay(alignment: .bottomTrailing) {
            if showsOrbitalButton, !paused, !leaving { GameOrbitalButton { askPause() } }
        }
        .onPreferenceChange(GamePauseFormKey.self) { if let spot = $0 { pauseSpot = spot } }
        .animation(DS.Motion.base(reduceMotion), value: holdRate)
        // Llega como lo demás y se va fundiéndose, también con «Reducir movimiento» (nunca de golpe).
        .animation(notice == nil ? DS.Motion.leave(reduceMotion) : DS.Motion.noticeIn(reduceMotion), value: notice)
        .animation(DS.Motion.base(reduceMotion), value: paused)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        // «◉ Orbital» va arriba al centro acostado: el primer jalón desde arriba no abre el Centro de notificaciones.
        .defersSystemGestures(on: .top)
        // Regla (Fer, 13 y 14 dic 2026: «la pantalla bloqueada en modo horizontal cerrado se quede así»; «cuando está en modo
        // acostado y le pico que no se pueda mover de orientación, se quede en modo acostado»): el juego abre en la orientación
        // en que tienes el iPhone y solo permite esa. Con el candado de giro de iOS, en el iPhone se iba a vertical (al
        // ponerlo, o al volver de otra app) porque se permitía cualquiera; ahora solo gira cuando el teléfono avisa que lo
        // giraste, y ese aviso no llega con el candado puesto.
        .onAppear {
            Orientation.beginDeviceNotifications()
            let side = Self.holding
            Orientation.rotate(allowed: side, to: side)
        }
        .onReceive(NotificationCenter.default.publisher(for: Orientation.deviceDidRotate)) { _ in
            Self.noteSide()
            if let side = Self.device.map(Self.mask) { Orientation.rotate(allowed: side, to: side) }
        }
        .onDisappear {
            Orientation.endDeviceNotifications()
            Orientation.rotate(allowed: .portrait, to: .portrait)
            GamePads.stopHome()   // fuera del juego, el botón vuelve a ser de iOS (aunque el mando ya no esté)
            MandoDePausa.soltar()   // y la B vuelve a ser del juego
        }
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
        // Un solo camino (E3/E4): guarda el instante y la partida y luego la manda a la TV, con tiempo pedido a iOS.
        .onChange(of: scenePhase) { _, phase in
            // Regla (11 dic 2026, Fer: «no me gusta que aparezca cuando no lo pedí»): la tarjeta de pausa sale solo cuando
            // tú la pides. Centro de control, una llamada, abrir o cerrar el Duo: el juego se congela en silencio y sigue
            // solo al volver, justo donde estaba.
            if phase == .active, !paused, !leaving { playing.open.seguir(); return }
            if phase == .inactive, !leaving { freeze(); return }
            guard phase == .background, !leaving else { return }
            freeze()
            // La tarea se cierra una sola vez (antes, si iOS se quedaba sin tiempo, se cerraba dos).
            let tarea = TareaDeFondo(nombre: "orbital.guardarJuego")
            InsideLaunch.keepInstant(playing)
            Task {
                await playing.session.partidas.alSalir()
                tarea.terminar()
            }
        }
        // Se corta el audio (una llamada, una alarma) o se apaga el mando a media partida: pausa, como en una consola.
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.began.rawValue, !leaving { freeze() }
            if raw == AVAudioSession.InterruptionType.ended.rawValue, !paused, !leaving { playing.open.seguir() }
        }
        // JC1-A: al conectar el mando, aviso con su nombre y su número, una vibración y su luz encendida: sabes que quedó listo.
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidConnect)) { note in
            guard let pad = note.object as? GCController, pad.extendedGamepad != nil, !pad.isSnapshot else { return }
            Task { @MainActor in
                GamePads.assignPlayers()
                let player = max(1, pad.playerIndex.rawValue + 1)
                // Con mando no hay botones en la pantalla: su botón de inicio abre la pausa, y el aviso lo dice.
                let home = GamePads.onHome(pad) { homePressed() }
                notice = .pad(pad.vendorName ?? "Mando", player, home: home)
                GamePads.rumble(.connected)
                GamePads.light(nil)
                AccessibilityNotification.Announcement("\(pad.vendorName ?? "Mando") conectado, jugador \(player)").post()
            }
        }
        .onChange(of: paused) { _, now in
            GamePads.rumble(now ? .pause : .resume)
            // PM-A (Fer, 14 dic 2026): con la pausa abierta, B la cierra (al soltarla: el juego no la recibe).
            if now { MandoDePausa.tomar { closePause() } } else { MandoDePausa.soltar() }
        }
        .task {
            // El mando que ya estaba conectado al abrir también regresa a Orbital con su botón de inicio (y se dice una vez).
            if let pad = GamePads.playerOne, let home = GamePads.onHome(pad, pause: { homePressed() }) {
                notice = .pad(pad.vendorName ?? "Mando", max(1, pad.playerIndex.rawValue + 1), home: home)
            }
            loadMoments()
            let partida = playing.session.partida.id
            // Cuando el juego guarda algo nuevo desde su menú (o solo, como Kirby), se dice al momento: «Partida guardada».
            // GS-A: en Game Boy y GBC no se avisa al momento (avisaba sin guardar); solo al salir.
            let announces = InsideGame.announcesSaveAtOnce(console: playing.session.console)
            playing.open.alGuardarPartida?(datos: { datos in
                UltimoGuardado.anotar(partida, datos: datos)
                gameSavedAt = .now
                gameHasSave = true
                guard announces else { return }   // GB/GBC: sin aviso; la pausa dice «Se guarda al salir»
                if notice == nil || notice == .gameSaved { notice = .gameSaved }
            })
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
            // La hora del último guardado de verdad, leída por detrás; si el juego ya guardó mientras, gana esa.
            let leida = await Self.lastSave(partida, file: playing.session.save)
            if gameSavedAt == nil { gameSavedAt = leida }
            gameHasSave = gameHasSave || FileManager.default.fileExists(atPath: playing.session.save.path)
            if playing.open.responds(to: #selector(getter: OrbitalJuegoAbierto.acelerarAlSostener)), !holdHintShown {
                holdHintShown = true
                withAnimation(DS.Motion.noticeIn(reduceMotion)) { showsHoldHint = true }
                do { try await Task.sleep(for: DS.Games.holdHintFor) } catch { return }
                withAnimation(DS.Motion.leave(reduceMotion)) { showsHoldHint = false }
            }
        }
        .task(id: "\(String(describing: notice))|\(inUse)|\(voiceOver)") {   // si VoiceOver se apaga, vuelve a correr
            guard let notice, !inUse else { return }   // con el dedo o el puntero encima no corre su tiempo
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

    /// Todos los avisos del juego se detienen con el dedo o el puntero encima (`noticeInUse`); «Deshacer» va al final para que
    /// la pieza quede junto a él.
    private func noticePill(_ notice: MomentNotice) -> some View {
        Group {
            switch notice {
            case .saved:
                DSToastPill(text: "Momento guardado", detail: Text("Solo en este iPhone"), symbol: DS.Symbol.saveState, dark: true)
            case .full:
                DSToastPill(text: "Momento guardado", detail: Text("Se borró el más viejo (caben \(InsideStates.keep))"),
                            symbol: DS.Symbol.saveState, dark: true)
            case .gameSaved:
                DSToastPill(text: "Partida guardada", detail: Text("Va a la TV al volver a Orbital"), symbol: "checkmark.circle.fill", dark: true)
            case .pad(let name, let player, let home):
                let detail = home.map { Text("Jugador \(player) · Para la pausa, pica \(Image(systemName: $0))") } ?? Text("Jugador \(player)")
                DSToastPill(text: "\(name) conectado", detail: detail, symbol: "gamecontroller.fill", dark: true)
            case .returned:
                DSToastPill(text: "Volviste a ese momento", symbol: "arrow.uturn.backward",
                            action: .init(title: "Deshacer") { undoReturn() }, dark: true)
            }
        }
        .noticeInUse { inUse = $0 }
    }

    /// La pausa de Orbital (PZ-C, la misma que la del juego de muestra y la de GameCube y Xbox): el juego a la vista, tu
    /// partida arriba, tus momentos, las teclas y «Volver» y «Seguir» abajo.
    private var pause: some View {
        GamePauseStage(frozen: frozen, resume: closePause) {
            GamePause(title: game.title, keys: keys, more: moreKeys, saved: gameSavedLine, savedShort: gameSavedShort,
                      savedMark: gameSavedMark, leaving: leaving, writing: writingMoment, resume: closePause, back: goBack) {
                GameMomentStrip(moments: gameMoments, total: moments.count, open: loadMoment, delete: deleteMoment,
                                save: saveMoment, all: { showsMoments = true }, full: InsideStates.full(moments))
                    .disabled(!gate.canOpenMoment)
            }
        }
    }

    private var saveLine: InsideGame.SaveLine {
        InsideGame.saveLine(console: playing.session.console, savedAt: gameSavedAt, hasSave: gameHasSave)
    }

    /// PZM-A (Fer, 14 dic 2026): la línea de tu partida, corta y con cuándo. La hora es la del último guardado de verdad (puede
    /// ser de otro día); si no se sabe, sin hora.
    private var gameSavedLine: Text {
        switch saveLine {
        case .onExit: Text("Se guarda al salir · va a la TV")
        case .pending: Text("Aún sin guardar en el juego")
        case .savedUntimed: Text("Guardada en el juego · va a la TV")
        case .saved: Text("Guardada en el juego \(savedAgo) · va a la TV")
        }
    }

    /// …y más corta en la barra de lado.
    private var gameSavedShort: Text {
        switch saveLine {
        case .onExit: Text("Se guarda al salir · va a la TV")
        case .pending: Text("Aún sin guardar")
        case .savedUntimed: Text("Guardada · va a la TV")
        case .saved: Text("Guardada \(savedAgo) · va a la TV")
        }
    }

    private var savedAgo: String { (gameSavedAt ?? .now).formatted(.relative(presentation: .named, unitsStyle: .abbreviated)) }

    /// La marca de la línea de la partida: ✓ guardada, ⓘ aún sin guardar, ninguna si se guarda al salir (GB/GBC).
    private var gameSavedMark: String? {
        switch saveLine {
        case .saved, .savedUntimed: "checkmark.circle.fill"
        case .pending: DS.Symbol.info
        case .onExit: nil
        }
    }

    /// Dónde van los avisos con la pausa abierta (sin pausa, arriba al centro).
    private var noticeSpot: Alignment {
        guard paused else { return .top }
        return switch pauseSpot.form {
        case .abajo: pauseSpot.above == nil ? .top : .bottom   // si lo de arriba se desliza, justo encima de «Volver | Seguir»
        case .lado(let left): left ? .topTrailing : .topLeading
        }
    }

    /// La hora del último guardado de verdad, leída fuera del hilo principal (la partida puede pesar 128 KB).
    @concurrent nonisolated private static func lastSave(_ partida: String, file: URL) async -> Date? {
        UltimoGuardado.leer(partida, ahora: try? Data(contentsOf: file))
    }

    /// Cómo tienes el iPhone ahora (`InsidePosture.opening`): de lado si la pantalla ya está de lado (giro bloqueado así)
    /// o si lo sostienes así; boca arriba o sin saber, como estuvo de lado la última vez.
    private static var holding: UIInterfaceOrientationMask {
        let screen: InsidePosture? = switch AppWindows.scene?.effectiveGeometry.interfaceOrientation {
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        case .portrait: .portrait
        default: nil
        }
        return mask(InsidePosture.holding(screen: screen, device: device))
    }

    private static func mask(_ posture: InsidePosture) -> UIInterfaceOrientationMask {
        switch posture {
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        case .portrait: .portrait
        }
    }

    /// El teléfono, ya en la orientación de la interfaz que le toca; nil boca arriba, boca abajo o sin saber.
    private static var device: InsidePosture? {
        switch Orientation.deviceInterface {
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        case .portrait: .portrait
        default: nil
        }
    }

    /// Anota cómo lo tienes (parado o de lado; boca arriba no cuenta), guardado para la próxima vez que abras la app
    /// (`InsidePosture.remember`). La ficha del juego ya escucha al teléfono (`GameDetailView`), así que al tocar «Jugar» ya
    /// se sabe aunque el juego abra en frío.
    static func noteSide() {
        if let side = device { InsidePosture.remember(side) }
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
        return keys
    }

    /// Lo de vez en cuando: sueltas si caben, si no en «Más» (`PlanDePausa.juntaEnMas`).
    private var moreKeys: [GamePauseKey] {
        var keys: [GamePauseKey] = []
        if let cheats {
            keys.append(GamePauseKey("cheats", name: Text("Trucos"), symbol: "wand.and.stars", active: cheats.activeCount > 0,
                                     hint: cheatsDetail(cheats)) { showsCheats = true })
        }
        if let skins {
            keys.append(GamePauseKey("skins", name: Text("Piel"), symbol: "rectangle.on.rectangle",
                                     hint: skins.chosenName.map { Text(verbatim: $0) } ?? Text(verbatim: "Orbital")) { showsSkins = true })
        }
        return keys
    }

    private var gate: InsideGame.PauseGate { .init(leaving: leaving, writing: writingMoment) }

    /// Cerrar la tarjeta, por cualquier camino (Seguir, Esc, tocar el juego, bajarla): nunca con un momento a medias.
    private func closePause() {
        guard gate.canClose else { return }
        paused = false
    }

    /// Pausa en silencio (la app inactiva o en segundo plano, una llamada): sin la tarjeta, sigue sola al volver.
    private func freeze() {
        if playing.open.responds(to: #selector(OrbitalJuegoAbierto.congelar)) { playing.open.congelar?() } else { playing.open.pausar() }
    }

    /// Si se ve el botón de Orbital: cuando la piel no enseña el suyo (`ReglaDelBotonOrbital`).
    private var showsOrbitalButton: Bool {
        ReglaDelBotonOrbital.seVe(mando: pads.hidesSkin, botonesEnPantalla: buttonsOnScreen)
    }

    /// La pausa que pides tú (el botoncito o el botón de inicio del mando): nunca sola.
    private func askPause() {
        guard !leaving else { return }
        paused = true   // lo pides tú: un toque
    }

    /// PM-A: el botón de inicio del mando abre la pausa y, abierta, la cierra.
    private func homePressed() {
        if paused { closePause() } else { askPause() }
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
        let wanted = moments.map(\.photo).filter { photos[$0] == nil }
        photos = photos.filter { url, _ in moments.contains { $0.photo == url } }
        thumbs?.cancel()   // una sola carga a la vez: la de antes ya no sirve
        thumbs = Task {   // R3: miniaturas por detrás, no hasta 12 fotos enteras en el hilo principal
            for url in wanted {
                if Task.isCancelled { return }
                if let image = await ImagePipeline.thumbnail(file: url, maxPixel: DS.Games.momentThumbPixels) { photos[url] = Image(uiImage: image) }
            }
        }
    }

    /// Comprime y escribe la foto del momento fuera del hilo principal (`@concurrent`: sin tarea suelta que nadie cancela).
    @concurrent nonisolated private static func escribirFoto(_ shot: UIImage, calidad: CGFloat, en photo: URL, log: Logger) async -> Bool {
        guard let jpg = shot.jpegData(compressionQuality: calidad) else { return false }
        do { try jpg.write(to: photo, options: .atomic); return true } catch {
            log.error("Juego dentro: sin foto del momento (\(error.localizedDescription, privacy: .public))"); return false
        }
    }

    /// Guardar un momento no traba nada (Fer, 13 dic 2026: «guardar es lento y se traba»): con la pausa abierta el estado se
    /// escribe por detrás y la foto se comprime aparte; el aviso sale cuando ya quedó.
    private func saveMoment() {
        guard !writingMoment else { return }
        let wasFull = InsideStates.full(moments)
        let name = InsideStates.name(at: .now)
        let state = playing.session.states.appendingPathComponent(name).appendingPathExtension("state")
        let shot = playing.open.foto()   // la foto es del cuadro de ahora
        let done: @MainActor (Bool) -> Void = { saved in
            writingMoment = false
            guard saved else { return Self.log.error("Juego dentro: no se guardó el momento") }
            if let shot {
                let photo = state.deletingPathExtension().appendingPathExtension("jpg")
                let quality = DS.Games.momentQuality, log = Self.log
                Task {
                    if await Self.escribirFoto(shot, calidad: quality, en: photo, log: log) { loadMoments() }
                }
            }
            let files = FileManager.default.enumerator(at: playing.session.states, includingPropertiesForKeys: nil,
                                                       options: [.skipsSubdirectoryDescendants])?.allObjects as? [URL] ?? []
            for old in InsideStates.extra(InsideStates.slots(in: files)) { remove(old.state); remove(old.photo) }
            loadMoments()
            GamePads.rumble(.saved)
            notice = wasFull ? .full : .saved
        }
        writingMoment = true
        if let behind = playing.open.guardarEstadoPorDetras { behind(state, done) } else { done(playing.open.guardarEstado(en: state)) }
    }

    /// Volver a un momento: antes, dónde ibas queda como «antes de volver», y «Deshacer» regresa ahí unos segundos.
    private func loadMoment(_ moment: GameMoment) {
        guard gate.canOpenMoment else { return }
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
        // Si mandas la app atrás justo al volver, iOS da tiempo a terminar de guardar y subir (revisión del 11 dic 2026).
        let tarea = TareaDeFondo(nombre: "orbital.salirDelJuego")   // la cierra la subida a la TV, al terminar
        if let foto = playing.open.foto()?.cgImage {
            _ = FotoDePartida.guardar(foto, partida: s.partida.id, motor: s.engine, juego: s.game)
        }
        let instant = InsideLaunch.keepInstant(playing, saving: false)   // pausa rápida: el instante, antes de parar
        // Escribe el .sav junto al ROM y para el emulador; el instante se marca cuando el .sav ya quedó escrito, aunque el
        // cierre haya tenido que esperar a un momento (octava revisión del 14 dic 2026).
        if playing.open.responds(to: #selector(OrbitalJuegoAbierto.terminar(despues:))) {
            playing.open.terminar?(despues: { if instant { InsideLaunch.stampInstant(s) } })
        } else {
            playing.open.terminar()
            if instant { InsideLaunch.stampInstant(s) }
        }
        // DeltaCore deja la sesión de audio en «grabar y reproducir»; el reproductor de video espera la de siempre.
        do { try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback) } catch {
            Self.log.error("Juego dentro: no volvió el audio del reproductor (\(error.localizedDescription, privacy: .public))")
        }
        // Fer, 13 dic 2026: «guardar es lento y se traba». La partida ya quedó en el iPhone; mandarla a la TV sigue por
        // detrás. Se espera solo un vistazo (si la TV contesta rápido, la ficha dice «al día»); si no, se vuelve ya.
        let sync = ExitSync()
        Task {
            await s.partidas.alSalir()
            sync.note = s.partidas.ultimo[s.partida.id]
            sync.done = true
            s.partidas.detener()
            tarea.terminar()
        }
        let until = ContinuousClock.now + DS.Games.exitSyncPeek
        while !sync.done, ContinuousClock.now < until { _ = await Task.nap(for: .milliseconds(50)) }
        // VE-A: «Guardado» solo con el archivo de la partida en el iPhone; si no existe, se dice cómo guardar.
        let outcome = InsideGame.saveOutcome(note: sync.done ? sync.note : nil, saveOnDisk: FileManager.default.fileExists(atPath: s.save.path))
        // Se aleja y se funde a negro antes de volver: la ficha entra sobre negro, no sobre el juego cortado de golpe.
        withAnimation(DS.Motion.base(reduceMotion)) { closing = true }
        if !reduceMotion { _ = await Task.nap(for: .seconds(DesignTokens.Motion.base)) }
        exit(.saved(GameItem.Save(rawValue: outcome) ?? .notYet))
    }
}

/// Lo que contestó la TV al volver a Orbital, si contestó a tiempo.
@MainActor private final class ExitSync {
    var done = false
    var note: String?
}

/// La pantalla del motor (un UIViewController de DeltaCore) dentro de SwiftUI.
private struct EngineScreen: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

/// Tiempo pedido a iOS al irse a segundo plano, que se devuelve exactamente una vez: lo cierra quien termina primero
/// (el trabajo o iOS al quedarse sin tiempo). Cerrarla dos veces es un error de iOS.
@MainActor final class TareaDeFondo {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(nombre: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: nombre) { [weak self] in
            MainActor.assumeIsolated { self?.terminar() }
        }
    }

    func terminar() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
