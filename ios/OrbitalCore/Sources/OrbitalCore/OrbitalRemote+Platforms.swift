import Foundation

/// FR-5 A · Tus plataformas, las mismas de la TV (Ajustes › Cuentas › Tus plataformas): GET y PUT `/api/foryou/platforms`
/// (capacidad «platforms»). Con TV, la TV manda; sin TV, `Taste.platforms`.
extension OrbitalRemote {
    public struct Platforms: Sendable, Equatable {
        public struct Choice: Sendable, Equatable, Hashable {
            public var brand: String, name: String, logo: String?, fresh: Bool
            public init(brand: String, name: String, logo: String?, fresh: Bool) {
                self.brand = brand; self.name = name; self.logo = logo; self.fresh = fresh
            }
        }
        /// Las tuyas («netflix»…), en el orden de `choices`; vacía, ninguna.
        public var platforms: [String]
        public var choices: [Choice]
        /// De cuáles sale «Nuevo en tus plataformas».
        public var fresh: [String]

        static func parse(_ json: JSON?) -> Platforms? {
            guard let json, let choices = json["choices"]?.array else { return nil }
            return Platforms(platforms: (json["platforms"]?.array ?? []).compactMap(\.nonEmptyString),
                             choices: choices.compactMap { c in
                                 c["brand"]?.nonEmptyString.map {
                                     Choice(brand: $0, name: c["name"]?.string ?? $0, logo: c["logo"]?.nonEmptyString, fresh: c["fresh"]?.bool ?? false)
                                 }
                             },
                             fresh: (json["fresh"]?.array ?? []).compactMap(\.nonEmptyString))
        }
    }

    public func foryouPlatforms() async throws -> Platforms? {
        Platforms.parse(try await send("api/foryou/platforms", method: "GET", body: nil))
    }

    /// Guarda las tuyas en la TV (vacía: ninguna). Una marca que la TV no conoce: 422.
    public func setForyouPlatforms(_ brands: [String]) async throws -> Platforms? {
        let body = JSON.object(["platforms": .array(brands.map { .string($0) })]).serialized()
        return Platforms.parse(try await send("api/foryou/platforms", method: "PUT", body: body))
    }
}
