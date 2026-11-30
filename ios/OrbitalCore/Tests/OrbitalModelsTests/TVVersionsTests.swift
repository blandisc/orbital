import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// «Ver» del control: si la TV pasa al siguiente capítulo mientras se piden las versiones, se usan las del capítulo nuevo; lo
/// que llega tarde del anterior no se pone ni deja la hoja en error (30 nov 2026).
@MainActor
final class TVVersionsTests: XCTestCase {
    let base = "https://tv.example/api"

    func playing(_ episode: Int) -> JSON {
        .object(["playing": ["kind": "series", "meta_id": "tt1", "video_id": .string("tt1:1:\(episode)"), "title": "Serie",
                             "position": 10, "duration": 1_300]])
    }

    func testAnOldEpisodeAnswerDoesNotWinOverTheNewOne() async throws {
        let rig = try ServicesRig()
        rig.services.settings.update { $0.orbitalAddress = "tv.example"; $0.orbitalEnabled = true }
        rig.secrets.set(SecretKey.orbitalToken, "tok")
        let first = "\(base)/stremio/sources?kind=series&id=tt1&video=tt1:1:1"
        let second = "\(base)/stremio/sources?kind=series&id=tt1&video=tt1:1:2"
        rig.http.json[first] = ["sources": []]
        rig.http.json[second] = ["sources": []]
        rig.http.delays[first] = 400
        rig.http.json["\(base)/companion/now"] = playing(1)
        let model = TVNowModel(rig.services)
        await model.refreshNow()
        let slow = Task { await model.loadVersions() }
        try await Task.sleep(nanoseconds: 50_000_000)
        rig.http.json["\(base)/companion/now"] = playing(2)
        await model.refreshNow()
        XCTAssertEqual(model.now?.videoID, "tt1:1:2")
        await model.loadVersions()
        XCTAssertEqual(model.versions?.id, "tt1:1:2", "las del capítulo nuevo")
        await slow.value
        XCTAssertEqual(model.versions?.id, "tt1:1:2", "las del anterior, que llegaron tarde, no las pisan")
        XCTAssertFalse(model.versionsFailed)
        XCTAssertFalse(model.versionsLoading)
    }

    /// Cambiar el modo de energía: un vistazo a la consola que salió antes no regresa el modo viejo (30 nov 2026).
    func testAnOldConsoleLookDoesNotUndoThePowerMode() async throws {
        let rig = try ServicesRig()
        rig.services.settings.update { $0.orbitalAddress = "tv.example"; $0.orbitalEnabled = true }
        rig.secrets.set(SecretKey.orbitalToken, "tok")
        let url = "\(base)/companion/console"
        rig.http.json[url] = ["power_mode": "balanced"]
        let model = TVNowModel(rig.services)
        await model.refreshConsole()
        XCTAssertEqual(model.console?.powerMode, "balanced")
        rig.http.delays[url] = 400
        let slow = Task { await model.refreshConsole() }
        try await Task.sleep(nanoseconds: 50_000_000)
        rig.http.delays[url] = nil
        rig.http.json[url] = ["power_mode": "performance"]
        await model.setConsole(powerMode: "performance")
        XCTAssertEqual(model.console?.powerMode, "performance")
        rig.http.json[url] = ["power_mode": "balanced"]   // lo que trae el vistazo viejo
        await slow.value
        XCTAssertEqual(model.console?.powerMode, "performance", "el vistazo de antes no regresa el modo viejo")
    }

    /// Siri con la app en segundo plano horas después: si la TV ya no tiene nada, «descárgalo» no baja lo de antes (30 nov 2026).
    func testAnOldAnswerIsNotTrustedWhenAskingAgainHoursLater() async throws {
        let rig = try ServicesRig()
        rig.services.settings.update { $0.orbitalAddress = "tv.example"; $0.orbitalEnabled = true }
        rig.secrets.set(SecretKey.orbitalToken, "tok")
        rig.http.json["\(base)/companion/now"] = playing(1)
        let model = TVNowModel(rig.services)
        await model.refreshNow()
        XCTAssertNotNil(model.now)
        model.fetchedAt = Date().addingTimeInterval(-3 * 3600)
        rig.http.json["\(base)/companion/now"] = .object([:])   // ya no hay nada en la TV
        await model.refreshNow()
        XCTAssertNil(model.now, "lo de hace horas no se da por bueno")
        model.fetchedAt = Date().addingTimeInterval(-3 * 3600)
        rig.http.json["\(base)/companion/now"] = playing(2)
        await model.refreshNow()
        rig.http.offline = true
        model.fetchedAt = Date().addingTimeInterval(-3 * 3600)
        await model.refreshNow()
        XCTAssertNil(model.now, "y si la TV no contesta, tampoco")
    }
}

