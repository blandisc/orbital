import XCTest
@testable import OrbitalCore
@testable import OrbitalModels

/// «Elegir versión» con las versiones reales de Intensa-Mente 2 (Torrentio, octubre de 2026).
@MainActor
final class VersionRowsTests: XCTestCase {
    func source(_ i: Int, _ res: String, _ first: String, gb: Double, site: String, flags: String = "", cached: Bool = true) -> Source {
        let stream: JSON = .object(["name": .string("Torrentio\n\(res)\(cached ? " [RD+]" : "")"), "title": .string("\(first)\n👤 10 💾 \(gb) GB ⚙️ \(site)\n\(flags)"),
                                    "url": .string("https://rd.example/\(i).mkv")])
        return Streams.parse(stream, addon: "Torrentio", transportURL: "", index: i, origin: TitleOrigin(language: "en", country: "United States", year: 2024))
    }

    func testOnlyExplicitExtraTracksAreListedOnce() {
        var item = source(1, "1080p", "IntensaMente.2.2024.1080p-Dual-Lat", gb: 2.93, site: "Cinecalidad")
        func option(_ evidence: AudioLanguage.Evidence) -> VersionOption {
            SourcesModel.option(item, code: "es-419", evidence: evidence, limitGB: 5, recommended: true)
        }
        XCTAssertTrue(option(.name).unnamedSecondAudio)
        XCTAssertEqual(option(.name).alsoHas, [])
        XCTAssertEqual(AllSources.languageEvidence(item).map(\.code), ["es-419"])
        XCTAssertEqual(AllSources.languageCodes(item), ["es-419"])
        let dual = SourcesModel.languageRows([item], prefs: Preferences(), limitGB: 5)
        XCTAssertEqual((dual.main + dual.more).map(\.code), ["es-419"])
        item = source(2, "4k", "Inside.Out.2.2024.2160p.WEB-DL.ENG.LATINO", gb: 17.72, site: "TorrentGalaxy")
        XCTAssertEqual(option(.name).alsoHas, ["en"])
        item.audio = [.init("es-419", .name), .init("en", .original), .init("ja", .maybe)]
        XCTAssertEqual(option(.name).alsoHas, [])
        item.audio += [.init("en", .name), .init("en", .name)]
        XCTAssertEqual(option(.name).alsoHas, ["en"])
        XCTAssertFalse(option(.name).unnamedSecondAudio)
        item.audio += [.init("fr", .checked)]
        XCTAssertEqual(option(.checked).alsoHas, ["fr"])
        XCTAssertFalse(option(.checked).unnamedSecondAudio)
    }

    func testOrderingBucketsAreNotPlaybackFacts() throws {
        func option(_ name: String) throws -> VersionOption {
            let input: JSON = .object(["name": .string("Torrentio"), "title": .string(name),
                                       "url": .string("https://example.invalid/test.mkv")])
            let parsed = Streams.parse(input, addon: "Torrentio", transportURL: "", index: 0, origin: nil)
            let rows = SourcesModel.languageRows([parsed], prefs: Preferences(), limitGB: 5)
            return try XCTUnwrap((rows.main + rows.more).first?.options.first)
        }
        let unknown = try option("Film.2025.WEB-DL")
        XCTAssertFalse(unknown.showsLanguage)
        XCTAssertNil(unknown.reportedQuality)
        XCTAssertNil(unknown.sizeGB)
        let anime = try option("Film.2025.1440p.LATINO")
        XCTAssertTrue(anime.showsLanguage)
        XCTAssertEqual(anime.quality, "1080p")
        XCTAssertEqual(anime.reportedQuality, "1440p")
        XCTAssertEqual(try option("Film.2025.2160p.LATINO").reportedQuality, "4K")
    }

    func testRowsByLanguageWithTheBestOfEachQuality() {
        let all = [
            source(1, "4k", "Inside.Out.2.2024.2160p.WEB-DL.DV.HDR10.PLUS.ENG.LATINO.DDP5.1.Atmos.H265-BEN.THE.MEN", gb: 17.72, site: "TorrentGalaxy", flags: "🇬🇧 🇲🇽"),
            source(2, "1080p", "IntensaMente.2.2024.1080p-Dual-Lat", gb: 2.93, site: "Cinecalidad", flags: "🇲🇽"),
            source(3, "1080p", "IntensaMente 2 (2024) 1080p WEBDL LAT - ZeiZ", gb: 12.32, site: "Cinecalidad", flags: "🇲🇽"),
            source(4, "4k", "Inside.Out.2.2024.2160p.WEB-DL.DDP5.1.Atmos.DV.HDR.H.265-FLUX[TGx]", gb: 16.65, site: "TorrentGalaxy"),
            source(5, "1080p", "Inside Out 2 2024 1080p BluRay", gb: 1.78, site: "YTS"),
            source(6, "1080p", "Del reves 2 (Inside Out 2) (2024) [Bluray 1080p][Esp]", gb: 6.73, site: "Wolfmax4k", flags: "🇪🇸"),
            source(7, "4k", "Inside Out 2 2024 Bluray 2160p AV1 HDR10 EN/FR/ES OPUS 7.1-UH [UserHEVC]", gb: 6.43, site: "1337x", flags: "🇬🇧 🇪🇸 🇫🇷", cached: false),
            source(8, "1080p", "Izvrnuto.obrnuto.2.(2024).1080p.x265.hrvatski", gb: 3.03, site: "1337x", flags: "🇭🇷"),
            source(9, "720p", "Inside Out 2 (Intensa-mente 2) (2024) ts-hq lat.mp4", gb: 1.94, site: "Cinecalidad", flags: "🇲🇽"),
        ]
        let prefs = Preferences(audio: "es", quality: "1080p", spanish: "es-419")
        let ranked = Streams.rank(all, prefs: prefs, kind: "movie")
        let rows = SourcesModel.languageRows(ranked, prefs: prefs, limitGB: 5)
        XCTAssertEqual(rows.main.map(\.code), ["es-419", "es", "en", "es-ES"], "latino, español que no dice cuál y tu orden: el original (inglés) y castellano")
        let latino = rows.main[0]
        XCTAssertTrue(latino.yours)
        XCTAssertEqual(latino.options.map(\.quality), ["4K", "1080p"], "solo las calidades que hay")
        let latino1080 = latino.options[1]
        XCTAssertEqual(latino1080.others.count, 1, "la otra latina de 1080p va en «Otras»")
        XCTAssertTrue(rows.main[2].original)
        XCTAssertEqual(rows.main[3].options.first?.evidence, .site, "[Esp] de Wolfmax4k: castellano, lo dice el sitio")
        XCTAssertEqual(Set(rows.more.map(\.code)), ["fr", "hr"], "los demás idiomas, aparte")
        XCTAssertTrue(rows.main.flatMap(\.options).contains { $0.recommended }, "la recomendada se marca")
        XCTAssertEqual(ranked.first.flatMap { Streams.playingLanguage($0, prefs)?.code }, "es-419", "la recomendada suena en latino")
    }

    /// Lo que hay que pedir no se esconde detrás de lo que arranca al instante (Fernando, 3 nov, probando la 1729: «no
    /// encuentro nada que no esté al instante»): «Por idioma» solo enseñaba la mejor de cada idioma y calidad, y la que
    /// arranca al instante siempre gana (+1000 contra −400). Las «[RD download]» van en su grupo, una por idioma y calidad.
    func testWhatMustBeRequestedIsNotBuriedUnderTheInstantOnes() {
        func pending(_ i: Int, _ res: String, _ first: String, flags: String) -> Source {
            let hash = String(repeating: String(i), count: 40)
            let stream: JSON = .object(["name": .string("[RD download] Torrentio\n\(res)"), "title": .string("\(first)\n👤 3 💾 40 GB ⚙️ 1337x\n\(flags)"),
                                        "url": .string("https://torrentio.strem.fun/resolve/realdebrid/KEY/\(hash)/null/0/\(first).mkv")])
            return Streams.parse(stream, addon: "Torrentio", transportURL: "", index: 100 + i, origin: TitleOrigin(language: "en", country: "United States", year: 2024))
        }
        let all = [
            source(1, "4k", "Inside.Out.2.2024.2160p.WEB-DL.DV.HDR10.PLUS.ENG.LATINO.DDP5.1.Atmos.H265-BEN.THE.MEN", gb: 17.72, site: "TorrentGalaxy", flags: "🇬🇧 🇲🇽"),
            source(2, "1080p", "IntensaMente.2.2024.1080p-Dual-Lat", gb: 2.93, site: "Cinecalidad", flags: "🇲🇽"),
            pending(3, "4k", "Inside.Out.2.2024.2160p.BluRay.REMUX.LATINO.ENG.TrueHD.Atmos", flags: "🇬🇧 🇲🇽"),
            pending(4, "1080p", "IntensaMente.2.2024.1080p.BluRay.LATINO", flags: "🇲🇽"),
            pending(5, "720p", "Inside.Out.2.2024.720p.WEB.ENG", flags: "🇬🇧"),
        ]
        let prefs = Preferences(audio: "es", quality: "1080p", spanish: "es-419")
        let ranked = Streams.rank(all, prefs: prefs, kind: "movie")
        let rows = SourcesModel.languageRows(ranked, prefs: prefs, limitGB: 5)
        XCTAssertTrue(rows.main[0].options.allSatisfy { $0.cached }, "en latino, las chips son las de al instante: las otras quedaban tapadas")
        let request = SourcesModel.toRequest(ranked, shown: rows.main + rows.more, prefs: prefs, limitGB: 5)
        XCTAssertEqual(request.map(\.option.id), [103, 104], "la inglesa de 720p ya es la chip de su fila: no se repite")
        XCTAssertEqual(request.map(\.code), ["es-419", "es-419"])
        XCTAssertTrue(request.allSatisfy { $0.option.speed == .cloudMustDownload })
        XCTAssertNotNil(ranked.first { $0.index == 103 }?.torrent, "se puede pedir esa misma")
    }
}
