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
                               logo: g["logo"]?.bool == true ? art(id, "logo") : nil)
        }
    }
}
