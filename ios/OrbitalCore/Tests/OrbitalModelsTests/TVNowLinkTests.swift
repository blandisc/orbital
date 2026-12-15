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
        let hades: JSON = ["id": "steam:1", "title": "Hades II", "system": "steam", "paused": false]
        let pausedGame: JSON = ["id": "steam:1", "title": "Hades II", "system": "steam", "paused": true]
        // Las pantallas de verdad (13b6dabb y `remote_truth`).
        let gamePage = try await mode(["playing": .null, "game": hades, "ui": ["screen": "game-page"]])
        XCTAssertEqual(gamePage, .game, "la ficha del juego con el juego abierto: manda el juego")
        let paused = try await mode(["playing": .null, "game": pausedGame, "ui": ["screen": "home", "section": "Inicio"]])
        XCTAssertEqual(paused, .game, "con el juego en pausa «Cerrar» no desaparece")
        let front = try await mode(["playing": .null, "game": hades, "ui": ["screen": "game"]])
        XCTAssertEqual(front, .game)
        let opening = try await mode(["playing": .null, "ui": ["screen": "player"]])
        XCTAssertEqual(opening, .video, "la TV ya en el reproductor y lo que suena aún no llega: abriendo, no «nada sonando»")
        let openingLive = try await mode(["playing": .null, "ui": ["screen": "live"]])
        XCTAssertEqual(openingLive, .live)
        let unknown = try await mode(["playing": .null, "ui": .null])
        XCTAssertEqual(unknown, .idle, "una TV de antes, sin pantalla")
        let other = try await mode(["playing": .null, "ui": ["screen": "other"]])
        XCTAssertEqual(other, .idle, "otra ventana de Windows al frente y nada abierto")
        let overlay = try await mode(["playing": .null, "ui": ["screen": "overlay"]])
        XCTAssertEqual(overlay, .menu)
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

    private func fresh(_ model: TVNowModel) -> Bool { model.link == .fresh }

    /// Al volver (o abrir el control) lo de antes no se da por bueno: con lo último ya viejo y la TV sin contestar, nunca
    /// «al día» (revisión del 14 dic 2026).
    func testComingBackNeverSaysFreshWithOldNews() async throws {
        let rig = try connected()
        rig.http.json[now] = ["playing": Self.movie, "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 0.05)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 60_000_000)
        XCTAssertTrue(fresh(model))
        model.setActive(false)
        try await Task.sleep(nanoseconds: UInt64((model.staleAfter + 0.1) * 1e9))
        rig.http.delays[now] = 2_000   // la TV ya no contesta
        model.setActive(true)
        for _ in 0..<10 {
            XCTAssertFalse(fresh(model), "con noticias viejas no dice «al día»")
            try await Task.sleep(nanoseconds: 30_000_000)
        }
        XCTAssertTrue(model.stale, "lo último ya era viejo: sin noticias de una vez")
        model.setActive(false)
    }

    /// «Intentar ya»: vuelve a preguntar y, mientras no contesta, no dice «al día».
    func testRetryAsksAgainAndWaitsForTheAnswer() async throws {
        let rig = try connected()
        rig.http.json[now] = ["playing": Self.movie, "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 60_000_000)
        XCTAssertTrue(fresh(model))
        let asked = rig.http.calls.filter { $0 == now }.count
        rig.http.delays[now] = 300
        await model.retryNow()
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertGreaterThan(rig.http.calls.filter { $0 == now }.count, asked, "volvió a preguntar")
        XCTAssertFalse(fresh(model), "sin la respuesta nueva, no «al día»")
        try await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertTrue(fresh(model), "con ella, sí")
        model.setActive(false)
    }

    /// «Sin noticias» no parpadea: una respuesta suelta no lo quita; dos seguidas, o pasado un mínimo, sí.
    func testWithoutNewsNeedsTwoAnswersOrSomeTimeToGoAway() throws {
        let rig = try connected()
        let model = TVNowModel(rig.services, intervalSeconds: 5)   // mínimo de 3 s
        model.heardAt = Date().addingTimeInterval(-model.staleAfter - 5)
        model.armStale()
        XCTAssertTrue(model.stale)
        model.heard(at: Date())
        XCTAssertTrue(model.stale, "una respuesta suelta no lo quita")
        model.heard(at: Date())
        XCTAssertFalse(model.stale, "dos seguidas, sí")
        model.heardAt = Date().addingTimeInterval(-model.staleAfter - 5)
        model.armStale()
        model.staleSince = Date().addingTimeInterval(-model.staleHold - 1)
        model.heard(at: Date())
        XCTAssertFalse(model.stale, "pasado el mínimo, con una basta")
        model.staleTask?.cancel()
    }

    /// Cada sondeo igual al anterior no repinta nada (la hora de la última noticia no se publica en cada respuesta).
    func testAnIdenticalAnswerRepaintsNothing() async throws {
        let rig = try connected()
        rig.http.json[now] = ["playing": Self.movie, "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 0.02)
        model.setActive(true)
        // La primera respuesta sí cambia cosas (lo que suena, «al día»): se cuenta desde que llegó, no tras un tiempo fijo
        // (con la Mac cargada, 60 ms no alcanzaban y la primera respuesta caía dentro de la cuenta: 5 > 2).
        for _ in 0..<100 where !(model.answered && model.now != nil && !model.catchingUp) { try await Task.sleep(nanoseconds: 20_000_000) }
        try await Task.sleep(nanoseconds: 60_000_000)
        var changes = 0
        let watch = model.onChange { changes += 1 }
        try await Task.sleep(nanoseconds: 150_000_000)
        model.setActive(false)
        withExtendedLifetime(watch) {}
        XCTAssertLessThanOrEqual(changes, 2, "solo lo que cambia (al desactivar), no cada sondeo")
    }

    /// El eco va atado a tu tecla: la respuesta que la sigue con otro foco lo dice; sin tecla, nada.
    func testTheEchoFollowsYourKey() async throws {
        let rig = try connected()
        rig.http.json[now] = ["playing": .null, "ui": ["screen": "home", "focus": ["title": "Dune"]]]
        rig.http.json[input] = ["ok": true]
        let model = TVNowModel(rig.services, intervalSeconds: 0.03)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(model.echoCount, 0, "sin tecla no hay eco")
        await model.press(.right)
        rig.http.json[now] = ["playing": .null, "ui": ["screen": "home", "focus": ["title": "Shōgun"]]]
        try await Task.sleep(nanoseconds: 600_000_000)
        model.setActive(false)
        XCTAssertEqual(model.echoCount, 1)
        XCTAssertEqual(model.echoTitle, "Shōgun")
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
        XCTAssertNil(model.heardAt, "el «recibido» de una tecla no dice cómo está la TV: solo /now la pone al día")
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
        XCTAssertEqual(model.droppedKeys, dropped, "las tiradas se avisan (la línea las marca)")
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
        XCTAssertEqual(model.players?.count, 1, "un fallo suelto conserva lo último")
        await model.loadPlayers()
        XCTAssertNil(model.players, "dos seguidos: ya no se sabe, no se enseña")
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
