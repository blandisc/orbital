import XCTest
@testable import OrbitalCore

/// «Buscar más subtítulos» desde el control (SB1-A · SB2-B · SB3-A, 30 nov 2026): los nueve ejemplos de la TV pasan por lo mismo
/// que usa la app.
extension ContractFixturesTests {
    func testTheFullListComesInTheTVsOrder() async throws {
        let list = try await remote(try FixtureTV("companion_subtitles")).subtitles()
        XCTAssertEqual(list.language, "es")
        XCTAssertEqual(list.languageName, "Español")
        XCTAssertFalse(list.offline)
        XCTAssertNil(list.notice)
        XCTAssertEqual(list.delayLabel, "A tiempo")
        XCTAssertEqual(list.mine.count, 4, "los de tu idioma, sin «Más opciones»")
        let first = try XCTUnwrap(list.mine.first)
        XCTAssertEqual(first.badge, "Coincide con tu copia")
        XCTAssertEqual(first.release, "Dune.2021.WEBRip-XYZ")
        XCTAssertEqual(first.downloads, 5000)
        XCTAssertFalse(first.fromVideo)
        XCTAssertTrue(list.others.contains { $0.sdh }, "los de sordos van en «Más opciones»")
        XCTAssertTrue(list.others.contains { $0.forced && $0.fromVideo })
        // El puesto (inglés del video, en «Más opciones») siempre sale en la hoja, con los tres mejores de tu idioma.
        XCTAssertEqual(list.current?.id, list.selected)
        let top = list.top(3)
        XCTAssertEqual(top.count, 4)
        XCTAssertEqual(top.first?.id, list.selected)
        XCTAssertEqual(Array(top.dropFirst().map(\.id)), Array(list.mine.prefix(3).map(\.id)))
        XCTAssertEqual(list.othersByLanguage.first?.language, "Español", "tu idioma primero en «Más opciones»")
    }

    func testApplyingOneComesBackSelected() async throws {
        let fixture = try Fixtures.json("contract/companion_subtitles_apply.json")
        let id = try XCTUnwrap(fixture["request"]?["body"]?["id"]?.string)
        let tv = try FixtureTV("companion_subtitles_apply")
        let list = try await remote(tv).subtitles(action: "apply", id: id)
        XCTAssertEqual(list.selected, id)
        XCTAssertEqual(list.current?.selected, true)
        let sent = try XCTUnwrap(JSON.parse(try XCTUnwrap(tv.sent.first?.body)))
        XCTAssertEqual(sent["action"]?.string, "apply")
        XCTAssertEqual(sent["id"]?.string, id)
        XCTAssertGreaterThanOrEqual(tv.sent.first?.timeout ?? 0, 60, "la TV lo baja en ese momento: hasta un minuto")
        let video = try await remote(try FixtureTV("companion_subtitles_apply_video")).subtitles(action: "apply", id: "t:1")
        XCTAssertEqual(video.selected, "t:1")
    }

    func testThisOneDidNotWorkPutsTheNextAndRemembersIt() async throws {
        let after = try await remote(try FixtureTV("companion_subtitles_reject")).subtitles(action: "reject")
        let bad = try XCTUnwrap(after.candidates.first(where: \.bad), "recuerda el que no quedó")
        XCTAssertNotEqual(after.selected, bad.id, "y pone el siguiente")
        XCTAssertEqual(after.current?.selected, true)
        XCTAssertTrue(bad.more, "el que no quedó baja a «Más opciones»")
        let none = try await remote(try FixtureTV("companion_subtitles_reject_no_more")).subtitles(action: "reject")
        XCTAssertEqual(none.message, "No hay más en español")
    }

    func testAdjustTimeSaysItInWords() async throws {
        let tv = try FixtureTV("companion_subtitles_delay")
        let list = try await remote(tv).subtitles(action: "delay", delta: 0.5)
        XCTAssertEqual(list.delay, 0.5)
        XCTAssertEqual(list.delayLabel, "0,5 s después")
        XCTAssertEqual(JSON.parse(try XCTUnwrap(tv.sent.first?.body))?["delta"]?.doubleValue, 0.5)
    }

    func testNoneInYourLanguageOrNoInternetIsSaidAsTheTVSaysIt() async throws {
        let notice = try await remote(try FixtureTV("companion_subtitles_notice")).subtitles()
        XCTAssertEqual(notice.notice, "No hay en español; hay en inglés")
        XCTAssertTrue(notice.mine.isEmpty)
        XCTAssertFalse(notice.top(3).isEmpty, "sin tu idioma, la hoja enseña lo mejor que hay")
        let offline = try await remote(try FixtureTV("companion_subtitles_offline")).subtitles(action: "search")
        XCTAssertTrue(offline.offline)
        XCTAssertEqual(offline.notice, "Sin internet: solo los subtítulos del video")
    }

    func testNothingPlayingSaysWhy() async throws {
        do { _ = try await remote(try FixtureTV("companion_subtitles_409")).subtitles(); XCTFail() }
        catch { XCTAssertEqual(error as? OrbitalRemote.Failure, .refused("No hay nada en la TV ahora mismo")) }
    }
}
