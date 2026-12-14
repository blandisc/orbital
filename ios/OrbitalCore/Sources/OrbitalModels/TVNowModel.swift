import Foundation
import OrbitalCore

/// «Viendo en la TV»: la tarjeta de Inicio que enseña y controla lo que se ve ahora en tu Orbital. Mientras la
/// app está activa consulta `OrbitalRemote.now()` cada pocos segundos; si tu Orbital no contesta (apagada, sin
/// túnel, una versión vieja) la tarjeta se oculta sin avisar; si el token ya no sirve, se oculta y queda un
/// aviso para que lo veas en Ajustes. Un botón de la tarjeta actualiza el estado al instante con su respuesta,
/// sin esperar al siguiente sondeo.
@MainActor
public final class TVNowModel: ObservableModel {
    public private(set) var now: OrbitalRemote.NowPlaying? { didSet { if oldValue != now { changed() } } }
    /// El juego que corre en la consola (modo acompañante) y cómo está la consola mientras tanto.
    public private(set) var game: OrbitalRemote.Game? { didSet { if oldValue != game { changed() } } }
    public private(set) var console: OrbitalRemote.ConsoleState? { didSet { if oldValue != console { changed() } } }
    private var consoleFetchedAt: Date?
    static let consoleSeconds: TimeInterval = 30
    /// Cuándo llegó `now` (para interpolar el avance entre sondeos, sin saltar cada pocos segundos).
    public internal(set) var fetchedAt = Date()
    /// El token de tu Orbital ya no sirve: Ajustes lo enseña (la tarjeta, mientras tanto, se oculta).
    public internal(set) var tokenProblem = false { didSet { if oldValue != tokenProblem { changed() } } }
    /// Un botón está en vuelo: el siguiente toque se ignora (sin doble acción) y el botón se atenúa.
    public private(set) var busy = false { didSet { if oldValue != busy { changed() } } }
    /// Hay un campo de texto con foco en la TV («Escribir» en el control completo). nil: la consola no lo dice (se enseña igual).
    public private(set) var textField: Bool? { didSet { if oldValue != textField { changed() } } }
    /// Lo que hace cada botón del mando en la pantalla de la TV ahora («alt» → «Mi lista»), para rotular el control.
    public private(set) var legend: [String: String] = [:] { didSet { if oldValue != legend { changed() } } }
    /// La sección de la TV al frente, para «‹ Sección ›».
    public private(set) var section: String? { didSet { if oldValue != section { changed() } } }
    /// Ya contestó la TV desde que la app se abrió: antes de eso «nada sonando» no se sabe (el control dice «Conectando…»).
    public private(set) var answered = false { didSet { if oldValue != answered { changed() } } }
    /// La TV no contesta (apagada, otra red): el control lo dice en vez de quedarse en «Conectando…» para siempre.
    public private(set) var unreachable = false { didSet { if oldValue != unreachable { changed() } } }
    /// Sube cada vez que la TV dice que el juego se cerró o cambió por otro (para quitar su temporizador). Que la TV no conteste
    /// un rato no cuenta: antes un tropiezo del Wi‑Fi borraba el temporizador (revisión del 30 nov 2026).
    public private(set) var gameEnded = 0 { didSet { changed() } }
    private var answeredGame: String?
    private func answered(game new: OrbitalRemote.Game?) {
        if let last = answeredGame, last != new?.id { gameEnded += 1 }
        answeredGame = new?.id
    }

    /// «Intentar de nuevo» del control: pregunta ya, sin esperar el siguiente sondeo.
    public func retryNow() async {
        unreachable = false
        // Con el sondeo en marcha se reinicia: si no, tras «Reintentar» seguía la espera larga de las fallas (revisión del
        // 28 nov 2026). El primer sondeo del reinicio va sin espera.
        if active, !localPlayerOpen, services.orbital.isConfigured { setActive(true); return }
        await tick()
    }
    /// La pantalla de la TV al frente (la manda la consola; nil en versiones viejas): el control se arma según ella.
    public private(set) var screen: String? { didSet { if oldValue != screen { changed() } } }
    /// Lo enfocado en la TV (CT-A): la tarjeta de arriba del pad. nil: nada, un panel encima o una TV de antes.
    public private(set) var focus: OrbitalRemote.Focus? { didSet { if oldValue != focus { changed() } } }
    /// Las versiones de lo que se ve (IV-A), del título que las pidió; nil mientras no se piden.
    public private(set) var versions: (id: String, list: [OrbitalRemote.Version])? { didSet { changed() } }
    public private(set) var versionsLoading = false { didSet { if oldValue != versionsLoading { changed() } } }
    public private(set) var versionsFailed = false { didSet { if oldValue != versionsFailed { changed() } } }
    /// Por qué no llegaron, en palabras de la TV («Actualiza tu Orbital…», «Tu Orbital no contesta…» o lo que dijo ella). nil:
    /// no se sabe (la hoja dice lo de siempre). Antes todo era «Revisa que esté prendida», también con la TV prendida.
    public private(set) var versionsProblem: String? { didSet { if oldValue != versionsProblem { changed() } } }

    /// Pide a la TV las versiones de lo que se ve (una vez por capítulo o película).
    /// Si la TV pasa al siguiente capítulo mientras se piden, se piden las suyas; lo que llega del anterior (o un pedido
    /// cancelado) no se usa: antes la hoja se quedaba en «No pude traer las versiones» o con las del capítulo de antes.
    public func loadVersions() async {
        guard let now, let meta = now.metaID, !now.live else { return }
        let id = now.videoID ?? meta
        if versions?.id == id || versionsAsked == id { return }
        versionsAsked = id
        if versions?.id != id { versions = nil }
        versionsLoading = true; versionsFailed = false; versionsProblem = nil
        defer { if versionsAsked == id { versionsAsked = nil; versionsLoading = false } }
        do {
            let list = try await services.orbital.versions(kind: now.kind, metaID: meta, videoID: now.videoID)
            if versionsAsked == id { versions = (id, list) }
        } catch {
            guard versionsAsked == id, !Task.isCancelled else { return }
            versionsFailed = true; versionsProblem = (error as? OrbitalRemote.Failure)?.description
        }
    }
    private var versionsAsked: String?

    /// Si la última versión pedida no se pudo poner (la TV no contestó o ya era otro capítulo).
    public private(set) var versionSwitchFailed = false { didSet { if oldValue != versionSwitchFailed { changed() } } }
    private var switching = false

    /// Pone esa versión en la TV en el mismo minuto (corta 2–4 s). true: la TV la puso.
    /// Solo si la lista es de lo que suena ahora: una versión del capítulo anterior abriría el archivo equivocado.
    @discardableResult public func switchVersion(_ version: OrbitalRemote.Version) async -> Bool {
        guard let now, !switching, versions?.id == (now.videoID ?? now.metaID) else { versionSwitchFailed = true; return false }
        switching = true; defer { switching = false }
        let at = now.paused ? now.position : now.position + max(0, Date().timeIntervalSince(fetchedAt))
        do { try await services.orbital.switchVersion(version, now: now, at: at); versionSwitchFailed = false }
        catch { versionSwitchFailed = true }
        await tick()
        return !versionSwitchFailed
    }
    /// Los sustos de la película que suena en la TV (Where's The Jump); nil: no hay mapa (o no es película).
    public internal(set) var scares: [JumpScare]? { didSet { if oldValue != scares { changed() } } }
    var scaresFor: String?

    /// Qué control conviene: lo que suena, la TV en vivo, escribir o moverse por la interfaz.
    public enum Context: Equatable, Sendable { case player, live, typing, browse }
    public var context: Context {
        if textField == true || screen == "search" || screen == "login" { return .typing }
        // Con algo sonando, el reproductor manda salvo que la TV diga que estás en su interfaz (un menú, una ficha).
        if let now, screen == nil || screen == "player" || screen == "live" { return now.live ? .live : .player }
        return .browse
    }
    /// El volumen de la TV (si la consola lo dice) y si tu Orbital todavía no sabe cambiarlo desde el iPhone.
    public private(set) var volume: OrbitalRemote.Volume? { didSet { if oldValue != volume { changed() } } }
    public private(set) var volumeOutdated = false { didSet { if oldValue != volumeOutdated { changed() } } }
    /// Cada vez que el + se frena en 100 (vibra, V5-B) y si toca decir «El Extra es solo para videos» (V6-A).
    public private(set) var volumeBrakes = 0 { didSet { if oldValue != volumeBrakes { changed() } } }
    public private(set) var extraOnlyForVideos = false { didSet { if oldValue != extraOnlyForVideos { changed() } } }
    /// Tu Orbital está conectada (dirección y token): el control de la TV está a la mano aunque no se reproduzca nada.
    public var isConfigured: Bool { services.orbital.isConfigured }
    /// La consola todavía no tiene el control completo (versión anterior): el pad se esconde y se avisa.
    public internal(set) var remoteOutdated = false { didSet { if oldValue != remoteOutdated { changed() } } }
    /// Lo que la TV le dejó al iPhone viaja en el mismo sondeo; aquí se le pasa a quien lo atiende (ver `InboxModel`).
    public var inbox: InboxModel?
    let services: Services
    let intervalNanoseconds: UInt64
    private var pollTask: Task<Void, Never>?
    /// Sondeos fallidos seguidos: uno solo (un tropiezo del Wi‑Fi) no esconde la tarjeta ni cierra el control remoto.
    private var failures = 0
    /// Si la app está al frente (lo último que pidió `setActive`).
    private var active = false
    private var servicesWatch: ObservableModel.Subscription?
    private var seenGeneration = 0
    /// Lo último que se supo de la conexión (dirección y si hay token): cualquier aviso de los servicios la compara.
    private var seenConnection = ""
    private var connection: String { let o = services.orbital; return o.isConfigured ? (o.base?.absoluteString ?? "") : "" }

    public init(_ services: Services, intervalSeconds: Double = 5) {
        self.services = services
        self.intervalNanoseconds = UInt64(intervalSeconds * 1_000_000_000)
        super.init()
        seenGeneration = services.generation
        seenConnection = connection
        // Conectar tu Orbital (a mano o con el QR) con la app abierta: el sondeo empieza ya, no al volver de segundo plano.
        // Se mira la conexión misma y no solo `generation`: volver a emparejar sin claves nuevas no rearma los servicios.
        servicesWatch = services.onChange { [weak self] in
            guard let self else { return }
            let connection = self.connection
            guard self.services.generation != self.seenGeneration || connection != self.seenConnection else { return }
            self.seenGeneration = self.services.generation
            self.seenConnection = connection
            self.changed()   // conectaste o desconectaste tu Orbital: el accesorio aparece o se va
            self.forgetTV()   // otra TV (o la misma, otra vez): su `rev`, su reloj y su red de casa no son los de la anterior
            if self.active { self.setActive(true) }
        }
    }

    /// La pantalla apareció o la app volvió a primer plano (`active`), o se fue (`!active`): empieza o para el sondeo.
    public func setActive(_ active: Bool) {
        pollTask?.cancel()
        pollTask = nil
        failures = 0
        answeredSinceActive = false
        self.active = active
        staleTask?.cancel()
        // Al activar (volver a la app, abrir o cerrar el control, «Intentar ya») lo de antes no se da por bueno: «poniéndose al
        // día» hasta que conteste una pregunta hecha desde ahora, y si lo último ya es viejo, «sin noticias» de una vez.
        if active { activatedAt = Date(); catchingUp = heardAt != nil; armStale(); recheckHome() }
        if !active { stopWatchingNetwork() }
        guard active, !localPlayerOpen else { return }   // con el reproductor del iPhone abierto, en pausa (A11)
        // Al volver de segundo plano se pregunta ya (el primer sondeo va sin espera); lo último que se supo se queda mientras
        // tanto: antes se borraba y el accesorio parpadeaba («de repente desaparece»).
        // Sin tu Orbital, nada de la tele se queda: el juego dejaba su barra abajo para siempre (revisión del 27 nov 2026).
        guard services.orbital.isConfigured else { answered(game: nil); now = nil; game = nil; console = nil; focus = nil; legend = [:]; return }
        pollTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                let started = Date()
                await self.tick()
                // `remote_wait`: si la TV de verdad esperó a que algo cambiara, la siguiente sale casi de una vez; si contestó de
                // inmediato (otra TV, su reloj atrasado), al ritmo de siempre: antes preguntaba 10 veces por segundo.
                let delay = self.failures == 0 && self.waits && Date().timeIntervalSince(started) >= Self.realWait ? Self.waitGapNanoseconds
                    : Self.pollDelay(failures: self.failures, remoteOpen: self.remoteOpen, base: self.intervalNanoseconds)
                guard await Task.nap(nanoseconds: delay) else { return }
            }
        }
    }

    /// Lo que se ve en la TV, al día aunque no se esté sondeando (Siri con la app en segundo plano): si lo último que se
    /// supo tiene más de unos segundos o no se está sondeando, se pregunta otra vez.
    public func refreshNow() async {
        guard services.orbital.isConfigured, pollTask == nil || Date().timeIntervalSince(fetchedAt) > Self.freshSeconds else { return }
        // Lo último que se supo ya es viejo (la app en segundo plano): esta respuesta manda tal cual. Antes la primera «nada»
        // se ignoraba y Siri descargaba lo que estaba en la TV hace horas; si no contesta, no se da por bueno lo de antes
        // (revisión del 30 nov 2026).
        let old = Date().timeIntervalSince(fetchedAt) > Self.hideAfter
        let before = fetchedAt
        await tick(immediately: old)
        if old, fetchedAt == before { now = nil; game = nil }
    }

    static let freshSeconds: TimeInterval = 3
    static let failuresToHide = 3
    static let hideAfter: TimeInterval = 15
    /// Con el control abierto se pregunta más seguido (la leyenda y el avance siguen a la TV).
    static let remoteInterval: UInt64 = 1_500_000_000
    private(set) var remoteOpen = false
    /// Si la TV no contesta, se le pregunta cada vez menos: 5 s → 15 s → 60 s (A11, 10 nov 2026). Antes era cada 5 s para
    /// siempre, con la TV apagada o lejos (batería y datos). «Intentar de nuevo» del control (`retryNow`) pregunta ya.
    /// Con el intervalo normal de 5 s: ×3 = 15 s, ×12 = 60 s.
    static let slowFactor: UInt64 = 3
    static let slowestFactor: UInt64 = 12

    /// Cuánto esperar antes del siguiente sondeo: lo normal (más seguido con el control abierto) mientras la TV contesta; un
    /// tropiezo suelto con el control abierto tampoco frena; tras eso, ×3, y desde `failuresToHide` fallos seguidos, ×12.
    static func pollDelay(failures: Int, remoteOpen: Bool, base: UInt64) -> UInt64 {
        if failures == 0 || (remoteOpen && failures == 1) { return remoteOpen ? remoteInterval : base }
        // Con el control abierto la espera no pasa del sondeo normal (5 s): lo estás usando y «se pone al día solo» al volver.
        if remoteOpen { return base }
        return base * (failures < failuresToHide ? slowFactor : slowestFactor)
    }

    /// El reproductor del iPhone está abierto: no se sondea la TV (lo que ves está aquí, no allá). Al cerrarlo, sigue.
    private var localPlayerOpen = false
    public func setLocalPlayerOpen(_ open: Bool) {
        guard localPlayerOpen != open else { return }
        localPlayerOpen = open
        if active { setActive(true) }
    }

    /// El control se abrió o se cerró: con él abierto, el sondeo va más rápido.
    public func setRemoteOpen(_ open: Bool) {
        guard remoteOpen != open else { return }
        remoteOpen = open
        if !open { stopWatchingNetwork() }
        if active { setActive(true) }   // y la red de casa se vuelve a comprobar (`recheckHome`)
    }


    /// `long`: puede usar la espera larga. La primera pregunta tras activar y la de después de una tecla (`refreshSoon`) no.
    func tick(immediately: Bool = false, long: Bool = true) async {
        let ticket = nextTicket()
        let asked = Date()   // la hora de la pregunta: la respuesta dice cómo estaba la TV entonces, no al llegar
        let since = long && answeredSinceActive && canWait && !skipWait ? lastRev : nil
        skipWait = false
        let waited = since != nil
        do {
            let snapshot = try await fetchSnapshot(since: since, wait: waited ? longWait : 0)
            // `gone`: la espera se cortó del lado de la TV. Contestó (no es falla) y nada cambió: la siguiente, sin espera.
            if snapshot.gone { failures = 0; skipWait = true; heard(at: asked); return }
            guard admit(snapshot, ticket: ticket, asked: asked, since: since) else { return }
            answeredSinceActive = true
            setNow(snapshot.playing, immediately: immediately)
            game = snapshot.game
            answered(game: snapshot.game)
            textField = snapshot.textField
            legend = snapshot.legend
            section = snapshot.section
            screen = snapshot.screen
            focus = snapshot.focus
            echoIfFocusMoved()
            if let live = snapshot.players { players = live }   // `players_live`: al día con cada respuesta
            // F1: si la TV ya dice qué sabe hacer y no anuncia el control completo, el pad se esconde sin esperar un 404.
            let remote = services.orbital
            if remote.contract.isKnown { remoteOutdated = !remote.supports("remote_input") }
            if let v = snapshot.volume, !sendingVolume, Date() >= volumeHeldUntil { volume = v }
            failures = 0
            fetchedAt = asked
            // Tras una espera larga la TV confirma cómo está al contestar, no al preguntar.
            heard(at: waited ? Date() : asked)
            answered = true
            unreachable = false
            tokenProblem = false
            if !snapshot.inbox.isEmpty { await inbox?.process(snapshot.inbox) }
            // Mientras hay juego, cómo está la consola (cada medio minuto; sin juego no se pide).
            if game != nil {
                if consoleFetchedAt.map({ Date().timeIntervalSince($0) > Self.consoleSeconds }) ?? true { await refreshConsole() }
            } else { console = nil; consoleFetchedAt = nil }
        } catch let failure as OrbitalRemote.Failure where failure.lostPairing {
            tokenProblem = true
            now = nil
            game = nil
        } catch is CancellationError {
            // Se canceló (se abrió o cerró el control, otra tecla): no es que la TV no conteste.
        } catch {
            // Sin red, la consola apagada o una versión vieja: la tarjeta se va sin ruido (se reintenta solo), pero no por un
            // solo tropiezo (un sondeo lento que vence a los 12 s tampoco cuenta doble).
            failures += 1
            if failures >= 2 { unreachable = true }
            let stale = Date().timeIntervalSince(fetchedAt) > Self.hideAfter
            // Unos tropiezos seguidos (Wi‑Fi que se duerme) no lo esconden; pero si lo último que se supo ya es viejo (volviste a
            // la app horas después, la TV apagada), con el primero basta: no se enseña lo de ayer.
            if stale, failures >= Self.failuresToHide || (!answeredSinceActive && failures >= 2) { now = nil; game = nil }
        }
    }

    /// Un botón del control que no llegó a la TV (apagada, otra red): la app lo dice (`notifyOrbital`). Antes el botón se
    /// apagaba un momento y nada; el control seguía viéndose vivo unos 35 s (revisión del 27 nov 2026).
    public var onCommandFailed: ((Error) -> Void)?
    private var lastMissed = Date.distantPast
    func missed(_ error: Error) {
        guard !(error is CancellationError) else { return }
        refreshSoon()   // que el sondeo se entere ya de que no contesta
        guard Date().timeIntervalSince(lastMissed) > 4 else { return }   // una ráfaga de teclas: un solo aviso
        lastMissed = Date()
        onCommandFailed?(error)
    }

    // MARK: orden de las respuestas
    private var issued = 0, applied = 0
    private func nextTicket() -> Int { issued += 1; return issued }; func inOrder(_ ticket: Int) -> Bool { ticket >= applied }
    func accept(_ ticket: Int) -> Bool {
        guard ticket >= applied else { return false }
        applied = ticket
        answeredSinceActive = true
        return true
    }
    private var answeredSinceActive = false

    /// Lo que suena. Una sola respuesta vacía (la TV entre un episodio y el siguiente) no lo quita: hacen falta dos seguidas
    /// o unos segundos; si no, la hoja del control se cerraba y el accesorio parpadeaba.
    private func setNow(_ value: OrbitalRemote.NowPlaying?, immediately: Bool = false) {
        if value == nil, now != nil, !immediately {
            emptyAnswers += 1
            if emptyAnswers == 1 { firstEmpty = Date() }
            // La primera vacía no lo quita; la segunda, o unos segundos después de la primera, sí (con cualquier ritmo de sondeo).
            if emptyAnswers < Self.emptyToStop, Date().timeIntervalSince(firstEmpty) < Self.emptyGrace { return }
        } else { emptyAnswers = 0 }
        now = value
    }
    private var emptyAnswers = 0
    private var firstEmpty = Date.distantPast
    static let emptyToStop = 2
    static let emptyGrace: TimeInterval = 3

    /// Una tecla del mando desde el control completo (sin esperar ni bloquear: el pad manda varias seguidas).
    /// Devuelve si llegó (lo que va en fila detrás de otra cuenta como enviado).
    @discardableResult
    public func press(_ action: OrbitalRemote.InputAction) async -> Bool {
        // En fila, una tras otra: «abajo, abajo, derecha» llega en ese orden (cada una en su propia petición podía llegar
        // revuelta por el túnel y el foco caía en otro lado).
        // Lo que no llegó no se amontona (CT-C): con unas ya esperando, la siguiente no entra (no llegan cinco flechas de golpe).
        guard pendingKeys.count < Self.maxQueuedKeys else { droppedKeys += 1; return false }
        pendingKeys.append((action, Date()))
        guard !sendingKeys else { return true }
        sendingKeys = true
        defer { sendingKeys = false }
        // `remote_batch`: lo que se juntó mientras iba una, en un solo lote con su `seq` (`TVNowModel+Wire`).
        if services.orbital.announces("remote_batch") {
            let sent = await sendBatches()
            refreshSoon()
            return sent
        }
        var sent = true
        while !pendingKeys.isEmpty {
            let next = pendingKeys.removeFirst()
            // Una tecla que esperó demasiado (la red se atoró) ya no se manda: llegaría tarde y haría otra cosa.
            guard Date().timeIntervalSince(next.at) < Self.keyFreshness else { droppedKeys += 1; sent = false; continue }
            // Un tropiezo suelto (la tele ocupada, «más despacio») se reintenta una vez antes de tirar la fila: antes la primera
            // falla tiraba todas las que esperaban y el control «se trababa» (Fer, 13 dic 2026: «a veces se traba»).
            var tries = 0
            while true {
                beginCommand(); defer { endCommand() }
                // El «recibido» solo dice que la tecla llegó (`unconfirmed`); «al día» lo dice el siguiente /now.
                do { try await services.orbital.input(next.action); remoteOutdated = false; armEcho(); break }
                catch OrbitalRemote.Failure.outdated { remoteOutdated = true; pendingKeys.removeAll(); sent = false; break }
                catch let failure as OrbitalRemote.Failure where failure.lostPairing { tokenProblem = true; pendingKeys.removeAll(); sent = false; break }
                catch {
                    tries += 1
                    if tries <= Self.keyRetries, !(error is CancellationError), Date().timeIntervalSince(next.at) < Self.keyFreshness,
                       await Task.nap(nanoseconds: Self.keyRetryNanoseconds) { continue }
                    pendingKeys.removeAll(); missed(error); sent = false; break   // sin red: las que esperaban se tiran (no llegan 50 s después)
                }
            }
        }
        refreshSoon()
        return sent
    }
    var pendingKeys: [(action: OrbitalRemote.InputAction, at: Date)] = []
    /// Cuánto puede esperar una tecla en fila. Era 1,5 s, y con la tele ocupada las teclas llegaban a ~1,2–1,5 s y se
    /// tiraban; la TV ya las atiende en su propio carril (13 dic 2026), y 3 s deja margen sin que lleguen «otra cosa».
    static let keyFreshness: TimeInterval = 3
    static let keyRetries = 1
    static let keyRetryNanoseconds: UInt64 = 250_000_000
    static let maxQueuedKeys = 3
    private var sendingKeys = false
    /// `remote_rev` y `remote_lan` (`TVNowModel+Wire`): lo último que dijo la TV de sí misma, el lote que sigue y el camino de casa.
    var lastRev: Int?, lastAt: Double?, seq = 0, homeTask: Task<Void, Never>?, homeProven = false, pathWatch: AnyObject?, skipWait = false, backwards = 0, takenAt: Date?
    let session = String(UUID().uuidString.prefix(12))
    public internal(set) var home: OrbitalRemote.HomeRoute? { didSet { if oldValue != home { changed() } } }
    /// A dónde fue la última tecla que la TV no tomó («other», «game», «offline»): la línea lo dice en palabras.
    public internal(set) var refusedTarget: String? { didSet { if oldValue != refusedTarget { changed() } } }
    /// La tecla que no llegó (en un lote, la que la TV dice en `targets`), y lo que dijo la TV (`detail`).
    public internal(set) var refusedKey: OrbitalRemote.InputAction?, refusedDetail: String?
    var refusalTask: Task<Void, Never>?

    /// Tras una tecla, la pantalla de la TV cambió: lo que hace cada botón (la leyenda) se pide enseguida, no al siguiente
    /// sondeo; varias teclas seguidas piden una sola vez.
    func refreshSoon() {
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            guard let self else { return }
            let before = (self.screen, self.legend)
            _ = await Task.nap(nanoseconds: Self.settleNanoseconds)
            guard !Task.isCancelled else { return }
            await self.tick(long: false)   // lo que hizo la tecla, ya: sin esperar a que cambie otra cosa
            // La tele junta ~300 ms antes de avisar qué pantalla tiene: si la respuesta aún es la de antes, se pregunta otra
            // vez enseguida en lugar de esperar el siguiente sondeo (1,5 s), que se veía como «no refleja la pantalla».
            guard self.screen == before.0, self.legend == before.1 else { return }
            guard await Task.nap(nanoseconds: Self.settleNanoseconds), !Task.isCancelled else { return }
            await self.tick(long: false)
        }
    }

    private var settleTask: Task<Void, Never>?
    static let settleNanoseconds: UInt64 = 400_000_000

    /// Las tres frases que se sugieren bajo el micrófono y de qué momento son (serie, película, en vivo o nada en la TV).
    public internal(set) var hints: [String] = VoiceMoment.home.fallbackHints { didSet { if oldValue != hints { changed() } } }
    public internal(set) var momentHints: VoiceMoment = .home { didSet { if oldValue != momentHints { changed() } } }

    /// Los controles conectados a la TV (IN2-A); vacío o nil: no se enseña nada (MN-A).
    public internal(set) var players: [OrbitalRemote.ConnectedPlayer]? { didSet { if oldValue != players { changed() } } }

    /// CT-C (14 dic 2026): cuándo contestó la TV por última vez (un sondeo o el «recibido» de una orden), si ya pasó demasiado
    /// sin noticias (`stale`) y si una orden lleva más de medio segundo sin «recibido» (`unconfirmed`). Ver `TVNowModel+Link`.
    /// Solo avisa al pasar de «nunca» a «ya contestó»: cada sondeo no repinta el control ni la isla.
    public internal(set) var heardAt: Date? { didSet { if (oldValue == nil) != (heardAt == nil) { changed() } } }
    public internal(set) var stale = false { didSet { if oldValue != stale { changed() } } }
    /// Desde cuándo no hay noticias (lo último que se supo al pasar a `stale`): el contador de la línea no vuelve a cero con
    /// una respuesta suelta mientras se confirma que volvió (`staleRecoveries`).
    public internal(set) var staleFrom: Date?
    /// Recién activado: lo que se ve es lo de antes y todavía no contesta una pregunta nueva.
    public internal(set) var catchingUp = false { didSet { if oldValue != catchingUp { changed() } } }
    public internal(set) var unconfirmed = false { didSet { if oldValue != unconfirmed { changed() } } }
    /// Sube con cada tecla tirada por no amontonarse (`maxQueuedKeys`): la línea lo marca un momento.
    public internal(set) var droppedKeys = 0 { didSet { if oldValue != droppedKeys { changed() } } }
    /// El eco de CT-A atado a tu tecla: lo enfocado en la TV en la respuesta que siguió a ella (`echoCount` sube con cada uno).
    public internal(set) var echoTitle: String?
    public internal(set) var echoCount = 0 { didSet { if oldValue != echoCount { changed() } } }
    var echoArmed: (before: String?, until: Date)?
    var staleTask: Task<Void, Never>?, confirmTask: Task<Void, Never>?, inFlight = 0
    var activatedAt = Date.distantPast, staleSince = Date.distantPast, staleRecoveries = 0, playersFailures = 0





    /// Escribir en la TV (lo que tiene el foco, normalmente la búsqueda); `submit`: además, buscar.
    public func type(_ text: String, submit: Bool, replace: Bool = false) async {
        beginCommand(); defer { endCommand() }
        do { try await services.orbital.type(text, submit: submit, replace: replace) }
        catch OrbitalRemote.Failure.outdated { remoteOutdated = true }
        catch { missed(error) }
    }


    /// Un botón de la tarjeta: `toggle · pause · play · skip (delta en segundos) · next · previous · stop · mute`. Devuelve
    /// si la TV lo recibió: Siri ya no dice «En pausa» cuando no llegó (revisión del 30 nov 2026).
    @discardableResult
    public func control(_ action: String, delta: Double? = nil, track: String? = nil) async -> Bool {
        guard !busy else { return false }
        busy = true
        beginCommand()
        defer { busy = false; endCommand() }
        let ticket = nextTicket()
        let asked = Date()
        do {
            var playing: OrbitalRemote.NowPlaying?
            do { playing = try await services.orbital.control(action: action, delta: delta, track: track) }
            catch OrbitalRemote.Failure.refused where ["channel_up", "channel_down"].contains(action) {
                // Una consola de antes no conoce «channel_up/down»: con «next/previous» cambiaba de canal igual.
                playing = try await services.orbital.control(action: action == "channel_up" ? "next" : "previous", delta: delta, track: track)
            }
            guard accept(ticket) else { return true }
            applied = issued   // la respuesta de una acción es la verdad: un sondeo de antes que llegue después no la deshace
            setNow(playing, immediately: action == "stop")   // «Salir» se ve al momento
            fetchedAt = asked; heard(at: asked)
            tokenProblem = false
            return true
        } catch let failure as OrbitalRemote.Failure where failure.lostPairing {
            tokenProblem = true
        } catch {
            // No se pudo: se deja como estaba (el siguiente sondeo lo corrige) y se dice que no llegó.
            missed(error)
        }
        return false
    }

    /// Sube o baja el volumen de la TV (de 5 en 5): la barra se mueve al momento y la TV lo recibe sin hacer fila. Si tocas
    /// varias veces (o mantienes el botón) mientras va una orden, se juntan en la siguiente («+15» en vez de tres «+5»
    /// esperando su turno). Mientras cambias, y un momento después, el sondeo no regresa la barra al volumen de antes (la TV
    /// todavía no se enteraba y la barra brincaba hacia atrás y adelante).
    public func changeVolume(by delta: Int) async {
        // Con el botón mantenido un rato (la repetición de iOS, cada ~0,1 s, ya van 3) sube de 10 en 10: más rápido (Fernando,
        // 6 nov). Tres toques tuyos seguidos siguen siendo +15.
        let now = Date()
        volumeStreak = now.timeIntervalSince(lastVolumePress) < VolumeSteps.repeatGap ? volumeStreak + 1 : 0
        lastVolumePress = now
        let delta = volumeStreak >= VolumeSteps.repeatsBeforeFast ? delta * 2 : delta
        let (outcome, shown) = volumeSteps.press(delta, on: volume)
        switch outcome {
        case .hold: return
        case .onlyVideos: showExtraOnlyForVideos(); return
        case .brake: volumeBrakes += 1
        case .send: break
        }
        let before = volume
        if let shown { volume = shown }
        volumeHeldUntil = Date().addingTimeInterval(Self.volumeHold)
        pendingVolume += delta
        guard !sendingVolume else { return }   // ya va una: esta se suma a la siguiente
        sendingVolume = true
        defer { sendingVolume = false; volumeHeldUntil = Date().addingTimeInterval(Self.volumeHold) }
        while pendingVolume != 0 {
            let step = pendingVolume
            pendingVolume = 0
            let ticket = nextTicket()
            let asked = Date()
            beginCommand(); defer { endCommand() }
            do {
                let playing = try await services.orbital.control(action: "volume", delta: Double(step))
                heard(at: asked)
                if accept(ticket) { setNow(playing); fetchedAt = asked }   // con su hora: la barra de avance no brinca
                volumeOutdated = false
            } catch let failure as OrbitalRemote.Failure where failure.lostPairing {
                tokenProblem = true; pendingVolume = 0
            } catch OrbitalRemote.Failure.outdated {
                volumeOutdated = true; pendingVolume = 0   // una consola sin la acción «volume»: se avisa que hay que actualizarla
            } catch OrbitalRemote.Failure.refused {
                volumeOutdated = true; pendingVolume = 0   // las de antes contestan «Esa acción no existe»
            } catch {
                // No llegó (la TV no contesta): la barra regresa a donde estaba y se dice, como las demás teclas.
                pendingVolume = 0; volume = before; missed(error)
            }
        }
    }

    private func showExtraOnlyForVideos() {
        extraOnlyForVideos = true
        Task { _ = await Task.nap(for: .seconds(Self.extraHintStays)); extraOnlyForVideos = false }
    }

    /// Lo que falta mandar del volumen, si ya va una orden, y hasta cuándo el sondeo no toca la barra.
    private var pendingVolume = 0, sendingVolume = false, lastVolumePress = Date.distantPast, volumeStreak = 0
    private var volumeSteps = VolumeSteps()
    static let extraHintStays: Double = 3
    private var volumeHeldUntil = Date.distantPast
    /// Cuánto se respeta la barra tras el último cambio antes de volver a creerle al sondeo.
    static let volumeHold: TimeInterval = 1.5

    /// Silencio sí / no (el de Windows, igual que en la TV).
    public func toggleMute() async {
        guard !busy else { return }   // si no se va a mandar, no se cambia el ícono
        if let v = volume { volume = .init(level: v.level, muted: !v.muted, extra: v.extra, extraMax: v.extraMax) }
        await control("mute")
    }

    /// Cómo está la consola, ya (al abrir la tarjeta o tras cambiar algo).
    public func refreshConsole() async {
        consoleFetchedAt = Date()
        let mine = consoleTurn
        // Un vistazo que salió antes de que cambiaras el modo no regresa el viejo (revisión del 30 nov 2026).
        if let state = try? await services.orbital.console(), mine == consoleTurn { console = state }
    }
    private var consoleTurn = 0

    /// Volver al juego, ir al Inicio de Orbital (lo congela) o cerrarlo.
    public func game(_ action: String) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let ticket = nextTicket()
        do {
            beginCommand(); defer { endCommand() }
            let state = try await services.orbital.game(action: action)
            guard accept(ticket) else { return }
            applied = issued   // como `control`: un sondeo de antes que llegue después no regresa la fila del juego
            game = state
            answered(game: state)
            tokenProblem = false
        } catch let failure as OrbitalRemote.Failure where failure.lostPairing { tokenProblem = true } catch { missed(error) }
    }

    /// El modo de energía de la consola, o cerrar una app que gasta memoria.
    public func setConsole(powerMode: String? = nil, closeApp: String? = nil) async {
        if let powerMode, var c = console { c.powerMode = powerMode; console = c }   // al momento; el siguiente vistazo trae el de verdad
        consoleTurn += 1
        let mine = consoleTurn
        try? await services.orbital.console(powerMode: powerMode, closeApp: closeApp)
        guard mine == consoleTurn else { return }   // otro toque después: su vistazo es el que cuenta
        await refreshConsole()
    }

    deinit { pollTask?.cancel() }
}

extension OrbitalRemote.Failure {
    /// La TV ya no reconoce este iPhone (otro token, sin llave, borrado o reinstalada): hay que volver a escanear su código. No
    /// es «no contesta»: reintentar no sirve (revisión del 28 nov 2026).
    var lostPairing: Bool { [.badToken, .needsKey, .removed, .unknownTV].contains(self) }
}
