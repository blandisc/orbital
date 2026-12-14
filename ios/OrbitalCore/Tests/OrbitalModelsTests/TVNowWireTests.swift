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

    private func snapshot(rev: Int, at: Double) -> OrbitalRemote.Snapshot {
        OrbitalRemote.parseSnapshot(["playing": .null, "rev": .int(rev), "at": .double(at), "ui": ["screen": "home"]], base: nil)
    }

    /// Hallazgo 1 (revisión de ff81aaaab): se ordena por (`at`, `rev`); una respuesta en orden pero más vieja no se come la
    /// nueva. Dos seguidas sí: la TV de verdad volvió atrás (reloj, reinicio, otra TV).
    func testOrderIsAtThenRevAndTwoBackwardsInARowAreTheTruth() throws {
        let (rig, _) = try rig(["remote_rev"])
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        XCTAssertTrue(model.takes(snapshot(rev: 12, at: 2), inOrder: true, asked: Date(), since: nil))
        XCTAssertFalse(model.takes(snapshot(rev: 11, at: 1), inOrder: true, asked: Date(), since: nil), "en orden, pero más vieja")
        XCTAssertEqual(model.lastRev, 12)
        XCTAssertTrue(model.takes(snapshot(rev: 11, at: 1), inOrder: true, asked: Date(), since: nil), "la segunda seguida: la TV volvió atrás")
        XCTAssertEqual(model.lastRev, 11)
        XCTAssertTrue(model.takes(snapshot(rev: 0, at: 5), inOrder: true, asked: Date(), since: nil), "`at` manda sobre `rev`: reinició con un cambio nuevo")
        XCTAssertFalse(model.takes(snapshot(rev: 9, at: 4), inOrder: false, asked: Date(), since: nil), "fuera de orden y más vieja")
        XCTAssertTrue(model.takes(snapshot(rev: 1, at: 5), inOrder: false, asked: Date(), since: nil), "fuera de orden y más nueva")
        XCTAssertFalse(model.takes(snapshot(rev: 1, at: 1), inOrder: true, asked: Date(), since: nil), "una sola atrás no basta")
        XCTAssertTrue(model.takes(snapshot(rev: 2, at: 6), inOrder: true, asked: Date(), since: nil), "y una nueva reinicia la cuenta")
    }

    /// Hallazgo 2: fuera de orden, una respuesta más vieja no vale aunque su `rev` sea distinto del `since`.
    func testOutOfOrderAnOlderAnswerNeverCountsEvenIfItDidNotWait() throws {
        let (rig, _) = try rig(["remote_rev"])
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        XCTAssertTrue(model.takes(snapshot(rev: 3, at: 3), inOrder: true, asked: Date(), since: nil))
        XCTAssertFalse(model.takes(snapshot(rev: 1, at: 1), inOrder: false, asked: Date(), since: 3), "rev distinto del since: no por eso manda")
        XCTAssertEqual(model.lastRev, 3)
    }

    /// Revisión 4 de 7f2d4099b: solo cuentan como «atrás» las preguntadas después de que llegó la última tomada. Dos que ya
    /// iban en camino (preguntadas antes) no hacen creer que la TV volvió atrás; dos preguntadas después, sí.
    func testOnlyAnswersAskedAfterTheLastTakenCountAsBackwards() throws {
        let (rig, _) = try rig(["remote_rev"])
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        let before = Date().addingTimeInterval(-2)
        XCTAssertTrue(model.takes(snapshot(rev: 12, at: 2), inOrder: true, asked: before, since: nil))
        XCTAssertFalse(model.takes(snapshot(rev: 11, at: 1), inOrder: true, asked: before, since: nil))
        XCTAssertFalse(model.takes(snapshot(rev: 11, at: 1), inOrder: true, asked: before, since: nil), "ya iban en camino: no cuentan")
        XCTAssertEqual(model.lastRev, 12)
        XCTAssertFalse(model.takes(snapshot(rev: 11, at: 1), inOrder: true, asked: Date(), since: nil))
        XCTAssertTrue(model.takes(snapshot(rev: 11, at: 1), inOrder: true, asked: Date(), since: nil), "preguntadas después: la TV volvió atrás")
    }

    /// Revisión 4: una respuesta rechazada no adelanta el turno. Si lo adelantara, la que se preguntó antes y llega después
    /// quedaría «fuera de orden» y nunca contaría para creerle a la TV que volvió atrás.
    func testARejectedAnswerDoesNotTakeTheTurn() throws {
        let (rig, _) = try rig(["remote_rev"])
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        XCTAssertTrue(model.admit(snapshot(rev: 12, at: 2), ticket: 1, asked: Date(), since: nil))
        XCTAssertFalse(model.admit(snapshot(rev: 11, at: 1), ticket: 5, asked: Date(), since: nil), "en orden, más vieja: la primera")
        XCTAssertTrue(model.inOrder(3), "el turno sigue en el de la última tomada")
        XCTAssertTrue(model.admit(snapshot(rev: 11, at: 1), ticket: 3, asked: Date(), since: nil), "la segunda en orden manda")
        XCTAssertFalse(model.inOrder(2), "la tomada sí adelanta el turno")
    }

    /// Revisión 4: un 200 tardío del camino de casa viejo no da por probado el camino nuevo (gemela de la falla tardía).
    func testALateHomeSuccessDoesNotProveTheNewRoute() async throws {
        let (rig, _) = try rig(["remote_lan", "remote_rev"])
        rig.http.json[Self.lan + "/control/now"] = ["playing": Self.movie, "rev": 2, "ui": ["screen": "player"]]
        rig.http.delays[Self.lan + "/control/now"] = 200
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.home = Self.route
        let fetch = Task { try await model.fetchSnapshot(since: nil, wait: 0) }
        try await Task.sleep(nanoseconds: 50_000_000)
        var fresh = Self.route; fresh.pass = "pase-nuevo"
        model.home = fresh; model.homeProven = false
        _ = try await fetch.value
        XCTAssertEqual(model.home, fresh)
        XCTAssertFalse(model.homeProven, "el éxito era del camino viejo")
        _ = try await model.fetchSnapshot(since: nil, wait: 0)
        XCTAssertTrue(model.homeProven, "el del camino de ahora sí lo prueba")
    }

    /// Con el `rev` y la hora de otra TV: la primera respuesta en orden se rechaza (más vieja), la segunda manda, y entre las
    /// dos se pregunta al ritmo normal, no en ráfaga (antes: 10 por segundo y congelado).
    func testAnotherTVsRevNeitherFreezesNorFloods() async throws {
        let (rig, base) = try rig(["remote_wait", "remote_rev"])
        let now = base + "/api/companion/now"
        rig.http.prefix[now] = ["playing": Self.movie, "rev": 3, "at": .double(1_700_000_000), "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.lastRev = 500; model.lastAt = 1_800_000_000   // lo de la TV de antes, con su reloj adelante
        model.setRemoteOpen(true)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertNil(model.heardAt, "la primera, más vieja, no se tomó")
        XCTAssertEqual(model.lastRev, 500)
        XCTAssertEqual(rig.http.calls.filter { $0.hasPrefix(now) }.count, 1, "sin ráfaga tras el rechazo")
        try await Task.sleep(nanoseconds: 1_400_000_000)
        model.setActive(false)
        XCTAssertNotNil(model.heardAt, "la segunda seguida manda")
        XCTAssertEqual(model.lastRev, 3)
        XCTAssertLessThanOrEqual(rig.http.calls.filter { $0.hasPrefix(now) }.count, 2)
    }

    /// Hallazgo 3: la falla de un camino de casa ya reemplazado no borra el nuevo ni cancela su comprobación.
    func testALateHomeFailureLeavesTheNewRouteAlone() async throws {
        let (rig, base) = try rig(["remote_lan", "remote_rev"])
        rig.http.statuses[Self.lan + "/control/now"] = 403
        rig.http.delays[Self.lan + "/control/now"] = 200
        rig.http.prefix[base + "/api/companion/now"] = ["playing": Self.movie, "rev": 2, "ui": ["screen": "player"]]
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.home = Self.route
        let fetch = Task { try await model.fetchSnapshot(since: nil, wait: 0) }
        try await Task.sleep(nanoseconds: 50_000_000)
        var fresh = Self.route; fresh.pass = "pase-nuevo"
        let checking = Task<Void, Never> { _ = await Task.nap(nanoseconds: 2_000_000_000) }
        model.home = fresh; model.homeTask = checking
        _ = try await fetch.value
        XCTAssertEqual(model.home, fresh, "el camino nuevo se queda")
        XCTAssertFalse(checking.isCancelled, "y su comprobación sigue")
        checking.cancel()
        model.dropHome(failed: fresh)
        XCTAssertNil(model.home, "la falla del camino de ahora sí lo deja")
    }

    /// Hallazgo 4: el vigilante de red avisa solo si cambia la red (no la primera noticia), y se apaga al cerrar el control y
    /// al irse la app.
    func testTheNetworkWatchOnlyReactsToAChangeAndStops() throws {
        let (rig, _) = try rig(["remote_lan"])
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        model.setRemoteOpen(true)
        model.setActive(true)
        let watch = try XCTUnwrap(model.pathWatch as? NetworkWatch)
        let home = NetworkWatch.key(status: "satisfied", wifi: true, wired: false, gateways: ["192.168.1.1:0"])
        watch.onKey?(home)
        model.home = Self.route
        watch.onKey?(home)
        XCTAssertEqual(model.home, Self.route, "la misma red: nada")
        watch.onKey?(NetworkWatch.key(status: "satisfied", wifi: false, wired: false, gateways: []))
        XCTAssertNil(model.home, "otra red: se vuelve a comprobar")
        model.setRemoteOpen(false)
        XCTAssertNil(model.pathWatch, "al cerrar el control")
        XCTAssertNil(watch.onKey)
        model.setRemoteOpen(true)
        XCTAssertNotNil(model.pathWatch)
        model.setActive(false)
        XCTAssertNil(model.pathWatch, "al irse la app")
    }

    /// Hallazgo 5: la razón de la línea es la nuestra (traducida) si la TV dice a dónde fue; lo que dijo la TV, solo si no.
    func testTheRefusalUsesOurWordsForAKnownTarget() async throws {
        let (rig, base) = try rig(["remote_batch", "remote_truth"])
        let input = base + "/api/companion/input"
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        rig.http.json[input] = ["ok": false, "target": "offline", "applied_seq": 1, "applied": 1, "detail": "La tecla no llegó: la interfaz no está lista"]
        model.pendingKeys = [(.down, Date())]
        _ = await model.sendBatches()
        XCTAssertEqual(model.refusal, .offline, "con target conocido, no el detail")
        rig.http.json[input] = ["ok": false, "target": "rara", "applied_seq": 2, "applied": 1, "detail": "Algo nuevo"]
        model.pendingKeys = [(.up, Date())]
        _ = await model.sendBatches()
        XCTAssertEqual(model.refusal, .said("Algo nuevo"))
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

    /// La espera larga cortada del lado de la TV (`gone`, con el ejemplo de la TV: `rev` 0): no es falla, no cuenta como una
    /// TV que volvió atrás, y la siguiente pregunta va sin espera.
    func testAWaitThatWasCutIsNoChangeAndAsksAgainWithoutWaiting() async throws {
        let (rig, base) = try rig(["remote_wait", "remote_rev"])
        let now = base + "/api/companion/now"
        rig.http.json[now] = ["playing": Self.movie, "rev": 7, "ui": ["screen": "player"]]
        rig.http.prefix[now + "?since"] = try XCTUnwrap(Fixtures.json("contract/companion_now_gone.json")["response"])   // el de la TV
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
        XCTAssertEqual(model.lastRev, 7, "su `rev` 0 no se toma")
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
