import Foundation
import OrbitalCore

/// CT-C «Según la tele» (Fer, 14 dic 2026: «Vamos a hacer de acuerdo a tu recomendación»): el control del iPhone cambia solo
/// según lo que hay en la TV (`mode`) y arriba dice siempre qué cree que hay y qué tan al día está (`heardAt`, `stale`,
/// `unconfirmed`, `unreachable`).
extension TVNowModel {
    /// Qué control conviene según la pantalla de la TV.
    /// - `video` / `live`: algo a pantalla completa (el control de video grande o los canales).
    /// - `menu`: un panel o menú de la TV (pad y teclas).
    /// - `typing`: la TV pide escribir (el teclado).
    /// - `game`: un juego abierto al frente («Cerrar» y la batería de los controles).
    /// - `idle`: nada sonando y la TV en una de sus secciones (en la hoja del iPhone, el pad como en un menú; «Seguir viendo» vive en Inicio y en el panel del iPad).
    public enum Mode: Equatable, Sendable { case video, live, menu, typing, game, idle }

    public var mode: Mode {
        switch context {
        case .player: return .video
        case .live: return .live
        case .typing: return .typing
        case .browse:
            // Con un juego abierto (al frente o en pausa) manda el juego: «Volver al juego» y «Cerrar» siempre a la mano; en
            // pausa, el pad debajo (revisión del 14 dic 2026: con el juego en pausa desaparecía «Cerrar»).
            if game != nil { return .game }
            if now != nil { return .menu }   // algo en pausa detrás de un menú de la TV
            // La TV ya está en el reproductor pero lo que suena todavía no llega: «abriendo…», nunca «nada sonando».
            if screen == "player" { return .video }
            if screen == "live" { return .live }
            return Self.panels.contains(screen ?? "") ? .menu : .idle
        }
    }

    /// Qué tan al día está lo que enseña el control (la línea de arriba). Nunca más vivo de lo que es: «al día» solo con una
    /// respuesta de /now (u orden del reproductor) desde que se activó y antes de `staleAfter`.
    public enum Link: Equatable, Sendable {
        case connecting, catchingUp, fresh, waiting, stale(since: Date), down, lostPairing
        /// La TV recibió la tecla y no la tomó (`remote_truth`): a dónde fue.
        case refused(String)
    }
    public var link: Link {
        if tokenProblem { return .lostPairing }
        if unreachable { return .down }
        guard let heardAt else { return .connecting }
        if stale { return .stale(since: staleFrom ?? heardAt) }
        if let refusedTarget { return .refused(refusedTarget) }
        if catchingUp { return .catchingUp }
        return unconfirmed ? .waiting : .fresh
    }

    /// Las pantallas de la TV que van encima de una sección (`ui.screen`, 13b6dabb): en ellas manda el pad.
    public static let panels: Set<String> = ["settings", "list", "game-page", "calendar", "decide", "showcase", "filter", "match", "viewer",
                                      "trakt-link", "phone-link", "art-picker", "sources", "title", "menu", "search", "login", "overlay"]

    /// Sin noticias de la TV pasado esto, el control lo dice («Sin noticias de la TV hace 9 s») y saca el pad básico. Con el
    /// control abierto se pregunta cada 1,5 s y esto da 4 s (un par de respuestas perdidas); cerrado, cada 5 s y da 12 s.
    /// Va en proporción al sondeo normal (5 s), así las pruebas con un sondeo de milisegundos no esperan segundos.
    public var staleAfter: TimeInterval { Double(intervalNanoseconds) / 1e9 * (remoteOpen ? Self.staleOpenShare : Self.staleClosedShare) }
    static let staleOpenShare = 0.8, staleClosedShare = 2.4
    /// Una orden sin «recibido» pasado esto: el control lo enseña.
    static let confirmNanoseconds: UInt64 = 500_000_000

    /// Tras «sin noticias», cuánto se queda el aviso como mínimo si no llegan dos respuestas seguidas (3 s con el sondeo de 5 s):
    /// una respuesta suelta en medio de una racha mala no lo hace parpadear.
    var staleHold: TimeInterval { Double(intervalNanoseconds) / 1e9 * Self.staleHoldShare }
    static let staleHoldShare = 0.6

    /// Contestó lo que suena (/now o una orden del reproductor), preguntado en `asked`: el reloj de «sin noticias» empieza
    /// otra vez desde ahí. Una tecla no cuenta (solo dice que llegó, `unconfirmed`).
    func heard(at asked: Date) {
        if let last = heardAt, last > asked { return }   // una respuesta más vieja que la última no adelanta nada
        heardAt = asked
        if asked >= activatedAt { catchingUp = false }
        if stale {
            staleRecoveries += 1
            // Si el aviso nació al activar (volviste con lo de hace rato), una respuesta nueva basta: la TV no se había callado.
            let bornAtActivation = staleSince >= activatedAt && staleSince.timeIntervalSince(activatedAt) < Self.activationSlack
            if (bornAtActivation && asked >= activatedAt) || staleRecoveries >= 2 || Date().timeIntervalSince(staleSince) >= staleHold {
                stale = false; staleFrom = nil
            }
        }
        armStale()
    }

    /// El reloj de «sin noticias», contado desde lo último que se supo (no desde ahora: al volver a la app con lo de hace un
    /// rato, el aviso sale de una vez).
    func armStale() {
        staleTask?.cancel()
        guard let last = heardAt else { return }
        let left = staleAfter - Date().timeIntervalSince(last)
        if left <= 0 { markStale(); return }
        staleTask = Task { [weak self] in
            guard await Task.nap(for: .seconds(left)), !Task.isCancelled else { return }
            self?.markStale()
        }
    }

    private func markStale() {
        staleSince = Date(); staleRecoveries = 0
        if !stale { staleFrom = heardAt }
        stale = true
    }

    /// El eco: tras una tecla que llegó, la siguiente respuesta con otro foco lo dice (y nada si no cambió o tardó).
    static let echoWindow: TimeInterval = 2.5
    /// Un «sin noticias» que sale en este rato tras activar nació al activar (no porque la TV dejara de contestar).
    static let activationSlack: TimeInterval = 0.5
    func armEcho() { echoArmed = (focus?.title, Date().addingTimeInterval(Self.echoWindow)) }
    func echoIfFocusMoved() {
        guard let armed = echoArmed else { return }
        guard Date() < armed.until else { echoArmed = nil; return }
        guard let title = focus?.title, title != armed.before else { return }
        echoArmed = nil
        echoTitle = title
        echoCount += 1
    }

    /// Una orden salió: si en medio segundo no hay «recibido», `unconfirmed`.
    func beginCommand() {
        inFlight += 1
        guard confirmTask == nil else { return }
        confirmTask = Task { [weak self] in
            guard await Task.nap(nanoseconds: Self.confirmNanoseconds), !Task.isCancelled, let self else { return }
            if self.inFlight > 0 { self.unconfirmed = true }
        }
    }

    func endCommand() {
        inFlight = max(0, inFlight - 1)
        guard inFlight == 0 else { return }
        confirmTask?.cancel(); confirmTask = nil
        unconfirmed = false
    }

    /// Los sustos de lo que suena (una película con id de IMDb), una vez por título y guardados para la próxima.
    public func loadScares() async {
        guard let now, !now.live, now.kind == "movie", let imdb = now.metaID, imdb.hasPrefix("tt") else { scares = nil; scaresFor = nil; return }
        guard scaresFor != imdb else { return }
        scaresFor = imdb
        scares = nil
        let found = await services.scares(imdb: imdb, fallbackTitle: now.title)
        guard scaresFor == imdb else { return }
        scares = found
        // Cerraste el control a medio pedir, o no había red: la próxima vez que lo abras se vuelve a pedir (antes el mapa no
        // volvía en toda la película).
        if found == nil { scaresFor = nil }
    }

    /// Los controles conectados a la TV, tal como los dice ahora. Antes se pedían una vez por pantalla y la respuesta vieja se
    /// quedaba: un control que se desconectó seguía «conectado» (Fer, 14 dic 2026: «los controles aparecen los dos como
    /// conectados cuando no lo están»). Ahora se repregunta (`playersSeconds`) y si la TV ya no los sabe (nil), no se enseña nada.
    public func loadPlayers() async {
        // `players_live` anunciado: vienen en cada /now (`tick`). Sin anuncio (una TV de antes), se piden aquí.
        if services.orbital.contract.isKnown, services.orbital.supports("players_live") { return }
        // Un fallo suelto conserva lo último; dos seguidos, ya no se sabe y no se enseña.
        do { players = try await services.orbital.connectedPlayers(); playersFailures = 0 }
        catch {
            guard !(error is CancellationError) else { return }
            playersFailures += 1
            if playersFailures >= 2 { players = nil }
        }
    }
    public static let playersSeconds: Double = 10

    public func loadHints() async {
        let local: VoiceMoment = context == .live ? .live : VoiceMoment(now)
        if let reply = try? await services.orbital.voiceHints() {
            let moment = VoiceMoment(rawValue: reply.moment) ?? local
            momentHints = moment
            hints = reply.hints.isEmpty ? moment.fallbackHints : Array(reply.hints.prefix(3))
        } else {
            momentHints = local
            hints = local.fallbackHints
        }
    }

    /// Por qué no se llega a tu Orbital (sin internet, el túnel, la consola, el token); nil: sí se llega.
    public func diagnoseConnection() async -> ConnectionIssue? {
        guard services.orbital.isConfigured else { return nil }
        return await services.orbital.diagnose()
    }

    /// Una orden de voz a tu Orbital (el micrófono del control, Siri): lo que contestó, o por qué no se pudo. Las frases que
    /// trae la respuesta (las del momento, tras la orden) reemplazan las sugerencias.
    public func say(_ text: String) async -> OrbitalRemote.VoiceReply {
        do {
            let reply = try await services.orbital.voice(text)
            if !reply.hints.isEmpty { hints = Array(reply.hints.prefix(3)) }
            return reply
        }
        catch let failure as OrbitalRemote.Failure { return .init(ok: false, speech: failure.description) }
        catch { return .init(ok: false, speech: OrbitalRemote.Failure.unreachable.description) }
    }

    /// LA-B: le da a la TV el buzón de la isla (ver `OrbitalRemote.registerActivityPush`). Si falla, se vuelve a dar con
    /// el siguiente buzón o al abrir la app; mientras, la isla sigue al día como antes (preguntando con la app abierta).
    public func registerActivityPush(token: String, language: String, sandbox: Bool) async {
        try? await services.orbital.registerActivityPush(token: token, language: language, sandbox: sandbox)
    }
}
