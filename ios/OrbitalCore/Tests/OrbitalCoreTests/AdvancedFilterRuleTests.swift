import XCTest
@testable import OrbitalCore

/// Regla de la búsqueda avanzada (Fer, 13 dic 2026: «pones un filtro y te dice 6,000 resultados, pones un filtro más,
/// querían ser menos resultados y te dan más resultados»): agregar un filtro nunca agranda lo que sale, y ordenar nunca
/// cambia qué sale. Se revisa en lo que se le pide a TMDB: cada búsqueda del filtro con uno más cabe en una del filtro de
/// antes, con parámetros iguales o más estrictos.
final class AdvancedFilterRuleTests: XCTestCase {
    func dict(_ p: [(String, String)]) -> [String: String] { Dictionary(p, uniquingKeysWith: { $1 }) }

    /// Las bases sobre las que se agrega cada filtro (vacío, y con otros ya puestos).
    var bases: [AdvancedFilter] {
        var empty = AdvancedFilter(); empty.currentYear = 2026; empty.today = "2026-12-14"
        var movies = empty; movies.format = .movie
        var drama = empty; drama.genres = ["drama"]; drama.years = 1990...2026
        var us = empty; us.countries = ["US"]
        var action = empty; action.genres = ["accion"]
        return [empty, movies, drama, us, action]
    }

    /// Cada filtro, agregado (un cambio que acota).
    let narrowings: [(String, (inout AdvancedFilter) -> Void)] = [
        ("Películas", { $0.format = .movie }),
        ("Series", { $0.format = .series }),
        ("en emisión", { $0.format = .series; $0.seriesStatus = .airing }),
        ("Comedia", { $0.genres.insert("comedia") }),
        ("Terror", { $0.genres.insert("terror") }),
        ("sin Animación", { $0.excluded.insert("animacion") }),
        ("Familia", { $0.genres.insert("familia") }),
        ("Animación", { $0.genres.insert("animacion") }),
        // La pareja de series: con Acción ya puesto, «sin Aventura» (en series son el mismo género) no puede agrandar.
        ("sin Aventura", { $0.excluded.insert("aventura"); $0.genres.remove("aventura") }),
        ("sin Fantasía", { $0.excluded.insert("fantasia"); $0.genres.remove("fantasia") }),
        ("los 90", { $0.years = 1990...1999 }),
        ("Estrenos", { $0.years = $0.releases }),
        ("desde 2024", { $0.years = 2024...2026 }),
        ("Repartido", { $0.spread = true }),
        ("Corta", { $0.length = .short }),
        ("7 del público", { $0.minRating = 7 }),
        ("★3.8", { $0.minLetterboxd = 3.8 }),
        ("Joyas", { $0.fame = .gems }),
        ("Clásicos", { $0.fame = .classics }),
        ("De nicho", { $0.fame = .niche }),
        ("Taquilleras", { $0.fame = .blockbusters }),
        ("Netflix", { $0.providers = [8] }),
        ("A24", { $0.studios = [41077] }),
        ("México", { $0.countries.insert("MX") }),
        ("Corea", { $0.countries.insert("KR") }),
    ]

    func testAgregarCualquierFiltroNuncaAgranda() {
        for base in bases {
            for (name, add) in narrowings {
                var narrow = base; add(&narrow)
                if base.format != .all, narrow.format != base.format { continue }   // de Películas a Series no es acotar: es otra búsqueda
                // Un país más es «o este otro»: suma sus títulos. Lo que no puede pasar es que baje el piso de los que ya salían.
                let addsCountry = narrow.countries.count > base.countries.count && !base.countries.isEmpty
                for ask in narrow.asks {
                    let wider = base.asks.filter { contains($0, ask, base: base, narrow: narrow, addsCountry: addsCountry) }
                    XCTAssertFalse(wider.isEmpty, "«\(name)» sobre \(describe(base)): \(ask) no cabe en ninguna búsqueda de antes")
                }
            }
        }
    }

    /// Un país donde se vota poco tiene su propio piso, solo para sus títulos: agregarlo no baja el de Estados Unidos.
    func testUnPaisNoBajaElPisoDeLosDemas() {
        var us = AdvancedFilter(); us.countries = ["US"]
        var both = us; both.countries.insert("MX")
        let usFloors = Set(us.asks.map { dict(us.params($0))["vote_count.gte"] })
        let bothUS = both.asks.filter { $0.countries == ["US"] }.map { dict(both.params($0))["vote_count.gte"] }
        XCTAssertEqual(Set(bothUS), usFloors)
        // Y el país chico lleva el suyo, más bajo, solo en su búsqueda.
        let mx = both.asks.filter { $0.countries == ["MX"] }
        XCTAssertFalse(mx.isEmpty)
        for ask in mx {
            XCTAssertTrue(ask.small)
            let floor = Int(dict(both.params(ask))["vote_count.gte"] ?? "") ?? 0
            let usFloor = both.asks.first { $0.countries == ["US"] && $0.kind == ask.kind && $0.from == ask.from }.flatMap { Int(dict(both.params($0))["vote_count.gte"] ?? "") } ?? 0
            XCTAssertLessThan(floor, usFloor, "México con su piso, más bajo que el de Estados Unidos")
        }
    }

    /// En series, la pareja que TMDB junta (Acción y Aventura) se dice en el cajón, y Familia avisa que entra lo infantil.
    func testLaParejaDeSeriesSeDice() {
        var f = AdvancedFilter(); f.genres = ["accion"]; f.excluded = ["aventura"]
        XCTAssertEqual(f.seriesPairs.map(\.wanted), ["Acción"])
        XCTAssertEqual(f.seriesPairs.map(\.unwanted), ["Aventura"])
        f.format = .movie
        XCTAssertTrue(f.seriesPairs.isEmpty, "en películas son dos géneros")
        f.format = .all; f.genres = ["familia"]; f.excluded = []
        XCTAssertTrue(f.seriesKidsBack)
    }

    /// Ordenar nunca cambia qué sale: lo pedido es igual salvo el orden, con cualquier filtro.
    func testOrdenarNoCambiaQueSale() {
        for base in bases {
            for (_, add) in [("nada", { (_: inout AdvancedFilter) in })] + narrowings {
                var f = base; add(&f)
                let reference = f.asks.map { strip(f.params($0)) }
                let kinds = f.kinds
                for sort in AdvancedFilter.Sort.allCases {
                    var g = f; g.sort = sort
                    XCTAssertEqual(g.kinds, kinds, "ordenar por \(sort) cambia los tipos")
                    XCTAssertEqual(g.asks.map { strip(g.params($0)) }, reference, "ordenar por \(sort) cambia lo pedido")
                }
            }
        }
    }

    // MARK: - ayudas

    private func strip(_ p: [(String, String)]) -> [String: String] { dict(p).filter { $0.key != "sort_by" } }

    private func describe(_ f: AdvancedFilter) -> String { "[\(f.format) \(f.genres.sorted()) \(f.countries.sorted())]" }

    /// ¿Lo que pide `narrow` (la búsqueda `ask`) cabe en lo que pedía `wide`, con parámetros iguales o más estrictos?
    private func contains(_ wide: FilterAsk, _ ask: FilterAsk, base: AdvancedFilter, narrow: AdvancedFilter, addsCountry: Bool) -> Bool {
        guard wide.kind == ask.kind else { return false }
        let w = dict(base.params(wide)), n = dict(narrow.params(ask))
        let field = ask.kind == "series" ? "first_air_date" : "primary_release_date"
        // Las fechas: dentro de las de antes.
        if let lo = w["\(field).gte"], (n["\(field).gte"] ?? "") < lo { return false }
        if let hi = w["\(field).lte"], (n["\(field).lte"] ?? "9999") > hi { return false }
        // Los países: los de antes o menos (o, al agregar uno más, cualquiera: «o este otro»).
        if !wide.countries.isEmpty, !ask.countries.isSubset(of: wide.countries), !addsCountry { return false }
        // El país que se suma: sus títulos con su propio piso; lo demás, igual.
        if addsCountry, ask.countries.isDisjoint(with: base.countries) { return same(w, n, except: ["with_origin_country", "vote_count.gte", "vote_count.lte"]) }
        // Un país donde se vota poco, elegido por primera vez, tiene su piso propio: lo que cuenta es lo demás.
        let ownFloor = ask.small && !wide.small && wide.countries.isEmpty
        // En series, con Familia o Animación entra lo infantil (decisión del 25 nov, el cajón lo dice: «En series, también sale
        // lo infantil»): se acepta solo si la búsqueda ya pide ese género.
        var n2 = n
        if narrow.seriesKidsBack, ask.kind == "series", !base.seriesKidsBack {
            n2["without_genres"] = ((n["without_genres"].map { [$0] } ?? []) + [String(AdvancedFilter.tvKids)]).joined(separator: ",")
        }
        return stricter(w, n2, ownFloor: ownFloor)
    }

    /// Todo igual salvo esos parámetros.
    private func same(_ w: [String: String], _ n: [String: String], except: Set<String>) -> Bool {
        w.filter { !except.contains($0.key) } == n.filter { !except.contains($0.key) }
    }

    private func stricter(_ w: [String: String], _ n: [String: String], ownFloor: Bool) -> Bool {
        func num(_ s: String?) -> Double? { s.flatMap(Double.init) }
        func set(_ s: String?, _ sep: Character) -> Set<Substring> { Set((s ?? "").split(separator: sep)) }
        // Mínimos: iguales o más altos.
        for key in ["vote_average.gte", "with_runtime.gte"] + (ownFloor ? [] : ["vote_count.gte"]) {
            if let a = num(w[key]), (num(n[key]) ?? -.infinity) < a { return false }
        }
        // Máximos: iguales o más bajos.
        for key in ["vote_count.lte", "with_runtime.lte"] {
            if let a = num(w[key]), (num(n[key]) ?? .infinity) > a { return false }
        }
        // Lo que se pide todo junto (géneros) y lo que se quita: lo de antes y quizá más.
        if !set(w["with_genres"], ",").isSubset(of: set(n["with_genres"], ",")) { return false }
        if !set(w["without_genres"], ",").isSubset(of: set(n["without_genres"], ",")) { return false }
        // Lo que es «cualquiera de» (plataformas, estudios, estado): lo de antes o menos.
        for key in ["with_watch_providers", "with_companies", "with_status"] where w[key] != nil {
            if !set(n[key], "|").isSubset(of: set(w[key], "|")) { return false }
        }
        return true
    }
}
