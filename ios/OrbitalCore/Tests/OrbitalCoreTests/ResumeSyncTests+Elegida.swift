import XCTest
@testable import OrbitalCore

/// SL-1: «la elegiste tú» viaja con «Continuar» (`source_chosen`): en el iPad o la Mac, la versión que elegiste en el iPhone no
/// se cambia sola por una más rápida.
extension ResumeSyncTests {
    func testLaVersionQueElegisteSigueSiendoTuyaEnOtroAparato() async {
        let tv = FakeResumeOrbital(), phone = device(tv), mac = device(tv)
        phone.remember(metaID: "tt1", choice: ResumeChoice(videoID: "tt1:1:1", source: "A", sourceChosen: true), now: Date(timeIntervalSince1970: 1000))
        await phone.syncResume()
        XCTAssertEqual(tv.saved["tt1"]?["source_chosen"]?.bool, true, "se manda")
        await mac.syncResume(want: ["tt1"])
        XCTAssertEqual(mac.resumeChoice(metaID: "tt1", videoID: "tt1:1:1")?.sourceChosen, true, "y llega")
    }

    /// Lo que puso la app, o lo de una TV que no lo manda, no se vuelve «tuyo».
    func testSinSourceChosenNoEsTuya() async {
        let tv = FakeResumeOrbital(), phone = device(tv), mac = device(tv)
        phone.remember(metaID: "tt1", choice: ResumeChoice(videoID: "tt1:1:1", source: "A"), now: Date(timeIntervalSince1970: 1000))
        await phone.syncResume()
        XCTAssertNil(tv.saved["tt1"]?["source_chosen"])
        await mac.syncResume(want: ["tt1"])
        XCTAssertNotEqual(mac.resumeChoice(metaID: "tt1", videoID: "tt1:1:1")?.sourceChosen, true)
    }
}
