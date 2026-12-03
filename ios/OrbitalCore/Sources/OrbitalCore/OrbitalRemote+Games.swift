import Foundation

/// Tus juegos de emulador en la TV para la pestaña «Juegos» del iPhone (IJ1-A, UX1-B): `/api/companion/games`, con la llave del
/// aparato. El arte es el mismo de la tele (`/api/art/<id>?kind=…`), ya con la dirección de tu Orbital.
extension OrbitalRemote {
    /// Codable: el iPhone guarda los que llevas contigo para verlos y bajarlos de tu OneDrive con la TV apagada (fase 8).
    public struct LibraryGame: Sendable, Equatable, Codable {
        public var id: String, title: String, system: String
        public var lastPlayed: Date?
        public var playtimeSeconds: Double
        public var favorite: Bool
        public var cover: URL?, hero: URL?, logo: URL?
        /// NB4: lo que pesa en la TV (bytes) y si hay archivo que el iPhone pueda bajar. Solo los que tienen app aquí.
        public var bytes: Int64 = 0
        public var file = false
        /// Fase 1: la app del iPhone que lo abre (por su consola o por ser conocido), lo que necesita para abrir directo en
        /// el juego (id del disco o Title ID) y, si no se puede bajar, por qué: «preparar», «demasiados» o «mac».
        public var engine: String?
        public var launch: String?
        public var problem: String?
        /// Fase 8, «Llevar conmigo»: nil si no lo llevas; si sí, cómo va su copia en tu OneDrive.
        public var cloud: Cloud? = nil
        /// Fase 8: la TV tiene permiso de guardar copias en tu OneDrive (si no, «Llevar conmigo» no se ofrece aquí).
        public var cloudOk: Bool? = nil
        /// Fase 7 (Switch): la actualización que viaja con el juego (su archivo) y cuántos extras; nil si no lleva.
        public var update: String? = nil
        public var extras: Int? = nil
        /// La ficha, la misma de la TV (`LibraryItem.extra`): de qué trata, año, géneros, estudio y jugadores. Una TV de antes
        /// no los manda.
        public var about: String? = nil
        public var year: Int? = nil
        public var genres: [String] = []
        public var developer: String? = nil
        public var players: String? = nil
        /// La partida de este juego en la TV (`/api/saves/<partida>`): todo GB, GBC, GBA y DS la trae (el .sav que mGBA deja
        /// junto al ROM). Una TV de antes no la manda: entonces, la tabla de los conocidos.
        public var partida: String? = nil
    }

    /// Cómo va la copia de un juego en tu OneDrive: «en cola», «subiendo» (con cuánto), «listo», «preparando» o
    /// «problema» (con qué hacer, `how`).
    public struct Cloud: Sendable, Equatable, Codable {
        public var state: String
        public var done: Int64 = 0, total: Int64 = 0
        public var how: String = ""
        public init(state: String, done: Int64 = 0, total: Int64 = 0, how: String = "") {
            self.state = state; self.done = done; self.total = total; self.how = how
        }
        public var ready: Bool { state == "listo" }
        public var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }

        static func parse(_ json: JSON?) -> Cloud? {
            guard let json, json["carry"]?.bool == true else { return nil }
            return Cloud(state: json["state"]?.string ?? "en cola", done: Int64(json["done"]?.doubleValue ?? 0),
                         total: Int64(json["total"]?.doubleValue ?? 0), how: json["how"]?.string ?? "")
        }
    }

    /// NB4 paso 1: lo que hay que bajar de un juego. `version` cambia si en la TV se agrega, quita o reescribe un archivo.
    public struct GameFiles: Sendable, Equatable {
        public struct File: Sendable, Equatable {
            public var path: String, bytes: Int64
            /// El sha256 del archivo (la TV lo calcula una vez): la huella no cambia si solo cambió la fecha.
            public var sha256: String? = nil
            /// Fase 8: su id en tu OneDrive, si el juego ya está completo ahí en esta versión.
            public var onedrive: String? = nil
        }
        /// Fase 4: los archivos chicos de un juego con muchos viajan juntos en un paquete (`files`: las rutas que trae;
        /// cada una sigue en `GameFiles.files` con su sha256).
        public struct Pack: Sendable, Equatable {
            public var path: String, bytes: Int64, sha256: String?, onedrive: String?, files: [String]
        }
        public var id: String, phone: String?, bytes: Int64, version: String
        public var files: [File]
        /// Fase 8: el juego entero está en tu OneDrive en esta versión (se puede bajar de ahí).
        public var cloud = false
        public var packs: [Pack] = []
    }

    /// nil: tu Orbital es de antes (no tiene la lista). La ficha de cada juego llega en tu idioma de fichas
    /// (`metadataLanguage`, `?lang=`); una TV de antes no lo conoce y la manda en el suyo.
    public func games() async throws -> [LibraryGame]? {
        let query = metadataLanguage.map { [URLQueryItem(name: "lang", value: String($0.prefix(2)).lowercased())] } ?? []
        do { return Self.parseGames(try await send("api/companion/games", method: "GET", query: query, body: nil), base: base) }
        catch Failure.refused { return nil }
    }

    /// El ancho en píxeles con que se pide cada arte de un juego: el fondo, a lo más que da la TV (1920; el Duo abierto a
    /// lo ancho pide eso y más, y Fernando lo veía borroso); la portada, también para cuando hace de fondo (la ficha y el
    /// telón sin fondo ancho, hasta ~420 pt × 3).
    static let artWidth = ["cover": 1000, "hero": 1920]

    static func parseGames(_ json: JSON?, base: URL?) -> [LibraryGame] {
        func art(_ id: String, _ kind: String) -> URL? {
            guard let base, let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#")))
            else { return nil }
            // La portada y el fondo, al tamaño que se ven (la TV guarda la reducción): el original de un fondo pesa megas y
            // por Tailscale tardaba en salir (1 dic 2026). El logo va entero: es chico y lleva transparencia.
            let width = artWidth[kind].map { "&w=\($0)" } ?? ""
            return URL(string: "/api/art/\(encoded)?kind=\(kind)\(width)", relativeTo: base)?.absoluteURL
        }
        return (json?["games"]?.array ?? []).compactMap { g in
            guard let id = g["id"]?.nonEmptyString, let title = g["title"]?.nonEmptyString else { return nil }
            return LibraryGame(id: id, title: title, system: g["system"]?.string ?? "",
                               lastPlayed: g["last_played"]?.doubleValue.map { Date(timeIntervalSince1970: $0) },
                               playtimeSeconds: g["playtime"]?.doubleValue ?? 0, favorite: g["favorite"]?.bool ?? false,
                               cover: art(id, "cover"), hero: g["hero"]?.bool == true ? art(id, "hero") : nil,
                               logo: g["logo"]?.bool == true ? art(id, "logo") : nil,
                               bytes: Int64(g["size"]?.doubleValue ?? 0), file: g["file"]?.bool ?? false,
                               engine: g["engine"]?.nonEmptyString, launch: g["launch"]?.nonEmptyString,
                               problem: g["problem"]?.nonEmptyString, cloud: Cloud.parse(g["cloud"]), cloudOk: g["cloud_ok"]?.bool,
                               update: g["update"]?.nonEmptyString, extras: g["dlc"]?.doubleValue.map(Int.init).flatMap { $0 > 0 ? $0 : nil },
                               about: g["description"]?.nonEmptyString, year: g["year"]?.string.flatMap { Int($0.prefix(4)) } ?? g["year"]?.doubleValue.map(Int.init),
                               genres: (g["genres"]?.array ?? []).compactMap(\.nonEmptyString), developer: g["developer"]?.nonEmptyString,
                               players: g["players"]?.string ?? g["players"]?.doubleValue.map { String(Int($0)) },
                               partida: g["partida"]?.nonEmptyString)
        }
    }

    /// nil: tu Orbital es de antes o ese juego no tiene archivo que bajar.
    public func gameFiles(id: String) async throws -> GameFiles? {
        let query = [URLQueryItem(name: "id", value: id), URLQueryItem(name: "packs", value: "1")]
        do { return Self.parseGameFiles(try await send("api/companion/games/files", method: "GET", query: query, body: nil)) }
        catch Failure.refused { return nil }
    }

    static func parseGameFiles(_ json: JSON?) -> GameFiles? {
        guard let json, let id = json["id"]?.nonEmptyString, let version = json["version"]?.nonEmptyString else { return nil }
        let files = (json["files"]?.array ?? []).compactMap { f -> GameFiles.File? in
            guard let path = f["path"]?.nonEmptyString else { return nil }
            return GameFiles.File(path: path, bytes: Int64(f["size"]?.doubleValue ?? 0), sha256: f["sha256"]?.nonEmptyString,
                                  onedrive: f["onedrive"]?.nonEmptyString)
        }
        guard !files.isEmpty else { return nil }
        let packs = (json["packs"]?.array ?? []).compactMap { p -> GameFiles.Pack? in
            guard let path = p["path"]?.nonEmptyString else { return nil }
            return GameFiles.Pack(path: path, bytes: Int64(p["size"]?.doubleValue ?? 0), sha256: p["sha256"]?.nonEmptyString,
                                  onedrive: p["onedrive"]?.nonEmptyString, files: (p["files"]?.array ?? []).compactMap(\.nonEmptyString))
        }
        // En tu OneDrive: cada paquete y cada archivo que va solo con su id (lo que va en un paquete no lo trae).
        let packed = Set(packs.flatMap(\.files))
        let whole = files.filter { !packed.contains($0.path) }.allSatisfy { $0.onedrive != nil } && packs.allSatisfy { $0.onedrive != nil }
        return GameFiles(id: id, phone: json["phone"]?.nonEmptyString, bytes: Int64(json["size"]?.doubleValue ?? 0),
                         version: version, files: files, cloud: json["cloud"]?.bool == true && whole, packs: packs)
    }

    /// Fase 8, «Llevar conmigo»: la TV sube el juego a tu OneDrive (o lo quita de ahí). Devuelve cómo va (nil: ya no lo
    /// llevas). nil también si tu Orbital es de antes.
    public func carryGame(id: String, carry: Bool) async throws -> Cloud? {
        let body = JSON.object(["id": .string(id), "carry": .bool(carry)]).serialized()
        do { return Cloud.parse(try await send("api/companion/games/carry", method: "POST", body: body)) }
        catch Failure.refused { return nil }
    }

    /// Fase 8: un enlace temporal de Microsoft (~1 h) para bajar un archivo del juego de tu OneDrive. La TV lo pide con su
    /// sesión; con la TV apagada, el iPhone lo pide con la suya (`OneDrive.streamURL`).
    public func gameCloudURL(id: String, path: String) async throws -> URL? {
        let json = try await send("api/companion/games/cloud-url", method: "GET",
                                  query: [URLQueryItem(name: "id", value: id), URLQueryItem(name: "path", value: path)], body: nil)
        return json?["url"]?.nonEmptyString.flatMap(URL.init(string:))
    }

    /// La dirección de un archivo del juego (se pide por partes con Range y la llave del aparato).
    public static func gameFileURL(base: URL, id: String, path: String) -> URL? {
        var parts = URLComponents(url: base.appendingPathComponent("api/companion/games/file"), resolvingAgainstBaseURL: false)
        parts?.queryItems = [URLQueryItem(name: "id", value: id), URLQueryItem(name: "path", value: path)]
        return parts?.url
    }
}
