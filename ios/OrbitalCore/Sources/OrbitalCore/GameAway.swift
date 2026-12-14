import Foundation

/// El juego que dejaste abierto en su app de consola (DukeX, iCube…), para la pausa que llega con `orbital-ios://pausa` y
/// para «cómo va tu avance» al volver. Se guarda en el iPhone (revisión del 14 dic 2026): si iOS cerró Orbital mientras
/// jugabas allá, el botón de inicio del mando abría Orbital sin saber de qué juego era la pausa.
public struct GameAway: Codable, Equatable, Sendable {
    public struct Visit: Codable, Equatable, Sendable {
        public let id: String
        /// Su id del iPhone (`PhoneGame.id`), si se supo.
        public var phone: String?
        public let since: Date
        public init(id: String, phone: String? = nil, since: Date) { self.id = id; self.phone = phone; self.since = since }

        func matches(_ asked: String) -> Bool { asked == id || asked == phone }

        /// Cuánto jugaste, para «Jugaste 40 min»; nil si pasa de `playedCap` (no lo estuviste jugando todo ese tiempo).
        public func played(until now: Date = Date()) -> TimeInterval? {
            let seconds = now.timeIntervalSince(since)
            return seconds >= 0 && seconds <= GameAway.playedCap ? seconds : nil
        }
    }

    /// Te fuiste a jugar allá y todavía no vuelves.
    public private(set) var playing: Visit?
    /// El último juego que se fue a su app, y cuándo: el botón de una app de antes no dice qué juego es, Orbital sí.
    public private(set) var last: String?
    public private(set) var lastAt: Date?
    /// La vuelta que se acaba de dar por hecha, y cuándo: si la pausa llega justo después, se deshace.
    public private(set) var welcomed: Visit?
    public private(set) var welcomedAt: Date?
    /// La pausa llegó y el catálogo todavía no tenía el juego (Orbital abrió en frío): se muestra en cuanto cargue, y
    /// mientras tanto la vuelta no se da por hecha (tercera revisión del 14 dic 2026). No se guarda.
    public private(set) var pendingPause: String?

    private enum CodingKeys: String, CodingKey { case playing, last, lastAt, welcomed, welcomedAt }

    /// Cuánto después de dar la vuelta por hecha una pausa todavía la deshace (iOS entrega la dirección y la activación en
    /// cualquier orden, a veces con más de medio segundo entre una y otra).
    public static let undoWindow: TimeInterval = 5
    /// Lo que se recuerda de un juego que se fue a su app: pasado esto, la pausa no lo abre (lo dejaste ayer, no ahora).
    public static let forgetAfter: TimeInterval = 12 * 3600
    /// Más de esto no se dice «Jugaste…»: no estuviste jugando, te fuiste y volviste mucho después.
    public static let playedCap: TimeInterval = 4 * 3600

    public init() {}

    /// Se fue a la app de consola con este juego (o volvió a ella desde la pausa: el reloj de «jugaste» sigue). `phone`:
    /// su id del iPhone, el que dice la app en `orbital-ios://pausa?juego=…`.
    public mutating func left(_ id: String, phone: String? = nil, since: Date, now: Date = Date()) {
        playing = Visit(id: id, phone: phone, since: playing?.id == id ? playing?.since ?? since : since)
        last = id; lastAt = now
        welcomed = nil; welcomedAt = nil
        dropPendingPause()   // volviste a jugar («Seguir»): la pausa que esperaba ya no va (quinta revisión)
    }

    /// `orbital-ios://pausa`: de qué juego es. `asked`: el que dice la app (`?juego=`, id del iPhone): manda sobre lo que
    /// se recuerda; si no es ninguno conocido, se devuelve tal cual para buscarlo en el catálogo. `undo`: la vuelta ya se
    /// había dado por hecha (la activación llegó antes que la dirección): sigues jugando allá, y lo que la vuelta empezó se
    /// cancela.
    public mutating func pause(now: Date = Date(), asked: String? = nil) -> (id: String, undo: Bool)? {
        // Una pausa nueva reemplaza a la que esperaba al catálogo: la de antes ya no sale encima (quinta revisión).
        dropPendingPause()
        if playing == nil, let back = welcomed, let at = welcomedAt, now.timeIntervalSince(at) < Self.undoWindow,
           asked.map(back.matches) ?? true {
            playing = back
            welcomed = nil; welcomedAt = nil
            return (back.id, true)
        }
        let fresh = playing.flatMap { now.timeIntervalSince($0.since) < Self.forgetAfter ? $0 : nil }
        let recent = lastAt.flatMap { now.timeIntervalSince($0) < Self.forgetAfter ? last : nil }
        // Sin un juego que se haya ido a su app hace poco, ninguna pausa: tampoco la que pide una dirección (de un atajo,
        // de otra app o de hace días). Cuarta revisión del 14 dic 2026.
        guard fresh != nil || recent != nil else { return nil }
        if let asked {
            if let fresh, fresh.matches(asked) { return (fresh.id, false) }
            return (asked, false)
        }
        if let fresh { return (fresh.id, false) }
        return recent.map { ($0, false) }
    }

    /// Lo que una pausa todavía espera después de que la TV contestó sin su juego: después ya no sale y la vuelta se da
    /// por hecha. Se cuenta desde la respuesta, no desde que llegó la pausa (quinta revisión del 14 dic 2026: con la TV
    /// lenta, la pausa se rendía antes de que el catálogo llegara).
    public static let pendingFor: TimeInterval = 3.5
    /// Lo más que espera en total, conteste o no la TV.
    public static let pendingCeiling: TimeInterval = 10
    public private(set) var pendingSince: Date?
    /// Cuándo terminó de pedirle el catálogo a la TV (con o sin su juego), mientras la pausa esperaba.
    public private(set) var pendingTried: Date?

    /// La pausa espera al catálogo (no tenía el juego todavía).
    public mutating func holdPause(_ id: String, now: Date = Date()) { pendingPause = id; pendingSince = now; pendingTried = nil }

    /// La TV ya contestó (o no contestó) a la carga que pidió la pausa de `id`: desde ahora espera `pendingFor` como mucho.
    /// Si ya espera otra pausa (llegó después), no cuenta: la suya es otra carga (sexta revisión del 14 dic 2026).
    public mutating func catalogTried(for id: String, now: Date = Date()) {
        guard pendingPause == id else { return }
        pendingTried = now
    }

    public enum PendingPause: Equatable, Sendable {
        /// Ya está en el catálogo: se abre su pausa.
        case show(String)
        /// Todavía no: sigue esperando.
        case wait
        /// Ya no va (pasó el tope o hay un juego abierto en Orbital): la vuelta se da por hecha.
        case drop
    }

    /// Cada vez que cambia el catálogo (y al vencerse el tope): qué hacer con la pausa que esperaba; nil si no había.
    /// `busy`: hay un juego abierto en Orbital (la pausa no va encima de él).
    public mutating func resolvePendingPause(has: (String) -> Bool, busy: Bool, now: Date = Date()) -> PendingPause? {
        guard let id = pendingPause else { return nil }
        let result: PendingPause = busy ? .drop : has(id) ? .show(id) : pendingExpired(now) ? .drop : .wait
        if result != .wait { dropPendingPause() }
        return result
    }

    private func pendingExpired(_ now: Date) -> Bool {
        guard let since = pendingSince, now.timeIntervalSince(since) < Self.pendingCeiling else { return true }
        return pendingTried.map { now.timeIntervalSince($0) >= Self.pendingFor } ?? false
    }

    /// Cuánto le queda a la pausa que espera, para rendirse a tiempo; nil si no espera.
    public func pendingLeft(now: Date = Date()) -> TimeInterval? {
        guard pendingPause != nil, let since = pendingSince else { return nil }
        let ceiling = Self.pendingCeiling - now.timeIntervalSince(since)
        let afterTV = pendingTried.map { Self.pendingFor - now.timeIntervalSince($0) } ?? .infinity
        return max(0, min(ceiling, afterTV))
    }

    /// La pausa que esperaba ya no va (te quedaste en Orbital, o el juego no está).
    public mutating func dropPendingPause() { pendingPause = nil; pendingSince = nil; pendingTried = nil }

    /// Volviste de jugar (y no a la pausa): la visita que termina; nil si no había, o si una pausa está esperando al
    /// catálogo (no volviste: vas a la pausa).
    public mutating func welcome(now: Date = Date()) -> Visit? {
        if pendingPause != nil, pendingExpired(now) { dropPendingPause() }   // esperó de más: sí volviste
        guard pendingPause == nil, let visit = playing else { return nil }
        playing = nil
        welcomed = visit; welcomedAt = now
        return visit
    }

    static let key = "games.away"

    public static func load(_ defaults: UserDefaults = .standard) -> GameAway {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(GameAway.self, from: $0) } ?? GameAway()
    }

    public func save(_ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
