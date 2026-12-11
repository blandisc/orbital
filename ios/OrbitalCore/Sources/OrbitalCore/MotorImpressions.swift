import Foundation
import os

/// Las impresiones del motor fresco en el iPhone (FR-1 B, 7 dic 2026): qué se te mostró de verdad en cada entrada, para que el
/// motor no repita de más. Sin TV, el iPhone las guarda (mismo formato que `impresiones.json` de la TV: {id: [primera, última,
/// veces, abierto, previa]}, tope de 2000 títulos y 30 días) y junta lotes; al volver la TV, los manda en una sola petición
/// (`POST /api/foryou/impressions` con `lots`), idempotente por el id del lote.
public final class MotorImpressions: Sendable {
    public static let entries = ["mosaic", "band", "saga", "moment", "because", "decide", "lists"]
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

    struct Saved: Codable, Sendable { var ids: [String: [Double]] = [:]; var seeds: [String: Int] = [:]; var lots: [Lot] = [] }

    private let kv: KeyValueStore
    struct State: Sendable {
        var saved: Saved
        var openedToday: [String: Int] = [:]   // entrada → día en que ya mandó con lo que abrió
    }
    private let state: OSAllocatedUnfairLock<State>
    /// Una ausencia así de larga empieza otra racha (`primera`), como `STREAK_GAP` de la TV (11 dic 2026).
    public static let streakGap: Double = 7 * 86_400

    public init(kv: KeyValueStore) {
        self.kv = kv
        state = OSAllocatedUnfairLock(initialState: State(saved: kv.decoded(Saved.self, Self.key) ?? Saved()))
    }

    /// Lo que estuvo en pantalla en una entrada. `turnStart`: lo mostrado dentro del turno guarda la vez anterior (`previa`).
    public func shown(_ entry: String, ids: [String], at now: Double, turnStart: Double, day: Int) {
        guard Self.entries.contains(entry) else { return }
        let keys = Array(Set(ids.map { Motor.titleID(key: $0) }.filter { !$0.isEmpty })).sorted()
        guard !keys.isEmpty else { return }
        state.withLock { st in
            for k in keys {
                var r = st.saved.ids[k] ?? [now, 0, 0, 0, 0]
                if r.count < 5 { r += Array(repeating: 0, count: 5 - r.count) }
                if r[1] < turnStart { r[4] = r[1] }
                if now - r[1] >= Self.streakGap { r[0] = now }   // vuelve tras una semana sin salir: otra racha (como la TV)
                r[1] = now; r[2] += 1
                st.saved.ids[k] = r
            }
            // Lo de la última hora va en el mismo lote (sin TV un día entero no llena el tope de lotes).
            var lot = st.saved.lots.last.flatMap { now - $0.at < 3600 ? $0 : nil } ?? Lot(id: UUID().uuidString, at: now)
            if lot.id == st.saved.lots.last?.id { st.saved.lots.removeLast() }
            lot.shown[entry] = Array(Set((lot.shown[entry] ?? []) + keys)).sorted()
            if st.openedToday[entry] != day { st.openedToday[entry] = day; lot.opens[entry] = Array(keys.prefix(30)) }
            st.saved.lots.append(lot)
            Self.trim(&st.saved, now: now)
            save(st.saved)
        }
    }

    /// «Porque viste»: qué semilla se usó qué día (la del iPhone sin TV).
    public func usedSeed(_ imdb: String, day: Int) {
        state.withLock { st in
            st.saved.seeds[imdb] = day
            st.saved.seeds = st.saved.seeds.filter { day - $0.value <= 14 }
            save(st.saved)
        }
    }

    /// Lo abriste (una lista de Descubre, LR-A): `abierto` sube y ya no se cansa. Va en el lote como en la TV (`opened`).
    public func opened(_ id: String, at now: Double) {
        let key = Motor.titleID(key: id)
        guard !key.isEmpty else { return }
        state.withLock { st in
            var r = st.saved.ids[key] ?? [now, now, 1, 0, 0]
            if r.count < 5 { r += Array(repeating: 0, count: 5 - r.count) }
            r[3] += 1
            st.saved.ids[key] = r
            var lot = st.saved.lots.last.flatMap { now - $0.at < 3600 ? $0 : nil } ?? Lot(id: UUID().uuidString, at: now)
            if lot.id == st.saved.lots.last?.id { st.saved.lots.removeLast() }
            if !lot.opened.contains(key) { lot.opened.append(key) }
            st.saved.lots.append(lot)
            save(st.saved)
        }
    }

    /// Los registros cuyo id empieza con `prefix` («lista:», «momento:»), sin él: lo que leen `Motor.pickLists` y `pickMoment`.
    public func records(prefix: String) -> [String: [Double]] {
        state.withLock { st in
            var out: [String: [Double]] = [:]
            for (k, v) in st.saved.ids where k.hasPrefix(prefix) { out[String(k.dropFirst(prefix.count))] = v }
            return out
        }
    }

    /// El registro de un título ([primera, última, veces, abierto, previa]) o nil si nunca salió.
    public func record(_ id: String) -> [Double]? { state.withLock { st in st.saved.ids[id] } }

    public var seedsUsed: [String: Int] { state.withLock { st in st.saved.seeds } }
    public func fatigue(turnStart: Double) -> [String: Int] { state.withLock { st in Motor.fatigueMap(st.saved.ids, turnStart: turnStart) } }
    public var pendingLots: [Lot] { state.withLock { st in st.saved.lots } }

    /// Los lotes que la TV ya tiene (`merged` y `known`): se olvidan.
    public func delivered(_ ids: Set<String>) {
        state.withLock { st in st.saved.lots.removeAll { ids.contains($0.id) }; save(st.saved) }
    }

    /// Manda lo pendiente a la TV. Idempotente: si se corta, se reintenta con los mismos ids.
    public func flush(to remote: OrbitalRemote) async {
        let lots = pendingLots
        guard !lots.isEmpty else { return }
        let reply: JSON?
        do { reply = try await remote.foryouImpressions(lots: lots) } catch {
            Log.network.info("impresiones: la TV no las recibió, se reintenta luego: \(error.localizedDescription, privacy: .public)")
            return
        }
        guard let answer = reply else { return }
        let done = Set(((answer["merged"]?.array ?? []) + (answer["known"]?.array ?? [])).compactMap(\.string))
        delivered(done)
    }

    private static func trim(_ saved: inout Saved, now: Double) {
        saved.ids = saved.ids.filter { now - ($0.value.count > 1 ? $0.value[1] : 0) <= maxAge }
        if saved.ids.count > maxIDs {
            let keep = saved.ids.sorted { ($0.value[1], $0.key) > ($1.value[1], $1.key) }.prefix(maxIDs)
            saved.ids = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        saved.lots = saved.lots.filter { now - $0.at <= maxAge }.suffix(maxLots)
    }

    private func save(_ saved: Saved) { kv.setEncoded(Self.key, saved) }
}
