import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// SL-1, revisión 5: con tu copia de Mi media (`ownCopy`), el número de tu OneDrive (`ownIndex`) y el de la lista de
/// Real-Debrid (`sourceIndex`) no se mezclan.
@MainActor
extension SlowVersionPlayerTests {
    func ownCopyRig() throws -> (Rig, Source) {
        let rig = try Rig()
        rig.http.json[Self.streamsURL] = ["streams": [
            .object(["name": "T\n1080p [RD+]", "title": "Show.S01E01.1080p.WEB-DL\n💾 2 GB", "url": "https://rd.example/web.mkv"]),
            .object(["name": "T\n720p [RD+]", "title": "Show.S01E01.720p.BluRay\n💾 1 GB", "url": "https://rd.example/bluray.mkv"]),
        ]]
        rig.settings.update { $0.audio = "en"; $0.subtitles = "en" }
        let own = OneDriveLibrary.source(OneDriveFile(id: "f1", name: "Show.S01E01.2160p.mkv", path: "Series/Show.S01E01.2160p.mkv", size: 5_000_000_000,
                                                      info: OneDriveName(kind: "series", title: "Show", season: 1, episode: 1)),
                                         url: URL(string: "https://onedrive.example/own.mkv")!)
        return (rig, own)
    }

    /// Tu copia no está a la mano y se cae a Real-Debrid con la versión de «Continuar» que elegiste: esa queda tuya por su huella
    /// (su número es de la lista de Real-Debrid); si también falla, a tu OneDrive se le vuelve a pedir la tuya (`ownIndex`), nunca
    /// ese número.
    func testYourOwnCopyNeverGetsARealDebridNumber() async throws {
        let (rig, _) = try ownCopyRig()
        let found = try await rig.finder.find(kind: "series", videoID: "tt0386676:1:1", prefs: Preferences(audio: "en"))
        let bluray = try XCTUnwrap(found.first { $0.release.contains("BluRay") })
        rig.titlePrefs.remember(metaID: "tt0386676", choice: ResumeChoice(videoID: "tt0386676:1:1", source: bluray.key, sourceChosen: true), share: false)
        let asked = Asked()
        rig.model.ownSource = { _, preferred in await asked.add(preferred); return nil }
        var request = rig.request()
        request.ownCopy = true; request.ownIndex = 7
        await rig.model.begin(request)
        XCTAssertEqual(rig.model.source?.key, bluray.key, "precondición: la de Real-Debrid que elegiste")
        XCTAssertEqual(rig.model.request?.sourceKey, bluray.key, "tuya por su huella")
        XCTAssertTrue(rig.model.playingYourPick)
        let before = await asked.all.count
        XCTAssertGreaterThanOrEqual(before, 1, "al abrir se le pidió a tu OneDrive")
        await rig.model.handle(rig.playing(0, state: .failed("403")))
        await rig.model.waitForTransition()
        XCTAssertEqual(rig.model.request?.ownIndex, 7, "tu copia sigue siendo la 7 de tu OneDrive")
        let preferred = await asked.all
        XCTAssertGreaterThan(preferred.count, before, "al fallar, a tu OneDrive se le vuelve a pedir: \(preferred)")
        XCTAssertTrue(preferred.allSatisfy { $0 == 7 }, "a tu OneDrive solo se le pide la tuya: \(preferred)")
    }

    /// Con tu copia, un número suelto en `sourceIndex` (de antes) no hace «tuya» la versión con ese número en Real-Debrid.
    func testWithYourCopyANumberAloneIsNotYourPick() async throws {
        let (rig, _) = try ownCopyRig()
        rig.model.ownSource = { _, _ in nil }
        var request = rig.request()
        request.ownCopy = true; request.sourceIndex = 1
        await rig.model.begin(request)
        await playOn(rig, at: 300)
        XCTAssertNotNil(rig.model.source)
        XCTAssertFalse(rig.model.playingYourPick, "sin huella, con tu copia el número no dice cuál elegiste")
    }
}

/// Lo que se le pidió a tu OneDrive.
actor Asked {
    private(set) var all: [Int?] = []
    func add(_ value: Int?) { all.append(value) }
}
