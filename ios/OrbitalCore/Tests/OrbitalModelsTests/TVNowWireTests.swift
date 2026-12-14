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
        try await Task.sleep(nanoseconds: 300_000_000)
        model.setActive(false)
        let waited = rig.http.calls.filter { $0.hasPrefix(now + "?since=7&wait=") }
        XCTAssertFalse(waited.isEmpty, "preguntó con since y wait")
        let wait = waited.first.flatMap { URLComponents(string: $0)?.queryItems?.first { $0.name == "wait" }?.value }.flatMap(Double.init)
        XCTAssertLessThan(try XCTUnwrap(wait), model.staleAfter)
        XCTAssertEqual(model.lastRev, 7)
    }

    /// Una respuesta con un `rev` más viejo no deshace la nueva; una TV reiniciada (su `rev` vuelve a cero con `at` nuevo), sí cuenta.
    func testAnOlderRevNeverUndoesANewerOne() throws {
        let (rig, _) = try rig(["remote_rev"])
        let model = TVNowModel(rig.services, intervalSeconds: 5)
        XCTAssertTrue(model.acceptRev(10, at: 100))
        XCTAssertFalse(model.acceptRev(9, at: 99), "atrasada")
        XCTAssertTrue(model.acceptRev(11, at: 101))
        XCTAssertTrue(model.acceptRev(0, at: 500), "la TV se reinició")
        XCTAssertEqual(model.lastRev, 0)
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
        let model = TVNowModel(rig.services, intervalSeconds: 0.05)
        model.setRemoteOpen(true)
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertNotNil(model.home, "esta TV contestó en la wifi")
        model.setActive(true)
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(rig.http.calls.contains { $0.hasPrefix(lan + "/control/now") }, "/now por la red de casa")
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
