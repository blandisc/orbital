import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

@MainActor
final class TVNowModelTests: XCTestCase {
    func connected() throws -> ServicesRig {
        let rig = try ServicesRig()
        rig.services.settings.update { $0.orbitalAddress = "tv.example"; $0.orbitalEnabled = true }
        rig.secrets.set(SecretKey.orbitalToken, "secreto")
        return rig
    }

    func testWithoutOrbitalConfiguredThereIsNothingToPoll() async throws {
        let rig = try ServicesRig()  // sin dirección ni token
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertNil(model.now)
        model.setActive(false)
    }

    /// Emparejar con el QR teniendo ya las claves (nada nuevo que traer): antes no se avisaba a nadie y el control no aparecía
    /// («Orbital no conectado») hasta mandar la app a segundo plano y volver.
    func testPairingWithNothingNewStartsPollingAtOnce() async throws {
        let rig = try ServicesRig()  // sin dirección ni token
        rig.http.json["https://tv.example/api/ping"] = .object(["ok": .bool(true)])
        rig.http.json["https://tv.example/api/companion"] = .object([:])
        let playing: JSON = .object(["kind": .string("movie"), "live": .bool(false), "title": .string("Interstellar"),
                                     "position": .int(10), "duration": .int(100), "paused": .bool(false)])
        rig.http.json["https://tv.example/api/companion/now"] = .object(["playing": playing])
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        var told = 0
        let watch = model.onChange { told += 1 }
        model.setActive(true)   // la app ya estaba al frente: sin configuración, no sondea
        let generation = rig.services.generation
        try await rig.services.connectOrbital(address: "tv.example", token: "secreto")
        XCTAssertEqual(rig.services.generation, generation)   // no se rearmó nada…
        try await Task.sleep(nanoseconds: 40_000_000)
        XCTAssertGreaterThan(told, 0)                          // …pero el control se enteró
        XCTAssertEqual(model.now?.title, "Interstellar")       // y ya sondea
        model.setActive(false)
        _ = watch
    }

    /// Borrar la app se lleva los ajustes, no el Keychain: al volver a instalarla, la dirección de tu Orbital y la app de Trakt
    /// se recuperan solas (antes Trakt y «Para ti» no cargaban hasta volver a escanear el QR).
    func testAfterReinstallingTheOrbitalAddressAndTraktAppComeBackFromTheKeychain() async throws {
        let rig = try ServicesRig()
        rig.http.json["https://tv.example/api/ping"] = .object(["ok": .bool(true)])
        rig.http.json["https://tv.example/api/companion"] = .object(["trakt_client_id": .string("CID")])
        try await rig.services.connectOrbital(address: "tv.example", token: "secreto")
        let reinstalled = Services(http: rig.http, secrets: rig.secrets, kv: InMemoryKeyValueStore(), pending: InMemoryPendingStore(),
                                   downloadTransport: FakeDownloadTransport(), downloadsRoot: rig.root, freeSpace: { 50_000_000_000 })
        XCTAssertEqual(reinstalled.appSettings.orbitalAddress, "tv.example")
        XCTAssertEqual(reinstalled.appSettings.traktClientID, "CID")
        XCTAssertTrue(reinstalled.orbital.isConfigured)
    }

    func testPollsWhileActiveAndStopsWhenNot() async throws {
        let rig = try connected()
        let playing: JSON = .object(["kind": .string("movie"), "live": .bool(false), "title": .string("Interstellar"),
                                     "position": .int(10), "duration": .int(100), "paused": .bool(false)])
        rig.http.json["https://tv.example/api/companion/now"] = .object(["playing": playing])
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(model.now?.title, "Interstellar")
        model.setActive(false)
        // La petición que ya iba en camino al parar puede llegar un instante después: se deja aterrizar antes de contar.
        try await Task.sleep(nanoseconds: 10_000_000)
        let callsAtStop = rig.http.calls.count
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(rig.http.calls.count, callsAtStop)  // ya no sondea
    }

    /// A11: si la TV no contesta, cada vez se le pregunta menos (5 → 15 → 60 s); un tropiezo con el control abierto no frena.
    func testPollingSlowsDownWhileTheTVDoesNotAnswer() {
        let base: UInt64 = 5_000_000_000
        XCTAssertEqual(TVNowModel.pollDelay(failures: 0, remoteOpen: false, base: base), base)
        XCTAssertEqual(TVNowModel.pollDelay(failures: 1, remoteOpen: false, base: base), 15_000_000_000)
        XCTAssertEqual(TVNowModel.pollDelay(failures: 2, remoteOpen: false, base: base), 15_000_000_000)
        XCTAssertEqual(TVNowModel.pollDelay(failures: 3, remoteOpen: false, base: base), 60_000_000_000)
        XCTAssertEqual(TVNowModel.pollDelay(failures: 9, remoteOpen: true, base: base), base, "con el control abierto, el tope es el sondeo normal")
        XCTAssertEqual(TVNowModel.pollDelay(failures: 1, remoteOpen: true, base: base), TVNowModel.remoteInterval)
    }

    func testUnreachableTVIsAskedLessAndLess() async throws {
        let rig = try connected()   // sin JSON para /now: no contesta
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 300_000_000)
        model.setActive(false)
        // 10 ms, luego 30 ms y desde el tercero 120 ms: en 300 ms son unas 5 preguntas (antes, unas 30).
        XCTAssertLessThanOrEqual(rig.http.calls.count, 8)
    }

    /// A11: con el reproductor del iPhone abierto no se pregunta a la TV; al cerrarlo, sigue.
    func testLocalPlayerPausesThePolling() async throws {
        let rig = try connected()
        let playing: JSON = .object(["kind": .string("movie"), "live": .bool(false), "title": .string("Interstellar"),
                                     "position": .int(10), "duration": .int(100), "paused": .bool(false)])
        rig.http.json["https://tv.example/api/companion/now"] = .object(["playing": playing])
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        model.setLocalPlayerOpen(true)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(rig.http.calls.count, 0)
        model.setLocalPlayerOpen(false)
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(model.now?.title, "Interstellar")
        model.setActive(false)
    }

    func testBadTokenHidesTheCardAndFlagsTheProblem() async throws {
        let rig = try connected()
        rig.http.statuses["https://tv.example/api/companion/now"] = 401
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertNil(model.now)
        XCTAssertTrue(model.tokenProblem)
        model.setActive(false)
    }

    /// Revisión del 28 nov: la TV pide la llave del aparato (`device_key_required`): el control dice que hay que volver a
    /// conectarlos, no «Tu Orbital no contesta» con un «Reintentar» que nunca sirve.
    func testAMissingDeviceKeyIsAPairingProblemNotUnreachable() async throws {
        let rig = try connected()
        rig.http.statuses["https://tv.example/api/companion/now"] = 401
        rig.http.json["https://tv.example/api/companion/now"] = .object(["code": .string("device_key_required")])
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertTrue(model.tokenProblem)
        XCTAssertFalse(model.unreachable)
        model.setActive(false)
    }

    func testUnreachableOrbitalHidesTheCardWithoutError() async throws {
        let rig = try connected()
        // Sin JSON para esa URL: FakeHTTP contesta 404 (como una Orbital de otra versión).
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        model.setActive(true)
        try await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertNil(model.now)
        XCTAssertFalse(model.tokenProblem)
        model.setActive(false)
    }

    func testControlUpdatesAtOnceAndIgnoresASecondTapWhileBusy() async throws {
        let rig = try connected()
        let playing: JSON = .object(["kind": .string("movie"), "live": .bool(false), "title": .string("Interstellar"),
                                     "position": .int(10), "duration": .int(100), "paused": .bool(true)])
        rig.http.json["https://tv.example/api/companion/player"] = .object(["playing": playing])
        rig.http.delays["https://tv.example/api/companion/player"] = 30
        let model = TVNowModel(rig.services)
        async let first: Bool = model.control("toggle")
        try await Task.sleep(nanoseconds: 5_000_000)
        XCTAssertTrue(model.busy)
        await model.control("toggle")  // llega mientras la primera sigue en vuelo: se ignora
        await first
        XCTAssertFalse(model.busy)
        XCTAssertEqual(model.now?.paused, true)
        XCTAssertEqual(rig.http.bodies("https://tv.example/api/companion/player").count, 1)
    }

    /// El control completo: cada tecla y el texto van a la consola como si fueran del mando.
    func testTheFullRemoteSendsKeysAndText() async throws {
        let rig = try connected()
        rig.http.json["https://tv.example/api/companion/input"] = ["ok": true, "target": "ui"]
        rig.http.json["https://tv.example/api/companion/text"] = ["ok": true]
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        await model.press(.right)
        await model.press(.select)
        await model.type("dune", submit: true)
        let sent = rig.http.bodies("https://tv.example/api/companion/input").compactMap { JSON.parse($0)?["action"]?.string }
        XCTAssertEqual(sent, ["right", "select"])
        let text = try XCTUnwrap(rig.http.bodies("https://tv.example/api/companion/text").first.flatMap { JSON.parse($0) })
        XCTAssertEqual(text["text"]?.string, "dune")
        XCTAssertEqual(text["submit"]?.bool, true)
        XCTAssertFalse(model.remoteOutdated)
    }

    /// Una consola de antes (sin la ruta): el pad se esconde y se avisa que hay que actualizarla.
    func testAnOlderOrbitalHidesThePad() async throws {
        let rig = try connected()   // /api/companion/input no se registra: 404, como una versión anterior
        let model = TVNowModel(rig.services, intervalSeconds: 0.01)
        await model.press(.up)
        XCTAssertTrue(model.remoteOutdated)
    }
}
