import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// CT-C «Según la tele» (Fer, 14 dic 2026): el control cambia solo según la pantalla de la TV y dice qué tan al día está.
@MainActor
final class TVNowLinkTests: XCTestCase {
    private let now = "https://tv.example/api/companion/now"
    private let input = "https://tv.example/api/companion/input"
    private let system = "https://tv.example/api/system"

    private func connected() throws -> ServicesRig {
        let rig = try ServicesRig()
        rig.services.settings.update { $0.orbitalAddress = "tv.example"; $0.orbitalEnabled = true }
        rig.secrets.set(SecretKey.orbitalToken, "secreto")
        return rig
    }

    private static let movie: JSON = .object(["kind": "movie", "live": false, "title": "Interstellar", "position": 10, "duration": 100, "paused": false])

    private func mode(_ answer: JSON) async throws -> TVNowModel.Mode {
        let rig = try connected()
        rig.http.json[now] = answer
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 40_000_000)
        model.setActive(false)
        return model.mode
    }

    /// Viendo algo: el control de video; en un panel de la TV: el pad; si pide escribir: el teclado; con un juego: «Cerrar» y
    /// sus controles; en una sección sin nada sonando: tus «Seguir viendo».
    func testTheRemoteFollowsWhatIsOnTheTV() async throws {
        let video = try await mode(["playing": Self.movie, "ui": ["screen": "player"]])
        XCTAssertEqual(video, .video)
        let menu = try await mode(["playing": .null, "ui": ["screen": "settings", "section": "Inicio"]])
        XCTAssertEqual(menu, .menu)
        let behind = try await mode(["playing": Self.movie, "ui": ["screen": "title"]])
        XCTAssertEqual(behind, .menu, "algo en pausa detrás de una ficha: el pad")
        let typing = try await mode(["playing": .null, "ui": ["screen": "search", "text_field": true]])
        XCTAssertEqual(typing, .typing)
        let idle = try await mode(["playing": .null, "ui": ["screen": "home", "section": "Inicio"]])
        XCTAssertEqual(idle, .idle)
        let game = try await mode(["playing": .null, "game": ["id": "steam:1", "title": "Hades II", "system": "steam", "paused": false],
                                   "ui": ["screen": "games"]])
        XCTAssertEqual(game, .game)
    }

    /// Con respuestas, «al día»; cuando la TV deja de contestar un rato, `stale` (sin noticias), y vuelve solo con la siguiente.
    func testWithoutNewsFromTheTVTheRemoteSaysSoAndRecoversAlone() async throws {
        let rig = try connected()
        rig.http.json[now] = ["playing": Self.movie, "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 0.05)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 60_000_000)
        XCTAssertNotNil(model.heardAt)
        XCTAssertFalse(model.stale, "al día")
        rig.http.delays[now] = 700   // la TV se tarda: nada nuevo
        try await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertTrue(model.stale, "sin noticias pasado `staleAfter`")
        rig.http.delays[now] = nil   // la respuesta que esperaba llega sola
        try await Task.sleep(nanoseconds: 600_000_000)
        XCTAssertFalse(model.stale, "se puso al día solo")
        model.setActive(false)
    }

    /// Una tecla sin «recibido» en medio segundo: el control lo enseña; al llegar, se quita.
    func testAKeyWithoutReceiptIsShownAsWaiting() async throws {
        let rig = try connected()
        rig.http.json[input] = ["ok": true]
        rig.http.delays[input] = 800
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        let sent = Task { await model.press(.down) }
        try await Task.sleep(nanoseconds: 650_000_000)
        XCTAssertTrue(model.unconfirmed, "pasado medio segundo sin «recibido»")
        _ = await sent.value
        XCTAssertFalse(model.unconfirmed, "llegó")
        XCTAssertNotNil(model.heardAt, "el «recibido» cuenta como noticia de la TV")
    }

    /// Lo que no llegó no se amontona: con la TV lenta, de seis flechas seguidas solo van la que salió y tres en fila.
    func testKeysDoNotPileUpWhileTheTVIsSlow() async throws {
        let rig = try connected()
        rig.http.json[input] = ["ok": true]
        rig.http.delays[input] = 150
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        let first = Task { await model.press(.down) }
        try await Task.sleep(nanoseconds: 20_000_000)
        var dropped = 0
        for _ in 0..<5 { if await !model.press(.down) { dropped += 1 } }
        _ = await first.value
        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertEqual(rig.http.calls.filter { $0 == input }.count, 1 + TVNowModel.maxQueuedKeys)
        XCTAssertEqual(dropped, 5 - TVNowModel.maxQueuedKeys)
    }

    /// Los controles: lo que dice la TV ahora. Un control que se apagó deja de salir, y si la TV ya no los sabe, no se inventan
    /// (Fer, 14 dic 2026: «los controles aparecen los dos como conectados cuando no lo están»).
    func testControllersAreWhatTheTVSaysNow() async throws {
        let rig = try connected()
        rig.http.json[system] = ["players": [["player": 1, "battery": "full"], ["player": 2, "battery": "low"]]]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        await model.loadPlayers()
        XCTAssertEqual(model.players?.count, 2)
        rig.http.json[system] = ["players": [["player": 1, "battery": "full"]]]
        await model.loadPlayers()
        XCTAssertEqual(model.players, [.init(player: 1, battery: "full")], "el que se fue ya no sale")
        rig.http.json[system] = ["players": .null]
        await model.loadPlayers()
        XCTAssertNil(model.players, "la TV ya no los sabe: nada")
        rig.http.json[system] = ["players": [["player": 1, "battery": "full"]]]
        await model.loadPlayers()
        rig.http.offline = true
        await model.loadPlayers()
        XCTAssertNil(model.players, "sin respuesta no se queda lo de antes")
    }

    /// `players_live`: los controles llegan con cada /now; uno que la TV no oye (un receptor con su control apagado) no
    /// cuenta como vivo.
    func testControllersComeWithEachAnswerAndSilentOnesAreNotLive() async throws {
        let rig = try connected()
        rig.http.json[now] = ["playing": .null, "players": [["player": 1, "battery": "wired", "kind": "gamesir", "source": "xinput", "heard": true],
                                                            ["player": 2, "battery": "wired", "kind": "gamesir", "source": "xinput", "heard": false]]]
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 40_000_000)
        model.setActive(false)
        XCTAssertEqual(model.players?.map(\.live), [true, false])
    }
}
