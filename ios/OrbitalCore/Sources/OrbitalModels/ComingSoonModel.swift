import Foundation
import OrbitalCore

/// EN5 en Explorar: lo que llega pronto a los cines y a quién ya le pediste «Avísame» (se guarda en el teléfono).
@MainActor
public final class ComingSoonModel: ObservableModel {
    public private(set) var items: [UpcomingRelease] = [] { didSet { if items != oldValue { changed() } } }
    /// Los que pediste que te avise (su id de TMDB).
    public private(set) var reminders: Set<Int> = [] { didSet { if reminders != oldValue { changed() } } }
    private let services: Services
    static let key = "coming-soon-reminders", cacheKey = "coming-soon:last"
    /// Cuántos caben en la fila.
    public static let count = 10

    public init(_ services: Services) {
        self.services = services
        super.init()
        // Lo último que llegó, al instante (la fila no aparece tarde); `load` lo pone al día.
        items = services.kv.decoded([UpcomingRelease].self, Self.cacheKey)?
            .filter { $0.daysLeft() >= 0 } ?? []
        if let data = services.kv.data(Self.key) {
            do { reminders = Set(try JSONDecoder().decode([Int].self, from: data)) } catch { reminders = [] }
        }
    }

    public func load() async {
        guard services.hasTMDBKey else { return }
        let region = services.appSettings.region
        do {
            items = Array(try await services.tmdb.upcomingMovies(region: region.isEmpty ? "MX" : region).prefix(Self.count))
            services.kv.setEncoded(Self.cacheKey, items)
        }
        catch { /* sin red: la fila no se pinta */ }
    }

    /// Modo demostración: estrenos de ejemplo (en la Mac no hay clave de TMDB y la fila no salía).
    public func showDemo(_ items: [UpcomingRelease]) { if self.items.isEmpty { self.items = items } }

    public func reminds(_ r: UpcomingRelease) -> Bool { reminders.contains(r.tmdbID) }

    /// «Avísame» ↔ «Te aviso ese día». Devuelve si quedó pedido.
    @discardableResult public func toggle(_ r: UpcomingRelease) -> Bool {
        if reminders.contains(r.tmdbID) { reminders.remove(r.tmdbID) } else { reminders.insert(r.tmdbID) }
        do { services.kv.set(Self.key, data: try JSONEncoder().encode(reminders.sorted())) } catch { /* una lista de números siempre se codifica */ }
        return reminders.contains(r.tmdbID)
    }
}
