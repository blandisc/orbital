import OrbitalCore
import OrbitalPartidas
import os
import SwiftUI

/// UP-A (Fernando, 7 dic 2026: «que se sienta como una experiencia única»): un juego se abre y se cierra igual venga de
/// donde venga (la ficha, la portada de Juegos o «Seguir jugando» en Inicio). Antes, solo la ficha daba la guía de la
/// primera vez, el aviso de cómo quedó tu partida y la hoja de «se cerró»; desde la portada e Inicio el regreso se perdía y
/// la partida no se marcaba. Ahora todo vive aquí, montado una sola vez en la raíz (`gameSessionHost`), y el regreso de la
/// app de consola se revisa aunque estés en otra pestaña.
@MainActor @Observable final class GameSession {
    static let shared = GameSession()

    struct Open: Identifiable, Equatable {
        let game: GameItem
        /// DL-A: false con «Abrir en Delta» (el respaldo).
        let inside: Bool
        var id: String { game.id }
    }

    /// El juego abierto (el telón, el juego dentro o el paso a la app de consola).
    var open: Open?
    /// P10: la guía antes del primer juego, con el juego que se iba a abrir.
    var firstTime: Open?
    /// P24: el juego que se cerró solo.
    var crashed: GameItem?
    /// Sube cada vez que se cierra un juego: la ficha abierta vuelve a leer la foto de tu partida.
    private(set) var closes = 0
    /// Se fue a la app de consola: qué juego y desde cuándo (para «jugaste 40 min» y revisar la partida al volver), y el
    /// último que se fue (el botón de la app no sabe qué juego es, Orbital sí). Guardado en el iPhone: si iOS cerró Orbital
    /// mientras jugabas allá, la pausa igual sabe de qué juego es (revisión del 14 dic 2026).
    @ObservationIgnored private var away = GameAway.load() { didSet { away.save() } }
    /// La pausa del juego que sigue abierto en su app de consola (`orbital-ios://pausa`, 13 dic 2026).
    var awayPause: GameItem?
    /// La revisión de «cómo va tu avance» en curso: una a la vez (volver otra vez a la app cancela la anterior).
    @ObservationIgnored private var returnCheck: Task<Void, Never>?

    static let firstTimeKey = "games.firstTimeDone"

    private init() {
        if Demo.has("-demo-game-first"), let game = GamesCatalog.shared.games.first { firstTime = Open(game: game, inside: true) }
        if Demo.has("-demo-game-crash") { crashed = GamesCatalog.shared.games.first }
    }

    /// Un juego que sigue abierto en su app de consola cuando pides otro de la misma app (revisión del 15 dic 2026: «Jugar»
    /// la reabría y cerraba la Xbox de golpe, el modo rápido la abre con `kill_existing`, y se perdía lo no mandado).
    struct Busy: Identifiable {
        /// El que sigue abierto allá; nil si la app no dice cuál (lo abriste a mano).
        let running: GameItem?
        let asked: GameItem
        var id: String { asked.id }
    }
    var busy: Busy?

    /// Lo único que llaman las pantallas al tocar «Jugar» o la portada de un juego.
    func play(_ game: GameItem, inside: Bool = true) {
        if let running = Self.runningAway(for: game) {
            // El mismo juego: vuelves a él (no se reabre). Otro: primero terminar el que sigue abierto o seguir jugándolo.
            if running.game?.id == game.id, let same = running.game { resumeAway(same); return }
            busy = Busy(running: running.game, asked: game); return
        }
        let open = Open(game: game, inside: inside)
        if UserDefaults.standard.bool(forKey: Self.firstTimeKey) { self.open = open } else { firstTime = open }
    }

    /// Lo que la app de consola de `game` tiene abierto ahora, según dejó dicho (`SalidaDeJuego.jugando`, de hace menos de
    /// `GameAway.forgetAfter`). nil: nada abierto, o una app de antes que no lo dice. `game`: el juego, si se sabe cuál.
    static func runningAway(for game: GameItem) -> RunningAway? {
        #if DEBUG
        if Demo.has("-demo-away-busy"), game.phoneGame?.engine.usesMailbox == true { return RunningAway(game: nil) }
        #endif
        guard let phone = game.phoneGame, phone.engine.usesMailbox,
              let salida = SalidaDeJuego.leer(motor: phone.engine.id), salida.como == .jugando,
              Date().timeIntervalSince(salida.cuando) < GameAway.forgetAfter else { return nil }
        let found = salida.juego.flatMap { id in GamesCatalog.shared.games.first { $0.phoneGame?.id == id } }
        return RunningAway(game: found)
    }
    struct RunningAway { let game: GameItem? }

    /// «Terminar y volver» o «Seguir jugando» con el juego que sigue abierto (`busy`).
    func settleBusy(_ busy: Busy, finish: Bool, env: AppEnvironment) {
        self.busy = nil
        let target = busy.running ?? busy.asked   // sin saber cuál, la misma app: la orden y la dirección son de ella
        if finish { finishAway(target, env: env) } else { resumeAway(target) }
    }

    func firstTimeDone() {
        UserDefaults.standard.set(true, forKey: Self.firstTimeKey)
        let next = firstTime
        firstTime = nil
        open = next
    }

    /// SA-A: al salir de un juego, el mismo aviso venga de dentro de Orbital o de la app de consola.
    func finished(_ how: GameExit?, game: GameItem, env: AppEnvironment) {
        open = nil
        closes += 1
        // Cerraste el telón sin abrir: el pedido (y una orden) se quitan del buzón, así la app que el motor abra de todos modos
        // no arranca el juego (revisión del 15 dic 2026).
        if how == nil, let phone = game.phoneGame, phone.engine.usesMailbox { Buzon.quitar(motor: phone.engine.id) }
        // «Seguir jugando» lo cuenta aunque la app de consola no deje fecha (Pikmin en iCube, 8 dic 2026), pero solo si de
        // verdad se abrió: «No abrir» o la ✕ del telón ya no lo suben al frente (15 dic 2026).
        if how != nil { PlayedHere.mark(game.id) }
        Task { await GameStates.shared.refresh(); HomeGamesStore.shared.repick() }   // la fecha de la partida que acabas de guardar
        guard let how else { return }
        switch how {
        case .crashed: crashed = game
        case .handedOff(let since):
            away.left(game.id, phone: game.phone, since: since)
            if Demo.has("-demo-engines") { welcomeBack(env: env) }   // en el simulador no hay consola: se regresa luego luego
        case .saved(let save):
            GamesCatalog.shared.setSave(game.id, save)
            // AV-A (3 dic 2026): el aviso de la app, el mismo de todas partes.
            if let note = GameNotice.exit(how) { env.notify(note.text, tone: note.tone) }
        }
    }

    /// `orbital-ios://pausa`: el botoncito de la app de consola o el botón de inicio del mando. Se abre la pausa del juego
    /// que dejaste allá: el que dice la app (`?juego=`) o, de una app de antes, el que Orbital recuerda (sin juego que
    /// recordar, Orbital se abre como siempre). true: era esa dirección.
    ///
    /// En frío (iOS cerró Orbital mientras jugabas) el catálogo está vacío: primero lo último que se supo, del iPhone; si
    /// tampoco está ahí, la pausa espera a que cargue (`waitingForCatalog`) y la vuelta no se da por hecha (tercera
    /// revisión del 14 dic 2026: antes no salía la pausa y además se gastaba la visita).
    @discardableResult func pauseAway(_ url: URL, env: AppEnvironment) -> Bool {
        guard url.absoluteString.hasPrefix(PausaOrbital.direccionDePausa) else { return false }
        guard open == nil, let (id, undo) = away.pause(asked: DireccionDePausa.juego(de: url)) else { return true }
        // La activación llegó antes que la dirección y la vuelta ya había empezado: se cancela («subiendo a la TV» no va).
        if undo { returnCheck?.cancel(); returnCheck = nil }
        let catalog = GamesCatalog.shared
        if catalog.find(id) == nil { catalog.restoreRemembered() }
        if let game = catalog.find(id) {
            // Una pausa de antes que seguía esperando ya no va: su espera se quita para que no salga encima de esta
            // (quinta revisión del 14 dic 2026).
            stopWaitingForCatalog()
            if game.phoneGame != nil { awayPause = game }
        } else {
            // Espera al catálogo: sale en cuanto llega (`onGames`), o se rinde al tope y la vuelta se da por hecha.
            away.holdPause(id)
            catalog.onGames = { [weak self] in self?.catalogLoaded(env: env) }
            giveUpLater(env: env)
            // Si mientras tanto ya haces otra cosa en Orbital (cualquier toque: otra pestaña, una ficha, el reproductor),
            // la pausa ya no sale encima: volviste (sexta revisión del 14 dic 2026).
            AnyTouch.watch { [weak self] in self?.userActed(env: env) }
        }
        return true
    }

    /// El tope de la pausa que espera al catálogo.
    @ObservationIgnored private var pendingGiveUp: Task<Void, Never>?

    /// Se rinde cuando le toca: el techo de `GameAway.pendingCeiling`, o `pendingFor` después de que la TV contestó.
    private func giveUpLater(env: AppEnvironment) {
        pendingGiveUp?.cancel()
        guard let left = away.pendingLeft() else { pendingGiveUp = nil; return }
        pendingGiveUp = Task { [weak self] in
            guard await Task.nap(for: .seconds(left)) else { return }
            self?.catalogLoaded(env: env)
        }
    }

    /// La pausa ya no espera al catálogo: ni su espera, ni el aviso del catálogo, ni el tope.
    private func stopWaitingForCatalog() {
        AnyTouch.stop()
        away.dropPendingPause()
        GamesCatalog.shared.onGames = nil
        pendingGiveUp?.cancel(); pendingGiveUp = nil
    }

    /// La TV terminó de contestar (con o sin el juego): la pausa sale si ya está, y si no, espera `pendingFor` más.
    func catalogTried(_ id: String, env: AppEnvironment) {
        // Solo si sigue esperando la misma pausa que pidió la carga (no una que llegó después; sexta revisión).
        guard away.pendingPause == id else { return }
        away.catalogTried(for: id)
        catalogLoaded(env: env)
        if away.pendingPause != nil { giveUpLater(env: env) }
    }

    /// La pausa espera a que cargue el catálogo.
    var waitingForCatalog: Bool { away.pendingPause != nil }
    /// De qué juego es la pausa que espera al catálogo.
    var waitingFor: String? { away.pendingPause }

    /// Tocaste Orbital mientras la pausa esperaba al catálogo: ya no sale y la vuelta se da por hecha.
    func userActed(env: AppEnvironment) {
        guard away.pendingPause != nil else { AnyTouch.stop(); return }
        stopWaitingForCatalog()
        welcomeBack(env: env)
    }

    /// El catálogo cambió (o pasó el tope): la pausa que esperaba sale si ya está su juego y no hay otro abierto en Orbital;
    /// si no va, volviste de jugar (cuarta revisión del 14 dic 2026).
    func catalogLoaded(env: AppEnvironment) {
        let catalog = GamesCatalog.shared
        guard let what = away.resolvePendingPause(has: { catalog.find($0)?.phoneGame != nil }, busy: open != nil),
              what != .wait else { return }
        AnyTouch.stop()
        catalog.onGames = nil
        pendingGiveUp?.cancel(); pendingGiveUp = nil
        if case .show(let id) = what, let game = catalog.find(id) { awayPause = game } else { welcomeBack(env: env) }
    }

    /// Al volver a primer plano, un momento después: si llegó `orbital-ios://pausa`, iOS lo entrega junto con la activación
    /// y en cualquier orden; esperar un poco deja que la pausa gane y `welcomeBack` no corra.
    func returned(env: AppEnvironment) async {
        _ = await Task.nap(for: DS.Games.pauseURLGrace)
        welcomeBack(env: env)
    }

    /// «Volver a Orbital» en esa pausa: ahora sí volviste de jugar.
    func stayHere(env: AppEnvironment) {
        awayPause = nil
        AnyTouch.stop()
        away.dropPendingPause()
        welcomeBack(env: env)
    }

    /// D2-C (Fer, 15 dic 2026): si la app de la consola sabe cerrar el juego cuando Orbital se lo pide, esa pausa dice
    /// «Seguir jugando» y «Terminar y volver»; con una app de antes, «Seguir» y «Volver», como siempre.
    static func canFinishAway(_ game: GameItem) -> Bool {
        guard let phone = game.phoneGame else { return false }
        return phone.engine.usesMailbox && EngineVersions.sabe("terminar", motor: phone.engine.id)
    }

    /// «Terminar y volver» en esa pausa: la app de la consola cierra el juego (el disco se guarda y va a la TV) y regresa a
    /// Orbital, que entonces dice cómo va tu avance. Antes «Volver a Orbital» dejaba la Xbox corriendo allá: iOS la cerraba
    /// después de golpe y el avance no llegaba a la TV.
    func finishAway(_ game: GameItem, env: AppEnvironment) {
        guard Self.canFinishAway(game), let phone = game.phoneGame else { stayHere(env: env); return }
        awayPause = nil
        stopWaitingForCatalog()
        away.left(game.id, phone: game.phone, since: .now)   // el mismo juego: el reloj de «jugaste» sigue desde que entraste
        #if DEBUG
        if Demo.has("-demo-engines") { welcomeBack(env: env); return }   // en el simulador no hay consola que cierre
        #endif
        do {
            try Buzon.ordenar(.terminar, motor: phone.engine.id)
            UIApplication.shared.open(phone.openURL)
        } catch {
            Logger(subsystem: "mx.iracheta.orbital", category: "juegos").error("no se pudo dejar «terminar» en el buzón: \(error.localizedDescription, privacy: .public)")
            stayHere(env: env)
        }
    }

    /// «Seguir» en esa pausa: de vuelta a la app de consola, donde el juego sigue abierto. Sin pedido en el buzón, su dirección
    /// solo la despierta.
    func resumeAway(_ game: GameItem) {
        awayPause = nil
        stopWaitingForCatalog()
        guard let phone = game.phoneGame else { return }
        away.left(game.id, phone: game.phone, since: .now)
        UIApplication.shared.open(phone.openURL)
    }

    /// Al volver de la app de la consola, en cualquier pestaña: se dice cómo va tu avance, revisando lo que deja la consola
    /// hasta que llegue a la TV (o se rinda: «va a la TV en cuanto la alcance»). VE-A: nunca «ya está» sin prueba.
    func welcomeBack(env: AppEnvironment) {
        // Con la pausa de un juego que sigue en su app (`orbital-ios://pausa`) no se volvió de jugar: ni «subiendo a la TV»
        // ni se reinicia desde cuándo juegas (revisión del 13 dic 2026). Se dice al quedarte en Orbital (`stayHere`).
        guard awayPause == nil, let visit = away.welcome() else { return }
        let id = visit.id, since = visit.since
        // VP-4: iOS deja una VPN a la vez; si la de Orbital apagó Tailscale (o la que fuera) al preparar el juego, se dice.
        if LocalTunnel.replacedAnother {
            LocalTunnel.forgetReplaced()
            env.notify("Se apagó tu otra VPN para preparar el juego", detail: "Vuelve a prender Tailscale para llegar a la TV fuera de casa", tone: .info)
        }
        let catalog = GamesCatalog.shared
        guard let partida = catalog.game(id)?.phoneGame?.partida else { return }
        let motor = catalog.game(id)?.phoneGame?.engine.id
        returnCheck?.cancel()
        returnCheck = Task {
            let clock = ContinuousClock(), started = clock.now, deadline = started + DS.Games.returnCheckFor
            // De una visita de horas no se dice «Jugaste…» (te fuiste y volviste mucho después; tercera revisión).
            let played = visit.played().flatMap { GameNotice.played($0, language: env.services.appSettings.uiLanguage) }
            var now = GameSaveNews.uploading
            while true {
                // Lo que la app dejó dicho después de que te fuiste manda: sigue abierto allá, se cerró de golpe, quedó
                // pendiente o ya llegó (revisión del 15 dic 2026: antes «va a la TV» aunque no fuera cierto).
                var said = motor.flatMap { SalidaDeJuego.leer(motor: $0) }.flatMap { $0.cuando >= since ? $0.como : nil }
                #if DEBUG
                if let fake = Demo.value(after: "-demo-salida").flatMap(SalidaDeJuego.Como.init(rawValue:)) { said = fake }
                #endif
                if let said, said != .mandando {
                    if let note = GameNotice.exitState(said) { env.notify(note.text, detail: note.detail ?? played, tone: note.tone) }
                    catalog.setSave(id, said == .mandada ? .synced : .pending)
                    return
                }
                // En el simulador no hay consola que escriba: «subiendo» un par de revisiones y luego «ya está».
                now = Demo.has("-demo-engines") ? (clock.now - started > DS.Games.returnCheckEvery ? .reachedTV : .uploading)
                                                 : GameSaveNews.from(GameStates.shared.saves[partida], since: since)
                if let note = GameNotice.news(now) { env.notify(note.text, detail: played, tone: note.tone) }
                if now != .uploading || clock.now > deadline { break }
                guard await Task.nap(for: DS.Games.returnCheckEvery) else { return }
            }
            if now == .uploading, let note = GameNotice.news(.waiting) { env.notify(note.text, detail: played, tone: note.tone) }
            catalog.setSave(id, now == .reachedTV ? .synced : .pending)
        }
    }
}

/// Montado una sola vez en la raíz: el telón y el juego a pantalla completa, la guía de la primera vez y la hoja de «se
/// cerró», para cualquier pantalla que abra un juego.
private struct GameSessionHost: ViewModifier {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase
    @Bindable private var session = GameSession.shared

    private func busyTitle(_ busy: GameSession.Busy) -> Text {
        let app = Text(verbatim: busy.asked.phoneGame?.engine.name ?? "")
        if let running = busy.running {
            return Text("«\(Text(verbatim: running.title))» sigue abierto en \(app)")   // no-es-título: el juego y su app
        }
        return Text("Hay un juego abierto en \(app)")   // no-es-título: la app de consola
    }

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $session.open) { open in
                GameLaunchView(game: open.game, inside: open.inside) { how in session.finished(how, game: open.game, env: env) }
                    .environment(env).environment(GamesCatalog.shared).duoBars()
            }
            .background {
                Color.clear.fullScreenCover(item: $session.awayPause) { game in
                    GameAwayPause(game: game, resume: { session.resumeAway(game) }, stay: { session.stayHere(env: env) },
                                  finish: GameSession.canFinishAway(game) ? { session.finishAway(game, env: env) } : nil)
                        .environment(env).duoBars()
                }
            }
            .onOpenURL { url in
                guard session.pauseAway(url, env: env), let asked = session.waitingFor else { return }
                #if DEBUG
                if Demo.has("-demo-games") { return }   // la demostración ya tiene su catálogo
                #endif
                Task { await GamesCatalog.shared.load(from: env.services.orbital); session.catalogTried(asked, env: env) }
            }
            // Otro juego de la misma app de consola sigue abierto allá: primero se decide qué pasa con él (no se cierra de golpe).
            .choiceSheet(item: $session.busy) { busy in
                ChoiceCard(title: busyTitle(busy),
                           detail: Text("Para abrir «\(Text(verbatim: busy.asked.title))» primero termina el que sigue abierto. Tu avance se guarda para la TV."),   // no-es-título: el juego
                           art: { let art = (busy.running ?? busy.asked).art; return (art.hero ?? art.cover)?.absoluteString }(),
                           primary: ChoiceAction(id: "game-busy-finish", title: Text("Terminar y volver"), symbol: "stop.circle") {
                               session.settleBusy(busy, finish: true, env: env)
                           },
                           options: [ChoiceAction(id: "game-busy-resume", title: Text("Seguir jugando"), symbol: "play.fill") {
                               session.settleBusy(busy, finish: false, env: env)
                           }],
                           id: "game-busy")
            }
            .appSheet(item: $session.firstTime) { _ in GameFirstTimeGuide { session.firstTimeDone() } }
            .appSheet(item: $session.crashed) { game in
                GameCrashPrompt(game: game) { again in session.crashed = nil; if again { session.play(game) } }
            }
            .onChange(of: scenePhase) { _, phase in
                // Al volver de una app de consola (aunque la hayas abierto directo, sin Orbital) la fecha de tu partida cambió:
                // «Seguir jugando» se vuelve a armar con ella (13 dic 2026).
                if phase == .active { Task { await session.returned(env: env) }; Task { await GameStates.shared.refresh(); HomeGamesStore.shared.repick() } }
            }
    }
}

extension View {
    func gameSessionHost() -> some View { modifier(GameSessionHost()) }
}

/// Cuándo abriste un juego desde este iPhone. iCube y DukeX no escriben la fecha de tu partida, así que sin esto Pikmin no
/// salía en «Seguir jugando» aunque lo acabaras de jugar (Fernando, 8 dic 2026). Se guarda por el id del juego de la TV.
enum PlayedHere {
    private static let key = "games.playedHere"
    static func mark(_ id: String, at date: Date = .now) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]
        all[id] = date.timeIntervalSince1970
        UserDefaults.standard.set(all, forKey: key)
    }
    static func date(_ id: String) -> Date? {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: Double])?[id].map { Date(timeIntervalSince1970: $0) }
    }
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
