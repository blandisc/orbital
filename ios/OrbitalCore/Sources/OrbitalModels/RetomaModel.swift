import Foundation
import OrbitalCore

/// Una serie que dejaste a medias hace tiempo («Retoma tus series», RT-A · RC-1 · RU-1, Fernando, 5 dic 2026).
public struct DroppedSeries: Sendable, Equatable, Codable, Identifiable {
    public var id: String
    public var name: String
    public var poster: String?
    /// El capítulo que sigue (o el que dejaste a medias).
    public var season: Int?
    public var episode: Int?
    /// Cuándo la viste por última vez (epoch).
    public var lastWatched: Double
    /// Dónde ibas dentro de ese capítulo (0–1), si lo dejaste a medias.
    public var progress: Double?
}

/// RC-1: viste 3 capítulos o más, no la acabaste (el que sigue no lo has visto) y no ves nada de ella desde hace 2 meses.
/// Las que quitaste con «No me interesa», nunca. La más reciente primero.
public enum DroppedRule {
    public static let minSeen = 3
    public static let idleDays: Double = 60
    public static let shown = 10

    public static func pick(_ library: [Watchable], dismissed: Set<String>, now: Double) -> [DroppedSeries] {
        let limit = now - idleDays * 86_400
        return library.compactMap { w -> DroppedSeries? in
            guard w.type == "series", !dismissed.contains(w.id), let video = w.videoID, let last = w.lastWatched, last < limit else { return nil }
            let seen = w.seen ?? []
            guard seen.count >= minSeen, !seen.contains(video) else { return nil }   // el que sigue ya visto: ibas al día
            let ep = w.episode
            return DroppedSeries(id: w.id, name: w.name, poster: w.poster, season: ep.season, episode: ep.episode, lastWatched: last,
                                 progress: w.progress)
        }
        .sorted { $0.lastWatched > $1.lastWatched }
        .prefix(shown).map { $0 }
    }
}

/// La entrada en Explorar: lo de la biblioteca del teléfono, sin pedir nada a la red.
@MainActor
public final class RetomaModel: ObservableModel {
    public private(set) var series: [DroppedSeries] = [] { didSet { if series != oldValue { changed() } } }
    private let services: Services
    static let dismissedKey = "retoma:dismissed"
    /// La última tira, para abrir con ella (llegar tarde empujaba lo de abajo, 15 dic 2026).
    static let lastKey = "retoma:last"

    public init(_ services: Services) {
        self.services = services
        super.init()
        series = services.kv.decoded([DroppedSeries].self, Self.lastKey) ?? []
    }

    public func load(now: Date = Date()) async {
        let library = await services.watch.library()
        let dismissed = Set(services.kv.decoded([String].self, Self.dismissedKey) ?? [])
        series = DroppedRule.pick(library, dismissed: dismissed, now: now.timeIntervalSince1970)
        services.kv.setEncoded(Self.lastKey, series)
    }

    /// «No me interesa»: no vuelve.
    public func dismiss(_ id: String) {
        var all = services.kv.decoded([String].self, Self.dismissedKey) ?? []
        all.append(id)
        services.kv.setEncoded(Self.dismissedKey, all)
        series.removeAll { $0.id == id }
        services.kv.setEncoded(Self.lastKey, series)
    }
}
