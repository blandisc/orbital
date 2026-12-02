import Foundation
import OrbitalCore
import OrbitalAddons

/// De dónde es cada título (idioma original y país), una vez por título: el audio de las versiones que no lo dicen.
actor OriginBook {
    private let tmdb: @Sendable () -> Tmdb
    private let cinemeta: Cinemeta
    private var known: [String: TitleOrigin] = [:]
    init(tmdb: @escaping @Sendable () -> Tmdb, cinemeta: Cinemeta) { self.tmdb = tmdb; self.cinemeta = cinemeta }

    func origin(kind: String, metaID: String) async -> TitleOrigin? {
        if let hit = known[metaID] { return hit }
        guard metaID.hasPrefix("tt") else { return await foreign(kind: kind, metaID: metaID) }
        let client = tmdb()
        async let facts = client.configured ? (try? await client.original(imdb: metaID, kind: kind)) : nil
        async let meta = try? await cinemeta.meta(kind: kind, id: metaID)
        let info = await meta
        // El año solo en películas (una serie dura años: sus episodios no dicen el del estreno).
        let year = kind == "movie" ? (info?["year"]?.string ?? info?["releaseInfo"]?.string).flatMap { Int($0.prefix(4)) } : nil
        // Los nombres de TMDB y el de Cinemeta: una versión que no dice ninguno puede ser otro título (como la TV).
        let tmdb = await facts
        var titles = tmdb?.titles ?? []
        if let name = info?["name"]?.nonEmptyString, !titles.contains(name) { titles.append(name) }
        let found = TitleOrigin(language: tmdb?.language, country: info?["country"]?.nonEmptyString, year: year, titles: titles,
                                seriesYears: kind == "series" ? Streams.seriesYears(info?["releaseInfo"]?.string ?? info?["year"]?.string) : nil)
        if found.language != nil || found.country != nil { known[metaID] = found }
        return found
    }

    /// Un id que no es de IMDb (`kitsu:…`, `tmdb:…`): su ficha (del complemento que la da) dice su IMDb, y de ahí lo mismo
    /// que un título de IMDb. Kitsu es solo anime: sin nada mejor, japonés. Antes no había origen y lo que no dice su idioma
    /// salía «Inglés (se supone)» (análisis de fondo con la TV, 3 nov: «Cowboy Bebop» por Kitsu).
    private func foreign(kind: String, metaID: String) async -> TitleOrigin? {
        let info = try? await cinemeta.meta(kind: kind, id: metaID)
        var found = TitleOrigin()
        if let imdb = info?["imdb_id"]?.nonEmptyString, imdb.hasPrefix("tt"), let mapped = await origin(kind: kind, metaID: imdb) { found = mapped }
        if found.language == nil, metaID.hasPrefix("kitsu:") { found.language = "ja" }
        for name in [info?["name"]?.nonEmptyString].compactMap({ $0 }) + (info?["aliases"]?.array ?? []).compactMap(\.nonEmptyString) where !found.titles.contains(name) {
            found.titles.append(name)
        }
        if found.language != nil || found.country != nil { known[metaID] = found }
        return found.language == nil && found.country == nil && found.titles.isEmpty ? nil : found
    }
}
