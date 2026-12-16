import Foundation

extension Motor {
    /// X1. La entrada ya respeta perfil y estrenos. Los temas proceden de una tabla editorial por IMDb.
    /// Las plataformas confirmadas se refieren a la región actual, nunca a pertenencia a listas.
    public struct Discovery: Sendable {
        public var topics: [String: [String]]
        public var anchor: String?
        /// Prioriza una conexión comprobada. A diferencia de intent, no restringe la otra rama.
        public var context: String?
        public var intent: String?
        public var kind: String?
        public var exclude = Set<String>()
        public var affinity = Set<String>()
        public var maxMinutes: Int?
        public var provider: String?
        public var confirmed = [String: [String]]()

        public init(topics: [String: [String]]) { self.topics = topics }
    }

    /// Claves ordenadas como en Python aunque las fuentes lleguen en otro orden. No convierte un episodio en una serie entera.
    public static func collectionTopics(_ collections: [CanonCollection]) -> [String: [String]] {
        var result = [String: [String]]()
        for collection in collections where !collection.id.isEmpty {
            let topic = (collection.family == .award ? "award:" : "canon:") + collection.id
            for item in collection.items where isIMDb(item.imdb) {
                if result[item.imdb]?.contains(topic) != true {
                    result[item.imdb, default: []].append(topic)
                }
            }
        }
        return result.mapValues { $0.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) } }
    }

    public struct Choice: Equatable, Sendable {
        public let imdb: String
        public let topic: String?
    }

    /// Una propuesta inicial o hasta dos caminos de motivo y destino distintos.
    /// El orden de llegada de las fuentes no determina el resultado. Espejo de foryou/discovery.py.
    public static func discover(_ items: [Suggestion], request: Discovery, turn: Int,
                                fatigue: [String: Int] = [:]) -> [Choice] {
        let origin = request.anchor.map { titleID(key: $0) }
        if let origin, !isIMDb(origin) { return [] }
        let blocked = Set(request.exclude.map { titleID(key: $0) })
        let preferred = Set(request.affinity.map { titleID(key: $0) })
        var tired = [String: Int]()
        for (key, value) in fatigue {
            let id = titleID(key: key)
            tired[id] = max(tired[id] ?? 0, min(2, value))
        }
        var formats = [String: Set<String>]()
        var durations = [String: Int]()
        for item in items {
            let id = item.motorID
            guard isIMDb(id), id != origin, !blocked.contains(id), item.kind == "movie" || item.kind == "series" else { continue }
            formats[id, default: []].insert(item.kind)
            if let minutes = item.runtime, minutes > 0 { durations[id] = max(durations[id] ?? 0, minutes) }
        }
        func eligible(_ id: String) -> Bool {
            guard let kinds = formats[id], kinds.count == 1 else { return false }
            if let kind = request.kind, !kinds.contains(kind) { return false }
            if let provider = request.provider, provider.isEmpty || request.confirmed[id]?.contains(provider) != true { return false }
            if let limit = request.maxMinutes {
                guard let minutes = durations[id], minutes <= limit else { return false }
            }
            if let intent = request.intent, intent.isEmpty || request.topics[id]?.contains(intent) != true { return false }
            return true
        }
        func rank(_ id: String) -> (Int, Int, UInt64, String) {
            (tired[id] ?? 0, preferred.contains(id) ? 0 : 1, fnvOrder(turn, id), id)
        }
        let ids = formats.keys.filter(eligible).sorted { rank($0) < rank($1) }
        guard let origin else {
            var links = [String: Int]()
            for id in ids {
                for t in Set(request.topics[id] ?? []) where !t.isEmpty { links[t, default: 0] += 1 }
            }
            func opening(_ id: String) -> (Int, Int, Int, UInt64, String) {
                let (level, cold, tie, name) = rank(id)
                let connected = (request.topics[id] ?? []).contains { (links[$0] ?? 0) > 1 }
                return (level, cold, connected ? 0 : 1, tie, name)
            }
            guard let first = ids.min(by: { opening($0) < opening($1) }) else { return [] }
            return [Choice(imdb: first, topic: request.intent)]
        }

        // Guardamos dos por formato y tema. La segunda rama puede necesitar el primer destino.
        var seen = Set<String>()
        var branches = [[Choice]]()
        for topic in request.topics[origin] ?? [] where !topic.isEmpty && seen.insert(topic).inserted {
            var options = [Choice]()
            var counts = [String: Int]()
            for id in ids where request.topics[id]?.contains(topic) == true {
                guard let kind = formats[id]?.first, (counts[kind] ?? 0) < 2 else { continue }
                counts[kind, default: 0] += 1
                options.append(Choice(imdb: id, topic: topic))
                if options.count == 4 { break }
            }
            if !options.isEmpty { branches.append(options) }
        }
        let active = branches.firstIndex { $0.first?.topic == request.context }
        if let active { branches.insert(branches.remove(at: active), at: 0) }
        var best = [Choice]()
        var cost = (Int.max, Int.max, Int.max)
        for (index, left) in branches.enumerated() where active == nil || index == 0 {
            for right in branches.dropFirst(index + 1) {
                for a in left {
                    for b in right where a.imdb != b.imdb {
                        let level = (tired[a.imdb] ?? 0) + (tired[b.imdb] ?? 0)
                        let cold = (preferred.contains(a.imdb) ? 0 : 1) + (preferred.contains(b.imdb) ? 0 : 1)
                        let candidate = (level, cold, formats[a.imdb] == formats[b.imdb] ? 1 : 0)
                        if candidate < cost { cost = candidate; best = [a, b] }
                    }
                }
            }
        }
        if !best.isEmpty { return best }
        if active != nil, let first = branches.first?.first { return [first] }
        guard let first = branches.compactMap(\.first).min(by: { rank($0.imdb) < rank($1.imdb) }) else { return [] }
        return [first]
    }
}
