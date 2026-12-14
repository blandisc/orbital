import Foundation

extension Tmdb {
    /// El fondo de TMDB de un título de IMDb («/abc.jpg»), para el «Mejor resultado» de Buscar: el de metahub tardaba 1.4 s
    /// en el más chico y el de TMDB llega en una décima (Fer, 13 dic 2026: «mejorar el tiempo de carga de los pósters en
    /// búsqueda muchísimo»). nil: TMDB no lo tiene.
    public func backdropPath(imdb: String, kind: String) async throws -> String? {
        guard imdb.range(of: #"^tt[0-9]{1,12}$"#, options: .regularExpression) != nil else { return nil }
        let data = try await get("/find/\(imdb)", [("external_source", "imdb_id")])
        let preferred = data[kind == "movie" ? "movie_results" : "tv_results"]?.array ?? []
        let rows = preferred + (data["movie_results"]?.array ?? []) + (data["tv_results"]?.array ?? [])
        return rows.lazy.compactMap { $0["backdrop_path"]?.string }.first { $0.hasPrefix("/") }
    }
}
