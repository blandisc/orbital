@testable import OrbitalCore
import XCTest

/// EJ-A (2 dic 2026): cada caja dice cómo está su juego. Lo que antes se veía igual ya no: en pausa, esperando wifi y sin red
/// son tres estados; una bajada que falló no es «se puede bajar»; lo que solo vive en la TV tiene el suyo.
final class GameShelfStateTests: XCTestCase {
    private func state(_ p: PhoneGame.Placement, note: String = "", failed: Bool = false, playable: Bool = true,
                       save: Bool = false) -> GameShelfState {
        GameShelfState.of(placement: p, note: note, failed: failed, playable: playable, saveNeedsLook: save)
    }

    func testStoppedDownloadsSayWhy() {
        XCTAssertEqual(state(.downloading(0.42, stopped: true), note: "pausa"), .paused(0.42))
        XCTAssertEqual(state(.downloading(0.42, stopped: true), note: "espera wifi"), .waitsWifi(0.42))
        XCTAssertEqual(state(.downloading(0.42, stopped: true), note: "sin red"), .offline(0.42))
        XCTAssertEqual(state(.downloading(0.42, stopped: false), note: "bajando"), .downloading(0.42))
        XCTAssertEqual(state(.downloading(0, stopped: false), note: "preparando"), .preparing)
        XCTAssertTrue(GameShelfState.paused(0.4).halted)
        XCTAssertFalse(GameShelfState.downloading(0.4).halted)
    }

    func testFailedIsNotTheSameAsNeverDownloaded() {
        XCTAssertEqual(state(.tv(downloadable: true), failed: true), .failed)
        XCTAssertEqual(state(.tv(downloadable: true)), .canDownload)
        XCTAssertEqual(state(.tv(downloadable: false)), .tvOnly, "lo que solo vive en la TV también dice algo")
    }

    func testOnPhoneAndItsSave() {
        XCTAssertEqual(state(.phone), .ready)
        XCTAssertEqual(state(.phone, save: true), .saveNeedsLook, "una partida por elegir no se ve igual que una al día")
    }

    func testNotYetWinsUnlessItIsAlreadyComing() {
        XCTAssertEqual(state(.tv(downloadable: true), playable: false), .notYet)
        XCTAssertEqual(state(.phone, playable: false), .notYet)
        XCTAssertEqual(state(.downloading(0.3, stopped: false), playable: false), .downloading(0.3), "si ya lo bajas para intentarlo, se ve cómo va")
    }
}
