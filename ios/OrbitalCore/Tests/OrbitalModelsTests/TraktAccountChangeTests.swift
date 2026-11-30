import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// Revisión del 28 nov 2026: conectar otra cuenta de Trakt no mezcla lo de la anterior.
@MainActor
final class TraktAccountChangeTests: XCTestCase {
    /// 30 nov 2026: cambiar tu nombre visible en trakt.tv (o un portal de Wi‑Fi que contesta otra cosa) no es otra cuenta:
    /// tu biblioteca y lo pendiente se quedan. Y al actualizar, la llave vieja (con el nombre visible) se adopta sin borrar.
    func testChangingYourDisplayNameKeepsYourLibrary() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        rig.services.kv.set("trakt-account", data: Data("Fernando Iracheta".utf8))   // lo que guardaba la versión anterior
        rig.http.json["https://api.trakt.tv/users/settings"] = ["user": ["username": "fer", "name": "Fernando Iracheta", "ids": ["slug": "fer"]]]
        let model = SettingsModel(rig.services)
        _ = rig.services.library.update("tt1160419", make: { LibraryMerge.make("tt1160419", kind: "movie", name: "Dune") }) { $0.seen.insert("tt1160419") }
        rig.services.traktOutbox.enqueue(.rating(imdb: "tt1", series: false, 8))
        await model.loadTraktName()
        rig.http.json["https://api.trakt.tv/users/settings"] = ["user": ["username": "fer", "name": "Fer", "ids": ["slug": "fer"]]]
        await model.loadTraktName()
        rig.http.json["https://api.trakt.tv/users/settings"] = ["user": ["vip": false]]   // sin saber quién eres
        await model.loadTraktName()
        rig.http.json["https://api.trakt.tv/users/settings"] = ["user": ["username": "fer", "name": "Fer", "ids": ["slug": "fer"]]]
        await model.loadTraktName()
        XCTAssertNotNil(rig.services.library.entry("tt1160419"))
        XCTAssertEqual(rig.services.traktOutbox.pending.count, 1)
    }

    func testAnotherAccountDropsWhatWaitedForTheOldOne() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        let model = SettingsModel(rig.services)
        await model.forgetIfAnotherAccount("ana")
        rig.services.traktOutbox.enqueue(.rating(imdb: "tt1", series: false, 8))
        await model.forgetIfAnotherAccount("ana")
        XCTAssertEqual(rig.services.traktOutbox.pending.count, 1, "la misma cuenta: lo pendiente se queda")
        await model.forgetIfAnotherAccount("beto")
        XCTAssertTrue(rig.services.traktOutbox.pending.isEmpty, "otra cuenta: no se manda a esta lo de la anterior")
    }

    /// Otra cuenta no hereda lo visto, «Seguir viendo», las escondidas, lo visto de Decide ni lo guardado del mazo (30 nov 2026).
    func testAnotherAccountDoesNotInheritWhatYouWatched() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        let model = SettingsModel(rig.services)
        await model.forgetIfAnotherAccount("ana")
        _ = rig.services.library.update("tt1160419", make: { LibraryMerge.make("tt1160419", kind: "movie", name: "Dune") }) {
            $0.seen.insert("tt1160419"); $0.position = 600; $0.duration = 9_000; $0.updatedAt = 1
        }
        for key in [ForYou.hiddenKey, ForYou.unfollowedKey, DecideModel.watchedKey, MatchDeckModel.savedKey] {
            rig.services.kv.set(key, data: try JSONEncoder().encode(["tt0386676"]))
        }
        await model.forgetIfAnotherAccount("ana")
        XCTAssertNotNil(rig.services.library.entry("tt1160419"), "la misma cuenta: se queda")
        await model.forgetIfAnotherAccount("beto")
        XCTAssertNil(rig.services.library.entry("tt1160419"), "lo visto y a medias de la otra cuenta se va")
        for key in [ForYou.hiddenKey, ForYou.unfollowedKey, DecideModel.watchedKey, MatchDeckModel.savedKey] {
            XCTAssertNil(rig.services.kv.data(key), key)
        }
    }

    /// Ni lo de Guardado: el orden a mano, la lista abierta, la foto del tablero ni sus listas sin conexión (revisión del 30 nov).
    func testAnotherAccountDoesNotInheritYourSavedLists() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        let model = SettingsModel(rig.services)
        await model.forgetIfAnotherAccount("ana")
        rig.services.traktOutbox.remember(lists: [("103", "Para ver con Ana")])
        let keys = [SavedModel.orderKey(SavedModel.watchlist), SavedModel.orderKey("list:103"), SavedModel.selectedKey, SavedModel.snapshotKey]
        for key in keys { rig.services.kv.set(key, data: Data("x".utf8)) }
        await model.forgetIfAnotherAccount("beto")
        for key in keys { XCTAssertNil(rig.services.kv.data(key), key) }
        XCTAssertTrue(rig.services.traktOutbox.cachedLists.isEmpty, "las listas de la otra cuenta no se ofrecen sin conexión")
    }

    /// Desconectar Trakt: tu historial del iPhone se queda; las notas de Trakt ya no se enseñan y lo nuevo va al iPhone.
    func testUnlinkingKeepsTheLibraryButNotTraktNotes() async throws {
        let rig = try ServicesRig(traktLinked: true, traktClientID: "CID")
        _ = rig.services.library.update("tt1160419", make: { LibraryMerge.make("tt1160419", kind: "movie", name: "Dune") }) { $0.seen.insert("tt1160419") }
        rig.services.kv.set(NotesModel.vipKey, data: Data("1".utf8))
        rig.services.kv.set(DecideModel.watchedKey, data: try JSONEncoder().encode(["tt1"]))
        let notes = NotesModel(rig.services)
        XCTAssertTrue(notes.savesInTrakt)
        await SettingsModel(rig.services).unlinkTrakt()
        XCTAssertNotNil(rig.services.library.entry("tt1160419"), "lo tuyo del iPhone se queda")
        XCTAssertNil(rig.services.kv.data(DecideModel.watchedKey))
        await notes.load()
        XCTAssertFalse(notes.savesInTrakt, "sin Trakt, las notas van al iPhone")
    }
}
