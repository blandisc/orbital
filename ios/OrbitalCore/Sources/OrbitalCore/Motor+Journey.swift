import Foundation

extension Motor {
    public struct Theme: Decodable, Sendable {
        public let id: String, es: String, en: String, ids: [String]
        public init(id: String, es: String, en: String, ids: [String]) {
            self.id = id; self.es = es; self.en = en; self.ids = ids
        }
    }

    /// Solo los títulos que ya recibió el perfil. Las etiquetas aportan motivos, nunca permisos.
    public struct Journey: Sendable {
        public static let sceneLimit = 4
        public struct Scene: Equatable, Sendable {
            public let topic: String, ids: [String]
            public var index: Int
            public var focus: String { ids[index] }
        }
        public let titles: [String: Suggestion]
        public let themes: [String: Theme]
        public let topics: [String: [String]]
        private let turn: Int, fatigue: [String: Int], affinity: Set<String>, avoided: Set<String>
        private let ranked: Set<String>
        public private(set) var path = [Scene]()
        public private(set) var finalists = [String]()
        public private(set) var skipped = Set<String>()
        private var previous = [Scene]()
        private var visits = [String: Int]()
        public var scene: Scene? { path.last }
        public var canUndo: Bool { !previous.isEmpty }

        public init(items: [Suggestion], labels: [Theme], collections: [CanonCollection] = [],
                    year: Int, turn: Int, kind: String = "all", excluded: Set<String> = [],
                    affinity: Set<String> = [], avoided: Set<String> = [], fatigue: [String: Int] = [:]) {
            self.turn = turn; self.fatigue = fatigue; self.affinity = affinity; self.avoided = avoided
            var book = Dictionary(labels.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            var links = Motor.collectionTopics(collections)
            for t in labels { for id in t.ids { links[id, default: []].append(t.id) } }
            let blocked = Set(excluded.map { Motor.titleID(key: $0) })
            var pool = [String: Suggestion](), top = Set<String>()
            var invalid = Set<String>()
            for item in items {
                let id = item.motorID
                guard Motor.isIMDb(id), !blocked.contains(id), ["movie", "series"].contains(item.kind) else { continue }
                if item.rank != nil || item.reason == .popular || item.reason == .trending { top.insert(id) }
                if item.next != nil || item.reason == .watching || (item.year ?? year) > year { invalid.insert(id); continue }
                if let old = pool[id], old.kind != item.kind { invalid.insert(id); continue }
                guard !item.poster.isEmpty, !item.wide.isEmpty, !item.title.isEmpty else { continue }
                var copy = item
                copy.imdb = id
                if var old = pool[id] {
                    old.genres = Array(Set(old.genres + item.genres)).sorted()
                    old.runtime = old.runtime ?? item.runtime
                    old.year = old.year ?? item.year
                    old.logo = old.logo ?? item.logo
                    copy = old
                }
                pool[id] = copy
            }
            pool = pool.filter { !invalid.contains($0.key) && (kind == "all" || $0.value.kind == kind) }
            for (id, item) in pool {
                var tags = links[id] ?? []
                for genre in item.genres {
                    let key = "genre:" + genre.lowercased().replacingOccurrences(of: " ", with: "-")
                    if book[key] != nil { tags.append(key) }
                }
                if let y = item.year, y >= 1888 {
                    let d = y / 10 * 10, key = "decade:\(d)"
                    book[key] = Theme(id: key, es: "La década de \(d)", en: "The \(d)s", ids: [])
                    tags.append(key)
                }
                links[id] = Array(Set(tags)).sorted()
            }
            themes = book; titles = pool; ranked = top
            topics = links.filter { pool[$0.key] != nil }
            if let first = opening() { path = [first] }
        }

        private func opening(avoiding old: Scene? = nil) -> Scene? {
            var groups = [String: [String]]()
            for (id, tags) in topics where !skipped.contains(id) {
                for tag in tags where themes[tag] != nil { groups[tag, default: []].append(id) }
            }
            let recent = Set(old?.ids ?? [])
            func priority(_ tag: String) -> (Int, Int, Int, Int, UInt64, String) {
                let ids = groups[tag] ?? []
                let level = tag.hasPrefix("decade:") ? 2 : tag.hasPrefix("genre:") ? 1 : 0
                let scenePriority = ids.count < Self.sceneLimit ? level + 3 : level
                return (tag == old?.topic ? 1 : 0, visits[tag, default: 0], ids.allSatisfy(recent.contains) ? 1 : 0,
                        scenePriority, Motor.fnvOrder(turn, tag), tag)
            }
            guard let tag = groups.keys.filter({ (groups[$0]?.count ?? 0) >= 3 }).min(by: { priority($0) < priority($1) }),
                  var pool = groups[tag] else { return nil }
            var picks = [String]()
            while picks.count < Self.sceneLimit, !pool.isEmpty {
                let decades = Set(picks.compactMap { titles[$0]?.year.map { $0 / 10 } })
                let formats = Set(picks.compactMap { titles[$0]?.kind })
                func score(_ id: String) -> (Int, Int, Int, Int, UInt64, String) {
                    let contrast = titles[id].map { !formats.contains($0.kind) || ($0.year.map { !decades.contains($0 / 10) } ?? false) } ?? false
                    let match = picks.isEmpty ? affinity.contains(id) : picks.count == 1 ? !ranked.contains(id) : contrast
                    return (recent.contains(id) ? 1 : 0, avoided.contains(id) ? 1 : 0, match ? 0 : 1, fatigue[id] ?? 0, Motor.fnvOrder(turn, id), id)
                }
                guard let id = pool.min(by: { score($0) < score($1) }) else { break }
                picks.append(id); pool.removeAll { $0 == id }
            }
            return Scene(topic: tag, ids: picks, index: 0)
        }

        public func branches() -> [Choice] {
            guard let s = scene else { return [] }
            let unseen = branches(from: s.focus, context: s.topic, excluding: Set(path.flatMap(\.ids)))
            if unseen.count == 2 { return unseen }
            let all = branches(from: s.focus, context: s.topic, excluding: Set(path.map(\.focus)))
            return unseen.count >= all.count ? unseen : all
        }
        public func branches(from id: String, context: String? = nil, excluding: Set<String> = []) -> [Choice] {
            guard let tags = topics[id], !tags.isEmpty else { return [] }
            var query = Discovery(topics: topics)
            query.anchor = id; query.context = context; query.affinity = affinity
            query.exclude = skipped.union(excluding)
            let shared = Set(tags)
            let options = titles.values.filter { !shared.isDisjoint(with: topics[$0.motorID] ?? []) }
            return Motor.discover(options, request: query, turn: turn, fatigue: fatigue)
        }

        public mutating func select(_ index: Int) {
            guard let s = scene, s.ids.indices.contains(index) else { return }
            path[path.count - 1].index = index
        }
        public mutating func follow(_ choice: Choice) {
            guard let topic = choice.topic, branches().contains(choice) else { return }
            let exclusions = Set(path.flatMap(\.ids)).union(skipped).union([choice.imdb])
            let others = topics.keys.filter { !exclusions.contains($0) && topics[$0]?.contains(topic) == true }.sorted {
                (fatigue[$0] ?? 0, Motor.fnvOrder(turn, $0), $0) < (fatigue[$1] ?? 0, Motor.fnvOrder(turn, $1), $1)
            }
            path.append(Scene(topic: topic, ids: [choice.imdb] + others.prefix(Self.sceneLimit - 1), index: 0))
        }
        public mutating func back() { if path.count > 1 { path.removeLast() } }
        public mutating func reshuffle() {
            if let topic = scene?.topic { visits[topic, default: 0] += 1 }
            if let next = opening(avoiding: scene), next != scene { path = [next] }
        }
        public mutating func removeFinalist(_ id: String) {
            finalists.removeAll { $0 == id }
        }
        public mutating func toggleFinalist() {
            guard let id = scene?.focus else { return }
            if finalists.contains(id) { finalists.removeAll { $0 == id } }
            else if finalists.filter({ !skipped.contains($0) }).count < 3 { finalists.removeAll { skipped.contains($0) }; finalists.append(id) }
        }
        public mutating func skip() {
            guard let s = scene else { return }
            previous = path
            skipped.insert(s.focus)
            path = path.compactMap { old in
                let ids = old.ids.filter { !skipped.contains($0) }
                return ids.isEmpty ? nil : Scene(topic: old.topic, ids: ids, index: ids.firstIndex(of: old.focus) ?? 0)
            }
            if path.isEmpty, let next = opening(avoiding: s) { path = [next] }
        }
        public mutating func undo() {
            guard let s = previous.last else { return }
            skipped.remove(s.focus); path = previous; previous = []
        }
    }
}
