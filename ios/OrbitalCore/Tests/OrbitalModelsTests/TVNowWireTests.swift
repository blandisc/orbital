import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Lo que la TV anuncia desde e451a373 (lotes con `seq`, espera larga, `rev`, red de casa y a dónde fue la tecla), usado solo
/// si lo anuncia (`TVNowModel+Wire`).
@MainActor
final class TVNowWireTests: XCTestCase {
    /// Una TV propia de cada prueba (el libro de contratos es uno para toda la app).
    private func rig(_ capabilities: Set<String>) throws -> (ServicesRig, String) {
        let rig = try ServicesRig()
        let host = "tv-\(UUID().uuidString.prefix(8).lowercased()).example"
        rig.services.settings.update { $0.orbitalAddress = host; $0.orbitalEnabled = true }
        rig.secrets.set(SecretKey.orbitalToken, "secreto")
        TVContractBook.shared.record(TVContract(api: 1, capabilities: capabilities.union(["now_playing", "remote_input"])), for: rig.services.orbital.base)
        return (rig, "https://\(host)")
    }

    private static let movie: JSON = .object(["kind": "movie", "live": false, "title": "Interstellar", "position": 10, "duration": 100, "paused": false])

    private func actions(_ data: Data) -> [String] { JSON.parse(data)?["actions"]?.array?.compactMap(\.string) ?? [] }

    /// Mientras va una tecla, las que llegan se juntan en un solo lote con el `seq` siguiente y la misma sesión.
    func testKeysThatArriveMeanwhileGoInOneBatchWithTheNextSeq() async throws {
        let (rig, base) = try rig(["remote_batch"])
        let input = base + "/api/companion/input"
        rig.http.json[input] = ["ok": true, "target": "ui", "applied_seq": 1, "ui_rev": 3, "applied": 1]
        rig.http.delays[input] = 150
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        let first = Task { await model.press(.down) }
        try await Task.sleep(nanoseconds: 30_000_000)
        Task { await model.press(.down) }
        Task { await model.press(.right) }
        _ = await first.value
        try await Task.sleep(nanoseconds: 400_000_000)
        let bodies = rig.http.bodies(input)
        XCTAssertEqual(bodies.count, 2, "una petición a la vez: la segunda junta las dos que llegaron")
        XCTAssertEqual(bodies.map(actions), [["down"], ["down", "right"]])
        XCTAssertEqual(bodies.compactMap { JSON.parse($0)?["seq"]?.intValue }, [1, 2])
        let sessions = Set(bodies.compactMap { JSON.parse($0)?["session"]?.string })
        XCTAssertEqual(sessions.count, 1)
    }

    /// Sin el anuncio, una tecla por petición, como siempre.
    func testWithoutTheAnnouncementKeysGoOneByOne() async throws {
        let (rig, base) = try rig([])
        let input = base + "/api/companion/input"
        rig.http.json[input] = ["ok": true]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        await model.press(.down)
        XCTAssertEqual(rig.http.bodies(input).compactMap { JSON.parse($0)?["action"]?.string }, ["down"])
    }

    /// La TV dice que la tecla no llegó a Orbital (otra app al frente): la línea lo dice; la siguiente que sí llega lo quita.
    func testAKeyTheTVDidNotTakeSaysWhere() async throws {
        let (rig, base) = try rig(["remote_batch", "remote_truth"])
        let input = base + "/api/companion/input"
        rig.http.json[input] = ["ok": false, "target": "other", "applied_seq": 1, "ui_rev": 0, "applied": 1]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        let took = await model.press(.down)
        XCTAssertFalse(took)
        XCTAssertEqual(model.refusedTarget, "other")
        rig.http.json[input] = ["ok": true, "target": "ui", "applied_seq": 2, "ui_rev": 1, "applied": 1]
        await model.press(.home)
        XCTAssertNil(model.refusedTarget)
    }

    /// Con el control abierto, la espera larga: /now con `since` (el último `rev`) y `wait`, menos que «sin noticias».
    func testWithTheRemoteOpenItWaitsForTheTVInsteadOfAsking() async throws {
        let (rig, base) = try rig(["remote_wait", "remote_rev"])
        let now = base + "/api/companion/now"
        rig.http.prefix[now] = ["playing": Self.movie, "rev": 7, "at": .double(1_700_000_000), "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 0.5)
        model.setRemoteOpen(true)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 1_900_000_000)   // la primera va sin esperar; la siguiente, con since y wait
        model.setActive(false)
        let waited = rig.http.calls.filter { $0.hasPrefix(now + "?since=7&wait=") }
        XCTAssertFalse(waited.isEmpty, "preguntó con since y wait")
        let wait = waited.first.flatMap { URLComponents(string: $0)?.queryItems?.first { $0.name == "wait" }?.value }.flatMap(Double.init)
        XCTAssertLessThan(try XCTUnwrap(wait), model.staleAfter)
        XCTAssertEqual(model.lastRev, 7)
    }

    private func snapshot(rev: Int?) -> OrbitalRemote.Snapshot {
        OrbitalRemote.parseSnapshot(["playing": .null, "rev": rev.map { .int($0) } ?? .null, "ui": ["screen": "home"]], base: nil)
    }

    /// Una respuesta en orden manda aunque su `rev` sea menor (otra TV, la misma reiniciada o con el reloj atrás); fuera de
    /// orden, solo si es más nueva o si la TV contestó sin esperar (`rev` distinto del `since`).
    func testARevThatGoesBackIsTheTVTellingTheTruth() throws {
        let (rig, _) = try rig(["remote_rev"])
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        XCTAssertTrue(model.takes(snapshot(rev: 10), inOrder: true, since: nil))
        XCTAssertTrue(model.takes(snapshot(rev: 3), inOrder: true, since: nil), "en orden, manda")
        XCTAssertEqual(model.lastRev, 3)
        XCTAssertFalse(model.takes(snapshot(rev: 2), inOrder: false, since: nil), "atrasada y fuera de orden")
        XCTAssertTrue(model.takes(snapshot(rev: 1), inOrder: false, since: 3), "contestó sin esperar: es lo de ahora")
    }

    /// Hallazgo 1 (revisión de a1e4f400b): con el `rev` de otra TV, el control se congelaba y preguntaba 10 veces por segundo.
    func testAnotherTVsRevNeitherFreezesNorFloods() async throws {
        let (rig, base) = try rig(["remote_wait", "remote_rev"])
        let now = base + "/api/companion/now"
        rig.http.prefix[now] = ["playing": Self.movie, "rev": 3, "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.lastRev = 500; model.lastAt = 9_999_999_999   // lo de la TV de antes
        model.setRemoteOpen(true)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 1_000_000_000)
        model.setActive(false)
        XCTAssertNotNil(model.heardAt, "la respuesta se tomó")
        XCTAssertLessThanOrEqual(rig.http.calls.filter { $0.hasPrefix(now) }.count, 2, "no pregunta 10 veces por segundo")
        XCTAssertEqual(model.lastRev, 3)
    }

    /// Otra conexión: el `rev`, el reloj y la red de casa de la TV anterior se olvidan.
    func testAnotherConnectionForgetsTheOldTV() async throws {
        let (rig, _) = try rig(["remote_rev", "remote_lan"])
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.lastRev = 500; model.home = Self.route
        let other = "otra-\(UUID().uuidString.prefix(6).lowercased()).example"
        rig.http.json["https://\(other)/api/ping"] = ["ok": true]
        rig.http.json["https://\(other)/api/companion"] = [:]
        try await rig.services.connectOrbital(address: other, token: "secreto")
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertNil(model.lastRev)
        XCTAssertNil(model.home)
    }

    /// Hallazgo 2: al volver con lo de hace rato, la primera pregunta va sin esperar y una respuesta quita «sin noticias».
    func testComingBackOneAnswerClearsTheOldNews() async throws {
        let (rig, base) = try rig(["remote_wait", "remote_rev"])
        let now = base + "/api/companion/now"
        rig.http.prefix[now] = ["playing": Self.movie, "rev": 7, "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.lastRev = 7
        model.heardAt = Date().addingTimeInterval(-model.staleAfter - 30)
        model.setRemoteOpen(true)
        model.setActive(true)
        XCTAssertTrue(model.stale, "lo de antes ya era viejo")
        try await Task.sleep(nanoseconds: 300_000_000)
        model.setActive(false)
        XCTAssertFalse(model.stale, "una respuesta basta: la TV no se había callado")
        XCTAssertEqual(rig.http.calls.first { $0.hasPrefix(now) }, now, "la primera, sin since ni wait")
    }

    /// Hallazgo 8: tras una tecla se pregunta sin esperar (lo que hizo la tecla, ya).
    func testAfterAKeyItAsksWithoutWaiting() async throws {
        let (rig, base) = try rig(["remote_wait", "remote_rev", "remote_batch"])
        let now = base + "/api/companion/now"
        rig.http.prefix[now] = ["playing": Self.movie, "rev": 7, "ui": ["screen": "player"]]
        rig.http.json[base + "/api/companion/input"] = ["ok": true, "target": "ui", "applied_seq": 1, "applied": 1]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.setRemoteOpen(true)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 200_000_000)
        let before = rig.http.calls.count
        await model.press(.down)
        try await Task.sleep(nanoseconds: 900_000_000)
        model.setActive(false)
        XCTAssertTrue(rig.http.calls.dropFirst(before).contains(now), "después de la tecla, una pregunta sin since ni wait")
    }

    /// La espera larga cortada del lado de la TV (`gone`): no es falla y la siguiente pregunta va sin espera.
    func testAWaitThatWasCutIsNoChangeAndAsksAgainWithoutWaiting() async throws {
        let (rig, base) = try rig(["remote_wait", "remote_rev"])
        let now = base + "/api/companion/now"
        rig.http.json[now] = ["playing": Self.movie, "rev": 7, "ui": ["screen": "player"]]
        rig.http.prefix[now + "?since"] = ["rev": 7, "gone": true]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.setRemoteOpen(true)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 3_400_000_000)
        model.setActive(false)
        let calls = rig.http.calls.filter { $0.hasPrefix(now) }
        let cut = try XCTUnwrap(calls.firstIndex { $0.contains("since=") }, "preguntó con espera")
        XCTAssertEqual(calls.dropFirst(cut + 1).first, now, "tras `gone`, sin espera")
        XCTAssertFalse(model.unreachable)
        XCTAssertEqual(model.now?.title, "Interstellar", "`gone` no borra lo que hay")
    }

    static let lan = "http://192.168.1.50:8712"
    static let route = OrbitalRemote.HomeRoute(base: URL(string: lan)!, orbital: "abc", pass: "dev.1.firma", expires: Date().addingTimeInterval(3600))

    /// Hallazgo 3: la red de casa se vuelve a comprobar al activar y al cambiar de red.
    func testTheHomeNetworkIsCheckedAgain() throws {
        let (rig, _) = try rig(["remote_lan"])
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.home = Self.route
        model.setActive(true); model.setActive(false)
        XCTAssertNil(model.home, "al activar")
        model.home = Self.route
        model.networkChanged()
        XCTAssertNil(model.home, "al cambiar de red")
    }

    /// Una red de casa que no contesta no frena: la primera respuesta llega por Funnel en menos de 2 s.
    func testAHomeNetworkThatDoesNotAnswerDoesNotHoldItUp() async throws {
        let (rig, base) = try rig(["remote_lan", "remote_rev"])
        rig.http.honorsTimeout = true
        rig.http.json[base + "/api/companion/lan"] = ["base": .string(Self.lan), "orbital": "abc", "pass": "p", "expires": .double(Date().timeIntervalSince1970 + 3600)]
        rig.http.json[Self.lan + "/hola"] = ["orbital": "abc"]
        rig.http.delays[Self.lan + "/control/now"] = 30_000   // la wifi «contesta» el saludo pero no lo demás
        rig.http.prefix[base + "/api/companion/now"] = ["playing": Self.movie, "rev": 2, "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.home = Self.route; model.homeProven = false
        let started = Date()
        let answer = try await model.fetchSnapshot(since: nil, wait: 0)
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
        XCTAssertEqual(answer.rev, 2, "por Funnel")
        XCTAssertNil(model.home, "y deja la red de casa")
    }

    /// Por la red de casa solo cuenta un objeto JSON de esta TV (con `rev`); y nunca se siguen redirecciones.
    func testTheHomeNetworkOnlyBelievesARealAnswer() async throws {
        let (rig, base) = try rig(["remote_lan", "remote_rev"])
        rig.http.prefix[Self.lan + "/control/now"] = ["hola": 1]
        rig.http.prefix[base + "/api/companion/now"] = ["playing": Self.movie, "rev": 2, "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.home = Self.route
        let answer = try await model.fetchSnapshot(since: nil, wait: 0)
        XCTAssertEqual(answer.rev, 2)
        XCTAssertNil(model.home)
        let home = try XCTUnwrap(rig.http.requests.first { $0.url.absoluteString.hasPrefix(Self.lan) })
        XCTAssertFalse(home.followsRedirects)
        XCTAssertEqual(home.headers["X-Orbital-Pass"], "dev.1.firma")
        XCTAssertNil(home.headers["Authorization"], "la llave nunca va por la red de casa")
    }

    /// Hallazgo 4: todo o nada. Una tecla vieja en la fila tira la fila entera (y lo cuenta).
    func testAStaleKeyDropsTheWholeQueue() async throws {
        let (rig, base) = try rig(["remote_batch"])
        rig.http.json[base + "/api/companion/input"] = ["ok": true, "target": "ui", "applied_seq": 1, "applied": 2]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.pendingKeys = [(.down, Date().addingTimeInterval(-5)), (.up, Date())]
        let sent = await model.sendBatches()
        XCTAssertFalse(sent)
        XCTAssertEqual(model.droppedKeys, 2)
        XCTAssertTrue(rig.http.bodies(base + "/api/companion/input").isEmpty, "no se manda partida")
    }

    /// Si la red de casa falla, se repite por Funnel con el mismo `seq` y la misma sesión; si para entonces la más vieja ya es
    /// vieja, no se repite.
    func testFromHomeToFunnelTheSameSeqOrNothing() async throws {
        let (rig, base) = try rig(["remote_batch", "remote_lan"])
        let input = base + "/api/companion/input"
        rig.http.json[input] = ["ok": true, "target": "ui", "applied_seq": 1, "applied": 1]
        rig.http.statuses[Self.lan + "/control/input"] = 403
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.home = Self.route
        model.pendingKeys = [(.down, Date())]
        let sent = await model.sendBatches()
        XCTAssertTrue(sent)
        let home = try XCTUnwrap(rig.http.bodies(Self.lan + "/control/input").first.flatMap { JSON.parse($0) })
        let funnel = try XCTUnwrap(rig.http.bodies(input).first.flatMap { JSON.parse($0) })
        XCTAssertEqual(home["seq"]?.intValue, funnel["seq"]?.intValue)
        XCTAssertEqual(home["session"]?.string, funnel["session"]?.string)

        model.home = Self.route
        rig.http.delays[Self.lan + "/control/input"] = 300
        model.pendingKeys = [(.up, Date().addingTimeInterval(-2.9))]
        let late = await model.sendBatches()
        XCTAssertFalse(late)
        XCTAssertEqual(rig.http.bodies(input).count, 1, "ya vieja: no se repite por Funnel")
        XCTAssertEqual(model.droppedKeys, 1)
    }

    /// Escribir nunca va por la red de casa.
    func testTypingNeverGoesThroughTheHomeNetwork() async throws {
        let (rig, base) = try rig(["remote_lan", "remote_text"])
        rig.http.json[base + "/api/companion/text"] = ["ok": true]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.home = Self.route
        await model.type("hola", submit: false)
        XCTAssertFalse(rig.http.calls.contains { $0.hasPrefix(Self.lan) })
        XCTAssertFalse(rig.http.bodies(base + "/api/companion/text").isEmpty)
    }

    /// Hallazgo 5: en un lote, la línea nombra la tecla que no llegó y lo que dijo la TV.
    func testABatchNamesTheKeyThatDidNotGetThrough() async throws {
        let (rig, base) = try rig(["remote_batch", "remote_truth"])
        rig.http.json[base + "/api/companion/input"] = ["ok": false, "target": "game", "targets": ["game", "game"], "applied_seq": 1, "applied": 2,
                                                         "detail": "El juego tiene el mando"]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.pendingKeys = [(.down, Date()), (.home, Date())]
        _ = await model.sendBatches()
        XCTAssertEqual(model.refusedKey, .down, "Inicio sí llega con el juego al frente; Abajo no")
        XCTAssertEqual(model.refusedDetail, "El juego tiene el mando")
        XCTAssertEqual(model.refusedTarget, "game")
    }

    /// En casa: pase por Funnel, `/hola` de esta TV, y /now por la wifi; si la wifi deja de servir, por Funnel y sin ella.
    func testAtHomeItGoesThroughTheWifiAndFallsBackToFunnel() async throws {
        let (rig, base) = try rig(["remote_lan", "remote_rev"])
        let lan = "http://192.168.1.50:8712"
        rig.http.json[base + "/api/companion/lan"] = ["base": .string(lan), "orbital": "abc", "pass": "dev.1.firma", "header": "X-Orbital-Pass",
                                                       "expires": .double(Date().timeIntervalSince1970 + 3600), "input": "/control/input", "now": "/control/now"]
        rig.http.json[lan + "/hola"] = ["orbital": "abc"]
        rig.http.prefix[lan + "/control/now"] = ["playing": Self.movie, "rev": 1, "ui": ["screen": "player"]]
        rig.http.prefix[base + "/api/companion/now"] = ["playing": Self.movie, "rev": 2, "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.setRemoteOpen(true)
        model.setActive(true)   // al activar se comprueba `/hola`
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertNotNil(model.home, "esta TV contestó en la wifi")
        try await Task.sleep(nanoseconds: 1_600_000_000)
        XCTAssertTrue(rig.http.calls.contains(lan + "/control/now"), "/now por la red de casa, la primera sin esperar")
        rig.http.statuses[lan + "/control/now"] = 403   // «pase»: ya no sirve
        rig.http.prefix[lan + "/control/now"] = nil
        try await Task.sleep(nanoseconds: 1_700_000_000)
        model.setActive(false)
        XCTAssertNil(model.home, "dejó la red de casa")
        XCTAssertTrue(rig.http.calls.contains { $0.hasPrefix(base + "/api/companion/now") }, "y siguió por Funnel")
        XCTAssertFalse(model.unreachable)
    }

    /// Otra TV en esa dirección de la wifi (el saludo no es el suyo): no se usa.
    func testAnotherTVOnTheWifiIsNotUsed() async throws {
        let (rig, base) = try rig(["remote_lan"])
        let lan = "http://192.168.1.50:8712"
        rig.http.json[base + "/api/companion/lan"] = ["base": .string(lan), "orbital": "abc", "pass": "p", "expires": .double(Date().timeIntervalSince1970 + 3600)]
        rig.http.json[lan + "/hola"] = ["orbital": "otra"]
        let route = await rig.services.orbital.homeRoute()
        XCTAssertNil(route)
    }
}
