import Foundation
import OrbitalCore

/// Una parte de una saga, ya con su id de IMDb (para su arte de metahub y para abrir su ficha).
public struct SagaPart: Sendable, Equatable, Identifiable, Codable {
    public var imdb: String
    public var title: String
    public var year: Int?
    public var watched: Bool
    /// Cuánto dura (para «Termina a las…»); nil si TMDB no lo dice.
    public var runtime: Int?
    public var id: String { imdb }
    public init(imdb: String, title: String, year: Int?, watched: Bool, runtime: Int? = nil) {
        self.imdb = imdb; self.title = title; self.year = year; self.watched = watched; self.runtime = runtime
    }
}

/// Una saga a la que le faltan una o dos (EN6, «Saga en mosaico», plan del motor de recomendación, 3 dic 2026).
public struct Saga: Sendable, Equatable, Codable {
    public var name: String
    public var parts: [SagaPart]
    /// La que sigue: la primera estrenada que no has visto.
    public var next: SagaPart
    public var watchedCount: Int { parts.filter(\.watched).count }
    /// Las estrenadas (las que cuentan para «2 de 3 vistas»).
    public var total: Int { parts.count }
    public init(name: String, parts: [SagaPart], next: SagaPart) { self.name = name; self.parts = parts; self.next = next }

    /// La regla de LU-1: sale solo si ya viste al menos una y faltan 1 o 2 de las estrenadas. Sin eso, nil.
    public static func pick(name: String, parts: [SagaPart], thisYear: Int) -> Saga? {
        let released = parts.filter { ($0.year ?? .max) <= thisYear }
        let missing = released.filter { !$0.watched }
        guard released.contains(where: \.watched), (1...2).contains(missing.count), let next = missing.first else { return nil }
        return Saga(name: name, parts: released, next: next)
    }
}

/// EN6 en Inicio: de lo último que viste (películas), la primera saga a la que le faltan una o dos. Sin clave de TMDB o sin
/// historial, nada (la fila no se pinta).
@MainActor
public final class SagaModel: ObservableModel {
    public private(set) var saga: Saga? { didSet { if saga != oldValue { changed() } } }
    private let services: Services
    /// Cuántas películas de lo último que viste se revisan (cada una cuesta una petición a TMDB).
    static let lookups = 4

    /// La última que salió, guardada en el teléfono: la fila aparece al instante y se pone al día por detrás (Fernando, 3 dic
    /// 2026: «se tardaron en salir las nuevas secciones»).
    static let cacheKey = "saga:last"

    public init(_ services: Services) {
        self.services = services
        super.init()
        saga = services.kv.decoded(Saga.self, Self.cacheKey)
    }

    public func load() async {
        let found = await find()
        guard !Task.isCancelled else { return }
        saga = found
        services.kv.setEncoded(Self.cacheKey, found)
    }

    private func find() async -> Saga? {
        guard services.hasTMDBKey else { return nil }
        let tmdb = services.tmdb
        let recent = await services.forYou.recentSeeds().filter { $0.kind == "movie" }
        var watched = Set(recent.map(\.imdb))
        if let trakt = services.trakt, trakt.linked {
            do { watched.formUnion(try await trakt.watchedIDs()) } catch { /* sin Trakt a la mano: basta lo reciente */ }
        }
        let thisYear = Calendar.current.component(.year, from: Date())
        var tried = Set<Int>()
        for seed in recent.prefix(Self.lookups) {
            guard !Task.isCancelled else { return nil }
            // Un tropiezo de TMDB con una semilla no tumba las demás: se brinca a la siguiente.
            let found: (id: Int, name: String), collection: (name: String, parts: [TmdbTitle])
            do {
                guard let ref = try await tmdb.collection(imdb: seed.imdb), tried.insert(ref.id).inserted else { continue }
                found = ref
                collection = try await tmdb.collectionParts(id: ref.id)
            } catch { continue }
            guard collection.parts.count > 1 else { continue }
            // Las fichas de todas las partes a la vez (antes una tras otra: con cinco películas, cinco esperas seguidas).
            let seen = watched
            let parts = await withTaskGroup(of: (Int, SagaPart?).self) { group in
                for (i, p) in collection.parts.enumerated() {
                    group.addTask {
                        let details: TmdbDetails
                        do { details = try await tmdb.details(kind: "movie", tmdbID: p.tmdbID) } catch { return (i, nil) }   // una parte que no llega no tumba la saga
                        guard let imdb = details.imdb else { return (i, nil) }
                        return (i, SagaPart(imdb: imdb, title: p.title, year: p.year, watched: seen.contains(imdb), runtime: details.runtime))
                    }
                }
                var all: [(Int, SagaPart?)] = []
                for await r in group { all.append(r) }
                return all.sorted { $0.0 < $1.0 }.compactMap(\.1)
            }
            if let pick = Saga.pick(name: collection.name.isEmpty ? found.name : collection.name, parts: parts, thisYear: thisYear) { return pick }
        }
        return nil
    }
}
