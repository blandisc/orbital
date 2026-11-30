import Foundation
import OrbitalAddons
import OrbitalCore

/// Canales de Inicio (docs/producto/inicio-benchmark/): las series que eliges, cada una siempre al aire con un episodio al
/// azar (`ChannelSchedule`), con la imagen y el nombre de ese capítulo (Cinemeta). Lo que eliges se guarda en el teléfono;
/// la primera vez hay unos canales de arranque. Se añade una serie buscándola o de las sugeridas.
@MainActor
public final class ChannelsModel: ObservableModel {
    /// Una serie elegida (lo que se guarda).
    public struct Pick: Codable, Sendable, Equatable, Identifiable {
        public var id: String, title: String, poster: String
        public init(id: String, title: String, poster: String) { self.id = id; self.title = title; self.poster = poster }
    }

    /// Un canal listo para pintar: la serie, su nombre original (el de Cinemeta, en inglés: con ese se buscan las fuentes),
    /// su logo, sus episodios y cuánto dura cada uno.
    public struct Channel: Sendable, Equatable, Identifiable {
        public var pick: Pick
        public var originalTitle: String
        public var logo: String?
        public var background: String
        public var episodes: [ChannelSchedule.Episode]
        public var length: TimeInterval
        public var id: String { pick.id }
        /// Lo que está al aire a esta hora.
        public func onAir(at now: Date) -> ChannelSchedule.OnAir? {
            ChannelSchedule.onAir(seriesID: pick.id, episodes: episodes, length: length, now: now)
        }
    }

    /// Los canales de arranque (antes de elegir) y las sugeridas para añadir.
    public nonisolated static let starters: [Pick] = [
        Pick(id: "tt0096697", title: "Los Simpson", poster: poster("tt0096697")),
        Pick(id: "tt0386676", title: "The Office", poster: poster("tt0386676")),
        Pick(id: "tt0108778", title: "Friends", poster: poster("tt0108778")),
        Pick(id: "tt0098904", title: "Seinfeld", poster: poster("tt0098904")),
        Pick(id: "tt0149460", title: "Futurama", poster: poster("tt0149460")),
    ]
    public nonisolated static let suggested: [Pick] = [
        Pick(id: "tt0903747", title: "Breaking Bad", poster: poster("tt0903747")),
        Pick(id: "tt0212671", title: "Malcolm", poster: poster("tt0212671")),
        Pick(id: "tt2467372", title: "Brooklyn Nine-Nine", poster: poster("tt2467372")),
        Pick(id: "tt10986410", title: "Ted Lasso", poster: poster("tt10986410")),
        Pick(id: "tt0118480", title: "Stargate SG-1", poster: poster("tt0118480")),
        Pick(id: "tt14452776", title: "The Bear", poster: poster("tt14452776")),
    ]
    nonisolated static func poster(_ id: String) -> String { String(format: ForYou.metahubPoster, id) }
    static let key = "home-channels"
    /// Si Cinemeta no dice cuánto dura un episodio.
    nonisolated static let defaultMinutes = 22

    /// Las series elegidas, en su orden.
    public private(set) var picks: [Pick] { didSet { if picks != oldValue { changed() } } }
    /// Las que ya se trajeron (en el orden de `picks`).
    public private(set) var channels: [Channel] = [] { didSet { if channels != oldValue { changed() } } }
    /// Lo que encontró la búsqueda.
    public private(set) var results: [Pick] = [] { didSet { if results != oldValue { changed() } } }
    /// La búsqueda no llegó (sin red): se dice eso, no «No encontré» (revisión del 28 nov 2026).
    public private(set) var searchFailed = false { didSet { if searchFailed != oldValue { changed() } } }
    /// Canales que agregaste y no salen en Inicio, y por qué (30 nov 2026: agregar una serie sin estrenar, o sin red, no
    /// hacía nada visible). Se vuelve a intentar al cargar otra vez.
    public enum Missing: Equatable, Sendable { case notAired, offline }
    public private(set) var missing: [String: Missing] = [:] { didSet { if missing != oldValue { changed() } } }
    private var loaded: [String: Channel] = [:]
    private var loading = false
    /// Se pidió cargar mientras otra carga seguía (cerraste la hoja con una serie nueva): al terminar, otra vuelta.
    private var loadAgain = false
    /// Cuántas letras hacen falta para buscar.
    public nonisolated static let minQuery = 2
    private let services: Services

    public init(_ services: Services) {
        self.services = services
        picks = services.kv.data(Self.key).flatMap { try? JSONDecoder().decode([Pick].self, from: $0) } ?? Self.starters
        super.init()
    }

    /// Sugeridas que aún no son canal.
    public var suggestions: [Pick] { Self.suggested.filter { s in !picks.contains { $0.id == s.id } } }
    public func isChannel(_ id: String) -> Bool { picks.contains { $0.id == id } }

    /// Trae los episodios de cada canal que falte (a la par); los que ya están no se vuelven a pedir.
    public func load() async {
        // Una a la vez (la del inicio y la de cerrar la hoja); la que llega durante otra no se pierde: se repite al final.
        guard !loading else { loadAgain = true; return }
        loading = true
        defer { loading = false }
        repeat {
            loadAgain = false
            await loadMissing()
        } while loadAgain
    }

    private func loadMissing() async {
        let pending = picks.filter { loaded[$0.id] == nil }
        let cinemeta = services.cinemeta
        let localizer = services.localizer
        let now = Date()
        await withTaskGroup(of: (String, Channel?, Missing?).self) { group in
            for pick in pending {
                group.addTask {
                    // En disco: la ficha de una serie larga pesa y no se vuelve a bajar en cada arranque.
                    guard let meta = try? await cinemeta.meta(kind: "series", id: pick.id, persist: true) else { return (pick.id, nil, .offline) }
                    // Los nombres de los episodios en tu idioma primero (TMDB, con su respaldo); lo que no, con su idioma
                    // marcado (R4: «Saddlesore Galactica» salía sin decir que es inglés). El nombre original de la serie se
                    // queda: con él se buscan las fuentes.
                    let local = await localizer.meta(kind: "series", meta: meta)
                    let channel = Self.channel(pick, meta: local, now: now, originalTitle: meta["name"]?.nonEmptyString)
                    return (pick.id, channel, channel == nil ? .notAired : nil)
                }
            }
            for await (id, channel, why) in group {
                if let channel { loaded[channel.id] = channel }
                missing[id] = why
            }
        }
        publish()
    }

    /// Un canal desde la ficha de Cinemeta: los episodios que ya salieron (sin especiales), con su imagen y su nombre.
    nonisolated static func channel(_ pick: Pick, meta: JSON, now: Date, originalTitle: String? = nil) -> Channel? {
        let day = ISODates.day
        let episodes = CinemetaParsing.seasons(meta).filter { !$0.isSpecials }.flatMap { season in
            season.episodes.filter { e in
                guard let released = e.released, let at = day.date(from: String(released.prefix(10))) else { return true }
                return at <= now
            }.map { ChannelSchedule.Episode(season: season.season, episode: $0.episode, name: $0.hasTitle ? $0.title : "", still: $0.thumbnail ?? "", videoID: $0.id,
                                            nameLanguage: $0.hasTitle ? $0.titleLanguage : nil) }
        }
        guard !episodes.isEmpty else { return nil }
        let info = CinemetaParsing.describe(meta)
        let minutes = Int(info.runtime.filter(\.isNumber)).flatMap { $0 >= 5 ? $0 : nil } ?? defaultMinutes
        return Channel(pick: pick, originalTitle: originalTitle ?? meta["name"]?.nonEmptyString ?? pick.title, logo: info.logo, background: meta["background"]?.nonEmptyString ?? String(format: ForYou.metahubBackground, pick.id),
                       episodes: episodes, length: TimeInterval(minutes * 60))
    }

    /// Prende o apaga un canal (al final de la fila si es nuevo).
    public func toggle(_ pick: Pick) {
        if isChannel(pick.id) { picks.removeAll { $0.id == pick.id } } else { picks.append(pick) }
        services.kv.set(Self.key, data: try? JSONEncoder().encode(picks))
        publish()
    }

    /// Busca series por nombre («mal» encuentra Malcolm).
    public func search(_ text: String) async {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= Self.minQuery else { results = []; searchFailed = false; return }
        let found: [JSON]
        do { found = try await services.cinemeta.search("series", query: query) } catch {
            guard !Task.isCancelled else { return }
            results = []; searchFailed = true; return
        }
        guard !Task.isCancelled else { return }
        searchFailed = false
        results = found.compactMap { m in
            guard let id = m["id"]?.nonEmptyString, id.hasPrefix("tt"), let name = m["name"]?.nonEmptyString else { return nil }
            return Pick(id: id, title: name, poster: m["poster"]?.nonEmptyString ?? Self.poster(id))
        }
    }

    private func publish() { channels = picks.compactMap { loaded[$0.id] } }
}
