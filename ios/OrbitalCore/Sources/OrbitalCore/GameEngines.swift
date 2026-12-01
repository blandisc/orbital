import Foundation

/// Las apps de consola del iPhone (IJ1-A, 30 nov 2026): Orbital es la puerta y cada juego corre en la app de su motor, que se
/// abre por su esquema de URL. Todas están firmadas con el equipo de Fer; `ours` dice si llevan código nuestro (arranque con
/// el arte del juego, «Volver a Orbital», partidas con la TV). Delta es un fork nuestro solo re-firmado (todavía sin código
/// nuestro) y XeniOS es ajena: con las dos, Orbital baja el juego y lo pasa con «Abrir con…» (IN2-A).
public struct GameEngine: Equatable, Sendable {
    public let id: String
    /// Cómo se llama la app en el iPhone, para «Instala DukeX».
    public let name: String
    public let scheme: String
    /// Si lleva código nuestro: arranca con el arte del juego y tiene «Volver a Orbital» (UX1-B).
    public let ours: Bool
    /// Necesita el modo rápido de iOS (JIT, lo prende StikDebug). Olympus también (emula el PS3). El port nativo de Mario Party (nxnative) y Delta, no.
    public let needsJIT: Bool
    /// El juego va dentro de la app y se instala desde la Mac (las conversiones de nxnative): nunca «Bajar».
    public let fromMac: Bool

    public init(id: String, name: String, scheme: String, ours: Bool, needsJIT: Bool, fromMac: Bool = false) {
        self.id = id; self.name = name; self.scheme = scheme; self.ours = ours; self.needsJIT = needsJIT; self.fromMac = fromMac
    }

    public static let dukex = GameEngine(id: "dukex", name: "DukeX", scheme: "dukex", ours: true, needsJIT: true)
    public static let icube = GameEngine(id: "icube", name: "iCube", scheme: "dolphinios", ours: true, needsJIT: true)
    public static let olympus = GameEngine(id: "olympus", name: "Olympus", scheme: "mx.iracheta.orbital.olympus", ours: true, needsJIT: true)
    public static let marioParty = GameEngine(id: "mps", name: "Mario Party Superstars", scheme: "orbital-mps", ours: true,
                                              needsJIT: false, fromMac: true)
    public static let melonx = GameEngine(id: "melonx", name: "MeloNX", scheme: "melonx", ours: true, needsJIT: true)
    public static let xenios = GameEngine(id: "xenios", name: "XeniOS", scheme: "xenios", ours: false, needsJIT: true)
    public static let delta = GameEngine(id: "delta", name: "Delta", scheme: "delta", ours: false, needsJIT: false)
    /// StikDebug, la que prende el modo rápido (JIT). Su esquema principal es `stikdebug`; también registra el viejo
    /// `stikjit` (así lo llaman DukeX y MeloNX). Cualquiera de los dos dice que está instalada.
    public static let stikDebugSchemes = ["stikdebug", "stikjit"]

    public static let all: [GameEngine] = [dukex, icube, olympus, marioParty, melonx, xenios, delta]

    public static func of(_ id: String) -> GameEngine? { all.first { $0.id == id } }

    /// Fase 1 del plan de juegos integrados (IN3-A): **por consola, no por juego**. Todo lo de GBA va a Delta, todo lo de
    /// GameCube a iCube… Así cada juego que copias a la TV aparece solo. Espejo de `CONSOLES` en orbital/phone_games.py.
    public static let consoles: [String: GameEngine] = [
        "gba": .delta,
        "gb": .delta,
        "gbc": .delta,
        "nds": .delta,
        "gc": .icube,
        "wii": .icube,
        "xbox": .dukex,
        "xbox360": .xenios,
        "switch": .melonx,
    ]

    /// La app de un sistema de la TV (`gba`, `gc`, «Game Boy Advance»…); nil si esa consola no se juega en el iPhone.
    public static func forSystem(_ system: String) -> GameEngine? {
        let key = system.lowercased()
        let aliases = ["game boy advance": "gba", "gamecube": "gc", "nintendo gamecube": "gc", "ngc": "gc", "nintendo wii": "wii",
                       "nintendo switch": "switch", "xbox 360": "xbox360", "game boy": "gb", "game boy color": "gbc", "nintendo ds": "nds"]
        return consoles[aliases[key] ?? key]
    }

    /// Con «Abrir con…»: Orbital baja el juego y luego se copia a la app (necesita lugar para dos copias un momento).
    public var opensWith: Bool { !ours }

    /// La dirección que abre esta app directo en un juego, con lo que la TV sabe de él (`hint`: el id del disco de
    /// GameCube, el Title ID de Xbox o de Switch). Sin eso, la app abre en su lista.
    public func launchURL(hint: String?, title: String) -> URL {
        var parts = URLComponents()
        parts.scheme = scheme
        switch (id, hint) {
        case ("icube", let hint?):
            parts.host = "play"; parts.queryItems = [URLQueryItem(name: "id", value: hint)]
        case ("dukex", let hint?):
            parts.host = "launch"; parts.queryItems = [URLQueryItem(name: "titleid", value: hint), URLQueryItem(name: "title", value: title)]
        case ("melonx", let hint):
            parts.host = "game"
            parts.queryItems = [hint.map { URLQueryItem(name: "id", value: $0.lowercased()) } ?? URLQueryItem(name: "name", value: title)]
        default:
            return URL(string: "\(scheme)://")!
        }
        return parts.url ?? URL(string: "\(scheme)://")!
    }

    /// Fase 2: la dirección solo nuestra de cada app de consola (`orbital-icube`…), que no choca con la app original si
    /// también está instalada. Solo despierta a la app: lo que abre viene del buzón (`Buzon` en OrbitalPartidas).
    public var mailboxScheme: String { "orbital-\(id)" }
    /// Las apps de consola que ya leen el buzón (se prende una por una al instalar su versión nueva).
    public static let withMailbox: Set<String> = ["icube"]
    public var usesMailbox: Bool { Self.withMailbox.contains(id) }

    /// Lo que va en `LSApplicationQueriesSchemes` de Orbital para saber qué está instalado (canOpenURL).
    public static var queriedSchemes: [String] { all.map(\.scheme) + all.filter(\.ours).map(\.mailboxScheme) + stikDebugSchemes }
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
    /// Uno de `known` (los de hoy se copiaron a mano a su app); los demás llegan por la regla de su consola.
    public var known: Bool { Self.known.contains { $0.id == id } }

    public init(id: String, engine: GameEngine, launch: URL, partida: String?, names: [String]) {
        self.id = id; self.engine = engine; self.launch = launch; self.partida = partida; self.names = names
    }

    /// Los que ya corren en el iPhone de Fernando (30 nov 2026), con su partida propia. Los demás de cada consola llegan
    /// por `GameEngine.consoles`. MeloNX abre directo por el Title ID (`melonx://game?id=`, en minúsculas como lo guarda).
    public static let known: [PhoneGame] = [
        PhoneGame(id: "bf2", engine: .dukex, launch: URL(string: "dukex://")!, partida: "xbox-disco", names: ["battlefront ii", "battlefront 2"]),
        PhoneGame(id: "pikmin", engine: .icube, launch: URL(string: "dolphinios://play?id=GPIE01")!, partida: "pikmin", names: ["pikmin"]),
        PhoneGame(id: "gow3", engine: .olympus, launch: URL(string: "mx.iracheta.orbital.olympus://")!, partida: "god-of-war-3",
                  names: ["god of war iii", "god of war 3"]),
        PhoneGame(id: "mps", engine: .marioParty, launch: URL(string: "orbital-mps://")!, partida: "mario-party-superstars",
                  names: ["mario party superstars"]),
        PhoneGame(id: "mk8", engine: .melonx, launch: URL(string: "melonx://game?id=0100152000022000")!, partida: nil, names: ["mario kart 8"]),
        PhoneGame(id: "lm3", engine: .melonx, launch: URL(string: "melonx://game?id=0100dca0064a6000")!, partida: nil,
                  names: ["luigi's mansion 3", "luigis mansion 3"]),
        PhoneGame(id: "bo2", engine: .xenios, launch: URL(string: "xenios://")!, partida: nil, names: ["black ops ii", "black ops 2"]),
        PhoneGame(id: "emerald", engine: .delta, launch: URL(string: "delta://")!, partida: nil, names: ["esmeralda", "emerald"]),
    ]

    /// El juego del iPhone para un renglón de la TV: el conocido si lo es (con lo que la TV sepa para abrir directo), si
    /// no el de la regla de su consola. `engine` es el que manda la TV (las TVs de antes no lo mandan: se usa `system`).
    public static func forTV(id tvID: String, title: String, system: String, engine engineID: String? = nil, hint: String? = nil) -> PhoneGame? {
        if let found = matching(tvTitle: title) {
            guard let hint else { return found }
            return PhoneGame(id: found.id, engine: found.engine, launch: found.engine.launchURL(hint: hint, title: title),
                             partida: found.partida, names: found.names)
        }
        guard let engine = engineID.flatMap(GameEngine.of) ?? GameEngine.forSystem(system) else { return nil }
        return PhoneGame(id: localID(tvID), engine: engine, launch: engine.launchURL(hint: hint, title: title), partida: nil, names: [])
    }

    /// El id de un juego que llegó por su consola: el de la TV, solo con letras, números y guiones (es nombre de carpeta y
    /// de cuenta del llavero).
    public static func localID(_ tvID: String) -> String {
        "tv-" + String(tvID.map { $0.isLetter || $0.isNumber ? $0 : "-" })
    }

    public static func of(_ id: String) -> PhoneGame? { known.first { $0.id == id } }

    /// Lo que Orbital abre al tocar «Jugar»: con buzón, solo `orbital-<motor>://jugar` (el pedido va en el buzón); si no,
    /// la dirección de siempre de la app.
    public var openURL: URL { engine.usesMailbox ? URL(string: "\(engine.mailboxScheme)://jugar")! : launch }

    /// Lo que la app necesita para abrirlo directo, sacado de su dirección: el id del disco o el Title ID.
    public var launchHint: String? {
        let items = URLComponents(url: launch, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return items.first { ["id", "titleid"].contains($0.name) }?.value
    }

    /// Fase 4 (IN5-A): Orbital baja todo a la carpeta que comparte con las apps de consola (`CarpetaCompartida`), cada juego
    /// en la de su app, y la app solo lee. Estas son las que ya leen esa carpeta (se prende una por una al instalar su
    /// versión nueva en el iPhone); con las demás nuestras la ficha no ofrece «Bajar» ni «Quitar», porque el juego quedaría
    /// donde su app no lo ve. XeniOS y Delta bajan a la de Orbital y se pasan con «Abrir con…».
    public static let enginesReadingShared: Set<String> = ["icube"]

    public var readsShared: Bool { Self.enginesReadingShared.contains(engine.id) }

    /// Hoy Orbital puede bajarlo: a la carpeta compartida (su app la lee) o para «Abrir con…». Lo que se instala desde la
    /// Mac (Mario Party convertido) nunca.
    public var canDownload: Bool { !engine.fromMac && (!engine.ours || readsShared) }

    /// Lo que se le pide a la bajada de un juego (la hace siempre Orbital). `bajarConWifi`: estás con datos y elegiste
    /// esperar la wifi; `conDatos`: lo que esperaba la wifi empieza ya.
    public enum DownloadStep: String, Sendable { case bajar, bajarConWifi, bajarConDatos, conDatos, pausa, seguir, quitar }

    /// Dónde está el juego para la ficha: sin nada que diga lo contrario, los conocidos en el iPhone (se copiaron a mano) y
    /// los que llegaron por su consola en la TV; bajando, en pausa o sin red mientras va; en la TV si lo quitaste o falló, y
    /// se puede bajar si la TV tiene su archivo.
    public enum Placement: Equatable, Sendable {
        case phone
        case tv(downloadable: Bool)
        case downloading(Double, stopped: Bool)
    }

    public static func placement(file: Bool, state: EngineLink.DownloadState?, byHand: Bool = true) -> Placement {
        guard let state else { return byHand ? .phone : .tv(downloadable: file) }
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
