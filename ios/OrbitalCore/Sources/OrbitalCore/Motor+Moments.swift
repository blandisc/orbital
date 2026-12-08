import Foundation

/// Un título de un momento del Inicio armado con TMDB (MO-A dinámico, 7 dic 2026): `{imdb, title, year, image, hero}` de
/// `orbital/foryou/moments.py`. `image` es el póster y `hero` el fondo.
public struct MomentTitle: Codable, Equatable, Sendable, MotorTitle {
    public var imdb: String?, title: String, year: Int?, image: String?, hero: String?
    public init(imdb: String?, title: String, year: Int?, image: String?, hero: String?) {
        self.imdb = imdb; self.title = title; self.year = year; self.image = image; self.hero = hero
    }
    public var motorID: String { Motor.titleID(key: "", imdb: imdb) }
}

/// Un momento posible ya armado (lo que se guarda 24 h): `{id, eyebrow, title, titles}`.
public struct BuiltMoment: Codable, Equatable, Sendable {
    public var id: String, eyebrow: String, title: String, titles: [MomentTitle]
    public init(id: String, eyebrow: String, title: String, titles: [MomentTitle]) {
        self.id = id; self.eyebrow = eyebrow; self.title = title; self.titles = titles
    }
}

/// La copia Swift de `moment_titles`, `moment_fits` y `moment_items` de `orbital/foryou/motor.py` (misma batería:
/// `tests/fixtures/motor/momento.json`, casos con `fn`).
extension Motor {
    /// Un momento sale con al menos 6 títulos con póster y fondo que no hayas visto.
    public static let momentMin = 6
    /// Los que lleva su fila.
    public static let momentCount = 10

    /// Los que pueden salir: con IMDb, póster y fondo.
    public static func momentTitles(_ titles: [MomentTitle]) -> [MomentTitle] {
        titles.filter { $0.motorID.hasPrefix("tt") && !($0.image ?? "").isEmpty && !($0.hero ?? "").isEmpty }
    }

    /// ¿Alcanza? Al menos `momentMin` sin ver con arte y, de los que tienen arte, no más de la mitad vistos.
    public static func momentFits(_ titles: [MomentTitle], watched: Set<String>) -> Bool {
        let art = momentTitles(titles)
        let seen = art.filter { watched.contains($0.motorID) }.count
        return art.count - seen >= momentMin && seen * 2 <= art.count
    }

    /// Los de la fila: con arte y sin ver, elegidos como la banda (`bandItems`) y puestos por año (desempate: su lugar).
    public static func momentItems(_ titles: [MomentTitle], watched: Set<String>, turn: Int, fatigue: [String: Int],
                                   away: Set<String> = []) -> [MomentTitle] {
        let fits = momentTitles(titles).filter { !watched.contains($0.motorID) }
        let picked = bandItems(fits, taken: [], turn: turn, fatigue: fatigue, count: momentCount, away: away)
        var place: [String: Int] = [:]
        for (n, t) in fits.enumerated() where place[t.motorID] == nil { place[t.motorID] = n }
        return picked.sorted { ($0.year ?? 0, place[$0.motorID] ?? 0) < ($1.year ?? 0, place[$1.motorID] ?? 0) }
    }
}
