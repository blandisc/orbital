import Foundation
import OrbitalCore

/// Lo que Buscar recuerda entre búsquedas y al volver a abrir la app (revisión del 14 dic 2026): los resultados de las
/// últimas búsquedas (un día) y qué tan conocido es cada título (7 días; uno de este año, 1 día, porque su fama aún se mueve).
/// Vive en un archivo de Caches (`Services.caches`), no en los ajustes del teléfono, con tope de tamaño; «Borrar búsquedas
/// recientes» también lo borra. También el fondo de TMDB del «Mejor resultado» (7 días): lo guardado se pinta sin preguntarle
/// nada a TMDB (Fer, 13 dic 2026: «no más de 10 % del tiempo»).
@MainActor
final class SearchMemory {
    struct Entry: Codable, Sendable { var results: [SearchModel.Result]; var date: Date }
    private struct Saved: Codable, Sendable {
        var entries: [String: Entry]; var order: [String]; var fame: [String: Double]; var fameUntil: [String: Date]
        /// Opcional: lo guardado antes del 14 dic 2026 no lo trae.
        var art: [String: String]?, artUntil: [String: Date]?
    }

    static let key = "search-memory"
    /// Lo de antes de esta versión (en los ajustes del teléfono): se borra al leer.
    static let legacyKey = "search-cache"
    static let searches = 40, perSearch = 40, fameMax = 3000
    static let ttl: TimeInterval = 86400, fameTTL: TimeInterval = 7 * 86400, fameTTLRecent: TimeInterval = 86400
    /// Se escribe un rato después y de una vez (las pruebas lo acortan).
    nonisolated(unsafe) static var persistDelay: UInt64 = 2_000_000_000

    private let store: CacheStore
    private let clock: () -> Date
    private var entries: [String: Entry] = [:], order: [String] = []
    private var fame: [String: Double] = [:], fameUntil: [String: Date] = [:]
    private var art: [String: String] = [:], artUntil: [String: Date] = [:]
    private var scheduled = false

    init(store: CacheStore, legacy: KeyValueStore, clock: @escaping () -> Date = { Date() }) {
        self.store = store; self.clock = clock
        legacy.set(Self.legacyKey, data: nil)
        guard let data = store.data(Self.key), let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        let now = clock()
        entries = saved.entries.filter { now.timeIntervalSince($0.value.date) < Self.ttl }
        order = saved.order.filter { entries[$0] != nil }
        for (id, until) in saved.fameUntil where until > now { fame[id] = saved.fame[id]; fameUntil[id] = until }
        for (id, until) in saved.artUntil ?? [:] where until > now { art[id] = saved.art?[id]; artUntil[id] = until }
    }

    /// Lo guardado de esa búsqueda, si aún no vence (también en memoria: la app puede llevar abierta más de un día).
    func results(_ key: String) -> [SearchModel.Result]? {
        guard let e = entries[key] else { return nil }
        guard clock().timeIntervalSince(e.date) < Self.ttl else { entries[key] = nil; order.removeAll { $0 == key }; return nil }
        return e.results
    }

    func remember(_ results: [SearchModel.Result], for key: String) {
        entries[key] = Entry(results: Array(results.prefix(Self.perSearch)), date: entries[key]?.date ?? clock())
        order.removeAll { $0 == key }; order.append(key)
        while order.count > Self.searches { entries[order.removeFirst()] = nil }
        persistSoon()
    }

    /// La fama ya sabida de ese título (nil: no se sabe o venció).
    func fame(_ id: String) -> Double? {
        guard let until = fameUntil[id], until > clock() else { return nil }
        return fame[id]
    }

    /// `recent`: los de este año (su fama dura menos).
    func rememberFame(_ found: [String: Double], recent: Set<String>) {
        guard !found.isEmpty else { return }
        let now = clock()
        for (id, value) in found { fame[id] = value; fameUntil[id] = now.addingTimeInterval(recent.contains(id) ? Self.fameTTLRecent : Self.fameTTL) }
        if fame.count > Self.fameMax {
            for id in fameUntil.sorted(by: { $0.value < $1.value }).prefix(fame.count - Self.fameMax).map(\.key) { fame[id] = nil; fameUntil[id] = nil }
        }
        persistSoon()
    }

    /// El fondo de TMDB ya decidido de ese título («»: TMDB no lo tiene; nil: no se sabe o venció).
    func art(_ id: String) -> String? {
        guard let until = artUntil[id], until > clock() else { return nil }
        return art[id]
    }

    /// Solo lo que contestó TMDB (no «tardó»: eso se vuelve a preguntar). Con el tope de la fama.
    func rememberArt(_ id: String, _ url: String) {
        guard art[id] != url || artUntil[id] == nil else { return }
        let now = clock()
        art[id] = url; artUntil[id] = now.addingTimeInterval(Self.fameTTL)
        if art.count > Self.fameMax {
            for old in artUntil.sorted(by: { $0.value < $1.value }).prefix(art.count - Self.fameMax).map(\.key) { art[old] = nil; artUntil[old] = nil }
        }
        persistSoon()
    }

    func clear() {
        entries = [:]; order = []; fame = [:]; fameUntil = [:]; art = [:]; artUntil = [:]
        store.set(Self.key, data: nil)
    }

    private func persistSoon() {
        guard !scheduled else { return }
        scheduled = true
        Task { [weak self] in
            _ = await Task.nap(nanoseconds: Self.persistDelay)
            guard let self else { return }
            self.scheduled = false
            let saved = Saved(entries: self.entries, order: self.order, fame: self.fame, fameUntil: self.fameUntil, art: self.art, artUntil: self.artUntil)
            self.store.set(Self.key) { try? JSONEncoder().encode(saved) }   // se codifica fuera del hilo principal
        }
    }
}
