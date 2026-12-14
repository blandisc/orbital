import XCTest
@testable import OrbitalCore

/// «La elegiste tú» viaja con «Continuar» (`source_chosen`, d190e5be3): el iPhone lo manda como lo espera la TV y lo lee de vuelta.
extension ContractFixturesTests {
    func testResumeCarriesTheVersionYouChose() async throws {
        let tv = try FixtureTV("companion_resume_source_chosen")
        let latino = ResumeChoice.Track(language: "es", title: "Latino")
        let changes = ["tt0386676": ResumeChoice(videoID: "tt0386676:2:5", source: "Torrentio|abc|3", audio: latino, subtitle: .init(off: true), at: 1_700_000_000, sourceChosen: true),
                       "tt0903747": ResumeChoice(videoID: "tt0903747:1:1", source: "Torrentio|def|0", at: 1_700_000_000)]
        let resume = try await remote(tv).syncResume(changes, want: ["tt0386676", "tt0903747"])
        let sent = try XCTUnwrap(JSON.parse(try XCTUnwrap(tv.sent.first?.body)))
        XCTAssertEqual(sent["changes"]?["tt0386676"]?["source_chosen"]?.bool, true, "se manda como en el ejemplo")
        XCTAssertNil(sent["changes"]?["tt0903747"]?["source_chosen"], "sin elegirla, no se manda (la TV lo toma como false)")
        XCTAssertEqual(resume?["tt0386676"]?.sourceChosen, true)
        XCTAssertEqual(resume?["tt0386676"]?.source, "Torrentio|abc|3")
        XCTAssertEqual(resume?["tt0903747"]?.sourceChosen, false)
    }

    /// «Seguir en el iPhone» también dice si la versión la elegiste tú.
    func testInboxChoiceCarriesTheVersionYouChose() throws {
        let json: JSON = ["video_id": "tt0386676:2:5", "source": "Torrentio|abc|3", "source_chosen": true]
        XCTAssertEqual(OrbitalRemote.InboxItem.choice(json)?.sourceChosen, true)
        XCTAssertNil(OrbitalRemote.InboxItem.choice(["video_id": "tt0386676:2:5", "source": "Torrentio|abc|3"])?.sourceChosen)
    }
}
