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

    /// Audio y subtítulos «tuyos» (SA-2) viajan con «Continuar»: se mandan y se leen como en el ejemplo de la TV.
    func testResumeCarriesTheTracksYouChose() async throws {
        let tv = try FixtureTV("companion_resume_tracks_chosen")
        let changes = ["tt0096697": ResumeChoice(videoID: "tt0096697:7:17", source: "Torrentio|ghi|1", audio: .init(language: "es", title: "Latino", chosen: true),
                                                 subtitle: .init(off: true, chosen: true), at: 1_700_000_000),
                       "tt1375666": ResumeChoice(videoID: "tt1375666", source: "Torrentio|jkl|0", audio: .init(language: "en"),
                                                 subtitle: .init(language: "es", chosen: false), at: 1_700_000_000)]
        let resume = try await remote(tv).syncResume(changes, want: ["tt0096697", "tt1375666"])
        let sent = try XCTUnwrap(JSON.parse(try XCTUnwrap(tv.sent.first?.body)))
        XCTAssertEqual(sent["changes"]?["tt0096697"]?["audio"]?["chosen"]?.bool, true, "el audio que pusiste tú")
        XCTAssertEqual(sent["changes"]?["tt0096697"]?["subtitle"]?["chosen"]?.bool, true, "apagados a mano")
        XCTAssertEqual(sent["changes"]?["tt1375666"]?["subtitle"]?["chosen"]?.bool, false)
        XCTAssertNil(sent["changes"]?["tt1375666"]?["audio"]?["chosen"], "sin saberlo, no se manda")
        XCTAssertEqual(resume?["tt0096697"]?.audio?.chosen, true)
        XCTAssertEqual(resume?["tt0096697"]?.subtitle?.chosen, true)
        XCTAssertEqual(resume?["tt0096697"]?.subtitle?.off, true)
        XCTAssertEqual(resume?["tt1375666"]?.audio?.chosen, false)
    }

    /// «Seguir en el iPhone» también dice si la versión la elegiste tú.
    func testInboxChoiceCarriesTheVersionYouChose() throws {
        let json: JSON = ["video_id": "tt0386676:2:5", "source": "Torrentio|abc|3", "source_chosen": true]
        XCTAssertEqual(OrbitalRemote.InboxItem.choice(json)?.sourceChosen, true)
        XCTAssertNil(OrbitalRemote.InboxItem.choice(["video_id": "tt0386676:2:5", "source": "Torrentio|abc|3"])?.sourceChosen)
    }

    /// «Ver en la TV» también dice si la versión la elegiste tú (`PlayRequest.source_chosen` de la TV): solo con la fuente.
    func testWatchOnTheTVCarriesTheVersionYouChose() async throws {
        let tv = try FixtureTV("stremio_play")
        let chosen = ResumeChoice(videoID: "tt0386676:2:5", source: "Torrentio|abc|3", sourceChosen: true)
        try await remote(tv).play(kind: "series", metaID: "tt0386676", videoID: "tt0386676:2:5", title: "The Office", position: 90, choice: chosen)
        let sent = try XCTUnwrap(JSON.parse(try XCTUnwrap(tv.sent.last?.body)))
        XCTAssertEqual(sent["source_key"]?.string, "Torrentio|abc|3")
        XCTAssertEqual(sent["source_chosen"]?.bool, true)
        let picked = ResumeChoice(videoID: "tt0386676:2:5", source: "Torrentio|abc|3")
        try await remote(tv).play(kind: "series", metaID: "tt0386676", videoID: "tt0386676:2:5", title: "The Office", choice: picked)
        XCTAssertNil(try XCTUnwrap(JSON.parse(try XCTUnwrap(tv.sent.last?.body)))["source_chosen"], "sin elegirla, no se manda")
        let noSource = ResumeChoice(videoID: "tt0386676:2:5", source: nil, sourceChosen: true)
        try await remote(tv).play(kind: "series", metaID: "tt0386676", videoID: "tt0386676:2:5", title: "The Office", choice: noSource)
        XCTAssertNil(try XCTUnwrap(JSON.parse(try XCTUnwrap(tv.sent.last?.body)))["source_chosen"], "sin fuente no hay qué elegir")
    }
}
