import Foundation

/// Tus juegos de emulador en la TV para la pestaña «Juegos» del iPhone (IJ1-A, UX1-B): `/api/companion/games`, con la llave del
/// aparato. El arte es el mismo de la tele (`/api/art/<id>?kind=…`), ya con la dirección de tu Orbital.
extension OrbitalRemote {
    public struct LibraryGame: Sendable, Equatable {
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
    }

    /// NB4 paso 1: lo que hay que bajar de un juego. `version` cambia si en la TV se agrega, quita o reescribe un archivo.
    public struct GameFiles: Sendable, Equatable {
        public struct File: Sendable, Equatable {
            public var path: String, bytes: Int64
            /// El sha256 del archivo (la TV lo calcula una vez): la huella no cambia si solo cambió la fecha.
            public var sha256: String? = nil
        }
        public var id: String, phone: String?, bytes: Int64, version: String
        public var files: [File]
    }

    /// nil: tu Orbital es de antes (no tiene la lista).
    public func games() async throws -> [LibraryGame]? {
        do { return Self.parseGames(try await send("api/companion/games", method: "GET", body: nil), base: base) }
        catch Failure.refused { return nil }
    }

    static func parseGames(_ json: JSON?, base: URL?) -> [LibraryGame] {
        func art(_ id: String, _ kind: String) -> URL? {
            guard let base, let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#")))
            else { return nil }
            return URL(string: "/api/art/\(encoded)?kind=\(kind)", relativeTo: base)?.absoluteURL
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
                               problem: g["problem"]?.nonEmptyString)
        }
    }

    /// nil: tu Orbital es de antes o ese juego no tiene archivo que bajar.
    public func gameFiles(id: String) async throws -> GameFiles? {
        do { return Self.parseGameFiles(try await send("api/companion/games/files", method: "GET", query: [URLQueryItem(name: "id", value: id)], body: nil)) }
        catch Failure.refused { return nil }
    }

    static func parseGameFiles(_ json: JSON?) -> GameFiles? {
        guard let json, let id = json["id"]?.nonEmptyString, let version = json["version"]?.nonEmptyString else { return nil }
        let files = (json["files"]?.array ?? []).compactMap { f -> GameFiles.File? in
            guard let path = f["path"]?.nonEmptyString else { return nil }
            return GameFiles.File(path: path, bytes: Int64(f["size"]?.doubleValue ?? 0), sha256: f["sha256"]?.nonEmptyString)
        }
        guard !files.isEmpty else { return nil }
        return GameFiles(id: id, phone: json["phone"]?.nonEmptyString, bytes: Int64(json["size"]?.doubleValue ?? 0),
                         version: version, files: files)
    }

    /// La dirección de un archivo del juego (se pide por partes con Range y la llave del aparato).
    public static func gameFileURL(base: URL, id: String, path: String) -> URL? {
        var parts = URLComponents(url: base.appendingPathComponent("api/companion/games/file"), resolvingAgainstBaseURL: false)
        parts?.queryItems = [URLQueryItem(name: "id", value: id), URLQueryItem(name: "path", value: path)]
        return parts?.url
    }
}
