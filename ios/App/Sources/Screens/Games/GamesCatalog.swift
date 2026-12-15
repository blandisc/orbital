import OrbitalCore
import OrbitalPartidas
import SwiftUI

/// Tus juegos en el iPhone (Ultra): el catálogo de la TV (`/api/companion/games`, con su arte) y, de ellos, los que tienen
/// app de consola en este iPhone (`PhoneGame`, IJ1-A). Con `-demo-games`, la muestra de las pantallas (`GamesCatalog.demo`,
/// `docs/producto/emulacion-iphone/plan-pantallas.html`, P1–P32).
struct GameConsole: Identifiable, Hashable, Sendable {
    let id: String
    let name: LocalizedStringResource
    /// La forma de su caja (ancho entre alto), la del estuche de verdad: la de Game Boy Advance es casi cuadrada y la de PSP,
    /// alta y angosta (Fernando, 1 dic 2026: «las cajas del Game Boy Advance son cuadradas»). La portada va completa adentro.
    var boxAspect: CGFloat = DS.Games.boxAspect
    /// Se juega en la mano (parado: el juego arriba y los botones abajo, E1-A).
    var portable = false
    /// El nombre corto, en las líneas de datos y las filas («GBA»; Fernando, 3 dic 2026). La página de la consola usa `name`.
    var shortName: LocalizedStringResource?
    var dataName: LocalizedStringResource { shortName ?? name }

    static func == (a: GameConsole, b: GameConsole) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

extension GameConsole {
    static let nintendoSwitch = GameConsole(id: "switch", name: "Switch", boxAspect: DS.Games.Box.nintendoSwitch)
    static let gamecube = GameConsole(id: "gamecube", name: "GameCube", boxAspect: DS.Games.Box.dvd)
    static let wii = GameConsole(id: "wii", name: "Wii", boxAspect: DS.Games.Box.dvd)
    /// Cada portátil es su consola, como en la TV (antes juntas en «Portátiles»; Fernando, 1 dic 2026: «divídelo»).
    static let gba = GameConsole(id: "gba", name: "Game Boy Advance", boxAspect: DS.Games.Box.gameBoy, portable: true,
                                  shortName: "GBA")
    static let nds = GameConsole(id: "nds", name: "Nintendo DS", boxAspect: DS.Games.Box.ds, portable: true)
    static let n3ds = GameConsole(id: "3ds", name: "Nintendo 3DS", boxAspect: DS.Games.Box.ds, portable: true)
    static let psp = GameConsole(id: "psp", name: "PSP", boxAspect: DS.Games.Box.psp, portable: true)
    static let xbox = GameConsole(id: "xbox", name: "Xbox", boxAspect: DS.Games.Box.dvd)
    static let xbox360 = GameConsole(id: "xbox360", name: "Xbox 360", boxAspect: DS.Games.Box.dvd)
    static let ps2 = GameConsole(id: "ps2", name: "PS2", boxAspect: DS.Games.Box.dvd)
    static let ps3 = GameConsole(id: "ps3", name: "PS3", boxAspect: DS.Games.Box.bluRay)
    static let ps4 = GameConsole(id: "ps4", name: "PS4", boxAspect: DS.Games.Box.bluRay)
    static let others = GameConsole(id: "others", name: "Otras")
    static let all: [GameConsole] = [nintendoSwitch, gamecube, wii, gba, nds, n3ds, psp, xbox, xbox360, ps2, ps3, ps4, others]

    /// La consola de un juego de la TV por su sistema (`switch`, `gc`, `xbox360`… como en `config.yaml`).
    static func of(system: String) -> GameConsole {
        switch system.lowercased() {
        case "switch", "nintendo switch": nintendoSwitch
        case "gc", "gamecube", "ngc", "nintendo gamecube": gamecube
        case "wii", "nintendo wii": wii
        case "gb", "gbc", "gba", "game boy", "game boy color", "game boy advance": gba
        case "nds", "ds", "nintendo ds": nds
        case "3ds", "n3ds", "nintendo 3ds": n3ds
        case "psp", "playstation portable": psp
        case "xbox": xbox
        case "xbox360", "xbox 360": xbox360
        case "ps2", "playstation 2": ps2
        case "ps3", "playstation 3": ps3
        case "ps4", "playstation 4": ps4
        default: others
        }
    }
}

/// El arte de un juego, el mismo de la TV: portada (caja), fondo ancho y logo.
struct GameArtwork: Hashable {
    var cover: URL?, hero: URL?, logo: URL?
}

struct GameItem: Identifiable, Hashable {
    /// Fase 2: con cuántos días de permiso de Apple la ficha avisa que su app de consola dejará de abrir.
    static let engineWarningDays = 14
    /// Dónde está el juego: en este iPhone, en la TV o bajando.
    enum Place: Hashable { case phone, tv, downloading(Double) }
    /// Cómo corre en este iPhone (M1-A): lo que reportan otros con tu iPhone o lo que probamos.
    enum Runs: Hashable { case good, issues, notYet }
    /// Cómo va tu partida con la TV (S1-A).
    /// `choose` (fase 6): jugaste aquí y en la TV sin juntarlas; hay que elegir con cuál sigues. `fromTV`: la de la TV es
    /// más nueva y la app la trae al abrir. `notYet`: la consola comparte, pero esta partida aún no se ha juntado nunca.
    enum Save: String, Hashable { case synced, pending, failed, notShared, choose, fromTV, notYet, nothingSaved }

    let id: String
    let title: String
    let console: GameConsole
    let year: Int
    let gigabytes: Double
    var place: Place
    let minutesPlayed: Int
    let runs: Runs
    /// Lo que se sabe de cómo corre («A veces hay que abrirlo varias veces»).
    var note: LocalizedStringKey?
    /// Pide el modo rápido de iOS (los motores con JIT).
    let needsFastMode: Bool
    var save: Save
    var favorite: Bool
    /// Días desde la última vez que se jugó (aquí o en la TV); sin jugar, nil.
    let lastPlayedDays: Int?
    let addedDays: Int
    /// Con nxnative pide una versión exacta del juego (P8).
    var versionHint: LocalizedStringKey?
    /// De dónde sale «Cómo corre» cuando es un dato real (Xbox 360).
    var runsSource: LocalizedStringKey?
    /// Dos pantallas (DS): una sobre otra parado, y una en cada mitad del Duo medio abierto.
    var dualScreen = false
    var art = GameArtwork()
    /// Con qué app de consola se abre en este iPhone (`PhoneGame.id`); sin decirlo, el mismo id (la muestra).
    var phone: String?
    /// Se puede bajar de la TV (la muestra). Los de verdad viven en la app de su consola: lo que no tiene app, por ahora
    /// se juega en la TV.
    var downloadable = true
    /// NB4: la bajada está en pausa o esperando red (hay que tocar «Reanudar»).
    var downloadStopped = false
    /// La TV tiene un archivo de este juego que el iPhone puede bajar (`/api/companion/games` › file).
    var tvFile = false
    /// El juego del iPhone cuando llegó por la regla de su consola (fase 1, IN3-A): ya trae su app y cómo abrirlo directo.
    var engineGame: PhoneGame?
    /// Por qué la TV no lo deja bajar: «preparar», «demasiados» o «mac» (fase 3).
    var tvProblem: String?
    /// Lo que dejó quien baja (fase 3): «sin red», «preparando», «cambió»… y, si algo salió mal, qué.
    var downloadNote = ""
    var downloadIssue: EngineLink.DownloadState.Issue?
    /// Fase 8, «Llevar conmigo»: nil si no lo llevas; si sí, cómo va su copia en tu OneDrive.
    var cloud: OrbitalRemote.Cloud?
    /// La TV puede guardar copias en tu OneDrive (dio el permiso). Sin él, «Llevar conmigo» no se ofrece en el iPhone.
    var cloudOk = true
    /// Fase 7 (Switch): viaja con su actualización y cuántos extras (como lo dice la TV en Juegos en tu iPhone).
    var withUpdate = false
    var extras = 0
    /// La ficha, la misma de la TV: de qué trata, géneros, estudio y jugadores (una TV de antes no los manda).
    var about: String?
    var genres: [String] = []
    var developer: String?
    var players: String?
    /// Switch (ES-A): cómo va lo que tu Mac prepara de este juego, si se lo pediste (`SwitchPrep`).
    var prep: SwitchPrep?
    /// Está completo en tu OneDrive: se puede bajar fuera de casa aunque la TV esté apagada.
    var awayReady: Bool { cloud?.ready == true && tvFile }

    static func == (a: GameItem, b: GameItem) -> Bool { a.id == b.id && a.place == b.place && a.favorite == b.favorite && a.save == b.save
        && a.downloadable == b.downloadable && a.downloadStopped == b.downloadStopped && a.downloadNote == b.downloadNote
        && a.downloadIssue == b.downloadIssue && a.cloud == b.cloud && a.prep == b.prep }
    func hash(into h: inout Hasher) { h.combine(id) }

    var playable: Bool { runs != .notYet }
    /// La app de consola que lo abre en este iPhone (IJ1-A), si la hay.
    var phoneGame: PhoneGame? { engineGame ?? PhoneGame.of(phone ?? id) }
    /// Lo que necesita libre para bajarlo: con «Abrir con…» (Delta, XeniOS) el juego se copia a la otra app y un momento
    /// hay dos copias.
    var neededGigabytes: Double { gigabytes * (phoneGame?.engine.opensWith == true ? 2 : 1) }

    /// Cómo se juega: las consolas de TV de lado; las portátiles parado, como una Game Boy.
    enum Layout { case tv, portable, dualScreen }
    var layout: Layout { dualScreen ? .dualScreen : console.portable ? .portable : .tv }
}

/// Cómo se ordenan los juegos de una consola (los órdenes de la TV). Lo que deja fuera juegos es un filtro (`GameFilter`):
/// antes iban revueltos en un selector de seis partes (Fernando, 2 dic 2026: «la de ordenado se ve mal»).
enum GameOrder: String, CaseIterable, Hashable {
    case recent, added, az
    var title: Text {
        switch self { case .recent: Text("Recientes"); case .added: Text("Añadidos"); case .az: Text("A–Z") }
    }
    func apply(_ games: [GameItem]) -> [GameItem] {
        switch self {
        case .recent: games.sorted { ($0.lastPlayedDays ?? .max) < ($1.lastPlayedDays ?? .max) }
        case .added: games.sorted { $0.addedDays < $1.addedDays }
        case .az: games.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
    }
}

/// Qué juegos se ven de una consola: todos, los de tu iPhone, tus favoritos o los que no has jugado.
enum GameFilter: String, CaseIterable, Hashable {
    case all, onPhone, favorites, unplayed
    var title: Text {
        switch self {
        case .all: Text("Todos"); case .onPhone: Text("En tu iPhone"); case .favorites: Text("Favoritos"); case .unplayed: Text("Sin jugar")
        }
    }
    func apply(_ games: [GameItem]) -> [GameItem] {
        switch self {
        case .all: games
        case .onPhone: games.filter { $0.place == .phone }
        case .favorites: games.filter(\.favorite)
        case .unplayed: games.filter { $0.minutesPlayed == 0 }
        }
    }
}

@MainActor @Observable
final class GamesCatalog {
    var games: [GameItem] { didSet { onGames?() } }
    /// Quien espera a que llegue el catálogo (la pausa de un juego con Orbital recién abierto): se llama cada vez que cambia.
    @ObservationIgnored var onGames: (@MainActor () -> Void)?
    /// La TV respondió y hay catálogo (sin ella y sin nada bajado: P3).
    var reachable: Bool

    /// Lo libre en el iPhone, en GB (la ficha y «No cabe» dicen lo mismo). En la muestra, 61; con `-demo-game-full`, 26.
    var demoFreeGigabytes: Int = Demo.has("-demo-game-full") ? 26 : 61
    /// Lo que cabe de verdad (lo que iOS puede liberar cuenta); en la muestra, el número de la muestra.
    var freeGigabytes: Int {
        guard live else { return demoFreeGigabytes }
        let free = DiskSpace.freeBytes()   // lo último que se supo: no se le pregunta al disco al pintar
        return Int(free / 1_000_000_000)
    }

    init(games: [GameItem], reachable: Bool = true) { self.games = games; self.reachable = reachable }

    /// Uno solo para la pestaña y para Ajustes › Juegos (AJ-A): lo que ocupan tus juegos se lee del mismo catálogo, abras
    /// Ajustes desde la pestaña que sea. Con `-demo-games`, la muestra de las pantallas.
    /// Con `-demo-games-late`, la muestra empieza vacía, como al abrir en frío, y llega con `restoreRemembered`; con
    /// `-demo-games-later`, llega 1.5 s después (como la TV); con `-demo-games-at5`, 5 s después (la TV lenta: más que
    /// los 3.5 s que la pausa espera tras la respuesta, menos que el techo); con `-demo-games-never`, nunca.
    static let shared = Demo.has("-demo-games") && !demoStartsEmpty ? GamesCatalog.demo() : GamesCatalog(games: [])
    static var demoStartsEmpty: Bool { ["-demo-games-late", "-demo-games-later", "-demo-games-at5", "-demo-games-never"].contains(where: Demo.has) }
    @ObservationIgnored private var demoArriving = false

    var onPhone: [GameItem] { games.filter { $0.place == .phone } }
    /// Lo que va bajando (también en pausa o esperando red), lo más avanzado primero.
    var downloading: [GameItem] {
        games.filter { if case .downloading = $0.place { true } else { false } }.sorted { $0.doneFraction > $1.doneFraction }
    }
    var isDownloading: Bool { games.contains { if case .downloading = $0.place { true } else { false } } }
    /// A qué velocidad baja cada juego, en bytes por segundo (lo que avanzó entre dos lecturas, suavizado). Sin dato todavía,
    /// no está.
    private(set) var speeds: [String: Double] = [:]
    @ObservationIgnored private var samples: [String: (bytes: Double, at: Date)] = [:]

    /// Anota cuánto lleva cada bajada para sacar su velocidad (Fernando, 1 dic 2026: «con su avance y su velocidad»).
    func trackSpeeds(now: Date = .now) {
        var seen = Set<String>()
        for game in games {
            guard case .downloading(let done) = game.place else { continue }
            seen.insert(game.id)
            let bytes = done * game.gigabytes * 1_000_000_000
            if game.downloadStopped { speeds[game.id] = nil; samples[game.id] = (bytes, now); continue }
            if let last = samples[game.id] {
                let seconds = now.timeIntervalSince(last.at)
                guard seconds >= DS.Games.speedSample else { continue }
                let rate = max(0, (bytes - last.bytes) / seconds)
                speeds[game.id] = speeds[game.id].map { $0 * (1 - DS.Games.speedSmoothing) + rate * DS.Games.speedSmoothing } ?? rate
            }
            samples[game.id] = (bytes, now)
        }
        for id in Array(samples.keys) where !seen.contains(id) { samples[id] = nil; speeds[id] = nil }
        GameReady.shared.watch(downloading)   // CD-B: para avisar al terminar, aunque la app se cierre
    }
    /// Lo que se ve: todo con la TV; sin ella, lo que ya bajaste (se juega igual, fuera de casa también) y lo que llevas
    /// contigo en tu OneDrive (fase 8: se baja de ahí).
    var visible: [GameItem] { reachable ? games : games.filter { $0.place != .tv || $0.awayReady } }
    var recent: [GameItem] { Array(GameOrder.recent.apply(visible.filter { $0.lastPlayedDays != nil }).prefix(6)) }
    var favorites: [GameItem] { visible.filter(\.favorite) }
    func games(of console: GameConsole) -> [GameItem] { visible.filter { $0.console == console } }
    /// Las consolas con juegos, en el orden de siempre.
    var consoles: [GameConsole] { GameConsole.all.filter { !games(of: $0).isEmpty } }
    /// Se está pidiendo la lista a la TV.
    var loading = false
    func game(_ id: String) -> GameItem? { games.first { $0.id == id } }
    /// Por el id de la TV o el del iPhone (el que dice la app de consola en `orbital-ios://pausa?juego=…`).
    func find(_ id: String) -> GameItem? { game(id) ?? games.first { $0.phone == id } }

    func toggleFavorite(_ id: String) {
        guard let i = games.firstIndex(where: { $0.id == id }) else { return }
        games[i].favorite.toggle()
    }

    /// Bajar de la TV: en la muestra avanza solo hasta quedar en el iPhone.
    /// Con tu TV de verdad (no la muestra): Bajar, Pausar, Reanudar y Quitar van a `GameDownloads`.
    var live = false

    /// Lo que dejó en el llavero quien baja cada juego (NB4); la ficha lo vuelve a leer cada segundo mientras baja.
    /// Lee lo que `GameStates` ya trajo del llavero (por detrás) y solo cambia los juegos que cambiaron: reasignar uno igual
    /// repintaba toda la pestaña cada segundo mientras algo bajaba (R2).
    func applyDownloads(_ downloads: [String: EngineLink.DownloadState] = GameStates.shared.downloads) {
        guard live else { return }
        for i in games.indices {
            guard let phone = games[i].phoneGame else { continue }
            let state = downloads[phone.id]
            let placed = games[i].placed(PhoneGame.placement(file: games[i].tvFile, state: state, byHand: phone.assumedCopiedByHand), state: state)
            if placed != games[i] { games[i] = placed }
        }
        trackSpeeds()
    }

    /// «Quitar del iPhone» solo para lo que Orbital bajó (lo copiado a mano o sin archivo en la TV no lo borra Orbital).
    func removable(_ game: GameItem) -> Bool { game.place == .phone && (!live || game.tvFile) }

    func perform(_ step: PhoneGame.DownloadStep, _ id: String) {
        guard let game = game(id) else { return }
        if !live {
            switch step {
            case .bajar, .bajarConDatos, .seguir, .conDatos: download(id)
            case .bajarConWifi: demoDownload(id, nota: "espera wifi")
            case .pausa, .quitar: cancelDownload(id)
            }
            return
        }
        Task { @MainActor in
            await GameDownloads.perform(step, game) { Task { await GameStates.shared.refresh(); self.applyDownloads() } }
            await GameStates.shared.refresh()
            applyDownloads()
        }
    }

    func download(_ id: String) {
        guard let i = games.firstIndex(where: { $0.id == id }) else { return }
        games[i].place = .downloading(0)
        games[i].downloadIssue = nil; games[i].downloadNote = ""
        Task { @MainActor [weak self] in
            for step in 1...20 {
                guard await Task.nap(for: DS.Games.demoDownloadStep) else { return }
                guard let self, let j = self.games.firstIndex(where: { $0.id == id }), case .downloading = self.games[j].place else { return }
                self.games[j].place = step == 20 ? .phone : .downloading(Double(step) / 20)
                self.trackSpeeds()
                if step == 20 { let g = self.games[j]; GameReady.shared.finished(.init(game: g.id, title: g.title, cover: g.art.cover)) }   // no-es-título: un juego (nombre fijo)
            }
        }
    }

    /// Fase 3 en el simulador: el juego como lo dejaría quien baja con esa nota («cambió», «sin red», «preparando»…).
    func demoDownload(_ id: String, nota: String) {
        guard let i = games.firstIndex(where: { $0.id == id }) else { return }
        let state = EngineLink.DownloadState(bajado: 1, total: 4, nota: nota)
        games[i] = games[i].placed(PhoneGame.placement(file: true, state: state, byHand: false), state: state)
    }

    /// Fase 3 en el simulador: lo que diría la TV de un juego que no se puede bajar.
    func demoTVProblem(_ id: String, _ why: String) {
        guard let i = games.firstIndex(where: { $0.id == id }) else { return }
        games[i].tvProblem = why
        games[i].place = .tv
        games[i].downloadable = false
    }

    /// Fase 8 en el simulador: la copia en tu OneDrive en ese estado.
    func demoCloud(_ id: String, _ state: String) {
        guard let i = games.firstIndex(where: { $0.id == id }) else { return }
        games[i].cloud = OrbitalRemote.Cloud(state: state, done: state == "subiendo" ? 2 : 1, total: state == "subiendo" ? 5 : 1,
                                             how: state == "problema" ? "Tu OneDrive está lleno" : "")
    }

    /// Para la captura: a la mitad y quieta.
    func downloadSample(_ id: String) {
        guard let i = games.firstIndex(where: { $0.id == id }) else { return }
        games[i].place = .downloading(0.5)
    }

    /// Cómo quedó tu partida al salir de un juego: lo dice el aviso y lo repite la línea de la ficha.
    func setSave(_ id: String, _ save: GameItem.Save) {
        guard let i = games.firstIndex(where: { $0.id == id }) else { return }
        games[i].save = save
    }

    func cancelDownload(_ id: String) {
        guard let i = games.firstIndex(where: { $0.id == id }) else { return }
        games[i].place = .tv
        games[i].downloadIssue = nil; games[i].downloadNote = ""
    }
}

extension GamesCatalog {
    /// Pide tus juegos a la TV. Sin respuesta, se queda con lo que tenía y lo dice («La TV no responde»).
    func load(from orbital: OrbitalRemote) async {
        loading = true   // desde el primer instante: la pestaña nunca se queda en negro mientras lee el llavero
        defer { loading = false }
        await GameStates.shared.refresh()   // partidas, bajadas y ROM: fuera del hilo principal, una vez
        // Lo último que se supo sale ya, y la TV lo pone al día al contestar (antes Juegos esperaba a la TV: hasta 8 s
        // vacío, y sin TV solo decía «viven en la TV» aunque tuvieras juegos bajados; 10 dic 2026).
        if games.isEmpty { restoreWithoutTV(); reachable = true }
        guard orbital.isConfigured else { restoreWithoutTV(); return }
        // Una TV que contesta con la lista vacía (recién prendida, todavía escaneando) no borra lo que ya se sabía.
        guard let found = try? await orbital.games(), !(found.isEmpty && Self.memory.saved()?.isEmpty == false) else {
            restoreWithoutTV()
            return
        }
        // Lo que la TV no mandó esta vez se queda con lo que ya se sabía, y lo de ahora se guarda para la próxima sin TV.
        let full = Self.memory.filled(found)
        Self.memory.save(full)
        // El arte guardado en el iPhone manda sobre la dirección de la TV (también con ella prendida: sale al instante).
        games = Self.items(full.map(Self.memory.offline), states: GameStates.shared.saves, downloads: GameStates.shared.downloads)
        live = true
        reachable = true
        Self.keepArt(full, items: games)
        await loadPreps(from: orbital)
        let items = games
        Task { await GameDownloads.keepAway(found, games: items, orbital: orbital) }
    }

    /// Sin la TV (apagada, fuera de casa o sin emparejar): lo último que dijo, con la ficha y el arte de lo que ya está en el
    /// iPhone (Fernando, 4 dic 2026: «no carga la metadata ni de juegos ya descargados»). Antes solo volvían los que llevas en tu
    /// OneDrive y un juego bajado quedaba sin catálogo. Lo que vive en la TV no se ve (`visible`) si no está en tu OneDrive.
    private func restoreWithoutTV() {
        restoreRemembered()
        reachable = false
    }

    /// Lo último que se supo, del iPhone, sin esperar a la TV y sin decir nada de ella: para la pausa que llega con Orbital
    /// recién abierto (tercera revisión del 14 dic 2026), y al abrir Juegos.
    func restoreRemembered() {
        #if DEBUG
        if games.isEmpty, Demo.has("-demo-games-late") { games = GamesCatalog.demo().games; return }
        if games.isEmpty, Demo.has("-demo-games-later") || Demo.has("-demo-games-at5") {
            let after: Duration = Demo.has("-demo-games-at5") ? .seconds(5) : .seconds(1.5)
            if !demoArriving { demoArriving = true; Task { _ = await Task.nap(for: after); games = GamesCatalog.demo().games } }
            return
        }
        if Demo.has("-demo-games-never") { return }
        #endif
        if games.isEmpty {
            let remembered = Self.memory.saved() ?? []
            let known = Set(remembered.map(\.id))
            let away = (Self.savedAway() ?? []).filter { !known.contains($0.id) }   // tu OneDrive guardó los suyos antes
            let saved = (remembered + away).map(Self.memory.offline)
            if !saved.isEmpty {
                games = Self.items(saved, states: GameStates.shared.saves, downloads: GameStates.shared.downloads)
                live = true
                Self.keepArt(saved, items: games)   // sin TV, lo que el caché de imágenes aún tenga se guarda en archivos
            }
        }
    }

    /// El arte de lo que está en el iPhone, bajando o llevas contigo se guarda en archivos, una vez, para verlo sin la TV
    /// (Fernando, 4 dic 2026: «siguen sin llegar metadatos de juegos ya descargados»): se llama al abrir Juegos, al abrir la app
    /// (`GameDownloads.keepAwayFresh`) y también sin TV, con lo que el caché de imágenes todavía tenga.
    nonisolated static func keepArt(_ found: [OrbitalRemote.LibraryGame], items: [GameItem]) {
        let ids = Set(items.filter { if case .tv = $0.place { $0.awayReady } else { true } }.map(\.id))
        let wanted = GamesMemory.artToKeep(found, ids: ids).filter { !$0.url.isFileURL }
        guard !wanted.isEmpty, !Demo.isOn else { return }
        Task(priority: .utility) { await saveArt(wanted) }
    }

    /// Baja y guarda el arte fuera del hilo principal.
    @concurrent nonisolated private static func saveArt(_ wanted: [(id: String, kind: String, url: URL)]) async {
        for art in wanted {
            let file = memory.artFile(id: art.id, kind: art.kind)
            if let when = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               Date().timeIntervalSince(when) < 3 * 86_400 { continue }   // ya la tengo; se refresca cada 3 días
            guard let data = await ImagePipeline.shared.original(art.url), ImagePipeline.isImage(data) else { continue }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
    }

    /// «Llevar conmigo» (fase 8): la TV lo sube a tu OneDrive o lo quita de ahí. En la muestra, queda listo al momento.
    /// false: la TV no contestó (la ficha lo dice con «Reintentar»).
    @discardableResult
    func carry(_ id: String, _ on: Bool, orbital: OrbitalRemote) async -> Bool {
        guard let i = games.firstIndex(where: { $0.id == id }) else { return false }
        guard live else {
            if Demo.has("-demo-game-carry-fails") { return false }
            games[i].cloud = on ? OrbitalRemote.Cloud(state: "listo", done: 1, total: 1) : nil
            return true
        }
        let phone = games[i].phoneGame?.id
        guard let cloud = try? await orbital.carryGame(id: id, carry: on) else {
            if !on, let j = games.firstIndex(where: { $0.id == id }) { games[j].cloud = nil }
            return false
        }
        if let j = games.firstIndex(where: { $0.id == id }) { games[j].cloud = cloud }   // tras esperar: el índice puede cambiar
        if on { GameDownloads.keepSoon() } else { GameDownloads.forgetAway(tv: id, phone: phone) }
        return true
    }

    /// Lo último que dijo la TV de tus juegos, con el arte de los que ya están en el iPhone (`GamesMemory`).
    nonisolated static let memory = GamesMemory(folder: AppFiles.support.appendingPathComponent("Juegos", isDirectory: true))
    static let awayKey = "OrbitalJuegos.llevarConmigo"
    static func saveAway(_ games: [OrbitalRemote.LibraryGame]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(games), forKey: awayKey)
    }
    static func savedAway() -> [OrbitalRemote.LibraryGame]? {
        UserDefaults.standard.data(forKey: awayKey).flatMap { try? JSONDecoder().decode([OrbitalRemote.LibraryGame].self, from: $0) }
    }

    /// Cómo va la partida con lo que dejó la app (fase 6: con lo último que supo de la TV). Nunca «al día» sin saberlo.
    static func save(_ state: EngineLink.SaveState) -> GameItem.Save {
        guard let tv = state.tv else {
            return state.aqui.isEmpty ? .notYet : (state.aqui == state.acordada ? .synced : .pending)
        }
        return switch PartidaJunta.de(aqui: state.aqui, acordada: state.acordada, tv: tv) {
        case .juntas: .synced
        case .porMandar: .pending
        case .porTraer: .fromTV
        case .elegir: .choose
        case .sinDatos: .notYet
        }
    }

    /// Los juegos de la TV como los ve el iPhone: los que tienen app de consola aquí se juegan; los demás, por ahora en la TV.
    static func items(_ library: [OrbitalRemote.LibraryGame], states: [String: EngineLink.SaveState],
                      downloads: [String: EngineLink.DownloadState] = [:], now: Date = .now,
                      lastPlayed: [String: Date] = [:], byMac: Set<String> = MacPrepared.ids) -> [GameItem] {
        library.enumerated().map { index, g in
            // Fase 1: por consola, no por juego. Los conocidos traen su partida; los demás, la app de su consola.
            let phone = PhoneGame.forTV(id: g.id, title: g.title, system: g.system, engine: g.engine, hint: g.launch, partida: g.partida)   // no-es-título: se busca su app, no se pinta
            let save: GameItem.Save = switch phone?.partida {
            case nil: .notShared
            case let partida?: states[partida].map(Self.save) ?? .notYet
            }
            // no-es-título: un juego de la TV, con el nombre que tiene allá
            return GameItem(id: g.id, title: g.title, console: GameConsole.of(system: g.system), year: g.year ?? 0, gigabytes: Double(g.bytes) / 1_000_000_000,   // no-es-título: un juego
                            place: phone == nil ? .tv : .phone, minutesPlayed: Int(g.playtimeSeconds / 60),
                            runs: phone == nil ? .notYet : .good, needsFastMode: phone?.engine.needsJIT ?? false, save: save,
                            favorite: g.favorite,
                            lastPlayedDays: (lastPlayed[g.id] ?? [g.lastPlayed, PlayedHere.date(g.id)].compactMap { $0 }.max()).map { ContinuePlaying.days(since: $0, now: now) },
                            addedDays: index, art: GameArtwork(cover: g.cover, hero: g.hero, logo: g.logo), phone: phone?.id,
                            downloadable: false, tvFile: g.file && phone?.canDownload == true, engineGame: phone, tvProblem: g.problem,
                            cloud: g.cloud, cloudOk: g.cloudOk == true, withUpdate: g.update != nil, extras: g.extras ?? 0,
                            about: g.about, genres: g.genres, developer: g.developer, players: g.players)
                .placed(phone.map { PhoneGame.placement(file: g.file && $0.canDownload, state: downloads[$0.id], byHand: $0.assumedCopiedByHand,
                                                        byMac: byMac.contains(g.id)) },
                        state: phone.flatMap { downloads[$0.id] })
        }
    }

    /// La muestra de las pantallas: tus juegos de Switch, God of War III, tus dos de Xbox 360 y algunos más (ejemplos).
    static func demo() -> GamesCatalog {
        func game(_ id: String, _ title: String, _ console: GameConsole, _ year: Int, _ gb: Double, _ place: GameItem.Place,
                  played: Int, runs: GameItem.Runs = .good, fast: Bool = false, save: GameItem.Save = .synced,
                  favorite: Bool = false, last: Int? = nil, added: Int = 30, note: LocalizedStringKey? = nil,
                  version: LocalizedStringKey? = nil, source: LocalizedStringKey? = nil) -> GameItem {
            GameItem(id: id, title: title, console: console, year: year, gigabytes: gb, place: place, minutesPlayed: played,
                     runs: runs, note: note, needsFastMode: fast, save: save, favorite: favorite, lastPlayedDays: last,
                     addedDays: added, versionHint: version, runsSource: source)
        }
        /// Como un juego de DS de la TV: va a Delta por su consola (DL-6, para probar el DS dentro en la demo).
        func withTwoScreens(_ g: GameItem) -> GameItem {
            var g = g; g.dualScreen = true
            g.engineGame = PhoneGame(id: g.id, engine: .delta, launch: URL(string: "delta://")!, partida: nil, names: [])
            return g
        }
        func onXbox(_ g: GameItem) -> GameItem {   // Halo 2 por Orbital Xbox: el telón de Xbox en el simulador (15 dic 2026)
            let launch = GameEngine.dukex.launchURL(hint: "4D530064", title: g.title)   // no-es-título: dato para abrir
            var g = g; g.engineGame = PhoneGame(id: g.id, engine: .dukex, launch: launch, partida: "xbox-disco", names: []); return g
        }
        /// Fase 7: los dos de Switch viajan con su actualización (MK8 también con el pase de pistas), como en tu TV.
        func withExtras(_ g: GameItem, _ extras: Int = 0) -> GameItem { var g = g; g.withUpdate = true; g.extras = extras; return g }
        /// La ficha como la manda la TV (1 dic 2026). Los demás de la muestra se quedan sin ella: así se ve una TV de antes.
        func withFacts(_ g: GameItem, _ about: String, _ genres: [String], _ developer: String, _ players: String) -> GameItem {
            var g = g; g.about = about; g.genres = genres; g.developer = developer; g.players = players; return g
        }
        /// Los que ya tienen app de consola en el iPhone (IJ1-A) se ven como los de verdad: «Jugar», sin bajar nada.
        func asReal(_ g: GameItem) -> GameItem {
            guard g.phoneGame != nil else { return g }
            let setup = g.id == "halo" && Demo.value(after: "-demo-engine-setup") != nil   // D3-A: aún en la TV, sin poder bajarse
            var g = g; g.place = setup ? .tv : .phone; g.downloadable = false; return g
        }
        let s = GameConsole.nintendoSwitch
        let catalog = GamesCatalog(games: [
            withFacts(withExtras(game("lm3", "Luigi's Mansion 3", s, 2019, 7.1, .phone, played: 580, favorite: true, last: 0, added: 40)),
                      "Luigi llega a un hotel de lujo que resulta embrujado. Con la Succionaentes y Gomiluigi recorre piso por piso para rescatar a Mario y a sus amigos.",
                      ["Aventura", "Acción"], "Next Level Games", "1–8"),
            withExtras(game("mk8", "Mario Kart 8 Deluxe", s, 2017, 13.4, .phone, played: 1210, favorite: true, last: 3, added: 90), 1),
            game("smo", "Super Mario Odyssey", s, 2017, 5.7, .phone, played: 0, runs: .issues, fast: true, added: 2,
                 version: "Tu copia es la 1.3.0. Con la actualización 1.4.1 corre más rápido y calienta menos el iPhone."),
            game("spl3", "Splatoon 3", s, 2022, 6.2, .tv, played: 95, runs: .issues, fast: true, last: 12, added: 60,
                 note: "Baja de velocidad en las partidas grandes"),
            game("kf2", "Kirby Fighters 2", s, 2020, 1.4, .tv, played: 0, runs: .notYet, fast: true, added: 70,
                 note: "Abre, pero se cierra en el primer combate"),
            game("gow3", "God of War III Remastered", .ps4, 2015, 34.6, .tv, played: 342, fast: true, favorite: true, last: 3, added: 9),
            game("bo2", "Call of Duty: Black Ops II", .xbox360, 2012, 8.0, .tv, played: 210, fast: true, last: 19, added: 25,
                 note: "A veces hay que abrirlo varias veces", source: "Un reporte en iPhone"),
            game("dante", "Dante's Inferno", .xbox360, 2010, 6.8, .tv, played: 0, fast: true, added: 25, source: "Un reporte en iPhone"),
            game("ww", "The Wind Waker", .gamecube, 2002, 1.4, .phone, played: 800, fast: true, favorite: true, last: 0, added: 120),
            game("mp", "Metroid Prime", .gamecube, 2002, 1.4, .tv, played: 0, fast: true, added: 15),
            onXbox(game("halo", "Halo 2", .xbox, 2004, 4.2, .tv, played: 60, fast: true, last: 40, added: 200)),
            game("mkwii", "Mario Kart Wii", .wii, 2008, 2.8, .tv, played: 300, fast: true, last: 30, added: 300),
            withFacts(game("emerald", "Pokémon Esmeralda", .gba, 2004, 0.016, .phone, played: 1500, favorite: true, last: 5, added: 400),
                      "Recorre Hoenn, atrapa Pokémon y enfrenta al Equipo Aqua y al Equipo Magma, que quieren despertar a Groudon y Kyogre. Al final espera el Frente de Batalla.",
                      ["Rol"], "Game Freak", "1–2"),
            withTwoScreens(game("mkds", "Mario Kart DS", .nds, 2005, 0.032, .phone, played: 120, last: 8, added: 400)),
            game("gowco", "God of War: Chains of Olympus", .psp, 2008, 1.1, .tv, played: 45, last: 60, added: 500),
        ].map(asReal))
        if Demo.has("-demo-game-states") { catalog.demoStates() }
        return catalog
    }

    /// EJ-A en el simulador (`-demo-game-states`): una caja en cada estado, para ver los círculos juntos.
    func demoStates() {
        demoDownload("spl3", nota: "bajando")
        demoDownload("mp", nota: "pausa")
        demoDownload("bo2", nota: "espera wifi")
        demoDownload("dante", nota: "sin red")
        demoDownload("mkwii", nota: "falló: la TV cortó")
        if let i = games.firstIndex(where: { $0.id == "halo" }) { games[i].downloadable = false }
        if let i = games.firstIndex(where: { $0.id == "ww" }) { games[i].save = .choose }
    }
}

extension GameItem {
    /// Dónde queda según la bajada (NB4); nil: no tiene app de consola, se queda como venía.
    func placed(_ placement: PhoneGame.Placement?, state: EngineLink.DownloadState? = nil) -> GameItem {
        guard let placement else { return self }
        var g = self
        g.downloadNote = state?.nota ?? ""
        g.downloadIssue = state?.issue
        switch placement {
        case .phone: g.place = .phone; g.downloadable = false; g.downloadStopped = false
        case .tv(let downloadable): g.place = .tv; g.downloadable = downloadable; g.downloadStopped = false
        case .downloading(let done, let stopped): g.place = .downloading(done); g.downloadable = true; g.downloadStopped = stopped
        }
        return g
    }
}
