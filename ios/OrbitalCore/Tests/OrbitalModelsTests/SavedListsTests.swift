import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// El «···» de tus listas (G4-A, Fernando, 10 nov 2026: «Vamos con tus sugerencias»).
@MainActor
final class SavedListsTests: XCTestCase {
    let api = "https://api.trakt.tv"

    func movie(_ imdb: String) -> Suggestion { Suggestion(art: imdb, kind: "movie", title: imdb, year: nil, reason: .inWatchlist) }

    func testElOrdenAManoMandaYLoNuevoVaPrimero() {
        let items = ["a", "b", "c", "d"].map(movie)
        XCTAssertEqual(SavedModel.manualOrder(items, ["c", "a", "b"]).map(\.imdb), ["d", "c", "a", "b"])
        XCTAssertEqual(SavedModel.manualOrder(items, nil).map(\.imdb), ["a", "b", "c", "d"])
    }

    func testCambiarNombreYQuienLaVeEsUnPUT() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        rig.http.json["\(api)/users/me/lists/42"] = ["ids": ["trakt": 42]]
        let model = SavedModel(rig.services)
        model.appendList(SavedModel.SavedList(id: "list:42", name: "Viejo"))
        try await model.renameList("list:42", to: "  Terror  ")
        try await model.setPrivacy("list:42", "link")
        let bodies = rig.http.bodies("\(api)/users/me/lists/42").compactMap(JSON.parse)
        XCTAssertEqual(bodies.first?["name"]?.string, "Terror")
        XCTAssertEqual(bodies.last?["privacy"]?.string, "link")
        XCTAssertEqual(model.name(of: "list:42"), "Terror")
        XCTAssertEqual(model.privacies["list:42"], "link")
    }

    func testOrdenarAManoMandaLosRenglonesEnTuOrden() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        rig.http.json["\(api)/users/me/lists/42/items"] = [
            ["id": 7, "movie": ["ids": ["imdb": "tt1"]]], ["id": 8, "movie": ["ids": ["imdb": "tt2"]]], ["id": 9, "show": ["ids": ["imdb": "tt3"]]],
        ]
        rig.http.json["\(api)/users/me/lists/42/items/reorder"] = ["updated": 3]
        let model = SavedModel(rig.services)
        try await model.reorder("list:42", imdbs: ["tt3", "tt1"])
        let body = try XCTUnwrap(rig.http.bodies("\(api)/users/me/lists/42/items/reorder").first.flatMap(JSON.parse))
        XCTAssertEqual(body["rank"]?.array?.compactMap(\.intValue), [9, 7, 8], "lo que no ordenaste se queda al final")
    }

    func testBorrarLaQuitaDeTusListas() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        rig.http.json["\(api)/users/me/lists/42"] = [:]
        rig.http.statuses["\(api)/users/me/lists/42"] = 204
        let model = SavedModel(rig.services)
        model.appendList(SavedModel.SavedList(id: "list:42", name: "Terror"))
        try await model.deleteList("list:42")
        XCTAssertFalse(model.lists.contains { $0.id == "list:42" })
    }

    func testSinTraktNoSeTocaNada() async throws {
        let rig = try ServicesRig(traktLinked: false, traktClientID: "CID")
        let model = SavedModel(rig.services)
        model.appendList(SavedModel.SavedList(id: "list:42", name: "Terror"))
        do { try await model.renameList("list:42", to: "Otro"); XCTFail("debió fallar") } catch {}
        XCTAssertEqual(model.name(of: "list:42"), "Terror")
    }

    /// Si Trakt no guarda el orden nuevo, se regresa el de antes: el iPhone no se queda con uno y Trakt con otro (30 nov 2026).
    func testOrdenQueTraktNoGuardoSeRegresa() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        rig.http.json["\(api)/users/me/lists/42/items"] = [["id": 7, "movie": ["ids": ["imdb": "tt1"]]], ["id": 8, "movie": ["ids": ["imdb": "tt2"]]]]
        rig.http.json["\(api)/users/me/lists/42/items/reorder"] = [:]
        rig.http.statuses["\(api)/users/me/lists/42/items/reorder"] = 500
        let model = SavedModel(rig.services)
        do { try await model.reorder("list:42", imdbs: ["tt2", "tt1"]); XCTFail("debió fallar") } catch {}
        XCTAssertNil(rig.services.kv.data(SavedModel.orderKey("list:42")), "el orden que no llegó a Trakt no se queda")
    }

    /// «Duplicar» que no alcanza a poner los títulos no deja una copia vacía en Trakt (30 nov 2026).
    func testDuplicarQueFallaNoDejaCopiaVacia() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        rig.http.json["\(api)/users/me/lists"] = ["name": "Copia de Terror", "ids": ["trakt": 55]]
        rig.http.json["\(api)/users/me/lists/55/items"] = [:]
        rig.http.statuses["\(api)/users/me/lists/55/items"] = 500
        rig.http.json["\(api)/users/me/lists/55"] = [:]
        rig.http.statuses["\(api)/users/me/lists/55"] = 204
        let model = SavedModel(rig.services)
        model.appendList(SavedModel.SavedList(id: "list:42", name: "Terror"))
        rig.http.prefix["\(api)/users/me/lists/42/items"] = .array([["listed_at": "2026-11-01T10:00:00.000Z", "type": "movie",
                                                                    "movie": ["title": "Uno", "year": 2020, "ids": ["imdb": "tt1", "trakt": 1]]]])
        do { _ = try await model.duplicateList("list:42", name: "Copia de Terror"); XCTFail("debió fallar") } catch {}
        XCTAssertTrue(rig.http.calls.contains("\(api)/users/me/lists/55"), "la copia vacía se borra")
        XCTAssertFalse(model.lists.contains { $0.id == "list:55" })
    }

    /// «Duplicar» justo al abrir la lista (aún cargando) copia sus títulos, no una lista vacía (revisión del 30 nov 2026).
    func testDuplicarMientrasCargaCopiaLosTitulos() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        rig.http.json["\(api)/users/me/lists"] = ["name": "Copia de Terror", "ids": ["trakt": 55]]
        rig.http.json["\(api)/users/me/lists/55/items"] = ["added": ["movies": 1]]
        let model = SavedModel(rig.services)
        model.appendList(SavedModel.SavedList(id: "list:42", name: "Terror"))
        rig.http.prefix["\(api)/users/me/lists/42/items"] = .array([["listed_at": "2026-11-01T10:00:00.000Z", "type": "movie",
                                                                    "movie": ["title": "Uno", "year": 2020, "ids": ["imdb": "tt1", "trakt": 1]]]])
        rig.http.delays["\(api)/users/me/lists/42/items?extended=full"] = 300
        let opening = Task { await model.choose("list:42") }
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(model.loading)
        _ = try await model.duplicateList("list:42", name: "Copia de Terror")
        await opening.value
        let body = try XCTUnwrap(rig.http.bodies("\(api)/users/me/lists/55/items").first.flatMap { String(data: $0, encoding: .utf8) })
        XCTAssertTrue(body.contains("tt1"), "la copia lleva sus títulos")
    }
}
