import Foundation

/// La rotación de Descubre y de los momentos de Inicio (LR-A y ME-A, Fernando, 7 dic 2026): la copia Swift de
/// `orbital/foryou/rotation.py`, con la misma batería (`tests/fixtures/motor/descubre.json` y `momento.json`).
/// Descubre: 2 listas por turno (mañana, tarde y noche), nunca una del turno anterior, la que se mostró y no abriste baja.
/// Momentos: uno por turno entre los que se pueden armar, sin repetir en dos semanas mientras haya otro.
extension Motor {
    public static let listsPerTurn = 2
    public static let momentRest = 14 * day
    public static let directorMin = 2
    /// El orden de la tabla de momentos.
    public static let moments = ["disney-childhood", "director", "sight-sound", "decade", "cahiers-sunday"]

    static func floorDiv(_ a: Int, _ b: Int) -> (Int, Int) {
        let q = Int(floor(Double(a) / Double(b)))
        return (q, a - q * b)
    }

    static func roundOrder(_ ids: [String], _ n: Int) -> [String] {
        ids.enumerated().map { (fnvOrder(n, $0.element), $0.offset, $0.element) }
            .sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }

    /// Las `count` del turno en la rueda (ver `turn_slice` de la TV).
    public static func turnSlice(_ ids: [String], turn: Int, count: Int) -> [String] {
        guard count > 0 else { return [] }
        if ids.count <= count { return ids }
        let k = ids.count / count
        let (r, s) = floorDiv(turn, k)
        var order = roundOrder(ids, r)
        if k >= 3 {
            let before = Set(roundOrder(ids, r - 1)[(k - 1) * count ..< k * count])
            for j in 0..<count where before.contains(order[j]) {
                if let m = (count..<2 * count).first(where: { !before.contains(order[$0]) }) { order.swapAt(j, m) }
            }
        }
        return Array(order[s * count ..< (s + 1) * count])
    }

    static func wheelRank(_ ids: [String], turn: Int, count: Int) -> [String: Int] {
        var out: [String: Int] = [:]
        let k = max(1, ids.count / max(1, count))
        for j in 0...k { for i in turnSlice(ids, turn: turn + j, count: count) where out[i] == nil { out[i] = out.count } }
        for i in ids where out[i] == nil { out[i] = out.count }
        return out
    }

    /// Cuándo se mostró por última vez antes de este turno.
    public static func shownBefore(_ r: [Double]?, turnStart: Double) -> Double {
        guard let r, r.count > 1 else { return 0 }
        return r[1] < turnStart ? r[1] : (r.count > 4 ? r[4] : 0)
    }

    /// «La que no abres baja»: el cansancio del motor, salvo las que abriste.
    public static func listFatigue(_ records: [String: [Double]], turnStart: Double) -> [String: Int] {
        records.compactMapValues { r in
            if r.count > 3, r[3] > 0 { return nil }
            let l = fatigueLevel(r, turnStart: turnStart)
            return l == 0 ? nil : l
        }
    }

    static func previous(_ ids: [String], _ records: [String: [Double]], turnStart: Double, previousStart: Double) -> Set<String> {
        Set(ids.filter { let t = shownBefore(records[$0], turnStart: turnStart); return t >= previousStart && t < turnStart })
    }

    /// Las listas del turno (`pick_lists` de la TV).
    public static func pickLists(_ ids: [String], turn: Int, turnStart: Double, previousStart: Double,
                                 records: [String: [Double]] = [:], count: Int = listsPerTurn, filled: Set<String>? = nil) -> [String] {
        // Con `filled` (las que traen algo sin ver), se recorre el orden del motor hasta juntar `count` que traigan algo: una
        // que llegó vacía cede su lugar a la siguiente (Fer, 8 dic 2026). La misma cuenta que la TV (`pick_lists`).
        var seen = Set<String>()
        let ids = ids.filter { seen.insert($0).inserted }
        if ids.count <= count { return ids.filter { filled?.contains($0) ?? true } }
        let prev = Set(turnSlice(ids, turn: turn - 1, count: count)).union(previous(ids, records, turnStart: turnStart, previousStart: previousStart))
        let fatigue = listFatigue(records, turnStart: turnStart)
        let rank = wheelRank(ids, turn: turn, count: count)
        func key(_ n: Int, _ i: String) -> [Int] { [prev.contains(i) ? 1 : 0, fatigue[i] ?? 0, rank[i] ?? 0, n] }
        return ids.enumerated().sorted { key($0.offset, $0.element).lexicographicallyPrecedes(key($1.offset, $1.element)) }
            .map(\.element).filter { filled?.contains($0) ?? true }.prefix(count).map { $0 }
    }

    /// El momento del turno (`pick_moment` de la TV). Con `filled` (los que traen algo que mostrar), el primero de ese orden
    /// que trae algo: uno vacío cede su lugar al siguiente.
    public static func pickMoment(_ candidates: [String], turn: Int, turnStart: Double, previousStart: Double,
                                  records: [String: [Double]] = [:], filled: Set<String>? = nil) -> String? {
        var seen = Set<String>()
        let ids = candidates.filter { seen.insert($0).inserted }
        guard !ids.isEmpty else { return nil }
        let prev = Set(turnSlice(ids, turn: turn - 1, count: 1)).union(previous(ids, records, turnStart: turnStart, previousStart: previousStart))
        let rank = wheelRank(ids, turn: turn, count: 1)
        func key(_ n: Int, _ i: String) -> (Int, Int, Double, Int, Int) {
            let last = shownBefore(records[i], turnStart: turnStart)
            let recent = last > 0 && last >= turnStart - momentRest
            return (prev.contains(i) ? 1 : 0, recent ? 1 : 0, recent ? last : 0, rank[i] ?? 0, n)
        }
        return ids.enumerated().filter { filled?.contains($0.element) ?? true }
            .min { key($0.offset, $0.element) < key($1.offset, $1.element) }?.element
    }

    /// «Domingo de clásico»: la tarde de un domingo (el día del motor 0 fue jueves).
    public static func sundayAfternoon(_ turn: Turn) -> Bool { sundayAfternoon(day: turn.day, slot: turn.slot) }
    public static func sundayAfternoon(day: Int, slot: String) -> Bool { ((day + 4) % 7 + 7) % 7 == 0 && slot == "tarde" }

    /// «Lo que veías a los 15»: la década de cuando tenías 15.
    public static func decade(birthYear: Int?) -> Int? {
        guard let y = birthYear, (1900...2100).contains(y) else { return nil }
        return (y + 15) / 10 * 10
    }
    /// «Los 80», «Los 2000».
    public static func decadeLabel(_ d: Int) -> String { d < 2000 ? "Los \(String(format: "%02d", d % 100))" : "Los \(d)" }

    public struct DirectorPick: Equatable, Sendable { public var director: String, because: String, seen: Int }

    /// «Porque te gustó X · Más de <director>»: el que más se repite en lo visto (lo más reciente primero).
    public static func directorOf(_ watched: [(title: String, directors: [String])]) -> DirectorPick? {
        var count: [String: Int] = [:], first: [String: (Int, String)] = [:]
        for (n, w) in watched.enumerated() {
            var seen = Set<String>()
            for d in w.directors where !d.isEmpty && seen.insert(d).inserted {
                count[d, default: 0] += 1
                if first[d] == nil { first[d] = (n, w.title) }
            }
        }
        guard let best = count.keys.min(by: { a, b in
            (-(count[a] ?? 0), first[a]?.0 ?? 0, a) < (-(count[b] ?? 0), first[b]?.0 ?? 0, b)
        }), let c = count[best], c >= directorMin else { return nil }
        return DirectorPick(director: best, because: first[best]?.1 ?? "", seen: c)
    }

    /// Los momentos que se pueden armar ahora, en el orden de la tabla. Disney, siempre. `extra` (MO-A dinámico, 7 dic 2026):
    /// los armados con TMDB y tu Trakt que ya alcanzan, después de los de la tabla y sin repetir.
    public static func eligibleMoments(director: Bool, sightSoundLeft: Int, decade: Bool, cahiers: Bool, day: Int, slot: String,
                                       extra: [String] = []) -> [String] {
        var out = ["disney-childhood"]
        if director { out.append("director") }
        if sightSoundLeft > 0 { out.append("sight-sound") }
        if decade { out.append("decade") }
        if cahiers, sundayAfternoon(day: day, slot: slot) { out.append("cahiers-sunday") }
        for id in extra where !out.contains(id) { out.append(id) }
        return out
    }

    // MARK: Explorar (OE-A y NS-A, Fernando, 8 dic 2026)

    /// «Unas 6 sin ver» en cada entrada de lista.
    public static let entryCount = 6
    /// En la Mac la fila es tan ancha que caben unas 8: se piden 10 para llenarla también en pantalla completa.
    public static let entryCountWide = 10
    /// La entrada de temporada del turno (una a la vez: ninguna es fija).
    public static let seasonPerTurn = 1
    /// «Para hoy»: dos recetas de ánimo por turno.
    public static let todayPerTurn = 2

    /// Las de temporada que tocan hoy, en el orden en que les toca salir este turno (`rank_season` de la TV): rotan como
    /// Descubre, nunca primero la del turno anterior si hay otra.
    public static func rankSeason(_ ids: [String], turn: Int, turnStart: Double, previousStart: Double,
                                  records: [String: [Double]] = [:]) -> [String] {
        // Lo que de verdad se mostró manda sobre la tajada de la rueda: con dos de temporada, sumar las dos las empataría.
        var seen = Set<String>()
        let ids = ids.filter { seen.insert($0).inserted }
        if ids.count <= 1 { return ids }
        let shown = previous(ids, records, turnStart: turnStart, previousStart: previousStart)
        let prev = shown.isEmpty ? Set(turnSlice(ids, turn: turn - 1, count: seasonPerTurn)) : shown
        let fatigue = listFatigue(records, turnStart: turnStart)
        let rank = wheelRank(ids, turn: turn, count: seasonPerTurn)
        func key(_ n: Int, _ i: String) -> [Int] { [prev.contains(i) ? 1 : 0, fatigue[i] ?? 0, rank[i] ?? 0, n] }
        return ids.enumerated().sorted { key($0.offset, $0.element).lexicographicallyPrecedes(key($1.offset, $1.element)) }.map(\.element)
    }

    /// La entrada de temporada del turno (`pick_season` de la TV), una a la vez. Con `filled` (las que sí traen algo sin ver),
    /// la primera de `rankSeason` que trae algo: si la del turno llegó vacía, entra la siguiente; nunca queda sin ninguna
    /// mientras alguna traiga algo (Fer, 8 dic 2026: en diciembre no salía ninguna de Navidad).
    public static func pickSeason(_ ids: [String], turn: Int, turnStart: Double, previousStart: Double,
                                  records: [String: [Double]] = [:], filled: Set<String>? = nil) -> [String] {
        let ranked = rankSeason(ids, turn: turn, turnStart: turnStart, previousStart: previousStart, records: records)
        return Array(ranked.filter { filled?.contains($0) ?? true }.prefix(seasonPerTurn))
    }

    struct ExploreKey: MotorTitle {
        let key: String
        var motorID: String { Motor.titleID(key: key) }
    }

    /// «Nunca la misma película dos veces en Explorar» (`explore_picks` de la TV): las entradas se arman de arriba abajo; cada
    /// una elige `count` sin ver con el motor (`bandItems`) entre las que ninguna de arriba enseñó.
    public static func explorePicks(_ entries: [(id: String, items: [String])], watched: Set<String>, turn: Int,
                                    fatigue: [String: Int], count: Int = entryCount) -> [[String]] {
        let seen = Set(watched.map { titleID(key: $0) })
        var taken = Set<String>()
        return entries.map { entry in
            var once = Set<String>()
            let fits = entry.items.filter {
                let id = titleID(key: $0)
                return !id.isEmpty && once.insert(id).inserted && !seen.contains(id) && !taken.contains(id)
            }.map(ExploreKey.init)
            let picked = bandItems(fits, taken: [], turn: turn, fatigue: fatigue, count: count).map(\.key)
            taken.formUnion(picked.map { titleID(key: $0) })
            return picked
        }
    }
}
