import Foundation

/// Tu Orbital (la consola de la TV) desde el iPhone: «Ver en la TV». Entra por el puerto público de Orbital (el del túnel
/// de Alexa), siempre con su token. Orbital pone la fuente recomendada y retoma donde ibas: el avance vive en Stremio.
public struct OrbitalRemote: Sendable {
    public enum Failure: Error, Equatable, CustomStringConvertible {
        case notConfigured, badToken, unreachable, refused(String)
        /// La consola no tiene esa ruta (versión anterior): el iPhone esconde lo que la usa.
        case outdated
        /// K1: la TV ya reparte llaves por aparato y este no tiene la suya (401 `device_key_required`), o la TV lo quitó
        /// (401 `device_removed`). Las dos se arreglan igual: «Escanear» el código de la TV.
        case needsKey, removed
        /// TEC-30 · la TV no conoce este aparato (401 `device_unknown`) o anuncia otro `tv_id`: se reinstaló o es otra consola.
        case unknownTV
        public var description: String {
            switch self {
            case .notConfigured: "Prende «Usar con tu Orbital» en Ajustes para conectarla."
            case .badToken: "Tu Orbital ya no reconoce este iPhone. Vuelve a escanear el código de tu TV."
            case .unreachable: "Tu Orbital no contesta. ¿Está prendida la consola?"
            case .refused(let message): message
            case .outdated: "Actualiza tu Orbital para usar el control completo."
            case .needsKey, .removed: OrbitalRemote.rescanLine
            case .unknownTV: OrbitalRemote.newTVLine
            }
        }
    }

    let http: HTTPClient
    public let base: URL?
    private let token: String
    private let device: Device?
    /// K1 · la llave de este aparato («od1.<id>.<secreto>», del llavero): si está, va en lugar del token del túnel.
    private let deviceKey: String
    /// F1 · dónde se guarda lo que anunció cada TV (`api` y `capabilities`). Las pruebas usan uno propio.
    public var contracts: TVContractBook = .shared
    /// A quién avisarle de un 401 con `device_key_required` o `device_removed` (Services: la frase de «Escanear»).
    public var authProblem: (@Sendable (Failure) -> Void)?
    /// El idioma de las fichas de este aparato (`AppSettings.titleLanguage`): lo que la TV manda en ese idioma (la ficha de
    /// los juegos, `?lang=`) llega como lo elegiste aquí. nil: el de la TV.
    public var metadataLanguage: String?

    /// Qué aparato le habla a tu Orbital: iPhone e iPad usan el mismo token, y así la TV distingue cuál sigue conectado
    /// (Ajustes › Cuentas: «iPhone de Fernando · ✓ Conectado» / «iPad · Lo usaste hace 3 h»). Va en cada petición como
    /// `X-Orbital-Device` (el nombre, codificado para URL: puede traer acentos), `X-Orbital-Device-Kind` («iphone» o
    /// «ipad») y `X-Orbital-Device-Id` (uno por instalación, para dos aparatos con el mismo nombre).
    public struct Device: Sendable, Equatable {
        public var name: String, kind: String, id: String
        public init(name: String, kind: String, id: String) { self.name = name; self.kind = kind; self.id = id }

        var headers: [String: String] {
            var out = ["X-Orbital-Device-Kind": kind]
            if let encoded = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics), !name.isEmpty { out["X-Orbital-Device"] = encoded }
            if !id.isEmpty { out["X-Orbital-Device-Id"] = id }
            return out
        }
    }

    /// `orbital-ios://pair?u=<dirección>&t=<token>` (el QR de «Conectar iPhone» en la TV, v1). El de v2 (`pairingLink`) no
    /// trae token: aquí da nil.
    public static func pairing(_ url: URL) -> (address: String, token: String)? {
        if case .token(let address, let token)? = pairingLink(url) { return (address, token) }
        return nil
    }

    public init(http: HTTPClient, address: String, token: String, device: Device? = nil, deviceKey: String? = nil) {
        self.http = http; self.token = token.trimmingCharacters(in: .whitespacesAndNewlines); self.device = device
        self.deviceKey = OrbitalDeviceKey.isValid(deviceKey ?? "") ? deviceKey ?? "" : ""
        self.base = Self.normalize(address)
    }

    public var isConfigured: Bool { base != nil && (!token.isEmpty || hasDeviceKey) }
    /// ¿Habla con su llave por aparato (K1)?
    public var hasDeviceKey: Bool { !deviceKey.isEmpty }

    /// «orbital.midominio.com», «https://orbital.midominio.com/» o con ruta: siempre https y sin la barra final. `http://`
    /// solo hacia tu red privada de Tailscale (100.64.0.0/10 o `*.ts.net`, que ya va cifrada): por ahí viaja tu token, y por
    /// `http` a cualquier otro lado viajaría a la vista (B-P1-6). Lo demás no se acepta (`addressProblem` dice por qué).
    public static func normalize(_ address: String) -> URL? {
        guard let url = parse(address), let scheme = url.scheme?.lowercased() else { return nil }
        return scheme == "https" || (scheme == "http" && isTailscale(url.host ?? "")) ? url : nil
    }

    /// Por qué no sirve una dirección escrita a mano (nil si sirve o si está vacía).
    public static func addressProblem(_ address: String) -> String? {
        guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, normalize(address) == nil else { return nil }
        if let url = parse(address), url.scheme?.lowercased() == "http" {
            return "Por seguridad, tu Orbital solo se conecta con https o por Tailscale (100.x o .ts.net)."
        }
        return "Esa dirección no sirve: escribe la de tu Orbital (orbital.tudominio.com)."
    }

    private static func parse(_ address: String) -> URL? {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", url.host != nil else { return nil }
        return url
    }

    /// Una dirección de Tailscale: `*.ts.net` o una IP 100.64.0.0/10 (de 100.64.x.x a 100.127.x.x).
    static func isTailscale(_ host: String) -> Bool {
        let host = host.lowercased()
        if host.hasSuffix(".ts.net") { return true }
        let parts = host.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4, host.split(separator: ".").count == 4, parts.allSatisfy({ (0...255).contains($0) }) else { return false }
        return parts[0] == 100 && (64...127).contains(parts[1])
    }

    /// Lo de «Para ti» que ya está en tu Orbital (para no escribirlo otra vez en el iPhone): la clave de TMDB, el Client ID de
    /// la aplicación de Trakt y el país. La sesión de Trakt de la consola no viaja: cada dispositivo conecta la suya con un código.
    public struct Keys: Sendable, Equatable {
        public var tmdbKey: String, traktClientID: String, region: String
        /// K1 · `"pairing": 2`: la TV reparte llaves por aparato (QR v2). 1: una TV de antes (solo el token del túnel).
        public var pairing = 1
        /// TEC-30 · el id de esta instalación de la TV (`tv_id`); vacío en una TV de antes.
        public var tvID = ""
        /// F1 · la versión del contrato y lo que sabe hacer (vacío en una TV de antes).
        public var contract = TVContract.unknown
        public init(tmdbKey: String, traktClientID: String, region: String) {
            self.tmdbKey = tmdbKey; self.traktClientID = traktClientID; self.region = region
        }
    }

    public func keys() async throws -> Keys {
        let json = try await send("api/companion", method: "GET", body: nil)
        func text(_ key: String) -> String { json?[key]?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
        var keys = Keys(tmdbKey: text("tmdb_key"), traktClientID: text("trakt_client_id"), region: text("region"))
        keys.pairing = json?["pairing"]?.intValue ?? 1
        keys.tvID = json?["tv_id"]?.nonEmptyString ?? ""
        keys.contract = TVContract.parse(json)
        contracts.record(keys.contract, for: base)
        return keys
    }

    /// Pone en la TV un título de Stremio (película o el episodio `videoID`), desde donde ibas.
    /// Desde el reproductor del iPhone («Ver en la TV»): `position` es el segundo exacto y `choice`, la fuente, el audio y los
    /// subtítulos que tenías (y si esa versión la elegiste tú); la TV sigue igual (lo que no encuentre, con su regla de siempre).
    public func play(kind: String, metaID: String, videoID: String?, title: String, position: Double? = nil,
                     choice: ResumeChoice? = nil) async throws {
        var body: [String: JSON] = ["kind": .string(kind), "id": .string(metaID), "title": .string(title)]
        if let videoID { body["video_id"] = .string(videoID) }
        if let position, position > 0 { body["position"] = .double(position) }
        if let source = choice?.source { body["source_key"] = .string(source) }
        if choice?.source != nil, choice?.sourceChosen == true { body["source_chosen"] = .bool(true) }   // la elegiste tú: SL-1 no la cambia
        if let audio = choice?.audio, !audio.off { body["audio"] = audio.json }
        if let subtitle = choice?.subtitle { body["subtitle"] = subtitle.json }
        _ = try await send("api/stremio/play", method: "POST", body: JSON.object(body).serialized(), timeout: Self.playTimeout)
    }

    /// La TV busca la mejor versión antes de contestar: «Ted» tardó 32 s y con los 12 de siempre el iPhone decía «falló»
    /// aunque la película sí empezaba (sesión de la TV, 11 dic 2026). Solo un 409/500 de verdad es error.
    public static let playTimeout: TimeInterval = 60

    // MARK: «Para ti» (RemoteForYou la usa cuando el iPhone está conectado a la consola)
    /// La consola arma «Para ti» antes de contestar (Trakt, el Top 10 de Netflix, JustWatch…): con la caché fría tarda más
    /// que un botón del control remoto. Con 12 s el iPhone se rendía y caía a sus listas propias, sin Top 10 ni plataformas.
    public static let forYouTimeout: TimeInterval = 45

    public func foryouOverview() async throws -> JSON? {
        try await send("api/foryou", method: "GET", body: nil, timeout: Self.forYouTimeout)
    }

    /// ME-A y MO-A dinámico: el momento del turno que eligió la TV ({id, eyebrow, heading, titles: [[imdb, nombre, año]], progress?, turn}).
    public func foryouMoment() async throws -> JSON? {
        try await send("api/foryou/moment", method: "GET", body: nil, timeout: Self.forYouTimeout)
    }

    public func foryouList(id: String, kind: String?) async throws -> JSON? {
        var query = [URLQueryItem(name: "id", value: id)]
        if let kind { query.append(URLQueryItem(name: "kind", value: kind)) }
        return try await send("api/foryou/list", method: "GET", query: query, body: nil, timeout: Self.forYouTimeout)
    }

    public func foryouDetails(key: String, kind: String?) async throws -> JSON? {
        var query = [URLQueryItem(name: "key", value: key)]
        if let kind { query.append(URLQueryItem(name: "kind", value: kind)) }
        return try await send("api/foryou/details", method: "GET", query: query, body: nil)
    }

    /// LA-B (26 nov 2026): el buzón de la isla «Viendo en la TV». Con él, la TV le avisa a la isla por Apple cuando cambia lo
    /// que suena, aunque la app esté cerrada. `sandbox`: compilación de desarrollo (los avisos van al servidor de pruebas).
    public func registerActivityPush(token: String, language: String, sandbox: Bool) async throws {
        _ = try await send("api/companion/activity", method: "POST", body: JSON.object([
            "token": .string(token), "language": .string(language), "sandbox": .bool(sandbox)]).serialized())
    }

    /// FR-1 B: lo que el iPhone mostró sin TV, en lotes con su id y su momento (idempotente: la TV dice `merged` y `known`).
    public func foryouImpressions(lots: [MotorImpressions.Lot]) async throws -> JSON? {
        try await send("api/foryou/impressions", method: "POST", body: JSON.object(["lots": .array(lots.map(\.json))]).serialized())
    }

    public func foryouDismiss(key: String) async throws {
        _ = try await send("api/foryou/dismiss", method: "POST", body: JSON.object(["key": .string(key)]).serialized())
    }

    /// Lo que se ve ahora en la TV, para la tarjeta «Viendo en la TV». nil si no hay nada abierto.
    public struct NowPlaying: Sendable, Equatable {
        public var kind: String, live: Bool
        public var metaID: String?, videoID: String?
        public var title: String, episodeLabel: String
        /// El nombre del capítulo («La boda roja»), si la TV lo manda; vacío en películas, en vivo o consolas viejas.
        public var episodeTitle = ""
        /// Temporada y episodio en números (0 = especiales); nil en películas, TV en vivo o consolas viejas (queda `episodeLabel`).
        public var season: Int?, episode: Int?
        public var poster: String?
        public var position: Double, duration: Double, paused: Bool
        public var channel: String?, number: Int?, category: String?, muted: Bool
        /// El logotipo del canal en vivo (o de la serie de un canal de Orbital 24/7), si la TV lo manda.
        public var logo: String?
        /// Lo que se pinta: en vivo, el logotipo del canal (si no hay, el póster); si no, el póster y, si la TV no lo manda,
        /// el de metahub por su IMDb (Fernando, 13 nov 2026: «no se ve en la pastilla de la película que está reproduciendo
        /// en la tele el póster»).
        public var art: String? { live ? (logo ?? poster) : (poster?.isEmpty == false ? poster : artFallback) }
        /// Si el arte de la TV no carga: el póster de metahub del título (nil en vivo o sin IMDb).
        public var artFallback: String? {
            guard !live, let id = metaID?.split(separator: ":").first.map(String.init), id.hasPrefix("tt") else { return nil }
            return String(format: ForYou.metahubPoster, id)
        }
        /// Las pistas de audio y subtítulos del reproductor (versiones de la consola que las mandan); vacío: no se sabe.
        public var audioTracks: [Track] = [], subtitleTracks: [Track] = []

        public struct Track: Sendable, Equatable, Identifiable {
            public var id: String, label: String, selected: Bool
            public init(id: String, label: String, selected: Bool) { self.id = id; self.label = label; self.selected = selected }
            static func parse(_ json: JSON) -> Track? {
                guard let id = json["id"].flatMap({ $0.string ?? $0.intValue.map(String.init) }) else { return nil }
                return Track(id: id, label: json["label"]?.nonEmptyString ?? json["lang"]?.nonEmptyString ?? id, selected: json["selected"]?.bool ?? false)
            }
        }

        public init(kind: String, live: Bool, metaID: String? = nil, videoID: String? = nil, title: String,
                    episodeLabel: String = "", poster: String? = nil, position: Double = 0, duration: Double = 0,
                    paused: Bool = false, channel: String? = nil, number: Int? = nil, category: String? = nil, muted: Bool = false,
                    season: Int? = nil, episode: Int? = nil) {
            self.kind = kind; self.live = live; self.metaID = metaID; self.videoID = videoID; self.title = title
            self.season = season; self.episode = episode
            self.episodeLabel = episodeLabel; self.poster = poster; self.position = position; self.duration = duration
            self.paused = paused; self.channel = channel; self.number = number; self.category = category; self.muted = muted
        }

        static func parse(_ json: JSON) -> NowPlaying? {
            guard let title = json["title"]?.string else { return nil }
            func number(_ key: String) -> Double {
                switch json[key] { case .int(let i)?: Double(i); case .double(let d)?: d; default: 0 }
            }
            var now = NowPlaying(kind: json["kind"]?.string ?? "movie", live: json["live"]?.bool ?? false,
                              metaID: json["meta_id"]?.string, videoID: json["video_id"]?.string, title: title,
                              episodeLabel: json["episode_label"]?.string ?? "", poster: json["poster"]?.string,
                              position: number("position"), duration: number("duration"), paused: json["paused"]?.bool ?? false,
                              channel: json["channel"]?.string, number: json["number"]?.intValue, category: json["category"]?.string,
                              muted: json["muted"]?.bool ?? false, season: json["season"]?.intValue, episode: json["episode"]?.intValue)
            now.logo = json["logo"]?.nonEmptyString
            now.episodeTitle = json["episode_title"]?.nonEmptyString ?? ""
            now.audioTracks = (json["tracks"]?["audio"]?.array ?? []).compactMap(Track.parse)
            now.subtitleTracks = (json["tracks"]?["subtitles"]?.array ?? []).compactMap(Track.parse)
            return now
        }
    }

    /// Algo que la TV le dejó al iPhone («Enviar al iPhone» o «Descargar en el iPhone»), a la espera de que la app actúe.
    public struct InboxItem: Sendable, Equatable, Codable, Identifiable {
        public enum Action: String, Sendable, Codable { case open, download, played }
        public var id: String
        public var kind: String
        public var metaID: String
        public var videoID: String?
        public var title: String
        public var episodeLabel: String
        /// Temporada y episodio en números (0 = especiales); nil si es película o la consola es de antes (queda `episodeLabel`).
        public var season: Int?, episode: Int?
        public var poster: String?
        public var action: Action
        public var at: Double
        /// «Seguir en el iPhone»: el segundo exacto donde iba en la TV (nil con «Enviar al iPhone»).
        public var position: Double?
        /// …y con qué lo venía viendo: la huella de la fuente (la misma en los dos: `Source.key`), el audio y los subtítulos.
        public var choice: ResumeChoice?
        /// `played` (se cerró un juego): cuánto jugaste esta vez y en total, si se cerró solo o por falta de memoria, y las capturas.
        public var played: Session?

        public struct Session: Sendable, Equatable, Codable {
            public var seconds: Double, totalSeconds: Double?
            public var crashed: Bool, lowMemory: Bool
            public var captures: Int
            /// El arte del juego en tu Orbital (su portada ancha), ya con la dirección completa.
            public var art: String?
            public init(seconds: Double, totalSeconds: Double? = nil, crashed: Bool = false, lowMemory: Bool = false, captures: Int = 0, art: String? = nil) {
                self.seconds = seconds; self.totalSeconds = totalSeconds; self.crashed = crashed; self.lowMemory = lowMemory; self.captures = captures; self.art = art
            }
        }

        public init(id: String, kind: String, metaID: String, videoID: String? = nil, title: String, episodeLabel: String = "",
                    poster: String? = nil, action: Action, at: Double = 0, season: Int? = nil, episode: Int? = nil, position: Double? = nil) {
            self.id = id; self.kind = kind; self.metaID = metaID; self.videoID = videoID; self.title = title; self.position = position
            self.season = season; self.episode = episode
            self.episodeLabel = episodeLabel; self.poster = poster; self.action = action; self.at = at
        }

        static func parse(_ json: JSON) -> InboxItem? {
            guard let id = json["id"]?.nonEmptyString, let metaID = json["meta_id"]?.nonEmptyString,
                  let raw = json["action"]?.string, let action = Action(rawValue: raw) else { return nil }
            let at: Double = { switch json["at"] { case .int(let i)?: Double(i); case .double(let d)?: d; default: 0 } }()
            return InboxItem(id: id, kind: json["kind"]?.string ?? "movie", metaID: metaID, videoID: json["video_id"]?.nonEmptyString,
                             title: json["title"]?.string ?? "", episodeLabel: json["episode_label"]?.string ?? "",
                             poster: json["poster"]?.nonEmptyString, action: action, at: at,
                             season: json["season"]?.intValue, episode: json["episode"]?.intValue,
                             position: json["position"]?.doubleValue.flatMap { $0 > 0 ? $0 : nil })
                .with(choice: choice(json))
                .with(played: action == .played ? Session(seconds: json["seconds"]?.doubleValue ?? 0, totalSeconds: json["total_seconds"]?.doubleValue,
                                                          crashed: json["crashed"]?.bool ?? false, lowMemory: json["low_memory"]?.bool ?? false,
                                                          captures: json["captures"]?.intValue ?? json["captures"]?.array?.count ?? 0,
                                                          art: "/api/art/\(uriComponent(metaID))?kind=hero") : nil)
        }

        func with(played: Session?) -> InboxItem { var copy = self; copy.played = played; return copy }
        func with(choice: ResumeChoice?) -> InboxItem { var copy = self; copy.choice = choice; return copy }

        /// La fuente y las pistas que mandó la TV con «Seguir en el iPhone» (nil si no mandó ninguna).
        static func choice(_ json: JSON) -> ResumeChoice? {
            let source = json["source"]?.nonEmptyString, audio = ResumeChoice.Track.parse(json["audio"])
            let subtitle = ResumeChoice.Track.parse(json["subtitle"])
            guard source != nil || audio != nil || subtitle != nil else { return nil }
            let videoID = json["video_id"]?.nonEmptyString ?? json["meta_id"]?.nonEmptyString ?? ""
            return ResumeChoice(videoID: videoID, source: source, audio: audio, subtitle: subtitle, sourceChosen: json["source_chosen"]?.bool)
        }

        /// «The Office T2 · E5» (o solo el título, si es una película).
        public var displayName: String { episodeLabel.isEmpty ? title : "\(title) \(episodeLabel)" }
    }

    /// Lo que contesta la consola en cada sondeo: lo que se ve ahora y lo que la TV le dejó al iPhone.
    /// El volumen de la TV (el de Windows, 0–100) y si está en silencio; con un video, el Extra (100–200; nil sin video).
    /// `extraMax`: el tope del Extra (la barra va de 0 a ahí); nil con una consola de antes.
    public struct Volume: Sendable, Equatable {
        public var level: Int, muted: Bool, extra: Int?, extraMax: Int?
        public init(level: Int, muted: Bool, extra: Int? = nil, extraMax: Int? = nil) { self.level = level; self.muted = muted; self.extra = extra; self.extraMax = extraMax }
        public var shown: Int { extra.map { $0 > 100 ? $0 : level } ?? level }
        static func parse(_ json: JSON?) -> Volume? {
            guard let level = json?["level"]?.intValue else { return nil }
            return Volume(level: max(0, min(100, level)), muted: json?["muted"]?.bool ?? false,
                          extra: json?["extra"]?.intValue.map { max(100, min(200, $0)) }, extraMax: json?["extra_max"]?.intValue)
        }
    }

    /// El juego que corre en la consola (modo acompañante). nil si no hay juego o la consola es de antes.
    public struct Game: Sendable, Equatable {
        public var id: String, title: String
        /// steam | gamecube | switch | ps2 | … | geforcenow
        public var system: String
        public var runner: String?
        public var cover: String?, hero: String?, logo: String?
        public var started: Date?
        /// Congelado al ir al Inicio de Orbital.
        public var paused: Bool
        /// Cuándo se cerraría solo por inactividad (para avisar antes).
        public var closesAt: Date?

        public init(id: String, title: String, system: String, runner: String? = nil, cover: String? = nil, hero: String? = nil, logo: String? = nil,
                    started: Date? = nil, paused: Bool = false, closesAt: Date? = nil) {
            self.id = id; self.title = title; self.system = system; self.runner = runner; self.cover = cover; self.hero = hero; self.logo = logo
            self.started = started; self.paused = paused; self.closesAt = closesAt
        }

        /// Cuándo avisar «se cierra solo en `lead`»: nil si ya no da tiempo (30 nov 2026: abrir la app con 3 minutos por delante
        /// mandaba al segundo «se cierra en 10 minutos»).
        public func closeWarning(lead: TimeInterval, now: Date = Date()) -> Date? {
            guard let closesAt else { return nil }
            let at = closesAt.addingTimeInterval(-lead)
            return at > now ? at : nil
        }

        static func parse(_ json: JSON?) -> Game? {
            guard let json, !json.isNull, let id = json["id"]?.nonEmptyString, let title = json["title"]?.nonEmptyString else { return nil }
            func date(_ key: String) -> Date? { json[key]?.doubleValue.map { Date(timeIntervalSince1970: $0) } }
            return Game(id: id, title: title, system: json["system"]?.string ?? "", runner: json["runner"]?.nonEmptyString,
                        cover: json["art"]?["cover"]?.nonEmptyString, hero: json["art"]?["hero"]?.nonEmptyString, logo: json["art"]?["logo"]?.nonEmptyString,
                        started: date("started"), paused: json["paused"]?.bool ?? false, closesAt: date("closes_at"))
        }
    }

    /// Cómo está la consola mientras juegas: batería, controles, Wi‑Fi, memoria y modo de energía.
    public struct ConsoleState: Sendable, Equatable {
        public struct Controller: Sendable, Equatable { public var kind: String, battery: String }
        public struct App: Sendable, Equatable { public var name: String, gb: Double, closable: Bool }
        public var batteryPercent: Int?, plugged: Bool, minutesLeft: Int?
        public var powerMode: String?, brightness: Int?
        public var wifiSSID: String?, wifiSignal: Int?
        public var controllers: [Controller]
        public var freeGB: Double?
        public var apps: [App]

        public init(batteryPercent: Int? = nil, plugged: Bool = false, minutesLeft: Int? = nil, powerMode: String? = nil, brightness: Int? = nil,
                    wifiSSID: String? = nil, wifiSignal: Int? = nil, controllers: [Controller] = [], freeGB: Double? = nil, apps: [App] = []) {
            self.batteryPercent = batteryPercent; self.plugged = plugged; self.minutesLeft = minutesLeft; self.powerMode = powerMode
            self.brightness = brightness; self.wifiSSID = wifiSSID; self.wifiSignal = wifiSignal; self.controllers = controllers
            self.freeGB = freeGB; self.apps = apps
        }

        static func parse(_ json: JSON?) -> ConsoleState? {
            guard let json, json.object != nil else { return nil }
            let battery = json["battery"]
            return ConsoleState(
                batteryPercent: battery?["percent"]?.intValue, plugged: battery?["plugged"]?.bool ?? false, minutesLeft: battery?["minutes_left"]?.intValue,
                powerMode: json["power_mode"]?.nonEmptyString, brightness: json["brightness"]?.intValue,
                wifiSSID: json["wifi"]?["ssid"]?.nonEmptyString, wifiSignal: json["wifi"]?["signal"]?.intValue,
                controllers: (json["controllers"]?.array ?? []).compactMap { c in c["kind"]?.string.map { Controller(kind: $0, battery: c["battery"]?.string ?? "") } },
                freeGB: json["memory"]?["free_gb"]?.doubleValue,
                apps: (json["memory"]?["apps"]?.array ?? []).compactMap { a in
                    a["name"]?.nonEmptyString.map { App(name: $0, gb: a["gb"]?.doubleValue ?? 0, closable: a["closable"]?.bool ?? false) }
                })
        }
    }

    public struct Snapshot: Sendable, Equatable {
        /// El juego que corre (modo acompañante), si la consola lo dice.
        public var game: Game?
        /// El volumen de la TV, si la consola lo dice (versiones nuevas).
        public var volume: Volume?
        public var playing: NowPlaying?
        public var inbox: [InboxItem]
        /// Hay un campo de texto con foco en la TV (el control completo enseña «Escribir»). nil: la consola no lo dice.
        public var textField: Bool?
        /// Lo que hace cada botón en la pantalla de la TV ahora (la leyenda del pie: «alt» → «Mi lista»…). Vacío: no lo dice.
        public var legend: [String: String]
        /// La sección de la TV al frente («Inicio», «Juegos», «Películas y series», «Apps»).
        public var section: String?
        /// La pantalla al frente: «search», «login», «menu», «title», «sources», «player», «live» o la sección («home»…).
        public var screen: String?, focus: Focus?
        /// `players_live`: los controles vienen en el mismo /now (`players` presente; null: la TV no los lee). nil: no los trae.
        public var players: [ConnectedPlayer]??
        /// `remote_rev`: el número de lo que la TV sabe de sí misma (sube con cada cambio) y su hora (segundos, reloj de la TV).
        public var rev: Int?, at: Double?
        /// La espera larga se colgó del lado de la TV (`{"rev", "gone": true}`): sin cambio; se vuelve a preguntar sin espera.
        public var gone = false

        public init(playing: NowPlaying?, inbox: [InboxItem], textField: Bool? = nil, legend: [String: String] = [:], section: String? = nil) {
            self.playing = playing; self.inbox = inbox; self.textField = textField; self.legend = legend; self.section = section
        }
    }

    /// Qué se ve ahora en la TV y qué le dejó la TV al iPhone, en una sola petición.
    public func snapshot() async throws -> Snapshot {
        Self.parseSnapshot(try await send("api/companion/now", method: "GET", body: nil), base: base)
    }

    static func parseSnapshot(_ json: JSON?, base: URL?) -> Snapshot {
        func absolute(_ n: NowPlaying) -> NowPlaying { OrbitalRemote.absolute(n, base: base) }
        func absolute(_ i: InboxItem) -> InboxItem { OrbitalRemote.absolute(i, base: base) }
        func absolute(_ g: Game) -> Game { OrbitalRemote.absolute(g, base: base) }
        var playing: NowPlaying?
        if let raw = json?["playing"], !raw.isNull { playing = NowPlaying.parse(raw).map(absolute) }
        var snapshot = Snapshot(playing: playing, inbox: (json?["inbox"]?.array ?? []).compactMap(InboxItem.parse).map(absolute),
                                textField: json?["ui"]?["text_field"]?.bool,
                                legend: (json?["ui"]?["legend"]?.object ?? [:]).compactMapValues { $0.nonEmptyString },
                                section: json?["ui"]?["section"]?.nonEmptyString)
        snapshot.screen = json?["ui"]?["screen"]?.nonEmptyString; snapshot.focus = Focus.parse(json?["ui"]?["focus"], base: base)
        snapshot.volume = Volume.parse(json?["ui"]?["volume"] ?? json?["volume"])
        snapshot.game = Game.parse(json?["game"]).map(absolute)
        if let raw = json?["players"] { snapshot.players = .some(raw.isNull ? nil : Self.players(raw)) }
        snapshot.rev = json?["rev"]?.intValue; snapshot.at = json?["at"]?.doubleValue; snapshot.gone = json?["gone"]?.bool == true
        return snapshot
    }

    /// Cómo está la consola (modo acompañante). nil: la consola es de antes.
    public func console() async throws -> ConsoleState? {
        do { return ConsoleState.parse(try await send("api/companion/console", method: "GET", body: nil)) }
        catch Failure.refused { return nil }
    }

    /// Volver al juego, ir al Inicio de Orbital (lo congela) o cerrarlo. Devuelve el juego como quedó.
    @discardableResult
    public func game(action: String) async throws -> Game? {
        let json = try await send("api/companion/game", method: "POST", body: JSON.object(["action": .string(action)]).serialized())
        return Game.parse(json?["game"] ?? json).map(absolute)
    }

    /// El modo de energía (efficiency · balanced · performance) o cerrar una app que gasta memoria (nunca el juego).
    public func console(powerMode: String? = nil, closeApp: String? = nil) async throws {
        var body: [String: JSON] = [:]
        if let powerMode { body["power_mode"] = .string(powerMode) }
        if let closeApp { body["close_app"] = .string(closeApp) }
        _ = try await send("api/companion/console", method: "POST", body: JSON.object(body).serialized())
    }

    private func absolute(_ game: Game) -> Game { Self.absolute(game, base: base) }
    static func absolute(_ game: Game, base: URL?) -> Game {
        var g = game
        func fix(_ s: String?) -> String? {
            guard let s, s.hasPrefix("/"), let base else { return s }
            return URL(string: s, relativeTo: base)?.absoluteString ?? s
        }
        g.cover = fix(g.cover); g.hero = fix(g.hero); g.logo = fix(g.logo)
        return g
    }

    /// Qué se ve ahora en la TV (para la tarjeta del iPhone). nil si no hay nada abierto.
    public func now() async throws -> NowPlaying? {
        try await snapshot().playing
    }

    /// El iPhone ya actuó sobre esos pendientes: la consola los quita de la bandeja.
    public func ack(ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        _ = try await send("api/companion/inbox/ack", method: "POST", body: JSON.object(["ids": .array(ids.map { .string($0) })]).serialized())
    }

    /// Las acciones del mando de la TV (como `input.js`): el control completo del iPhone las manda como si fueran del mando.
    public enum InputAction: String, Sendable, CaseIterable {
        case up, down, left, right, select, back, home, menu, search, options, pageleft, pageright
        /// X del mando; LB y RB (cambiar de sección); F5 (recargar).
        case alt, prevsection, nextsection, refresh
    }

    /// Una tecla del mando, a la interfaz de la TV.
    public func input(_ action: InputAction) async throws {
        _ = try await send("api/companion/input", method: "POST", body: JSON.object(["action": .string(action.rawValue)]).serialized(), timeout: 5)
    }

    /// Texto al campo con foco de la TV (buscar); con `submit`, además lo envía.
    /// `replace`: el texto reemplaza el campo entero (consolas nuevas); sin él, se agrega letra por letra.
    public func type(_ text: String, submit: Bool, replace: Bool = false) async throws {
        var body: [String: JSON] = ["text": .string(text), "submit": .bool(submit)]
        if replace { body["replace"] = .bool(true) }
        _ = try await send("api/companion/text", method: "POST", body: JSON.object(body).serialized(), timeout: 8)
    }

    /// Un botón de la tarjeta: `toggle · pause · play · skip (con delta en segundos) · next · previous · stop · mute`.
    /// Devuelve lo que quedó viendo (nil si se detuvo).
    @discardableResult
    public func control(action: String, delta: Double? = nil, track: String? = nil) async throws -> NowPlaying? {
        var body: [String: JSON] = ["action": .string(action)]
        if let delta { body["delta"] = .double(delta) }
        if let track { body["track"] = .string(track) }
        let json = try await send("api/companion/player", method: "POST", body: JSON.object(body).serialized())
        guard let playing = json?["playing"], !playing.isNull else { return nil }
        return NowPlaying.parse(playing).map(absolute)
    }

    /// Una imagen que la consola sirve ella misma («/api/img?…») se pide a su dirección.
    private func absolute(_ item: InboxItem) -> InboxItem { Self.absolute(item, base: base) }
    static func absolute(_ item: InboxItem, base: URL?) -> InboxItem {
        guard var session = item.played, let art = session.art, art.hasPrefix("/"), let base else { return item }
        session.art = URL(string: art, relativeTo: base)?.absoluteString
        return item.with(played: session)
    }

    private func absolute(_ now: NowPlaying) -> NowPlaying { Self.absolute(now, base: base) }
    static func absolute(_ now: NowPlaying, base: URL?) -> NowPlaying {
        var n = now
        func fix(_ s: String?) -> String? {
            guard let s, s.hasPrefix("/"), let base else { return s }
            return URL(string: s, relativeTo: base)?.absoluteString ?? s
        }
        n.poster = fix(n.poster); n.logo = fix(n.logo)
        return n
    }

    /// La petición a `path` con el token y el aparato (sin mandarla).
    func request(_ path: String, method: String, query: [URLQueryItem] = [], body: Data?, timeout: TimeInterval) throws -> HTTPRequest {
        guard let base, isConfigured else { throw Failure.notConfigured }
        // F1: lo que la TV no anuncia no se pide (y no se adivina por un 404).
        if let capability = TVContract.capability(for: path), !supports(capability) {
            throw Self.padPaths.contains(path) ? Failure.outdated : Failure.refused(contract.missingLine)
        }
        // K1: con llave, la llave (y la TV ignora `X-Orbital-Device-Id`, así que ya no va); sin ella, el token del túnel.
        var headers = ["Authorization": "Bearer \(hasDeviceKey ? deviceKey : token)"]
        if let device { headers.merge(device.headers) { mine, _ in mine } }
        if hasDeviceKey { headers["X-Orbital-Device-Id"] = nil }
        if body != nil { headers["Content-Type"] = "application/json" }
        var components = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw Failure.unreachable }
        return HTTPRequest(url: url, method: method, headers: headers, body: body, timeout: timeout)
    }

    func send(_ path: String, method: String, query: [URLQueryItem] = [], body: Data?, timeout: TimeInterval = 12) async throws -> JSON? {
        let request = try request(path, method: method, query: query, body: body, timeout: timeout)
        let response: HTTPResponse
        do { response = try await http.send(request) }
        catch { if Task.isCancelled { throw CancellationError() }; throw Failure.unreachable }   // cancelar no es «la consola no contesta»
        switch response.status {
        case 200..<300: return JSON.parse(response.data)
        case 403 where method == "DELETE" && path.hasPrefix("api/devices/"): throw Failure.refused(Self.removeOthersLine)   // CX5
        case 401, 403: throw authFailure(response)
        case 429: throw Failure.refused(Self.waitLine)
        case 404 where Self.padPaths.contains(path):
            throw Failure.outdated
        case 404:
            // Solo es «versión anterior» si la ruta no existe (FastAPI dice «Not Found»): eso nunca se muestra crudo. La consola
            // también contesta 404 cuando en ese momento no halló de dónde verlo: ese motivo se dice tal cual.
            if let detail = JSON.parse(response.data)?["detail"]?.string, detail != "Not Found" { throw Failure.refused(detail) }
            throw Failure.refused(contract.missingLine)
        default:
            let detail = JSON.parse(response.data)?["detail"]?.string
            throw Failure.refused(detail ?? "Tu Orbital contestó con un error (\(response.status)).")
        }
    }
}
