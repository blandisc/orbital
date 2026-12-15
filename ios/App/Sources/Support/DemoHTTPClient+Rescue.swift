import Foundation
import OrbitalCore

extension DemoHTTPClient {
    /// Cuándo arrancó la demo (para `-demo-rescue-down`).
    private static let started = Date()

    /// `-demo-rescue-down` (con `-demo-tmdb`): los primeros segundos TMDB falla con lo que no da cero, y la salida de «Nada
    /// con esos filtros» no llega; al abrir otra vez los resultados se vuelve a pedir (revisión 4 del 14 dic 2026).
    static func rescueDown(_ url: URL) -> HTTPResponse? {
        guard url.host == "api.themoviedb.org", Demo.tmdb, Demo.has("-demo-rescue-down"), url.path.contains("/discover/"),
              url.query?.contains("vote_average.gte=9.9") != true, Date().timeIntervalSince(started) < 6 else { return nil }
        return HTTPResponse(status: 500, data: Data())
    }
}
