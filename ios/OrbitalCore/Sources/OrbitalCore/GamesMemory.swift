import Foundation

/// Lo último que la TV dijo de tus juegos, guardado en el iPhone (Fernando, 4 dic 2026: «no carga la metadata ni de juegos ya
/// descargados: sin arte ni datos»). Antes solo se guardaban los que llevas en tu OneDrive: sin la TV (fuera de casa, apagada o
/// sin responder) la pestaña salía sin catálogo, y un juego ya bajado perdía su ficha y su arte. Ahora cada respuesta buena de
/// la TV se guarda entera (nombre, año, sinopsis, géneros, estudio, jugadores y las direcciones del arte) y, de los juegos que
/// ya están en el iPhone (o bajando), también el arte mismo en archivos: la portada, el fondo y el logo se ven sin la TV y aunque
/// cambie la dirección con que se llega a ella.
public struct GamesMemory: Sendable {
    public let folder: URL
    public init(folder: URL) { self.folder = folder }

    var index: URL { folder.appendingPathComponent("catalogo.json") }

    /// Guarda lo que la TV acaba de decir (la lista entera: la caja de los que viven allá también, para saber cómo se llaman).
    public func save(_ games: [OrbitalRemote.LibraryGame]) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(games).write(to: index, options: .atomic)
    }

    public func saved() -> [OrbitalRemote.LibraryGame]? {
        (try? Data(contentsOf: index)).flatMap { try? JSONDecoder().decode([OrbitalRemote.LibraryGame].self, from: $0) }
    }

    /// El archivo donde queda un arte de un juego (`cover`, `hero` o `logo`).
    public func artFile(id: String, kind: String) -> URL {
        let safe = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "juego"
        return folder.appendingPathComponent("arte", isDirectory: true).appendingPathComponent("\(safe)-\(kind)")
    }

    /// Los que ya están en el iPhone no dependen de la TV para su arte: si el archivo está guardado, se usa ese.
    public func offline(_ game: OrbitalRemote.LibraryGame) -> OrbitalRemote.LibraryGame {
        var game = game
        func local(_ url: URL?, _ kind: String) -> URL? {
            guard url != nil else { return nil }
            let file = artFile(id: game.id, kind: kind)
            return FileManager.default.fileExists(atPath: file.path) ? file : url
        }
        game.cover = local(game.cover, "cover"); game.hero = local(game.hero, "hero"); game.logo = local(game.logo, "logo")
        return game
    }

    /// La ficha que la TV no mandó esta vez (la está volviendo a buscar, o es una TV de antes) se queda con la que ya se sabía,
    /// en vez de dejar al juego sin datos.
    public func filled(_ games: [OrbitalRemote.LibraryGame]) -> [OrbitalRemote.LibraryGame] {
        guard let old = saved() else { return games }
        let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return games.map { game in
            guard let was = before[game.id] else { return game }
            var game = game
            if game.about == nil { game.about = was.about }
            if game.year == nil { game.year = was.year }
            if game.genres.isEmpty { game.genres = was.genres }
            if game.developer == nil { game.developer = was.developer }
            if game.players == nil { game.players = was.players }
            return game
        }
    }

    /// Qué arte de cada juego hay que tener en archivo: `(id, tipo, dirección)` de los que se piden.
    public static func artToKeep(_ games: [OrbitalRemote.LibraryGame], ids: Set<String>) -> [(id: String, kind: String, url: URL)] {
        games.filter { ids.contains($0.id) }.flatMap { game in
            [("cover", game.cover), ("hero", game.hero), ("logo", game.logo)].compactMap { kind, url in url.map { (game.id, kind, $0) } }
        }
    }
}
