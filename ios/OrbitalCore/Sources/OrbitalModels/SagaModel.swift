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
    /// Su nombre en inglés si está hecha en inglés (lo que dice el logo de metahub); `title` ya viene en tu idioma.
    public var englishTitle: String?
    /// Su logo de TMDB en tu idioma (o sin texto): va si el de metahub no dice `title`.
    public var localLogo: String?
    /// El día de estreno («2026-12-18»); nil si TMDB no lo trae (entonces cuenta el año).
    public var release: String?
    public var id: String { imdb }
    public init(imdb: String, title: String, year: Int?, watched: Bool, runtime: Int? = nil, englishTitle: String? = nil, localLogo: String? = nil) {
        self.imdb = imdb; self.title = title; self.year = year; self.watched = watched; self.runtime = runtime; self.englishTitle = englishTitle; self.localLogo = localLogo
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

    /// La regla de LU-1: sale solo si ya viste al menos una y faltan 1 o 2 de las estrenadas. Sin eso, nil. Estrenada es por
    /// su día (`today`, «2026-12-11»), no por el año: la que sale en unos días va en «Llega pronto» (PT-A, 11 dic 2026).
    public static func pick(name: String, parts: [SagaPart], thisYear: Int, today: String? = nil) -> Saga? {
        let released = parts.filter { part in
            if let today, let day = part.release { return day <= today }
            return (part.year ?? .max) <= thisYear
        }
        let missing = released.filter { !$0.watched }
        guard released.contains(where: \.watched), (1...2).contains(missing.count), let next = missing.first else { return nil }
        return Saga(name: name, parts: released, next: next)
    }

    /// La frase de arriba (la misma que la TV, `sagaPhrase` de entradas.js): «Te quedaste en la primera» solo si la única vista
    /// es la primera; si no, «Solo te falta una» o «Te faltan N».
    public enum Phrase: Equatable, Sendable { case stoppedAtFirst, oneLeft, left(Int) }
    public var phrase: Phrase {
        let left = total - watchedCount
        if watchedCount == 1, parts.first?.watched == true { return .stoppedAtFirst }
        return left == 1 ? .oneLeft : .left(left)
    }

    /// El nombre de la saga sin el «Colección» de TMDB («Dune - Colección» → «Dune»).
    public static func cleanName(_ name: String) -> String {
        for tail in [" - Colección", " – Colección", " Collection", " (Colección)"] where name.hasSuffix(tail) { return String(name.dropLast(tail.count)) }
        if name.hasPrefix("Colección ") { return String(name.dropFirst("Colección ".count)) }
        return name
    }

    /// Bajo cada póster, solo su nombre propio y sin año (`sagaPartName` de la TV): «Dune: Parte Dos» → «Parte Dos»; la
    /// primera, que se llama como la saga, se queda entera.
    public static func partName(_ title: String, saga: String) -> String {
        var t = title.trimmingCharacters(in: .whitespaces)
        if let r = t.range(of: #"\s*\((19|20)\d\d\)$"#, options: .regularExpression) { t.removeSubrange(r) }
        let base = cleanName(saga)
        for sep in [": ", " - ", " – ", " — ", " "] where t.count > base.count + sep.count && t.lowercased().hasPrefix((base + sep).lowercased()) {
            let rest = String(t.dropFirst(base.count + sep.count)).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return rest }
        }
        return t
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

    /// «Ya no me interesa la saga»: no vuelve a salir (se guarda su nombre en el teléfono).
    static let dismissedKey = "saga:dismissed"
    public func dismiss() {
        guard let saga else { return }
        var gone = services.kv.decoded([String].self, Self.dismissedKey) ?? []
        gone.append(saga.name)
        services.kv.setEncoded(Self.dismissedKey, gone)
        self.saga = nil
        services.kv.setEncoded(Self.cacheKey, Saga?.none)
    }

    /// «Marcar como vista» desde la saga: la parte se apaga al momento; si ya no falta ninguna, la saga se va.
    public func markedWatched(_ imdb: String) {
        guard let saga else { return }
        let parts = saga.parts.map { p in var p = p; if p.imdb == imdb { p.watched = true }; return p }
        let left = parts.filter { !$0.watched }
        self.saga = left.first.map { Saga(name: saga.name, parts: parts, next: $0) }
        services.kv.setEncoded(Self.cacheKey, self.saga)
    }

    /// Se vio la saga: la que sigue cuenta como mostrada (para que se canse, `Motor.sagaTired`), como en la TV.
    public func noteShown() {
        guard let saga else { return }
        let t = services.now().timeIntervalSince1970, zone = Motor.zone()
        services.forYou.impressions.shown("saga", ids: [saga.next.imdb], at: t, turnStart: Motor.turn(of: t, zone: zone).start,
                                          day: Motor.dayNumber(t, offset: zone(t)))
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
        let today = IsoDay().string(from: services.now())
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
                        var part = SagaPart(imdb: imdb, title: p.title, year: p.year, watched: seen.contains(imdb), runtime: details.runtime, englishTitle: details.englishTitle, localLogo: details.localLogo)
                        part.release = p.release
                        return (i, part)
                    }
                }
                var all: [(Int, SagaPart?)] = []
                for await r in group { all.append(r) }
                return all.sorted { $0.0 < $1.0 }.compactMap(\.1)
            }
            if (services.kv.decoded([String].self, Self.dismissedKey) ?? []).contains(collection.name.isEmpty ? found.name : collection.name) { continue }
            if let pick = Saga.pick(name: collection.name.isEmpty ? found.name : collection.name, parts: parts, thisYear: thisYear, today: today),
               !Motor.sagaTired(services.forYou.impressions.record(pick.next.imdb), now: services.now().timeIntervalSince1970) { return pick }
        }
        return nil
    }
}
