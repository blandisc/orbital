@testable import OrbitalCore
import XCTest

/// Un juego ya bajado conserva su ficha y su arte sin la TV (Fernando, 4 dic 2026: «no carga la metadata ni de juegos ya
/// descargados: sin arte ni datos»). Antes, sin la TV la pestaña salía sin catálogo.
final class GamesMemoryTests: XCTestCase {
    private func memory() -> GamesMemory {
        GamesMemory(folder: FileManager.default.temporaryDirectory.appendingPathComponent("juegos-\(UUID().uuidString)"))
    }

    private func game(_ id: String, about: String? = nil) -> OrbitalRemote.LibraryGame {
        var g = OrbitalRemote.LibraryGame(id: id, title: id, system: "xbox", lastPlayed: nil, playtimeSeconds: 0, favorite: false,
                                          cover: URL(string: "https://tv.example/api/art/\(id)?kind=cover"),
                                          hero: nil, logo: URL(string: "https://tv.example/api/art/\(id)?kind=logo"))
        g.about = about; g.year = 2005; g.genres = ["Acción"]; g.developer = "LucasArts"
        return g
    }

    func testSavesAndReadsTheWholeCatalogWithItsFacts() throws {
        let memory = memory(); defer { try? FileManager.default.removeItem(at: memory.folder) }
        XCTAssertNil(memory.saved(), "sin nada guardado no hay catálogo")
        memory.save([game("battlefront", about: "Guerra en las estrellas."), game("halo")])
        let saved = try XCTUnwrap(memory.saved())
        XCTAssertEqual(saved.map(\.id), ["battlefront", "halo"])
        XCTAssertEqual(saved.first?.about, "Guerra en las estrellas.")
        XCTAssertEqual(saved.first?.developer, "LucasArts")
    }

    func testTheArtComesFromTheSavedFileWhenThereIsOne() throws {
        let memory = memory(); defer { try? FileManager.default.removeItem(at: memory.folder) }
        let cover = memory.artFile(id: "star wars/battlefront", kind: "cover")
        try FileManager.default.createDirectory(at: cover.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1, 2, 3]).write(to: cover)
        let g = memory.offline(game("star wars/battlefront"))
        XCTAssertEqual(g.cover, cover, "la portada guardada, sin pedirla a la TV")
        XCTAssertEqual(g.logo?.host, "tv.example", "lo que no se guardó sigue con su dirección")
        XCTAssertNil(g.hero, "lo que el juego no tiene no se inventa")
    }

    func testFactsTheTVDidNotSendThisTimeAreKept() throws {
        let memory = memory(); defer { try? FileManager.default.removeItem(at: memory.folder) }
        memory.save([game("battlefront", about: "Guerra en las estrellas.")])
        var bare = game("battlefront"); bare.year = nil; bare.genres = []; bare.developer = nil
        let filled = try XCTUnwrap(memory.filled([bare]).first)
        XCTAssertEqual(filled.about, "Guerra en las estrellas.")
        XCTAssertEqual(filled.year, 2005)
        XCTAssertEqual(filled.genres, ["Acción"])
        var newer = game("battlefront", about: "Nueva sinopsis.")
        newer.genres = ["Disparos"]
        let kept = try XCTUnwrap(memory.filled([newer]).first)
        XCTAssertEqual(kept.about, "Nueva sinopsis.", "lo que la TV sí dice manda")
        XCTAssertEqual(kept.genres, ["Disparos"])
    }

    func testOnlyTheGamesOnThePhoneKeepTheirArt() {
        let games = [game("a"), game("b")]
        let kept = GamesMemory.artToKeep(games, ids: ["b"])
        XCTAssertEqual(kept.map(\.id), ["b", "b"])
        XCTAssertEqual(Set(kept.map(\.kind)), ["cover", "logo"])
    }
}
