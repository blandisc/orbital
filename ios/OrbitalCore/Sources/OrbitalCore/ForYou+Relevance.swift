import Foundation

// MARK: RS-A · el Índice de relevancia

extension ForYou {
    /// Cuántos días se esconden en el examen y de cuántas semillas anteriores se recomienda.
    static let backtestDays = 30, backtestSeeds = 8

    /// El examen con tu historial de Trakt: lo que viste en los últimos 30 días se esconde; con lo de antes, «Porque viste»
    /// recomienda, y se cuenta qué tanto acertó con lo que viste o guardaste después. Nil sin Trakt o sin historial suficiente.
    public func relevanceBacktest() async -> Double? {
        guard let trakt, trakt.linked else { return nil }
        let cut = clock().addingTimeInterval(-Double(Self.backtestDays) * 86_400)
        var entries: [TraktHistoryEntry] = []
        for page in 1...3 {
            let found: (entries: [TraktHistoryEntry], full: Bool)
            do { found = try await trakt.history(page: page, limit: 100) } catch {
                Log.network.info("relevancia: el historial de Trakt no llegó (página \(page)): \(error.localizedDescription)")
                break
            }
            entries += found.entries
            if !found.full || (found.entries.last.map { $0.at < cut } ?? true) && entries.count > 50 { break }
        }
        let after = Set(entries.filter { $0.at >= cut }.map(\.target.imdb))
        var watchlist: [TraktEntry] = []
        do { watchlist = try await trakt.watchlist() } catch {
            Log.network.info("relevancia: sin la lista de Trakt: \(error.localizedDescription)")
        }
        let saved = Set(watchlist.filter { ($0.listedAt ?? .distantPast) >= cut }.map(\.imdb))
        let before = entries.filter { $0.at < cut }
        let watchedBefore = Set(before.map(\.target.imdb))
        var seeds: [TraktEntry] = [], picked: Set<String> = []
        for e in before where picked.insert(e.target.imdb).inserted {
            seeds.append(TraktEntry(kind: e.kind, imdb: e.target.imdb, title: e.title, year: e.year, overview: ""))
            if seeds.count == Self.backtestSeeds { break }
        }
        var lists: [[String]] = []
        for seed in seeds {
            var related: [TraktEntry] = []
            do { related = try await trakt.related(kind: seed.kind, imdb: seed.imdb) } catch {
                Log.network.info("relevancia: sin parecidos de \(seed.imdb): \(error.localizedDescription)")
            }
            lists.append(related.map(\.imdb).filter { !watchedBefore.contains($0) && !dismissed.contains($0) })
        }
        return RelevanceIndex.backtest(recommendations: lists, hits: after.union(saved).subtracting(watchedBefore))
    }

    /// El índice completo: el examen más lo que pasa en este aparato.
    public func relevance() async -> RelevanceIndex {
        let log = RelevanceLog.load(kv)
        return RelevanceIndex(backtest: await relevanceBacktest(), use: log.use, keep: log.keep, freshness: log.freshness)
    }

    /// Lo que ves y haces con las recomendaciones se cuenta aquí (no sale del aparato).
    public func noteRelevance(_ change: @Sendable (inout RelevanceLog) -> Void) {
        var log = RelevanceLog.load(kv)
        change(&log)
        log.save(kv)
    }
}
