import Foundation
import OrbitalCore

/// EN5 en Explorar: lo que llega pronto a los cines y a quién ya le pediste «Avísame» (se guarda en el teléfono).
@MainActor
public final class ComingSoonModel: ObservableModel {
    public private(set) var items: [UpcomingRelease] = [] { didSet { if items != oldValue { changed() } } }
    /// Los que pediste que te avise (su id de TMDB).
    public private(set) var reminders: Set<Int> = [] { didSet { if reminders != oldValue { changed() } } }
    private let services: Services
    static let key = "coming-soon-reminders"
    /// Cuántos caben en la fila.
    public static let count = 10

    public init(_ services: Services) {
        self.services = services
        super.init()
        reminders = Set((services.kv.data(Self.key).flatMap { try? JSONDecoder().decode([Int].self, from: $0) }) ?? [])
    }

    public func load() async {
        guard services.hasTMDBKey else { return }
        let region = services.appSettings.region
        if let found = try? await services.tmdb.upcomingMovies(region: region.isEmpty ? "MX" : region) {
            items = Array(found.prefix(Self.count))
        }
    }

    public func reminds(_ r: UpcomingRelease) -> Bool { reminders.contains(r.tmdbID) }

    /// «Avísame» ↔ «Te aviso ese día». Devuelve si quedó pedido.
    @discardableResult public func toggle(_ r: UpcomingRelease) -> Bool {
        if reminders.contains(r.tmdbID) { reminders.remove(r.tmdbID) } else { reminders.insert(r.tmdbID) }
        services.kv.set(Self.key, data: try? JSONEncoder().encode(reminders.sorted()))
        return reminders.contains(r.tmdbID)
    }
}
