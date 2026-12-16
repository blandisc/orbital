import Foundation

/// Un título para el motor: su llave única (`Motor.titleID`).
public protocol MotorTitle {
    var motorID: String { get }
    /// La plataforma del título si se sabe («netflix»…): lo nuevo de una plataforma (FR-5 A). Por omisión, ninguna.
    var motorBrand: String? { get }
}

public extension MotorTitle {
    var motorBrand: String? { nil }
}

/// El motor fresco (Fernando, 6–7 dic 2026; MO-1A a MO-5A): la copia Swift de `orbital/foryou/motor.py`. Funciones puras, sin
/// red ni reloj propio. La batería compartida `tests/fixtures/motor/*.json` la corren las dos copias (MotorFixtureTests, M-A).
/// Conectado a la TV, el iPhone no calcula el turno ni la semilla: usa los de `/api/foryou` (`motor`).
public enum Motor {
    public static let day = 86400.0
    static let turnStartHour = 5.0
    static let turns: [(slot: String, until: Double)] = [("manana", 12), ("tarde", 19), ("noche", 29)]
    static let fatigueRecent = day, fatigueOld = 7 * day
    static let topTenths = 3, discoveryEvery = 5, mosaicMinVideos = 24, rankBucket = 8
    public static let seedsMax = 12, seedRestDays = 5
    /// FR-5 A: lo de fuera de tus plataformas, a lo más uno de cada tres lugares de su cola (mientras haya de lo otro).
    static let awayEvery = 3

    /// Desfase (segundos) que rige en cada instante. En la app, `TimeZone.secondsFromGMT(for:)`.
    public typealias Zone = (Double) -> Double
    public static func zone(_ tz: TimeZone = .current) -> Zone {
        { Double(tz.secondsFromGMT(for: Date(timeIntervalSince1970: $0))) }
    }

    // MARK: el revuelto, el día y el turno

    /// FNV-1a de 64 bits sobre los bytes UTF-8 con la mezcla final: el mismo que `fnv_order` de la TV.
    public static func hash(_ s: String) -> UInt64 {
        var x = s.utf8.reduce(14_695_981_039_346_656_037 as UInt64) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        x ^= x >> 33; x = x &* 0xff51_afd7_ed55_8ccd; x ^= x >> 33
        return x
    }
    public static func fnvOrder(_ n: Int, _ id: String) -> UInt64 { hash("\(n):\(id)") }

    /// La semana ISO 8601 (de lunes a domingo, la 1 es la del primer jueves), la de `weekOfYear` de la TV
    /// (`core/moments.js`): no depende de la región del iPhone.
    public static func isoWeek(_ date: Date, timeZone: TimeZone = .current) -> Int {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = timeZone
        return calendar.component(.weekOfYear, from: date)
    }

    public static func dayNumber(_ t: Double, offset: Double) -> Int { Int(floor((t + offset) / day)) }

    public struct Turn: Equatable, Sendable {
        public var day: Int, slot: String, number: Int, start: Double, ends: Double
        public init(day: Int, slot: String, number: Int, start: Double, ends: Double) {
            self.day = day; self.slot = slot; self.number = number; self.start = start; self.ends = ends
        }
        /// La diferencia con UTC de quien armó el turno (la TV): su inicio cae a las 5, 12 o 19 de su día. Sirve para seguir
        /// contando los turnos de la TV con la app abierta sin volver a preguntarle.
        public var utcOffset: Double {
            let index = Motor.turns.firstIndex { $0.slot == slot } ?? 0
            let begins = index == 0 ? Motor.turnStartHour : Motor.turns[index - 1].until
            return Double(day) * Motor.day + begins * 3600 - start
        }
    }

    static func instant(_ wall: Double, _ zone: Zone) -> Double {
        let guess = wall - zone(wall)
        return wall - zone(wall - zone(guess))
    }

    public static func turn(of t: Double, zone: Zone) -> Turn {
        let local = t + zone(t) - turnStartHour * 3600
        let d = Int(floor(local / day))
        let hour = (local - Double(d) * day) / 3600 + turnStartHour
        let index = turns.firstIndex { hour < $0.until } ?? turns.count - 1
        let begins = index == 0 ? turnStartHour : turns[index - 1].until
        let base = Double(d) * day
        return Turn(day: d, slot: turns[index].slot, number: d * 3 + index,
                    start: instant(base + begins * 3600, zone), ends: instant(base + turns[index].until * 3600, zone))
    }

    // MARK: la llave

    static func isIMDb(_ s: String) -> Bool {
        let u = Array(s.utf8)
        guard u.count >= 3, u.count <= 14, u[0] == 116, u[1] == 116 else { return false }
        return u.dropFirst(2).allSatisfy { $0 >= 48 && $0 <= 57 }
    }

    /// IMDb de `metaID`, `imdb` o del final de la clave («video:tt…»); sin IMDb, la clave tal cual («game:12»).
    public static func titleID(key: String?, metaID: String? = nil, imdb: String? = nil) -> String {
        let tail = (key ?? "").split(separator: ":", omittingEmptySubsequences: false).last.map(String.init)
        for raw in [metaID, imdb, tail] { if let raw, isIMDb(raw) { return raw } }
        return key ?? ""
    }

    // MARK: el cansancio

    /// [primera, última, veces, abierto, previa].
    public static func fatigueLevel(_ record: [Double]?, turnStart: Double) -> Int {
        guard let r = record, r.count > 1 else { return 0 }
        let last = r[1] < turnStart ? r[1] : (r.count > 4 ? r[4] : 0)
        if last == 0 { return 0 }
        let age = turnStart - last
        return age <= fatigueRecent ? 2 : age <= fatigueOld ? 1 : 0
    }

    public static func fatigueMap(_ records: [String: [Double]], turnStart: Double) -> [String: Int] {
        records.compactMapValues { let l = fatigueLevel($0, turnStart: turnStart); return l == 0 ? nil : l }
    }

    /// Lo menos cansado primero; luego el puesto (de 8 en 8), el revuelto del turno y el lugar original. Hash una vez por título.
    public static func rotated<T: MotorTitle>(_ items: [T], turn: Int, fatigue: [String: Int], keepRank: Bool = true) -> [T] {
        items.enumerated().map { n, i -> (Int, Int, UInt64, Int, T) in
            let id = i.motorID
            return (fatigue[id] ?? 0, keepRank ? n / rankBucket : 0, fnvOrder(turn, id), n, i)
        }
        .sorted { ($0.0, $0.1, $0.2, $0.3) < ($1.0, $1.1, $1.2, $1.3) }
        .map(\.4)
    }

    public struct Batch<T: MotorTitle> {
        public var top: Bool, items: [T]
        /// La plataforma de la lista (`brandOf`); "" si no es de una plataforma.
        public var brand: String
        public init(top: Bool, items: [T], brand: String = "", source: String = "") {
            self.top = top; self.items = items; self.brand = Motor.brandOf(brand: brand, source: source)
        }
    }

    // MARK: tus plataformas (FR-5 A)

    /// La plataforma de una lista: su `brand`, o la de su id («chart:netflix», «jw:hbo» → «netflix», «hbo»). "" si no es de una.
    public static func brandOf(brand: String?, source: String?) -> String {
        if let brand, !brand.isEmpty { return brand }
        let parts = (source ?? "").split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0] == "chart" || parts[0] == "jw", !parts[1].isEmpty else { return "" }
        return String(parts[1])
    }

    /// Dónde se sabe que está cada título ({titleID: plataformas}): la marca de su lista y la `motorBrand` del título.
    public static func knownPlatforms<T: MotorTitle>(_ batches: [Batch<T>], discovery: [T] = []) -> [String: Set<String>] {
        var where_: [String: Set<String>] = [:]
        for b in batches {
            for i in b.items {
                for found in [b.brand, i.motorBrand ?? ""] where !found.isEmpty { where_[i.motorID, default: []].insert(found) }
            }
        }
        for i in discovery { if let b = i.motorBrand, !b.isEmpty { where_[i.motorID, default: []].insert(b) } }
        return where_
    }

    /// Lo que se sabe que solo está fuera de tus plataformas, menos `keep` (lo tuyo). Sin plataformas, nada.
    public static func awayFrom(_ where_: [String: Set<String>], platforms: [String], keep: Set<String> = []) -> Set<String> {
        let mine = Set(platforms)
        guard !mine.isEmpty else { return [] }
        return Set(where_.filter { !$0.value.isEmpty && $0.value.isDisjoint(with: mine) && !keep.contains($0.key) }.keys)
    }

    /// Lo de fuera de tus plataformas según las listas que ya hay (`batches`): lo de las que no son Top (lo tuyo) nunca baja.
    /// La banda y «Decide por mí» lo usan igual que el mosaico.
    public static func awayFrom<T: MotorTitle>(_ batches: [Batch<T>], platforms: [String]) -> Set<String> {
        guard !platforms.isEmpty else { return [] }
        return awayFrom(knownPlatforms(batches), platforms: platforms, keep: Set(batches.filter { !$0.top }.flatMap { $0.items.map(\.motorID) }))
    }

    /// Lo de fuera baja sin desaparecer y nunca sube: cada grupo en su orden; uno de fuera entra antes que el siguiente de
    /// dentro solo si ya iba antes y le toca el 3.º de cada 3 lugares. Acabado lo de dentro, sigue lo de fuera.
    /// `from`: el lugar donde empieza (Decide elige de uno en uno: `platformsFirst(resto, from: k).first` es el k-ésimo de
    /// `platformsFirst(todo)` si los k primeros ya salieron).
    public static func platformsFirst<T: MotorTitle>(_ items: [T], away: Set<String>, from: Int = 0) -> [T] {
        guard !away.isEmpty else { return items }
        let all = Array(items.enumerated())
        let inside = all.filter { !away.contains($0.element.motorID) }, outside = all.filter { away.contains($0.element.motorID) }
        var out: [T] = [], a = 0, b = 0
        while a < inside.count || b < outside.count {
            let turn = (from + out.count) % awayEvery == awayEvery - 1
            if b < outside.count, a >= inside.count || (turn && outside[b].offset < inside[a].offset) {
                out.append(outside[b].element); b += 1
            } else {
                out.append(inside[a].element); a += 1
            }
        }
        return out
    }

    /// «Decide por mí» (FR-5 A con tiempo, 7 dic 2026; `decide.pick` de la TV, casos «decide-time» de plataformas-banda.json):
    /// del revuelto ya filtrado por ánimo, lo que cabe pasa por `platformsFirst` y se corta a `count`; si faltan, lo que no
    /// cabe también pasa por `platformsFirst` y luego va de la más corta a la más larga (estable; sin duración, al final).
    /// Las plataformas van DESPUÉS del tiempo: antes lo de fuera sin duración (los Tops) «cabía» y se quedaba adelante.
    /// `longest` (LG-A, 7 dic 2026; «Sin prisa»): lo que cabe va antes de lo más largo a lo más corto (`longestFirst`).
    public static func decidePick<T: MotorTitle>(_ order: [T], minutes: (T) -> Int?, fits: (Int?) -> Bool, count: Int,
                                                 away: Set<String>, longest: Bool = false) -> [T] {
        let fitting = order.filter { fits(minutes($0)) }
        let picked = Array(platformsFirst(longest ? longestFirst(fitting, minutes: minutes) : fitting, away: away).prefix(count))
        return Array((picked + closestFirst(order.filter { !fits(minutes($0)) }, minutes: minutes, away: away)).prefix(count))
    }

    /// LG-A (7 dic 2026, `decide.pick` de la TV con «long»): de lo más largo a lo más corto, estable; sin duración cuenta
    /// como 0 y va al final. Va ANTES de `platformsFirst`.
    public static func longestFirst<T>(_ items: [T], minutes: (T) -> Int?) -> [T] {
        items.enumerated()
            .sorted { a, b in
                let x = minutes(a.element) ?? 0, y = minutes(b.element) ?? 0
                return x != y ? x > y : a.offset < b.offset
            }
            .map(\.element)
    }

    /// Lo que no cabe: `platformsFirst` y luego de la más corta a la más larga (sin duración = 10000; empate, su lugar).
    public static func closestFirst<T: MotorTitle>(_ items: [T], minutes: (T) -> Int?, away: Set<String>) -> [T] {
        platformsFirst(items, away: away).enumerated()
            .sorted { a, b in
                let x = minutes(a.element).flatMap { $0 > 0 ? $0 : nil } ?? 10_000, y = minutes(b.element).flatMap { $0 > 0 ? $0 : nil } ?? 10_000
                return x != y ? x < y : a.offset < b.offset
            }
            .map(\.element)
    }

    // MARK: el mosaico

    /// `platforms`: las tuyas (FR-5 A); en los Tops y el descubrimiento, lo que se sabe que solo está en otras baja.
    /// La saga también se cansa (Fer, 8 dic 2026, «ya van varios días con la entrada de Beetlejuice»; `saga_tired` de la TV):
    /// la que sigue lleva `sagaPatience` en pantalla, nunca la abriste y salió hace menos de `sagaRest`. Entonces pasa a la
    /// siguiente saga empezada (o la fila no sale) y regresa tras el descanso.
    public static let sagaPatience: Double = 3 * 86_400, sagaRest: Double = 7 * 86_400
    public static func sagaTired(_ record: [Double]?, now: Double) -> Bool {
        guard let r = record, r.count >= 4, r[3] == 0 else { return false }
        return r[1] - r[0] >= sagaPatience && now - r[1] < sagaRest
    }

    public static func arrangeMosaic<T: MotorTitle>(_ batches: [Batch<T>], games: [T], turn: Int, fatigue: [String: Int],
                                                    watched: Set<String> = [], hidden: [String] = [], discovery: [T] = [],
                                                    size: Int = 96, perSource: Int = 16, platforms: [String] = []) -> [T] {
        let away = awayFrom(knownPlatforms(batches, discovery: discovery), platforms: platforms,
                            keep: Set(batches.filter { !$0.top }.flatMap { $0.items.map(\.motorID) }))
        let hiddenIDs = Set(hidden.map { titleID(key: $0) })
        let watchedIDs = Set(watched.map { titleID(key: $0) })
        var seen = Set<String>()
        func fits(_ i: T) -> Bool { let k = i.motorID; return !k.isEmpty && !hiddenIDs.contains(k) && !seen.contains(k) && !watchedIDs.contains(k) }
        func take(_ items: [T]) -> [T] {
            var unique = Set<String>()
            let eligible = items.filter { fits($0) && unique.insert($0.motorID).inserted }
            return Array(rotated(eligible, turn: turn, fatigue: fatigue).prefix(perSource))
        }

        let topKeys = Set(batches.filter(\.top).flatMap { $0.items.map(\.motorID) })
        let mine = interleave(batches.filter { !$0.top }.map { take($0.items) })
        let found = rotated(discovery.filter(fits), turn: turn, fatigue: fatigue, keepRank: false)
        let ranked = found.filter { topKeys.contains($0.motorID) }
        let fresh = found.filter { !topKeys.contains($0.motorID) }
        let tops = interleave(batches.filter(\.top).map { take($0.items) })
        let queues: [String: [T]] = [
            "mine": mine.filter { !topKeys.contains($0.motorID) },
            "tops": platformsFirst(mine.filter { topKeys.contains($0.motorID) } + tops + ranked, away: away),
            "fresh": platformsFirst(fresh.filter { fatigue[$0.motorID] == nil } + fresh.filter { fatigue[$0.motorID] != nil }, away: away),
        ]
        var cursor: [String: Int] = ["mine": 0, "tops": 0, "fresh": 0]
        func peek(_ name: String) -> T? {
            let q = queues[name]!
            var c = cursor[name]!
            while c < q.count, seen.contains(q[c].motorID) { c += 1 }
            cursor[name] = c
            return c < q.count ? q[c] : nil
        }
        func pop(_ name: String) -> T? { let i = peek(name); if i != nil { cursor[name]! += 1 }; return i }

        var videos: [T] = [], topCount = 0
        while videos.count < size {
            let slot = videos.count
            var item: T?, source = ""
            if slot % discoveryEvery == discoveryEvery - 1, peek("fresh") != nil {
                item = pop("fresh"); source = "fresh"
            } else {
                let room = (topCount + 1) * 10 <= topTenths * (slot + 1)
                if room, peek("tops") != nil, peek("mine") == nil || topCount * 10 < topTenths * slot {
                    source = "tops"
                } else {
                    source = ["mine", "fresh"].first { peek($0) != nil } ?? (room ? "tops" : "")
                }
                item = source.isEmpty ? nil : pop(source)
            }
            guard let item else { break }
            if source == "tops" { topCount += 1 }
            seen.insert(item.motorID); videos.append(item)
        }
        while videos.count < mosaicMinVideos, let item = pop("tops") { seen.insert(item.motorID); videos.append(item) }
        return mix(videos, games.filter(fits), size: size)
    }

    static func mix<T: MotorTitle>(_ videos: [T], _ games: [T], size: Int) -> [T] {
        var out: [T] = [], keys = Set<String>(), vi = 0, gi = 0
        while out.count < size, vi < videos.count || gi < games.count {
            for _ in 0..<3 where vi < videos.count {
                if keys.insert(videos[vi].motorID).inserted { out.append(videos[vi]) }
                vi += 1
            }
            for _ in 0..<2 where gi < games.count {
                if keys.insert(games[gi].motorID).inserted { out.append(games[gi]) }
                gi += 1
            }
        }
        return Array(out.prefix(size))
    }

    static func interleave<T>(_ batches: [[T]]) -> [T] {
        var out: [T] = [], i = 0
        while batches.contains(where: { i < $0.count }) { out += batches.compactMap { i < $0.count ? $0[i] : nil }; i += 1 }
        return out
    }

    // MARK: la banda

    public static func pickMood(_ moods: [String], turn: Int) -> String? {
        guard !moods.isEmpty else { return nil }
        let moods = moods.sorted { Array($0.utf8).lexicographicallyPrecedes(Array($1.utf8)) }
        func mod(_ a: Int, _ b: Int) -> Int { ((a % b) + b) % b }
        if moods.count <= 2 { return moods[mod(turn, moods.count)] }
        func order(_ n: Int) -> [String] {
            moods.enumerated().map { (fnvOrder(n, $1), $0, $1) }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
        }
        let r = Int(floor(Double(turn) / Double(moods.count)))
        var o = order(r)
        if o[0] == order(r - 1).last! { o.swapAt(0, 1) }
        return o[mod(turn, moods.count)]
    }

    /// `away` (FR-5 A, 7 dic 2026): lo que se sabe que solo está fuera de tus plataformas baja con `platformsFirst` antes de
    /// cortar (`tests/fixtures/motor/plataformas-banda.json`). Vacío, la banda de siempre.
    public static func bandItems<T: MotorTitle>(_ fits: [T], taken: Set<String>, turn: Int, fatigue: [String: Int], count: Int,
                                                away: Set<String> = []) -> [T] {
        let t = Set(taken.map { titleID(key: $0) })
        let fresh = rotated(fits.filter { !t.contains($0.motorID) }, turn: turn, fatigue: fatigue, keepRank: false)
        let rest = rotated(fits.filter { t.contains($0.motorID) }, turn: turn, fatigue: fatigue, keepRank: false)
        return Array(platformsFirst(fresh + rest, away: away).prefix(count))
    }

    // MARK: «Porque viste»

    /// La semilla del día entre las últimas 12 (`imdbOf`), saltando las usadas los últimos 5 días (`used`: imdb → día).
    public static func pickSeed<T>(_ seeds: [T], imdbOf: (T) -> String?, day: Int, used: [String: Int],
                                   hasRelated: (T) -> Bool = { _ in true }) -> T? {
        let pool = seeds.prefix(seedsMax).compactMap { s in imdbOf(s).flatMap { $0.isEmpty ? nil : ($0, s) } }
        guard !pool.isEmpty else { return nil }
        let order = pool.enumerated().map { (fnvOrder(day, $1.0), $0, $1) }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
        func rested(_ id: String) -> Bool { day - (used[id] ?? -1_000_000) > seedRestDays || used[id] == day }
        let fresh = order.filter { rested($0.0) }
        let tired = order.enumerated().filter { !rested($1.0) }.map { (used[$1.0] ?? 0, $0, $1) }
            .sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
        return (fresh + tired).first { hasRelated($0.1) }?.1 ?? order[0].1
    }
}
