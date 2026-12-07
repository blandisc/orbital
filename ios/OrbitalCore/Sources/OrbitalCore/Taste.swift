import Foundation

/// Lo que dijiste en la guía (H1, Fernando, 3 nov 2026): los títulos que te gustan y tus plataformas. Son gustos, no vistos:
/// nunca van a tu historial de Trakt. Sirven mientras Trakt no sabe nada de ti: «Porque viste» los usa como semillas y
/// «Nuevo en tus plataformas» solo enseña las tuyas.
public enum Taste {
    public struct Like: Codable, Sendable, Equatable, Hashable {
        public var kind: String, imdb: String, title: String, year: Int?
        public init(kind: String, imdb: String, title: String, year: Int?) { self.kind = kind; self.imdb = imdb; self.title = title; self.year = year }
    }

    static let likesKey = "taste-likes"
    static let platformsKey = "taste-platforms"

    public static func likes(_ kv: KeyValueStore) -> [Like] {
        kv.data(likesKey).flatMap { try? JSONDecoder().decode([Like].self, from: $0) } ?? []
    }

    public static func setLikes(_ likes: [Like], _ kv: KeyValueStore) {
        kv.set(likesKey, data: likes.isEmpty ? nil : try? JSONEncoder().encode(likes))
    }

    /// Las marcas de tus plataformas («netflix», «disney»…). Vacío: no dijiste, se enseñan todas las de tu país.
    public static func platforms(_ kv: KeyValueStore) -> [String] {
        kv.data(platformsKey).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
    }

    public static func setPlatforms(_ brands: [String], _ kv: KeyValueStore) {
        kv.set(platformsKey, data: brands.isEmpty ? nil : try? JSONEncoder().encode(brands))
    }

    /// FR-5 A · las que se pueden marcar en Ajustes › Cuentas › Tus plataformas, en el orden de la TV (`PLATFORM_CHOICES`):
    /// marca, nombre y logo de JustWatch (los mismos que manda `/api/foryou/platforms`). Sin TV, de aquí.
    public static let platformChoices: [OrbitalRemote.Platforms.Choice] = [
        ("netflix", "Netflix", "/icon/207360008/s100/netflix.png"), ("disney", "Disney+", "/icon/313118777/s100/disneyplus.png"),
        ("hbo", "HBO Max", "/icon/332884837/s100/max.png"), ("prime", "Prime Video", "/icon/322992749/s100/amazonprimevideo.png"),
        ("appletv", "Apple TV+", "/icon/338367329/s100/appletvplus.png"), ("paramount", "Paramount+", "/icon/242706661/s100/paramountplus.png"),
        ("crunchyroll", "Crunchyroll", "/icon/324213205/s100/crunchyroll.png"),
    ].map { c in .init(brand: c.0, name: c.1, logo: Charts.justWatchImages + c.2, fresh: Tmdb.platforms.contains { $0.brand == c.0 }) }

    /// Tus gustos como semillas de «Porque viste» (cuando Trakt aún no tiene historial).
    public static func seeds(_ kv: KeyValueStore) -> [TraktEntry] {
        likes(kv).map { TraktEntry(kind: $0.kind, imdb: $0.imdb, title: $0.title, year: $0.year, runtime: nil, episodes: nil, overview: "", traktID: nil, next: nil) }
    }
}
