import Foundation

/// Las apps de consola del iPhone (IJ1-A, 30 nov 2026): Orbital es la puerta y cada juego corre en la app de su motor, que se
/// abre por su esquema de URL. `partida` es el id con que el motor deja su estado en el llavero compartido (`EngineLink`) y
/// con que la TV guarda la partida (`/api/saves/<id>`); nil si ese motor no junta partidas solo (XeniOS y Delta, cerradas).
public struct GameEngine: Equatable, Sendable {
    public let id: String
    /// Cómo se llama la app en el iPhone, para «Instala DukeX».
    public let name: String
    public let scheme: String
    /// Si la armamos nosotros: arranca con el arte del juego y tiene «Volver a Orbital» (UX1-B).
    public let ours: Bool

    public static let dukex = GameEngine(id: "dukex", name: "DukeX", scheme: "dukex", ours: true)
    public static let icube = GameEngine(id: "icube", name: "iCube", scheme: "dolphinios", ours: true)
    public static let olympus = GameEngine(id: "olympus", name: "Olympus", scheme: "mx.iracheta.orbital.olympus", ours: true)
    public static let marioParty = GameEngine(id: "mps", name: "Mario Party Superstars", scheme: "orbital-mps", ours: true)
    public static let melonx = GameEngine(id: "melonx", name: "MeloNX", scheme: "melonx", ours: true)
    public static let xenios = GameEngine(id: "xenios", name: "XeniOS", scheme: "xenios", ours: false)
    public static let delta = GameEngine(id: "delta", name: "Delta", scheme: "delta", ours: false)
    /// La que prende el modo rápido (JIT) de los motores.
    public static let stikDebugScheme = "stikjit"

    public static let all: [GameEngine] = [dukex, icube, olympus, marioParty, melonx, xenios, delta]

    /// Lo que va en `LSApplicationQueriesSchemes` de Orbital para saber qué está instalado (canOpenURL).
    public static var queriedSchemes: [String] { all.map(\.scheme) + [stikDebugScheme] }
}

/// Un juego que se juega en el iPhone: con qué motor, cómo se abre directo en él y con qué partida de la TV se junta.
public struct PhoneGame: Equatable, Sendable {
    public let id: String
    public let engine: GameEngine
    /// La dirección que abre el motor (directo en el juego cuando el motor lo permite).
    public let launch: URL
    public let partida: String?
    /// Cómo se llama en la TV (pedazos, sin mayúsculas ni acentos): así se junta con su renglón del catálogo de la tele.
    public let names: [String]

    /// Los que ya corren en el iPhone de Fernando (30 nov 2026). Mario Kart y Luigi's Mansion con MeloNX hasta tener las
    /// actualizaciones que pide nxnative.
    public static let known: [PhoneGame] = [
        PhoneGame(id: "bf2", engine: .dukex, launch: URL(string: "dukex://")!, partida: "xbox-disco", names: ["battlefront ii", "battlefront 2"]),
        PhoneGame(id: "pikmin", engine: .icube, launch: URL(string: "dolphinios://play?id=GPIE01")!, partida: "pikmin", names: ["pikmin"]),
        PhoneGame(id: "gow3", engine: .olympus, launch: URL(string: "mx.iracheta.orbital.olympus://")!, partida: "god-of-war-3",
                  names: ["god of war iii", "god of war 3"]),
        PhoneGame(id: "mps", engine: .marioParty, launch: URL(string: "orbital-mps://")!, partida: "mario-party-superstars",
                  names: ["mario party superstars"]),
        PhoneGame(id: "mk8", engine: .melonx, launch: URL(string: "melonx://")!, partida: nil, names: ["mario kart 8"]),
        PhoneGame(id: "lm3", engine: .melonx, launch: URL(string: "melonx://")!, partida: nil, names: ["luigi's mansion 3", "luigis mansion 3"]),
        PhoneGame(id: "bo2", engine: .xenios, launch: URL(string: "xenios://")!, partida: nil, names: ["black ops ii", "black ops 2"]),
        PhoneGame(id: "emerald", engine: .delta, launch: URL(string: "delta://")!, partida: nil, names: ["esmeralda", "emerald"]),
    ]

    public static func of(_ id: String) -> PhoneGame? { known.first { $0.id == id } }

    /// NB4: lo que se le pide a la bajada de un juego.
    public enum DownloadStep: String, Sendable { case bajar, pausa, seguir, quitar }

    /// En las apps de consola nuestras baja la app misma (el juego tiene que quedar dentro de ella): Orbital se lo pide por
    /// su esquema. XeniOS y Delta no son nuestras: baja Orbital y luego «Abrir con…» (nil aquí).
    /// Las apps de consola que ya saben bajar por `orbital-bajar` (se prende una por una al instalar su versión nueva);
    /// mientras tanto, la ficha no ofrece «Bajar» ni «Quitar» con ellas: abrirían la app sin hacer nada.
    public static let enginesThatDownload: Set<String> = []

    /// Hoy Orbital puede bajarlo: lo baja él (XeniOS, Delta) o su app de consola ya sabe hacerlo.
    public var canDownload: Bool { !engine.ours || Self.enginesThatDownload.contains(engine.id) }

    public func downloadURL(_ step: DownloadStep, tvID: String) -> URL? {
        guard engine.ours else { return nil }
        var parts = URLComponents()
        parts.scheme = engine.scheme
        parts.host = "orbital-bajar"
        parts.queryItems = [URLQueryItem(name: "juego", value: id), URLQueryItem(name: "tv", value: tvID),
                            URLQueryItem(name: "hacer", value: step.rawValue)]
        return parts.url
    }

    /// Dónde está el juego para la ficha: sin nada que diga lo contrario, en el iPhone (los de hoy se copiaron a mano);
    /// bajando, en pausa o sin red mientras va; en la TV si lo quitaste o falló, y se puede bajar si la TV tiene su archivo.
    public enum Placement: Equatable, Sendable {
        case phone
        case tv(downloadable: Bool)
        case downloading(Double, stopped: Bool)
    }

    public static func placement(file: Bool, state: EngineLink.DownloadState?) -> Placement {
        guard let state else { return .phone }
        if state.inProgress { return .downloading(state.fraction, stopped: state.stopped) }
        if state.nota == "listo" { return .phone }
        return .tv(downloadable: file)
    }

    /// El que corresponde a un juego de la TV por su nombre («Pikmin (USA)» → Pikmin); nil si no corre en el iPhone.
    public static func matching(tvTitle: String) -> PhoneGame? {
        let plain = tvTitle.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).replacingOccurrences(of: "’", with: "'")
        return known.first { game in game.names.contains { plain.contains($0) } }
    }
}

/// Qué dice Orbital de tu partida antes de abrir y al volver (UX1-B): solo lo que sabe por el estado que dejó el motor. Nunca
/// «ya está en la TV» sin que el motor lo haya escrito después de que te fuiste a jugar.
public enum GameSaveNews: Equatable, Sendable {
    /// Antes de jugar: la última vez que el motor la juntó con la TV.
    case agreed(at: Date)
    /// Al volver, el motor ya la mandó (o no hubo cambios) después de la hora en que abriste el juego.
    case reachedTV
    /// Al volver: todavía no hay confirmación; el motor la está mandando.
    case uploading
    /// El motor quedó con una partida distinta a la de la TV y no la pudo mandar (sin red, la TV jugando…).
    case waiting
    /// Este juego no junta partidas solo o nunca se ha juntado.
    case unknown

    /// `state` es lo que dejó el motor; `since` la hora en que Orbital abrió el juego (nil antes de jugar).
    public static func from(_ state: EngineLink.SaveState?, since: Date?) -> GameSaveNews {
        guard let state else { return since == nil ? .unknown : .uploading }
        let when = Date(timeIntervalSince1970: state.fecha)
        let together = !state.aqui.isEmpty && state.aqui == state.acordada
        guard let since else { return together ? .agreed(at: when) : .waiting }
        guard when > since else { return .uploading }
        return together ? .reachedTV : .waiting
    }
}
