import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// «Deshacer» justo después de «Guardar» en el mazo, con Trakt conectado (revisión del 30 nov 2026).
@MainActor
final class MatchDeckUndoTests: XCTestCase {
    let api = "https://api.trakt.tv"

    func testDeshacerAntesDeQueTerminaElGuardadoLaSacaAlFinal() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        rig.http.json[stremioGet] = ["result": []]
        rig.http.json["\(api)/users/me/lists"] = [["name": .string(MatchDeckModel.matchListName), "ids": ["trakt": 7]]]
        rig.http.json["\(api)/users/me/lists/7/items"] = ["added": ["movies": 1]]
        rig.http.json["\(api)/users/me/lists/7/items/remove"] = ["deleted": ["movies": 1]]
        rig.http.delays["\(api)/users/me/lists/7/items"] = 1500   // el «agregar» tarda más que la pausa de un segundo entre escrituras
        let pool = ["tt1", "tt2"].map { Suggestion(kind: "movie", imdb: $0, title: $0, poster: "", wide: "", reason: .popular) }
        let model = MatchDeckModel(rig.services, pool: pool, watched: { [] })
        await model.load()
        let top = try XCTUnwrap(model.cards.first)
        var saveDone = false
        let saving = Task { await model.save(top); saveDone = true }
        for _ in 0..<100 where !rig.http.calls.contains("\(api)/users/me/lists/7/items") { try await Task.sleep(nanoseconds: 5_000_000) }
        await model.undo(top)
        XCTAssertTrue(saveDone, "el «quitar» espera a que llegue el «agregar»: si no, el agregar tardío la deja en la lista")
        let calls = rig.http.calls.filter { $0.hasPrefix("\(api)/users/me/lists/7/items") }
        XCTAssertEqual(calls.last, "\(api)/users/me/lists/7/items/remove")
        await saving.value
    }
}
