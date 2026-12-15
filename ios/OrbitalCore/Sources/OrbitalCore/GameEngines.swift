import Foundation
import os

/// Las apps de consola del iPhone (IJ1-A, 30 nov 2026): Orbital es la puerta y cada juego corre en la app de su motor, que se
/// abre por su esquema de URL. Todas están firmadas con el equipo de Fer; `ours` dice si llevan código nuestro (arranque con
/// el arte del juego, «Volver a Orbital», partidas con la TV). Delta es nuestro fork (`mx.iracheta.orbital.portatiles`, 1 dic
/// 2026: carpeta compartida y buzón como las demás). XeniOS es ajena (solo .ipa): Orbital baja el juego y lo pasa con «Abrir
/// con…» (IN2-A). Mientras el iPhone tenga la Delta de antes (sin carpeta), también ella va con «Abrir con…».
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
    /// Recibe un juego con «Abrir con…» de iOS (Delta y XeniOS importan lo que les pasas). Las demás no.
    public let opensIn: Bool
    /// JT-B: la app que Orbital Ultra abre ya con el modo rápido (su motor OrbitalJIT, sin StikDebug). Nil: va por StikDebug.
    /// Solo DukeX por ahora (GameCube después).
    public let rapidBundleID: String?

    public init(id: String, name: String, scheme: String, ours: Bool, needsJIT: Bool, fromMac: Bool = false, opensIn: Bool = false,
                rapidBundleID: String? = nil) {
        self.id = id; self.name = name; self.scheme = scheme; self.ours = ours; self.needsJIT = needsJIT; self.fromMac = fromMac
        self.opensIn = opensIn; self.rapidBundleID = rapidBundleID
    }

    /// JT-B: Orbital abre DukeX con su propio modo rápido, sin pasar por StikDebug. Se apagó tras colgar el iPhone de Fer
    /// (3004) y volvió el 3 dic 2026 por la noche, ya probado ahí con el motor 2 y su vigilante (Battlefront II, ~5 s).
    /// D1-A (Fer, 15 dic 2026): se llama como en la pantalla de inicio, «Orbital Xbox» (por dentro sigue siendo DukeX); antes
    /// Orbital decía «Falta DukeX» y no había nada con ese nombre que buscar.
    public static let dukex = GameEngine(id: "dukex", name: "Orbital Xbox", scheme: "dukex", ours: true, needsJIT: true,
                                         rapidBundleID: "mx.iracheta.orbital.xbox")
    /// JT-B: GameCube también abre con el modo rápido de Orbital (Pikmin, probado en el iPhone de Fer el 3 dic, noche).
    public static let icube = GameEngine(id: "icube", name: "iCube", scheme: "dolphinios", ours: true, needsJIT: true,
                                         rapidBundleID: "mx.iracheta.orbital.gamecube")
    /// JT-3 listo en el parche (7 dic 2026, `parches/olympus.patch`): con `ORBITAL_JUGAR=1` toma el buzón y no va a
    /// StikDebug. Falta probarla en el iPhone; hasta entonces sin `rapidBundleID` (sería "mx.iracheta.orbital.olympus").
    public static let olympus = GameEngine(id: "olympus", name: "Olympus", scheme: "mx.iracheta.orbital.olympus", ours: true, needsJIT: true)
    /// Switch (IN-A · MC-A, Fernando, 2–3 dic 2026): sin emulador. Cada juego es su propia app que tu Mac arma (nxnative) y
    /// te instala; «Bajar al iPhone» se lo pide a la Mac por la TV (`SwitchPrep`). Los conocidos tienen su app con nombre
    /// (`lm3App`, `mk8App`); este es el de los demás, mientras la Mac no lo haya armado.
    public static let nxApp = GameEngine(id: "nx", name: "Switch", scheme: "mx.iracheta.orbital.nx", ours: false, needsJIT: false, fromMac: true)
    /// Sin modo rápido de Orbital: XeniOS es solo un .ipa (sin código nuestro), así que no puede leer `ORBITAL_JUGAR`.
    public static let xenios = GameEngine(id: "xenios", name: "XeniOS", scheme: "xenios", ours: false, needsJIT: true, opensIn: true)
    public static let delta = GameEngine(id: "delta", name: "Delta", scheme: "delta", ours: true, needsJIT: false, opensIn: true)
    /// Juegos de Switch convertidos en su propia app (nxnative, JT-C, 2 dic 2026): corren sin emulador ni modo rápido. Su
    /// esquema es su bundle id (cada app el suyo; uno fijo para todas abría la que fuera).
    public static let lm3App = GameEngine(id: "nx-lm3", name: "Luigi's Mansion 3", scheme: "mx.iracheta.orbital.lm3", ours: false,
                                          needsJIT: false, fromMac: true)
    public static let mk8App = GameEngine(id: "nx-mk8", name: "Mario Kart 8 Deluxe", scheme: "mx.iracheta.orbital.mk8", ours: false,
                                          needsJIT: false, fromMac: true)
    /// Mario Party Superstars, un Switch más (11 dic 2026): su app de antes (`orbital-mps`, armada a mano) se borró del iPhone
    /// y la Mac ya no tenía con qué rearmarla; ahora la arma tu Mac como las demás (`mx.iracheta.orbital.mps`).
    public static let mpsApp = GameEngine(id: "nx-mps", name: "Mario Party Superstars", scheme: "mx.iracheta.orbital.mps", ours: false,
                                          needsJIT: false, fromMac: true)
    /// StikDebug, la que prende el modo rápido (JIT). Su esquema principal es `stikdebug`; también registra el viejo
    /// `stikjit` (así lo llama DukeX). Cualquiera de los dos dice que está instalada.
    public static let stikDebugSchemes = ["stikdebug", "stikjit"]

    public static let all: [GameEngine] = [dukex, icube, olympus, nxApp, xenios, delta, lm3App, mk8App, mpsApp]

    public static func of(_ id: String) -> GameEngine? { all.first { $0.id == id } }

    /// Un juego de Switch: su propia app, que arma tu Mac (los conocidos con nombre y los demás).
    public var isSwitchApp: Bool { id == "nx" || id.hasPrefix("nx-") }

    /// La dirección de la app de un juego de Switch que arma tu Mac: su bundle id, `mx.iracheta.orbital.<id>`, con el id
    /// del iPhone si es conocido y si no su nombre en minúsculas y guiones, sin región ni versión. Espejo de `app_id` en
    /// orbital/switch_prep.py (`tests/test_switch_prep.py` falla si no dicen lo mismo).
    public static func switchScheme(title: String, phone: String?) -> String {
        if let phone, !phone.isEmpty { return "mx.iracheta.orbital.\(phone)" }
        var plain = title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
        plain = plain.unicodeScalars.filter(\.isASCII).map(String.init).joined()
        plain = plain.replacingOccurrences(of: #"\([^)]*\)|\[[^\]]*\]"#, with: " ", options: .regularExpression)
        var slug = plain.replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
        slug = slug.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        slug = String(slug.prefix(30)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return "mx.iracheta.orbital.\(slug.isEmpty ? "juego" : slug)"
    }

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
        "switch": .nxApp,
    ]

    /// La app de un sistema de la TV (`gba`, `gc`, «Game Boy Advance»…); nil si esa consola no se juega en el iPhone.
    public static func forSystem(_ system: String) -> GameEngine? {
        let key = system.lowercased()
        let aliases = ["game boy advance": "gba", "gamecube": "gc", "nintendo gamecube": "gc", "ngc": "gc", "nintendo wii": "wii",
                       "nintendo switch": "switch", "xbox 360": "xbox360", "game boy": "gb", "game boy color": "gbc", "nintendo ds": "nds"]
        return consoles[aliases[key] ?? key]
    }

    /// Con «Abrir con…»: Orbital baja el juego y luego se copia a la app (necesita lugar para dos copias un momento). Solo
    /// las que lo aceptan y todavía no leen la carpeta compartida (XeniOS siempre; Delta hasta que esté su versión nueva).
    public var opensWith: Bool { opensIn && !readsSharedNow }

    /// Lo instalado en el iPhone ya trae el código de la carpeta y el buzón: lo dice la propia app al abrir (`MotorInfo` en
    /// la carpeta compartida). Orbital lo pone al arrancar (antes de pintar nada: `OrbitalApp.init`); aquí, por omisión,
    /// sí (las pruebas, la demo). Se lee desde cualquier hilo (las bajadas): va con candado.
    public static var isInstalledNew: @Sendable (String) -> Bool {
        get { installedLock.withLock { installed } }
        set { installedLock.withLock { installed = newValue } }
    }
    private static let installedLock = NSLock()
    nonisolated(unsafe) private static var installed: @Sendable (String) -> Bool = { _ in true }

    /// Lee la carpeta compartida ahora: su código lo hace (`PhoneGame.enginesReadingShared`) y la versión instalada también.
    public var readsSharedNow: Bool { PhoneGame.enginesReadingShared.contains(id) && Self.isInstalledNew(id) }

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
        case ("xenios", let hint?):
            // XeniOS (`ios_external_url.mm`): `xenios://launch?title-id=…`; un `xenios://` solo decía «enlace no válido».
            parts.host = "launch"; parts.queryItems = [URLQueryItem(name: "title-id", value: hint.uppercased())]
        default:
            return URL(string: "\(scheme)://")!
        }
        return parts.url ?? URL(string: "\(scheme)://")!
    }

    /// Fase 2: la dirección solo nuestra de cada app de consola (`orbital-icube`…), que no choca con la app original si
    /// también está instalada. Solo despierta a la app: lo que abre viene del buzón (`Buzon` en OrbitalPartidas).
    public var mailboxScheme: String { "orbital-\(id)" }
    /// Las apps de consola cuyo código ya lee el buzón. Se usa solo si la versión instalada lo dijo (`isInstalledNew`): con
    /// la de antes, la dirección de siempre.
    public static let withMailbox: Set<String> = ["icube", "dukex", "olympus", "delta"]
    public var usesMailbox: Bool { Self.withMailbox.contains(id) && Self.isInstalledNew(id) }

    /// ¿Está instalada la app con este esquema? Orbital lo pone al arrancar y al volver (`canOpenURL`); por omisión, no
    /// (las pruebas eligen). Se lee desde cualquier hilo: va con candado.
    public static var hasApp: @Sendable (String) -> Bool {
        get { apps.withLock { $0 } }
        set { apps.withLock { $0 = newValue } }
    }
    private static let apps = OSAllocatedUnfairLock<@Sendable (String) -> Bool>(initialState: { _ in false })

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
    /// por `GameEngine.consoles`.
    public static let known: [PhoneGame] = [
        PhoneGame(id: "bf2", engine: .dukex, launch: URL(string: "dukex://")!, partida: "xbox-disco", names: ["battlefront ii", "battlefront 2"]),
        PhoneGame(id: "pikmin", engine: .icube, launch: URL(string: "dolphinios://play?id=GPIE01")!, partida: "pikmin", names: ["pikmin"]),
        PhoneGame(id: "gow3", engine: .olympus, launch: URL(string: "mx.iracheta.orbital.olympus://")!, partida: "god-of-war-3",
                  names: ["god of war iii", "god of war 3"]),
        PhoneGame(id: "mps", engine: .mpsApp, launch: URL(string: "mx.iracheta.orbital.mps://")!, partida: "mario-party-superstars",
                  names: ["mario party superstars"]),
        // Fase 6: Mario Kart 8 y Luigi's Mansion 3 juntan su partida con la TV (un lugar por juego). Cada uno es su propia app,
        // armada en tu Mac (nxnative): sin emulador.
        PhoneGame(id: "mk8", engine: .mk8App, launch: URL(string: "mx.iracheta.orbital.mk8://")!, partida: "mario-kart-8",
                  names: ["mario kart 8"]),
        PhoneGame(id: "lm3", engine: .lm3App, launch: URL(string: "mx.iracheta.orbital.lm3://")!, partida: "luigis-mansion-3",
                  names: ["luigi's mansion 3", "luigis mansion 3"]),
        PhoneGame(id: "bo2", engine: .xenios, launch: URL(string: "xenios://launch?title-id=415608C3")!, partida: nil, names: ["black ops ii", "black ops 2"]),
        PhoneGame(id: "emerald", engine: .delta, launch: URL(string: "delta://")!, partida: "pokemon-esmeralda",
                  names: ["esmeralda", "emerald"]),
    ]

    /// El juego del iPhone para un renglón de la TV: el conocido si lo es (con lo que la TV sepa para abrir directo), si
    /// no el de la regla de su consola. `engine` es el que manda la TV (las TVs de antes no lo mandan: se usa `system`).
    /// Los que también existen como app propia (nxnative): si está instalada, «Jugar» la abre a ella y no al emulador.
    public static let ownApps: [String: GameEngine] = ["lm3": .lm3App, "mk8": .mk8App]

    /// Este juego en su app propia, si la tiene instalada; si no, tal cual (con su emulador). La partida es la misma.
    public var preferringOwnApp: PhoneGame {
        guard let app = Self.ownApps[id], GameEngine.hasApp(app.scheme), let url = URL(string: "\(app.scheme)://") else { return self }
        return PhoneGame(id: id, engine: app, launch: url, partida: partida, names: names)
    }

    /// `partida`: la que manda la TV en su renglón; manda sobre la de la tabla (Esmeralda incluida). Sin ella (TV de antes),
    /// los conocidos con la suya y los demás sin partida.
    public static func forTV(id tvID: String, title: String, system: String, engine engineID: String? = nil, hint: String? = nil,
                             partida tvPartida: String? = nil) -> PhoneGame? {
        if let found = matching(tvTitle: title) {
            let partida = tvPartida ?? found.partida
            if ownApps[found.id] != nil, found.preferringOwnApp.engine != found.engine {
                let app = found.preferringOwnApp
                return PhoneGame(id: app.id, engine: app.engine, launch: app.launch, partida: partida, names: app.names)
            }
            let launch = hint.map { found.engine.launchURL(hint: $0, title: title) } ?? found.launch
            return PhoneGame(id: found.id, engine: found.engine, launch: launch, partida: partida, names: found.names)
        }
        guard let engine = engineID.flatMap(GameEngine.of) ?? GameEngine.forSystem(system) else { return nil }
        // Switch: cada juego es su propia app (`mx.iracheta.orbital.<id>`, la que arma tu Mac); su dirección es la de ella.
        // Antes todos abrían `mx.iracheta.orbital.nx`, que no es ninguna app: armado y todo, el juego «no estaba» (11 dic 2026).
        if engine.id == GameEngine.nxApp.id, let own = URL(string: "\(GameEngine.switchScheme(title: title, phone: nil))://") {
            return PhoneGame(id: localID(tvID), engine: engine, launch: own, partida: tvPartida, names: [])
        }
        return PhoneGame(id: localID(tvID), engine: engine, launch: engine.launchURL(hint: hint, title: title), partida: tvPartida, names: [])
    }

    /// El id de un juego que llegó por su consola: el de la TV, solo con letras, números y guiones (es nombre de carpeta y
    /// de cuenta del llavero).
    public static func localID(_ tvID: String) -> String {
        "tv-" + String(tvID.map { $0.isLetter || $0.isNumber ? $0 : "-" })
    }

    public static func of(_ id: String) -> PhoneGame? { known.first { $0.id == id }?.preferringOwnApp }

    /// Lo que Orbital abre al tocar «Jugar»: con buzón, solo `orbital-<motor>://jugar` (el pedido va en el buzón); si no,
    /// la dirección de siempre de la app.
    public var openURL: URL { engine.usesMailbox ? URL(string: "\(engine.mailboxScheme)://jugar")! : launch }

    /// Lo que la app necesita para abrirlo directo, sacado de su dirección: el id del disco o el Title ID.
    public var launchHint: String? {
        let items = URLComponents(url: launch, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return items.first { ["id", "titleid", "title-id"].contains($0.name) }?.value
    }

    /// Fase 4 (IN5-A): Orbital baja todo a la carpeta que comparte con las apps de consola (`CarpetaCompartida`), cada juego
    /// en la de su app, y la app solo lee. Estas son las que ya la leen en su código (1 dic 2026: todas las nuestras salvo
    /// Mario Party, que va dentro de su app); se usa cuando la versión instalada lo dice (`GameEngine.isInstalledNew`). Con
    /// una de antes, la ficha no ofrece «Bajar» ni «Quitar» (el juego quedaría donde su app no lo ve), salvo Delta, que
    /// mientras tanto lo recibe con «Abrir con…» como XeniOS.
    public static let enginesReadingShared: Set<String> = ["icube", "dukex", "olympus", "delta"]

    public var readsShared: Bool { engine.readsSharedNow }

    /// Sin registro de bajada, ¿se da por hecho que está aquí (copiado a mano)? Solo con una app de antes, que no lee la
    /// carpeta compartida. Con la nueva, solo Orbital lo pone ahí y deja su registro: sin él, no está (un iPhone recién
    /// estrenado decía «Jugar» y la app abría vacía, 1 dic 2026).
    public var assumedCopiedByHand: Bool { known && !readsShared }

    /// Hoy Orbital puede bajarlo: a la carpeta compartida (su app la lee) o para «Abrir con…». Lo que se instala desde la
    /// Mac (Mario Party convertido) nunca.
    public var canDownload: Bool { !engine.fromMac && (readsShared || engine.opensWith) }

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

    /// `byMac`: tu Mac lo dejó instalado (Switch sin emulador, `SwitchPrep.readyIDs`): está aquí, como los copiados a mano.
    public static func placement(file: Bool, state: EngineLink.DownloadState?, byHand: Bool = true, byMac: Bool = false) -> Placement {
        if byMac { return .phone }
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

/// «Seguir jugando» en Inicio: los juegos que puedes jugar en este iPhone y jugaste en los últimos días, el más nuevo
/// primero (Fer, 13 dic 2026: «Seguir jugando… a veces no está jalando»). Antes solo contaban los cinco de `PhoneGame.known`
/// (por su nombre): Kirby o cualquier GBA, GB o DS que juegas dentro de Orbital nunca salía. Ahora cuenta cualquier juego de
/// la TV que tenga app aquí (`PhoneGame.forTV`, como la pestaña Juegos) y esté en el iPhone (bajado o de los copiados a mano),
/// con la última fecha que se sepa: la de la TV, la vez que lo abriste aquí o cuando su app de consola guardó la partida
/// (también si abriste esa app directo, sin Orbital). Una partida que comparten varios juegos (el disco de Xbox) no dice cuál
/// se jugó: su fecha no cuenta.
public enum ContinuePlaying {
    /// Un juego de «Seguir jugando» con la fecha que lo puso ahí (la tarjeta dice esa misma, no otra).
    public struct Picked: Equatable, Sendable {
        public let game: OrbitalRemote.LibraryGame
        public let last: Date
    }

    /// Partidas que comparten varios juegos por definición: su fecha no dice cuál jugaste (el disco de Xbox es uno para
    /// todos, aunque hoy la biblioteca tenga un solo juego de Xbox).
    public static let sharedSaves: Set<String> = ["xbox-disco"]
    /// Una fecha más adelante que esto (la hora de la TV o del iPhone movida) no cuenta: quedaba primero para siempre.
    public static let futureSlack: TimeInterval = 86_400

    /// `byMac`: los juegos de la TV que tu Mac dejó instalados aquí (A1, 14 dic 2026).
    public static func pick(_ library: [OrbitalRemote.LibraryGame], states: [String: EngineLink.SaveState],
                            downloads: [String: EngineLink.DownloadState], playedHere: (String) -> Date?,
                            now: Date = .now, withinDays: Int, byMac: Set<String> = []) -> [Picked] {
        let phones = library.map { g in
            PhoneGame.forTV(id: g.id, title: g.title, system: g.system, engine: g.engine, hint: g.launch, partida: g.partida)
        }
        var uses: [String: Int] = [:]
        for partida in phones.compactMap({ $0?.partida }) { uses[partida, default: 0] += 1 }
        var picked: [Picked] = []
        for (g, phone) in zip(library, phones) {
            guard let phone else { continue }
            let onPhone = phone.known
                || PhoneGame.placement(file: g.file && phone.canDownload, state: downloads[phone.id], byHand: phone.assumedCopiedByHand,
                                       byMac: byMac.contains(g.id)) == .phone
            guard onPhone else { continue }
            let saved = phone.partida.flatMap { uses[$0] == 1 && !sharedSaves.contains($0) ? states[$0] : nil }
                .map { Date(timeIntervalSince1970: $0.jugada ?? $0.fecha) }
            let dates = [g.lastPlayed, playedHere(g.id), saved].compactMap { $0 }.filter { $0 <= now.addingTimeInterval(futureSlack) }
            guard let last = dates.max(), now.timeIntervalSince(last) <= Double(withinDays) * 86_400 else { continue }
            picked.append(Picked(game: g, last: last))
        }
        return picked.sorted { $0.last > $1.last }
    }

    /// Los días que dice la tarjeta, de la misma fecha que la ordenó.
    public static func days(since last: Date, now: Date = .now, calendar: Calendar = .current) -> Int {
        max(0, calendar.dateComponents([.day], from: last, to: now).day ?? 0)
    }
}
