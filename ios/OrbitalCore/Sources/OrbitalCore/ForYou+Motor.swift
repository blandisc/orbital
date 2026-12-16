import Foundation

/// Motor fresco (MO, 7 dic 2026) y huecos del Top 10 (T10-1 B) en ForYou.
extension ForYou {
    /// «Porque viste X»: lo último que viste (película o serie) y lo que Trakt relaciona con él, sin lo que ya descartaste.
    ///
    /// Sin elegir, cambia solo: cada día con otro de lo último que viste (antes era siempre lo más reciente, y si veías la
    /// misma serie varios días se quedaba clavado). `seed` (un id de IMDb): «Porque vi esto», el que elegiste tú.
    ///
    /// Motor fresco (MO, 7 dic 2026): la semilla del día es `Motor.pickSeed` (entre las últimas 12, sin repetir la de los
    /// últimos 5 días). Con TV, `console` trae la que eligió la TV hoy y su memoria de semillas: el iPhone no la calcula.
    public func becauseYouWatched(seed chosen: String? = nil, console: ConsoleMotor? = nil, timeZone: TimeZone = .current) async -> (seed: TraktEntry, items: [Suggestion])? {
        let seeds = await recentSeeds()
        guard !seeds.isEmpty else { return nil }
        if let chosen, let seed = seeds.first(where: { $0.imdb == chosen }), let found = await related(to: seed) { return found }
        if let wanted = console?.seed, let seed = seeds.first(where: { $0.imdb == wanted }), let found = await related(to: seed) { return found }
        let now = clock().timeIntervalSince1970
        let day = console?.dayNumber ?? Motor.dayNumber(now, offset: Double(timeZone.secondsFromGMT(for: clock())))
        let used = console?.seedsUsed ?? impressions.seedsUsed
        // El orden del día; la primera que tenga relacionados (se piden en ese orden, una a la vez).
        var pool = Array(seeds.prefix(Motor.seedsMax))
        while let seed = Motor.pickSeed(pool, imdbOf: { $0.imdb }, day: day, used: used) {
            if let found = await related(to: seed) {
                if console == nil { impressions.usedSeed(seed.imdb, day: day) }
                return found
            }
            pool.removeAll { $0.imdb == seed.imdb }
        }
        return nil
    }

    /// Lo que ya viste (IMDb), del historial de Trakt (guardado un rato): el motor no te lo vuelve a proponer. Sin Trakt, nada.
    public func motorWatched() async -> Set<String> {
        guard let trakt, trakt.linked else { return [] }
        return await Self.orEmpty("lo visto en Trakt") { try await remember("trakt:watched-ids", ttl: Self.recsTTL) { try await trakt.watchedIDs() } }
    }

    /// Lo que aún no se estrena (Fer, 8 dic 2026: Endgame, que vuelve a cines, salía en «Para esta noche»): solo sale en
    /// «Llega pronto». Los IMDb de sus estrenos, que deja `ComingSoonModel` al cargar; el motor los trata como vistos.
    public static let notOutYetKey = "coming-soon:imdb"
    public nonisolated func notOutYet() -> Set<String> { Set(kv.decoded([String].self, Self.notOutYetKey) ?? []) }

    /// El turno del iPhone sin TV (con TV, el de la TV: `ConsoleMotor.turn`).
    public nonisolated static func localTurn(_ now: Date, timeZone: TimeZone = .current) -> Motor.Turn {
        Motor.turn(of: now.timeIntervalSince1970, zone: Motor.zone(timeZone))
    }

    /// Una lista que no llegó se queda vacía, pero se anota en la bitácora (en vez de tragarse el error con `try?`).
    static func orEmpty<C: ExpressibleByArrayLiteral & Sendable>(_ what: String, isolation: isolated (any Actor)? = #isolation, _ op: () async throws -> C) async -> C {
        do { return try await op() } catch {
            Log.network.info("\(what, privacy: .public) no llegó: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// T10-1 B: los puestos de un Top 10 que no se encontraron (sin IMDb), con su nombre y su puesto oficial.
    public func chartGaps(listID: String, kind: String) async -> [ChartGap] {
        let kind = kind == "movie" ? "movie" : "series"
        var entries: [ChartEntry] = []
        if let charts, listID == "chart:netflix" { entries = await Self.orEmpty("Top 10 de Netflix") { try await charts.netflix(kind: kind) } }
        if let charts, let p = Charts.justWatchPlatforms.first(where: { "jw:\($0.brand)" == listID }) { entries = await Self.orEmpty("Top de \(p.brand)") { try await charts.justWatch(brand: p.brand, kind: kind) } }
        return entries.filter(\.isGap).map { ChartGap(rank: $0.rank, title: $0.title, kind: kind, poster: $0.poster) }
    }
}
