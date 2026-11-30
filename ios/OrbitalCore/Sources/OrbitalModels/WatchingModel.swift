import Foundation
import OrbitalCore

/// «Lo que ves» y el Wrapped: tu historial de Trakt (se trae una vez y se guarda un rato) contado por periodo. La tarjeta de
/// Para ti usa la semana; la pantalla cambia entre semana, mes, año y siempre.
@MainActor
public final class WatchingModel: ObservableModel {
    public private(set) var plays: [TraktPlay] = [] { didSet { changed() } }
    public private(set) var loaded = false { didSet { changed() } }
    /// La última vez no llegó el historial y no hay nada guardado: «No se pudo cargar», no «Nada en este periodo».
    public private(set) var failed = false { didSet { changed() } }
    public var period: WatchingStats.Period = .month { didSet { if period != oldValue { changed() } } }
    private var fetchedAt: Date?

    /// Cuánto se usa lo traído antes de preguntar por lo nuevo.
    public nonisolated static let ttl: TimeInterval = 10 * 60
    /// Hasta dónde se mira atrás para «Siempre».
    public nonisolated static let years = 10
    /// Cuántos días atrás se vuelven a pedir al forzar.
    public nonisolated static let refreshDays = 90
    static let cacheKey = "watching-history"
    /// Lo guardado en el iPhone: desde cuándo cubre y las vistas (así no se vuelve a bajar todo en cada arranque). Con el
    /// nombre del episodio: antes, al volver a abrir la app, «Día por día» se quedaba sin nombres (revisión del 30 nov 2026).
    private struct Saved: Codable {
        struct P: Codable { var at: Date; var kind, imdb, title: String; var minutes: Int; var genres: [String]; var season, episode: Int?; var episodeTitle: String? }
        var since: Date
        var plays: [P]
    }
    private var since: Date?

    private let services: Services
    private let clock: @Sendable () -> Date
    private let calendar: Calendar
    public init(_ services: Services, clock: @escaping @Sendable () -> Date = { Date() }, calendar: Calendar = .current) {
        self.services = services; self.clock = clock; self.calendar = calendar
        super.init()
        if let data = services.caches.data(Self.cacheKey), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            plays = saved.plays.map { TraktPlay(at: $0.at, kind: $0.kind, imdb: $0.imdb, title: $0.title, minutes: $0.minutes, genres: $0.genres, season: $0.season, episode: $0.episode, episodeTitle: $0.episodeTitle) }
            since = saved.since
            loaded = true
        }
    }

    public var linked: Bool { services.trakt?.linked == true }

    public func stats(_ period: WatchingStats.Period? = nil) -> WatchingStats {
        WatchingStats.make(plays, period: period ?? self.period, now: clock(), calendar: calendar)
    }

    /// El primer periodo con algo (semana, mes, año o siempre): a donde se cae al abrir y lo que dice la tarjeta de Explorar
    /// (Fernando, 1 nov 2026: el domingo la semana empieza vacía y todo decía «Aún nada»). nil sin nada en el historial.
    public func firstPeriodWithData() -> WatchingStats.Period? {
        WatchingStats.Period.allCases.first { !stats($0).isEmpty }
    }

    /// Lo último que viste (para decir por qué un periodo está vacío).
    public var lastPlay: TraktPlay? { plays.max { $0.at < $1.at } }

    /// Cuándo empezó un periodo (el domingo de esta semana, el 1 del mes…).
    public func start(of period: WatchingStats.Period) -> Date {
        WatchingStats.start(of: period, now: clock(), calendar: calendar, oldest: plays.map(\.at).min())
    }

    /// Quitaste algo de vistos (la ficha): sale ya de «Lo que ves» (lo guardado solo pregunta por lo nuevo y nunca se
    /// enteraba de lo que quitabas). `videoID` «tt123:1:5» es un episodio; si no, toda la película.
    public func forget(metaID: String, videoID: String) {
        let parts = videoID.split(separator: ":")
        if parts.count == 3, let season = Int(parts[1]), let episode = Int(parts[2]) {
            plays.removeAll { $0.imdb == metaID && $0.season == season && $0.episode == episode }
        } else {
            plays.removeAll { $0.imdb == metaID }
        }
        save()
    }

    /// Un historial ya armado (modo demostración, vistas previas): cuenta como recién traído.
    public func preload(_ plays: [TraktPlay]) {
        self.plays = plays; since = .distantPast; fetchedAt = clock(); loaded = true
    }

    /// Trae tu historial. La tarjeta de Para ti pide solo la semana (`full: false`); «Lo que ves» pide los diez años la
    /// primera vez. Lo traído se guarda en el iPhone y después solo se pregunta por lo nuevo (desde la última vista).
    public func load(full: Bool = false, force: Bool = false) async {
        guard let trakt = services.trakt, trakt.linked else { if fetchedAt == nil && since == nil { plays = [] }; loaded = true; return }
        let now = clock()
        let needed = full ? (calendar.date(byAdding: .year, value: -Self.years, to: now) ?? now)
                          : WatchingStats.start(of: .week, now: now, calendar: calendar)
        let covered = since.map { $0 <= needed } ?? false
        if covered, !force, let fetchedAt, now.timeIntervalSince(fetchedAt) < Self.ttl { return }
        var ok = true
        if covered {
            // Ya está guardado: solo lo nuevo desde la última vista. Al forzar (jalar, o viste / quitaste / cambiaste la fecha
            // de algo), los últimos 90 días se vuelven a pedir y reemplazan lo guardado: lo marcado con una fecha pasada
            // nunca llegaba y lo deshecho se quedaba contado (revisión del 28 nov 2026).
            let last = plays.map(\.at).max() ?? needed
            let window = calendar.date(byAdding: .day, value: -Self.refreshDays, to: now) ?? now
            let from = force ? max(needed, min(last.addingTimeInterval(1), window)) : last.addingTimeInterval(1)
            if let new = try? await trakt.plays(since: from, until: now, maxPages: force ? 20 : 5) {
                // Solo si llegó completa (sin topar las páginas): si no, lo que no llegó se borraría.
                if force, new.count < 20 * Trakt.historyPage { plays.removeAll { $0.at >= from && $0.at <= now } }
                merge(new)
            } else { ok = false }
        } else if let found = try? await trakt.plays(since: needed, until: now, maxPages: full ? 40 : 4) {
            // Se junta con lo que ya hay (no se reemplaza): si la semana de la tarjeta llegaba después de los diez años,
            // los borraba y guardaba solo la semana.
            merge(found); since = min(since ?? needed, needed)
        } else { ok = false }
        // Saliste antes de que llegara (cambiar de sección cancela): no es una falla; se vuelve a pedir al regresar.
        if Task.isCancelled { loaded = true; return }
        // Con algo guardado se muestra eso (aunque no llegara lo nuevo); sin nada, es un error de verdad.
        failed = !ok && plays.isEmpty
        guard ok else { loaded = true; return }
        fetchedAt = now
        loaded = true
        save()
    }

    private func merge(_ new: [TraktPlay]) {
        func key(_ p: TraktPlay) -> String { "\(p.at.timeIntervalSince1970)|\(p.imdb)|\(p.season ?? -1)|\(p.episode ?? -1)" }
        var seen = Set(plays.map(key))
        plays += new.filter { seen.insert(key($0)).inserted }
    }

    private func save() {
        guard let since else { return }
        let saved = Saved(since: since, plays: plays.map { .init(at: $0.at, kind: $0.kind, imdb: $0.imdb, title: $0.title, minutes: $0.minutes, genres: $0.genres, season: $0.season, episode: $0.episode, episodeTitle: $0.episodeTitle) })
        services.caches.set(Self.cacheKey) { try? JSONEncoder().encode(saved) }   // se codifica fuera del hilo principal
    }
}
