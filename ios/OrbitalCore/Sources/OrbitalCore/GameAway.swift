import Foundation

/// El juego que dejaste abierto en su app de consola (DukeX, iCube…), para la pausa que llega con `orbital-ios://pausa` y
/// para «cómo va tu avance» al volver. Se guarda en el iPhone (revisión del 14 dic 2026): si iOS cerró Orbital mientras
/// jugabas allá, el botón de inicio del mando abría Orbital sin saber de qué juego era la pausa.
public struct GameAway: Codable, Equatable, Sendable {
    public struct Visit: Codable, Equatable, Sendable {
        public let id: String
        public let since: Date
        public init(id: String, since: Date) { self.id = id; self.since = since }
    }

    /// Te fuiste a jugar allá y todavía no vuelves.
    public private(set) var playing: Visit?
    /// El último juego que se fue a su app: el botón de la app no sabe qué juego es, Orbital sí.
    public private(set) var last: String?
    /// La vuelta que se acaba de dar por hecha, y cuándo: si la pausa llega justo después, se deshace.
    public private(set) var welcomed: Visit?
    public private(set) var welcomedAt: Date?

    /// Cuánto después de dar la vuelta por hecha una pausa todavía la deshace (iOS entrega la dirección y la activación en
    /// cualquier orden, a veces con más de medio segundo entre una y otra).
    public static let undoWindow: TimeInterval = 5

    public init() {}

    /// Se fue a la app de consola con este juego (o volvió a ella desde la pausa: el reloj de «jugaste» sigue).
    public mutating func left(_ id: String, since: Date) {
        playing = Visit(id: id, since: playing?.id == id ? playing?.since ?? since : since)
        last = id
        welcomed = nil; welcomedAt = nil
    }

    /// `orbital-ios://pausa`: de qué juego es. `undo`: la vuelta ya se había dado por hecha (la activación llegó antes que la
    /// dirección): sigues jugando allá, y lo que la vuelta empezó se cancela.
    public mutating func pause(now: Date = Date()) -> (id: String, undo: Bool)? {
        if playing == nil, let back = welcomed, let at = welcomedAt, now.timeIntervalSince(at) < Self.undoWindow {
            playing = back
            welcomed = nil; welcomedAt = nil
            return (back.id, true)
        }
        guard let id = playing?.id ?? last else { return nil }
        return (id, false)
    }

    /// Volviste de jugar (y no a la pausa): la visita que termina; nil si no había.
    public mutating func welcome(now: Date = Date()) -> Visit? {
        guard let visit = playing else { return nil }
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
