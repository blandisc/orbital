import Foundation

/// Quién eres en Trakt.
extension Trakt {
    public func username() async throws -> String { try await account().name }

    /// Tu nombre visible y quién eres de verdad (`ids.slug` o `username`, que no cambian): el nombre visible se puede cambiar en
    /// trakt.tv y no es otra cuenta (30 nov 2026: cambiarlo borraba tu biblioteca y lo pendiente por mandar).
    public func account() async throws -> (name: String, id: String) {
        let user = try await get("/users/settings")?["user"]
        let id = user?["ids"]?["slug"]?.nonEmptyString ?? user?["username"]?.nonEmptyString ?? ""
        return (user?["name"]?.nonEmptyString ?? user?["username"]?.nonEmptyString ?? "", id)
    }
}
