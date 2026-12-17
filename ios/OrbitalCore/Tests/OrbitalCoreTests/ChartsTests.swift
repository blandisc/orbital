import XCTest
@testable import OrbitalCore

/// Las listas con puesto calculadas en el iPhone: la misma cuenta que `orbital/library/charts.py` en la TV.
final class ChartsTests: XCTestCase {
    private func html(_ name: String) throws -> Data { try Data(contentsOf: Fixtures.root.appendingPathComponent("charts/\(name)")) }

    private func charts(_ http: FakeHTTP, kv: KeyValueStore = InMemoryKeyValueStore(), clock: Clock = Clock()) -> Charts {
        Charts(http: http, tmdb: nil, cinemeta: Cinemeta(http: http), kv: kv, region: { "MX" }, clock: { clock.now })
    }

    func testParsesTheNetflixPageTableAndItsWeeks() throws {
        let page = Charts.parseNetflixPage(String(decoding: try html("netflix_mexico_tv.html"), as: UTF8.self))
        XCTAssertEqual(page.rows.count, 10)
        XCTAssertEqual(page.rows.first?.rank, 1)
        XCTAssertEqual(page.rows.first?.title, "Below: Limited Series")
        XCTAssertEqual(page.weeks.last, "2026-10-11", "la semana que enseña la página")
        XCTAssertEqual(page.weeks.dropLast().last, "2026-10-04", "y la anterior, para el sube y baja")
    }

    func testNetflixKeepsTheOfficialImageAtAnUnidentifiedRank() async throws {
        let http = FakeHTTP()
        let page = #"<tr><td><span class="rank">06</span><img class="desktop-only" src="https://dnm.nflximg.net/raw.jpg?a=1&amp;b=2"/><button>Raw: December 7</button></td><td data-uia="top10-table-row-weeks">1</td></tr>"#
        http.raw["https://www.netflix.com/tudum/top10/mexico/tv"] = Data(page.utf8)
        let source = ForYou(trakt: nil, tmdb: nil, charts: charts(http), region: { "MX" }, kv: InMemoryKeyValueStore())
        let ranked = try await source.rankedChart(listID: "chart:netflix", kind: "series")
        XCTAssertTrue(ranked.items.isEmpty)
        let gap = try XCTUnwrap(ranked.gaps.first)
        XCTAssertEqual(gap.rank, 6)
        XCTAssertEqual(gap.poster, "https://dnm.nflximg.net/raw.jpg?a=1&b=2")
    }

    func testTheSeasonIsTakenOffToFindTheShow() {
        XCTAssertEqual(Charts.showTitle("Below: Limited Series"), "Below")
        XCTAssertEqual(Charts.showTitle("Physical 100: Mexico: Season 1"), "Physical 100: Mexico")
        XCTAssertEqual(Charts.showTitle("Monster: The Lizzie Borden Story: Season 1"), "Monster: The Lizzie Borden Story")
        XCTAssertEqual(Charts.showTitle("Animals"), "Animals")
    }

    func testMovementAgainstTheWeekBeforeLikeTheTV() {
        let latest = [Charts.NetflixRow(rank: 1, title: "A", weeks: 1), Charts.NetflixRow(rank: 2, title: "B", weeks: 3), Charts.NetflixRow(rank: 3, title: "C", weeks: 2)]
        let previous = [Charts.NetflixRow(rank: 1, title: "B", weeks: 2), Charts.NetflixRow(rank: 5, title: "C", weeks: 1)]
        let marked = Charts.withMovement(latest, previous: previous)
        XCTAssertEqual(marked.map(\.movement), [nil, -1, 2])
        XCTAssertEqual(marked.map(\.isNew), [true, false, false], "nuevo: primera semana, o no estaba la semana pasada")
        XCTAssertEqual(Charts.withMovement(latest, previous: nil).map(\.movement), [nil, nil, nil], "sin semana pasada no se inventan flechas")
    }

    func testNetflixTop10WithIMDbFromCinemetaWhenThereIsNoTMDB() async throws {
        let http = FakeHTTP()
        http.raw["https://www.netflix.com/tudum/top10/mexico/tv"] = try html("netflix_mexico_tv.html")
        http.raw["https://www.netflix.com/tudum/top10/mexico/tv?week=2026-10-04"] = try html("netflix_mexico_tv_prev.html")
        http.json["https://v3-cinemeta.strem.io/catalog/series/top/search=Below.json"] = ["metas": [["id": "tt9000001", "name": "Below", "type": "series", "poster": "https://p"]]]
        let found = try await charts(http).netflix(kind: "series")
        XCTAssertEqual(found.first?.imdb, "tt9000001", "el n.º 1 resuelto a IMDb")
        XCTAssertEqual(found.first?.rank, 1)
        XCTAssertEqual(found.first?.title, "Below")
        XCTAssertTrue(found.allSatisfy { $0.isGap || $0.imdb.hasPrefix("tt") }, "los que no se encuentran quedan como hueco (T10-1 B)")
    }

    func testNetflixIsKeptOnDiskAndNotDownloadedAgain() async throws {
        let http = FakeHTTP(), kv = InMemoryKeyValueStore(), clock = Clock()
        http.raw["https://www.netflix.com/tudum/top10/mexico/tv"] = try html("netflix_mexico_tv.html")
        http.json["https://v3-cinemeta.strem.io/catalog/series/top/search=Below.json"] = ["metas": [["id": "tt9000001", "name": "Below", "type": "series", "poster": "https://p"]]]
        _ = try await charts(http, kv: kv, clock: clock).netflix(kind: "series")
        let before = http.calls.count
        let again = try await charts(http, kv: kv, clock: clock).netflix(kind: "series")   // otra sesión de la app
        XCTAssertEqual(http.calls.count, before, "dentro de las 12 h sale del disco")
        XCTAssertEqual(again.first?.imdb, "tt9000001")
    }

    /// Vencida pero de esta semana: sale ya la guardada (sin esperar a Netflix) y la nueva se pide detrás (11 dic 2026).
    func testAnExpiredChartFromThisWeekShowsAtOnceAndRefreshesBehind() async throws {
        let http = FakeHTTP(), kv = InMemoryKeyValueStore(), clock = Clock()
        http.raw["https://www.netflix.com/tudum/top10/mexico/tv"] = try html("netflix_mexico_tv.html")
        http.json["https://v3-cinemeta.strem.io/catalog/series/top/search=Below.json"] = ["metas": [["id": "tt9000001", "name": "Below", "type": "series", "poster": "https://p"]]]
        _ = try await charts(http, kv: kv, clock: clock).netflix(kind: "series")
        clock.now = clock.now.addingTimeInterval(Charts.netflixTTL + 3600)   // al día siguiente
        http.json["https://v3-cinemeta.strem.io/catalog/series/top/search=Below.json"] = ["metas": [["id": "tt9000002", "name": "Below", "type": "series", "poster": "https://p"]]]
        let next = charts(http, kv: kv, clock: clock)
        let shown = try await next.netflix(kind: "series")
        XCTAssertEqual(shown.first?.imdb, "tt9000001", "la de ayer, al instante")
        await next.settleRefreshes()
        let after = try await charts(http, kv: kv, clock: clock).netflix(kind: "series")
        XCTAssertEqual(after.first?.imdb, "tt9000002", "la nueva ya quedó guardada para la próxima")
        clock.now = clock.now.addingTimeInterval(Charts.staleTTL + 3600)   // más de una semana: esa sí se espera
        http.json["https://v3-cinemeta.strem.io/catalog/series/top/search=Below.json"] = ["metas": [["id": "tt9000003", "name": "Below", "type": "series", "poster": "https://p"]]]
        let old = try await charts(http, kv: kv, clock: clock).netflix(kind: "series")
        XCTAssertEqual(old.first?.imdb, "tt9000003")
    }

    func testJustWatchKeepsTheOfficialPlaceAndMarksTitlesWithoutIMDbAsGaps() throws {
        let entries = Charts.parseJustWatch(try Fixtures.json("charts/justwatch_disney_series.json"))
        XCTAssertFalse(entries.isEmpty)
        XCTAssertEqual(entries.map(\.rank), Array(1...entries.count), "el lugar en la plataforma, 1…n")
        XCTAssertTrue(entries.allSatisfy { $0.isGap || $0.imdb.hasPrefix("tt") })
        XCTAssertTrue(entries.contains { $0.title == "Dragon Ball Super: Beerus" && $0.isGap }, "sin IMDb, hueco con su puesto (T10-1 B)")
    }

    func testJustWatchMovementComesFromYesterdaysSnapshot() {
        let kv = InMemoryKeyValueStore(), snapshots = ChartSnapshots(kv: kv)
        let day1 = Date(timeIntervalSince1970: 1_760_000_000), day2 = day1.addingTimeInterval(86_400)
        let first = snapshots.annotate(listID: "jw:disney", kind: "series", entries: [ChartEntry(imdb: "tt1", title: "A", rank: 1), ChartEntry(imdb: "tt2", title: "B", rank: 2)], today: day1)
        XCTAssertEqual(first.map(\.movement), [nil, nil], "el primer día no hay con qué comparar")
        XCTAssertEqual(first.map(\.isNew), [false, false])
        let second = snapshots.annotate(listID: "jw:disney", kind: "series", entries: [ChartEntry(imdb: "tt2", title: "B", rank: 1), ChartEntry(imdb: "tt3", title: "C", rank: 2)], today: day2)
        XCTAssertEqual(second.map(\.movement), [1, nil])
        XCTAssertEqual(second.map(\.isNew), [false, true])
    }

    func testPlatformBrandIsFoundByNameOrById() {
        XCTAssertEqual(Charts.brand(named: "Prime Video"), "prime")
        XCTAssertEqual(Charts.brand(named: "Prime"), "prime", "así llegaba Prime Video a la píldora de Para ti")
        XCTAssertEqual(Charts.brand(named: "Paramount+"), "paramount")
        XCTAssertEqual(Charts.brand(named: "Top 10 en Netflix"), "netflix")
        XCTAssertNil(Charts.brand(named: "Lo más visto"))
    }
}

/// JustWatch responde distinto según el nombre corto que se pida: «prv» vacío (como en Estados Unidos) y «amp» con un título.
private final class PrimeByCountryHTTP: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _asked: [String] = []
    var asked: [String] { lock.withLock { _asked } }
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let body = String(decoding: request.body ?? Data(), as: UTF8.self)
        let package = body.contains("\"amp\"") ? "amp" : "prv"
        lock.withLock { _asked.append(package) }
        let edges = package == "amp"
            ? #"[{"streamingChartInfo":{"rank":1},"node":{"objectType":"SHOW","content":{"title":"Dexter","originalReleaseYear":2006,"externalIds":{"imdbId":"tt0773262"}}}}]"#
            : "[]"
        return HTTPResponse(status: 200, data: Data(#"{"data":{"streamingCharts":{"edges":\#(edges)}}}"#.utf8))
    }
}

final class ChartsPrimeTests: XCTestCase {
    /// La Mac en inglés de EE. UU. pedía Prime Video como «prv», que allá no trae nada: la tarjeta salía en blanco
    /// (Fernando, 16 nov 2026). Si el primer nombre no trae nada, se pide el otro.
    func testPrimeVideoTriesItsOtherNameWhenTheFirstIsEmpty() async throws {
        let http = PrimeByCountryHTTP()
        let charts = Charts(http: http, tmdb: nil, cinemeta: Cinemeta(http: http), kv: InMemoryKeyValueStore(), region: { "US" })
        let entries = try await charts.justWatch(brand: "prime", kind: "series")
        XCTAssertEqual(entries.map(\.imdb), ["tt0773262"])
        XCTAssertEqual(http.asked, ["prv", "amp"])
    }
}

extension ChartsTests {
    func testJustWatchKeepsPosterWithoutIMDb() throws {
        let data = Data(#"{"data":{"streamingCharts":{"edges":[{"node":{"content":{"title":"La emperatriz divorciada","posterUrl":"/poster/356946012/{profile}/the-remarried-empress.{format}","externalIds":{"imdbId":null}}}}]}}}"#.utf8)
        let entry = try XCTUnwrap(Charts.parseJustWatch(try XCTUnwrap(JSON.parse(data))).first)
        XCTAssertTrue(entry.isGap)
        XCTAssertEqual(entry.poster, "https://images.justwatch.com/poster/356946012/s592/the-remarried-empress.webp")
    }
}
