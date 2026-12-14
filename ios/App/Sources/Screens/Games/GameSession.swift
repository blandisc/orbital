import OrbitalCore
import OrbitalPartidas
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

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

    /// Lo único que llaman las pantallas al tocar «Jugar» o la portada de un juego.
    func play(_ game: GameItem, inside: Bool = true) {
        let open = Open(game: game, inside: inside)
        PlayedHere.mark(game.id)   // «Seguir jugando» lo cuenta aunque la app de consola no deje fecha (Pikmin en iCube, 8 dic 2026)
        HomeGamesStore.shared.repick()   // y sube al frente de «Seguir jugando» en Inicio desde ya
        if UserDefaults.standard.bool(forKey: Self.firstTimeKey) { self.open = open } else { firstTime = open }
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
        returnCheck?.cancel()
        returnCheck = Task {
            let clock = ContinuousClock(), started = clock.now, deadline = started + DS.Games.returnCheckFor
            // De una visita de horas no se dice «Jugaste…» (te fuiste y volviste mucho después; tercera revisión).
            let played = visit.played().flatMap { GameNotice.played($0, language: env.services.appSettings.uiLanguage) }
            var now = GameSaveNews.uploading
            while true {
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

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $session.open) { open in
                GameLaunchView(game: open.game, inside: open.inside) { how in session.finished(how, game: open.game, env: env) }
                    .environment(env).environment(GamesCatalog.shared).duoBars()
            }
            .background {
                Color.clear.fullScreenCover(item: $session.awayPause) { game in
                    GameAwayPause(game: game, resume: { session.resumeAway(game) }, stay: { session.stayHere(env: env) })
                        .environment(env).duoBars()
                }
            }
            .onOpenURL { url in
                guard session.pauseAway(url, env: env), let asked = session.waitingFor, !Demo.has("-demo-games") else { return }
                Task { await GamesCatalog.shared.load(from: env.services.orbital); session.catalogTried(asked, env: env) }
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

/// Cualquier toque en la ventana de Orbital, sin quitárselo a nadie (nunca se reconoce: avisa y falla). Lo usa la pausa que
/// espera al catálogo para saber que ya estás haciendo otra cosa.
final class AnyTouch: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private static var current: AnyTouch?
    private var onTouch: (() -> Void)?

    static func watch(_ onTouch: @escaping () -> Void) {
        stop()
        // En frío, la dirección llega antes de que la ventana sea la principal: sirve la primera de la escena.
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return }
        let watcher = AnyTouch(target: nil, action: nil)
        watcher.onTouch = onTouch
        watcher.cancelsTouchesInView = false
        watcher.delaysTouchesBegan = false
        watcher.delaysTouchesEnded = false
        watcher.delegate = watcher
        window.addGestureRecognizer(watcher)
        current = watcher
    }

    static func stop() {
        guard let watcher = current else { return }
        current = nil
        watcher.onTouch = nil   // un toque que ya iba en camino tampoco avisa
        watcher.view?.removeGestureRecognizer(watcher)
    }

    /// Dónde empezó el toque: solo un toque que termina donde empezó cuenta (séptima revisión del 14 dic 2026: avisar al
    /// empezar contaba también el arrastre desde el borde de abajo, el de iOS para ir al inicio).
    private var startedAt: CGPoint?
    /// Lo más que se mueve un toque para seguir siendo un toque y no un arrastre.
    static let tapSlop: CGFloat = 20

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        // Se queda en `.possible` hasta que termine (nunca se reconoce: no le quita el toque a nadie).
        if startedAt == nil, let touch = touches.first, let view { startedAt = touch.location(in: view) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        defer { startedAt = nil; state = .failed }
        guard let start = startedAt, let touch = touches.first, let view else { return }
        let end = touch.location(in: view)
        guard hypot(end.x - start.x, end.y - start.y) <= Self.tapSlop, let touched = onTouch else { return }
        // Después de que el toque siga su camino, y solo con Orbital al frente (no un toque que llegó al irse).
        DispatchQueue.main.async { [weak self] in
            guard UIApplication.shared.applicationState == .active, let self, self.onTouch != nil else { return }
            self.onTouch = nil
            touched()
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        startedAt = nil
        state = .failed   // iOS se llevó el toque (un gesto del sistema): no cuenta
    }

    override func reset() {
        super.reset()
        startedAt = nil
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
