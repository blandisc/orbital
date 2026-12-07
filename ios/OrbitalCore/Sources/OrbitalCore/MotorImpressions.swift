import Foundation

/// Las impresiones del motor fresco en el iPhone (FR-1 B, 7 dic 2026): qué se te mostró de verdad en cada entrada, para que el
/// motor no repita de más. Sin TV, el iPhone las guarda (mismo formato que `impresiones.json` de la TV: {id: [primera, última,
/// veces, abierto, previa]}, tope de 2000 títulos y 30 días) y junta lotes; al volver la TV, los manda en una sola petición
/// (`POST /api/foryou/impressions` con `lots`), idempotente por el id del lote.
public final class MotorImpressions: @unchecked Sendable {
    public static let entries = ["mosaic", "band", "saga", "moment", "because", "decide"]
    static let maxIDs = 2000, maxAge = 30 * Motor.day, maxLots = 100
    static let key = "motor-impressions"

    public struct Lot: Codable, Equatable, Sendable {
        public var id: String, at: Double
        public var shown: [String: [String]] = [:], opens: [String: [String]] = [:], opened: [String] = []
        public var json: JSON {
            .object(["id": .string(id), "at": .double(at),
                     "shown": .object(shown.mapValues { .array($0.map(JSON.string)) }),
                     "opens": .object(opens.mapValues { .array($0.map(JSON.string)) }),
                     "opened": .array(opened.map(JSON.string))])
        }
    }

    struct Saved: Codable { var ids: [String: [Double]] = [:]; var seeds: [String: Int] = [:]; var lots: [Lot] = [] }

    private let kv: KeyValueStore
    private let lock = NSLock()
    private var saved: Saved
    private var openedToday: [String: Int] = [:]   // entrada → día en que ya mandó con lo que abrió

    public init(kv: KeyValueStore) {
        self.kv = kv
        saved = kv.decoded(Saved.self, Self.key) ?? Saved()
    }

    /// Lo que estuvo en pantalla en una entrada. `turnStart`: lo mostrado dentro del turno guarda la vez anterior (`previa`).
    public func shown(_ entry: String, ids: [String], at now: Double, turnStart: Double, day: Int) {
        guard Self.entries.contains(entry) else { return }
        let keys = Array(Set(ids.map { Motor.titleID(key: $0) }.filter { !$0.isEmpty })).sorted()
        guard !keys.isEmpty else { return }
        lock.withLock {
            for k in keys {
                var r = saved.ids[k] ?? [now, 0, 0, 0, 0]
                if r.count < 5 { r += Array(repeating: 0, count: 5 - r.count) }
                if r[1] < turnStart { r[4] = r[1] }
                r[1] = now; r[2] += 1
                saved.ids[k] = r
            }
            // Lo de la última hora va en el mismo lote (sin TV un día entero no llena el tope de lotes).
            var lot = saved.lots.last.flatMap { now - $0.at < 3600 ? $0 : nil } ?? Lot(id: UUID().uuidString, at: now)
            if lot.id == saved.lots.last?.id { saved.lots.removeLast() }
            lot.shown[entry] = Array(Set((lot.shown[entry] ?? []) + keys)).sorted()
            if openedToday[entry] != day { openedToday[entry] = day; lot.opens[entry] = Array(keys.prefix(30)) }
            saved.lots.append(lot)
            trim(now: now)
            save()
        }
    }

    /// «Porque viste»: qué semilla se usó qué día (la del iPhone sin TV).
    public func usedSeed(_ imdb: String, day: Int) {
        lock.withLock {
            saved.seeds[imdb] = day
            saved.seeds = saved.seeds.filter { day - $0.value <= 14 }
            save()
        }
    }

    public var seedsUsed: [String: Int] { lock.withLock { saved.seeds } }
    public func fatigue(turnStart: Double) -> [String: Int] { lock.withLock { Motor.fatigueMap(saved.ids, turnStart: turnStart) } }
    public var pendingLots: [Lot] { lock.withLock { saved.lots } }

    /// Los lotes que la TV ya tiene (`merged` y `known`): se olvidan.
    public func delivered(_ ids: Set<String>) {
        lock.withLock { saved.lots.removeAll { ids.contains($0.id) }; save() }
    }

    /// Manda lo pendiente a la TV. Idempotente: si se corta, se reintenta con los mismos ids.
    public func flush(to remote: OrbitalRemote) async {
        let lots = pendingLots
        guard !lots.isEmpty, let answer = try? await remote.foryouImpressions(lots: lots) else { return }
        let done = Set(((answer["merged"]?.array ?? []) + (answer["known"]?.array ?? [])).compactMap(\.string))
        delivered(done)
    }

    private func trim(now: Double) {
        saved.ids = saved.ids.filter { now - ($0.value.count > 1 ? $0.value[1] : 0) <= Self.maxAge }
        if saved.ids.count > Self.maxIDs {
            let keep = saved.ids.sorted { ($0.value[1], $0.key) > ($1.value[1], $1.key) }.prefix(Self.maxIDs)
            saved.ids = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        saved.lots = saved.lots.filter { now - $0.at <= Self.maxAge }.suffix(Self.maxLots)
    }

    private func save() { kv.setEncoded(Self.key, saved) }
}
