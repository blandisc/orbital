import Foundation
import OrbitalAddons
import OrbitalCore

/// Descargas › Mi media: tu carpeta de OneDrive como biblioteca (como Infuse). Lo más reciente primero, filtros, sagas,
/// lo que no se reconoció (para corregirlo) y lo que ya bajaste al iPhone.
@MainActor
public final class MiMediaModel: ObservableModel {
    public enum Filter: String, CaseIterable, Sendable { case all, movies, series, unwatched }
    public enum Sort: String, CaseIterable, Sendable { case added, name }

    /// Una saga con al menos dos de tus películas («Dune: colección»).
    public struct Saga: Sendable, Equatable, Identifiable {
        public var id: Int
        public var name: String
        public var titles: [OneDriveLibrary.Title]
    }

    public private(set) var all: [OneDriveLibrary.Title] = [] { didSet { changed() } }
    public private(set) var unmatched: [OneDriveFile] = [] { didSet { changed() } }
    public private(set) var scannedAt: Date? { didSet { changed() } }
    public private(set) var scanning = false { didSet { changed() } }
    public private(set) var error: String? { didSet { changed() } }
    public private(set) var watched: Set<String> = [] { didSet { changed() } }
    /// Los videos que ya están (o se están bajando) en el iPhone: videoID → avance (1 = listo).
    public private(set) var onPhone: [String: Double] = [:] { didSet { changed() } }
    public private(set) var sagas: [Saga] = [] { didSet { changed() } }
    /// Los nombres en el idioma de la app (TMDB: es-MX, si no otra variante del español, si no el de Cinemeta): imdb → nombre.
    public private(set) var localizedNames: [String: String] = [:] { didSet { changed() } }
    public var filter: Filter = .all { didSet { changed() } }
    public var sort: Sort = .added { didSet { changed() } }

    /// Cuánto tiempo algo cuenta como «Nuevo».
    public static let newFor: TimeInterval = 14 * 86_400
    static let sagasKey = "onedrive-sagas"

    private let services: Services
    public init(_ services: Services) {
        self.services = services
        super.init()
        reload()
    }

    public var ready: Bool { services.oneDriveLibrary.ready }
    /// Conectado, pero sin carpeta elegida.
    public var needsFolder: Bool { services.oneDrive.linked && folder.isEmpty }
    public var folder: String { services.appSettings.oneDriveFolder }
    public var movies: Int { all.filter { $0.kind == "movie" }.count }
    public var series: Int { all.filter { $0.kind == "series" }.count }

    /// Lo que se ve con el filtro y el orden elegidos.
    public var shown: [OneDriveLibrary.Title] {
        let filtered = all.filter { t in
            switch filter {
            case .all: return true
            case .movies: return t.kind == "movie"
            case .series: return t.kind == "series"
            case .unwatched: return !watched.contains(t.imdb)
            }
        }
        switch sort {
        case .added: return filtered
        case .name: return filtered.sorted { name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending }
        }
    }

    /// «Recién agregado»: lo de las últimas dos semanas (hasta 12).
    public var recent: [OneDriveLibrary.Title] {
        let now = services.now()
        return Array(all.filter { ($0.added.map { now.timeIntervalSince($0) < Self.newFor }) ?? false }.prefix(12))
    }

    /// El nombre que se enseña: el traducido si lo hay.
    public func name(_ title: OneDriveLibrary.Title) -> String { localizedNames[title.imdb] ?? title.name }

    /// Pide a TMDB (por el mismo `Localizer` de las fichas) los nombres de tu biblioteca en el idioma de la app.
    public func localizeNames() async {
        var found: [String: String] = [:]
        for kind in ["movie", "series"] {
            let metas: [JSON] = all.filter { $0.kind == kind && $0.imdb.hasPrefix("tt") }.map { JSON.object(["id": .string($0.imdb), "name": .string($0.name)]) }
            guard !metas.isEmpty else { continue }
            for meta in await services.localizer.catalog(kind: kind, metas: metas) {
                if let id = meta["id"]?.string, let name = meta["name"]?.string { found[id] = name }
            }
        }
        if found != localizedNames { localizedNames = found }
    }

    public func isNew(_ title: OneDriveLibrary.Title) -> Bool {
        title.added.map { services.now().timeIntervalSince($0) < Self.newFor } ?? false
    }

    /// Cómo va bajar estos videos al iPhone (una película o una temporada entera): nil si alguno falta por pedir; menos de 1
    /// mientras alguno baja o está en pausa; 1 solo cuando todos llegaron. Así «Bajar temporada» lleva su anillo como la
    /// película y no dice «En el iPhone» en cuanto se encola (revisión del 29 nov 2026).
    public func phoneProgress(_ videoIDs: [String]) -> Double? {
        guard !videoIDs.isEmpty else { return nil }
        var sum = 0.0
        for id in videoIDs {
            guard let state = onPhone[id] else { return nil }
            sum += min(state, 1)
        }
        let all = videoIDs.allSatisfy { (onPhone[$0] ?? 0) >= 1 }
        return all ? 1 : min(sum / Double(videoIDs.count), 0.99)
    }

    /// Cuántos de sus videos ya están en el iPhone (película: 1 si alguna versión; serie: episodios).
    public func onPhoneCount(_ title: OneDriveLibrary.Title) -> Int {
        Set(title.entries.map(\.videoID)).filter { (onPhone[$0] ?? 0) >= 1 }.count
    }

    public func reload() {
        let library = services.oneDriveLibrary
        let before = scannedAt
        all = library.titles()
        unmatched = library.saved?.unmatchedFiles ?? []
        scannedAt = library.saved?.scannedAt
        // Una revisión nueva (la de Ajustes de OneDrive, tras volver a conectar u otra carpeta): el aviso de antes ya no aplica
        // y las sagas se rehacen. Antes el aviso se quedaba sobre una lista ya bien y las sagas enseñaban lo de la carpeta
        // anterior (revisión del 30 nov 2026).
        if let scannedAt, scannedAt != before { error = nil; sagasStale = true }
    }
    /// Las sagas son de una revisión anterior.
    private var sagasStale = false

    private var loadedAt: Date?
    /// Cuándo se intentó por última vez revisar en silencio una biblioteca vieja.
    private var quietScanAt: Date?
    /// Cada cuánto se vuelve a preguntar lo visto y las sagas al regresar a Mi media (s).
    static let reloadEvery: TimeInterval = 300
    /// Cada cuánto se ve el avance de lo que se baja mientras Mi media está a la vista (s).
    public static let downloadPoll: TimeInterval = 1

    /// Al abrir: lo guardado al instante; luego lo que esté viejo se revisa, lo visto (Trakt) y lo que ya está en el iPhone.
    /// Al regresar de una ficha no se repite todo (solo si pasaron `reloadEvery`), salvo la carpeta: si la acabas de elegir
    /// (o no hay nada guardado), se espera su revisión con «Revisando tu carpeta…» y sale lo encontrado sin salir y volver a
    /// entrar (revisión del 29 nov 2026: se quedaba en «Nada reconocido todavía»). Si ya va una revisión (la de Ajustes), se
    /// espera esa misma, no se pide otra.
    public func load() async {
        reload()
        await refreshPhone()
        let fresh = loadedAt.map { services.now().timeIntervalSince($0) < Self.reloadEvery } ?? false
        let stale = services.oneDriveLibrary.stale
        // Con lo de antes a la vista, una revisión vieja que ya se intentó hace poco no se repite en cada regreso (sin
        // internet pedía y fallaba cada vez, con «Revisando…» parpadeando).
        let triedLately = !all.isEmpty && (quietScanAt.map { services.now().timeIntervalSince($0) < Self.reloadEvery } ?? false)
        if fresh && (!stale || triedLately) { if sagasStale { await loadSagas() }; return }
        if !fresh { loadedAt = services.now() }
        // Sin nada que enseñar, el error se ve (con «Reintentar»); con lo de antes a la vista, una revisión vieja que falla no avisa.
        if stale && !triedLately {
            if !all.isEmpty { quietScanAt = services.now() }
            await scan(quiet: !all.isEmpty)
        }
        await refreshPhone()
        if !fresh, let trakt = services.trakt, trakt.linked, let ids = try? await trakt.watchedIDs() { watched = ids }
        await loadSagas()
    }

    public func refreshPhone() async {
        var found: [String: Double] = [:]
        // Lo que falló no cuenta (se puede volver a bajar desde aquí); lo pausado sí (con su avance).
        for item in await services.downloads.all where item.state != .failed && (item.addon == OneDriveLibrary.addonName || all.contains(where: { $0.imdb == item.metaID })) {
            found[item.videoID] = item.state == .done ? 1 : min(item.progress ?? 0, 0.99)
        }
        if found != onPhone { onPhone = found }
    }

    /// Mientras se ve Mi media (o una de sus fichas): el avance de lo que se baja.
    public func followDownloads() async {
        while !Task.isCancelled {
            await refreshPhone()
            guard await Task.nap(nanoseconds: UInt64(Self.downloadPoll * 1_000_000_000)) else { return }
        }
    }

    /// La copia que ya está en el iPhone (lista) de ese video, si la hay.
    func downloaded(_ title: OneDriveLibrary.Title, videoID: String) async -> DownloadItem? {
        guard let item = await services.downloads.item(DownloadItem.makeID(metaID: title.imdb, videoID: videoID)), item.state == .done else { return nil }
        return item
    }

    /// Con qué sigue «Ver» en una serie: donde ibas (lo tuyo en el teléfono, al día con Trakt), si ese episodio está en tu
    /// carpeta; si no, el primero que tienes.
    public func continueVideo(_ title: OneDriveLibrary.Title) async -> String? {
        let have = Set(title.entries.map(\.videoID))
        if title.kind == "movie" { return title.imdb }
        if let video = await services.watch.entry(metaID: title.imdb)?.videoID, have.contains(video) { return video }
        return title.entries.sorted { ($0.file.info.season ?? 0, $0.file.info.episode ?? 0) < ($1.file.info.season ?? 0, $1.file.info.episode ?? 0) }.first?.videoID
    }

    public func rescan() async {
        guard ready else { return }
        await scan(quiet: false)
        await loadSagas()
    }

    /// Revisa la carpeta con «Revisando…» a la vista. `quiet`: si falla, no se avisa (lo de antes se queda).
    private func scan(quiet: Bool) async {
        scanning = true; error = nil
        defer { scanning = false }
        do { _ = try await services.oneDriveLibrary.scan(); reload() }
        catch let e as OneDriveError { if !quiet { error = e.description } }
        catch { if !quiet { self.error = "No pude revisar tu OneDrive. Revisa tu conexión." } }
    }

    /// Sagas (TMDB): cada película se pregunta una vez y se recuerda; solo salen las que tienen dos o más tuyas.
    func loadSagas() async {
        sagasStale = false
        let tmdb = services.tmdb
        guard tmdb.configured else { return }
        var known = services.kv.data(Self.sagasKey).flatMap { try? JSONDecoder().decode([String: SagaRef].self, from: $0) } ?? [:]
        var asked = false
        for t in all where t.kind == "movie" && known[t.imdb] == nil {
            let found: (id: Int, name: String)?
            do { found = try await tmdb.collection(imdb: t.imdb) } catch { continue }   // sin red: se vuelve a preguntar después
            known[t.imdb] = SagaRef(id: found?.id ?? 0, name: found?.name ?? "")
            asked = true
        }
        if asked { services.kv.set(Self.sagasKey, data: try? JSONEncoder().encode(known)) }
        var groups: [Int: Saga] = [:]
        for t in all where t.kind == "movie" {
            guard let ref = known[t.imdb], ref.id > 0 else { continue }
            groups[ref.id, default: Saga(id: ref.id, name: ref.name, titles: [])].titles.append(t)
        }
        sagas = groups.values.filter { $0.titles.count >= 2 }.sorted { $0.name < $1.name }
    }

    struct SagaRef: Codable { var id: Int; var name: String }

    // MARK: un título
    /// Las temporadas de una serie con lo que tienes y lo que falta (los episodios ya estrenados que no están en tu carpeta).
    public struct EpisodeRow: Sendable, Equatable, Identifiable {
        public var episode: Episode
        public var season: Int
        public var versions: [OneDriveLibrary.Entry]
        public var id: String { episode.id }
        public var missing: Bool { versions.isEmpty }
    }

    public func episodes(_ title: OneDriveLibrary.Title) async -> [(season: Int, rows: [EpisodeRow])] {
        let have = Dictionary(grouping: title.entries, by: \.videoID)
        guard let meta = try? await services.cinemeta.meta(kind: "series", id: title.imdb) else {
            // Sin la ficha: solo lo que tienes, por temporada.
            let bySeason = Dictionary(grouping: title.entries) { $0.file.info.season ?? 0 }
            return bySeason.keys.sorted().map { s in
                (s, (bySeason[s] ?? []).sorted { ($0.file.info.episode ?? 0) < ($1.file.info.episode ?? 0) }.map { e in
                    EpisodeRow(episode: Episode(id: e.videoID, episode: e.file.info.episode ?? 0, title: "", thumbnail: nil, overview: "", released: nil, hasTitle: false),
                               season: s, versions: have[e.videoID] ?? [])
                })
            }
        }
        let now = services.now()
        let seasons = CinemetaParsing.seasons(meta).filter { !$0.isSpecials }
        // Solo las temporadas de las que tienes algo (una serie de 20 temporadas con una sola tuya no se llena de faltantes).
        let mine = Set(title.entries.compactMap(\.file.info.season))
        var result: [(season: Int, rows: [EpisodeRow])] = seasons.filter { mine.contains($0.season) }.map { season in
            (season.season, season.episodes.compactMap { ep in
                let versions = (have[ep.id] ?? []).sorted(by: OneDriveLibrary.better)
                if versions.isEmpty, let released = ep.released.flatMap(Self.date), released > now { return nil }   // aún no sale
                return EpisodeRow(episode: ep, season: season.season, versions: versions)
            })
        }
        // Lo que tienes y la ficha no conoce (especiales, una temporada que Cinemeta no lista): también sale, nunca se esconde.
        let known = Set(result.flatMap { $0.rows.map(\.id) })
        for (videoID, versions) in have where !known.contains(videoID) {
            guard let e = versions.first else { continue }
            let s = e.file.info.season ?? 0
            let row = EpisodeRow(episode: Episode(id: videoID, episode: e.file.info.episode ?? 0, title: "", thumbnail: nil, overview: "", released: nil, hasTitle: false),
                                 season: s, versions: versions.sorted(by: OneDriveLibrary.better))
            if let i = result.firstIndex(where: { $0.season == s }) { result[i].rows.append(row); result[i].rows.sort { $0.episode.episode < $1.episode.episode } }
            else { result.append((s, [row])) }
        }
        return result.sorted { ($0.season == 0 ? Int.max : $0.season) < ($1.season == 0 ? Int.max : $1.season) }
    }

    static func date(_ text: String) -> Date? { ISODates.parse(text) }

    /// Para ver: el pedido del reproductor con tu copia primero (también para el siguiente episodio).
    public func playRequest(_ title: OneDriveLibrary.Title, videoID: String, version: OneDriveLibrary.Entry? = nil, fromStart: Bool = false) async -> PlayRequest {
        // Ya está en el iPhone (y no pediste otra versión): de ahí, sin red (en el avión) ni datos.
        if version == nil, let item = await downloaded(title, videoID: videoID) { return await DownloadsModel.playRequest(item, services: services) }
        let meta = try? await services.cinemeta.meta(kind: title.kind, id: title.imdb)
        var label = ""
        if title.kind == "series", let meta { label = DownloadsModel.episodeLabel(videoID, meta: meta, services: services) }
        var request = PlayRequest(kind: title.kind, metaID: title.imdb, videoID: videoID, originalTitle: title.name, displayTitle: title.name,
                                  episodeLabel: label, poster: title.poster, year: title.year, meta: meta, fromStart: fromStart)
        request.ownCopy = true
        request.sourceIndex = version?.details.index
        return request
    }

    /// Bajar al iPhone: la versión que mejor sirve para el teléfono (1080p), o la que elegiste.
    public func download(_ title: OneDriveLibrary.Title, videoID: String, entry: OneDriveLibrary.Entry? = nil) async -> TitleModel.DownloadOutcome {
        let library = services.oneDriveLibrary
        guard let pick = entry ?? library.pick(videoID, purpose: .download) else { return .noSources }
        guard let source = try? await library.source(pick) else { return .failed("No pude pedir el archivo a OneDrive.") }
        var subtitle = ""
        if title.kind == "series", let meta = try? await services.cinemeta.meta(kind: "series", id: title.imdb) {
            subtitle = DownloadsModel.episodeLabel(videoID, meta: meta, services: services)
        }
        let outcome = await services.queueDownload(kind: title.kind, metaID: title.imdb, videoID: videoID, title: title.name, originalTitle: title.name,
                                                   subtitle: subtitle, poster: title.poster, source: source)
        await refreshPhone()
        return outcome
    }

    /// Lo que contestó «Corregir ficha»: lo encontrado, o que no se pudo buscar (sin red no es «Sin resultados»).
    public enum FixSearch: Equatable, Sendable {
        case found([SearchResult])
        case failed
    }

    private var fixSearchTicket = 0
    /// «Corregir ficha»: buscar por nombre (del mismo tipo) y elegir. nil: ya hay una búsqueda más nueva (escribiste otra
    /// cosa) y esta respuesta no la pisa.
    public func search(_ query: String, kind: String) async -> FixSearch? {
        fixSearchTicket += 1
        let ticket = fixSearchTicket
        let answer: FixSearch
        do { answer = .found(try await services.cinemeta.searchAll(query, limit: 20).filter { $0.kind == kind && $0.metaID.hasPrefix("tt") }) }
        catch { answer = .failed }
        return ticket == fixSearchTicket ? answer : nil
    }

    /// Corregir un título entero (todos sus nombres: una serie puede venir con nombres distintos por temporada).
    public func fix(_ title: OneDriveLibrary.Title, to result: SearchResult) async {
        var seen = Set<String>()
        for e in title.entries where seen.insert(OneDriveLibrary.key(e.file.info)).inserted {
            await services.oneDriveLibrary.fix(e.file.info, to: OneDriveLibrary.Fix(imdb: result.metaID, name: result.title, poster: result.poster, year: result.year))
        }
        reload()
        await loadSagas()
    }

    public func fix(_ info: OneDriveName, to result: SearchResult) async {
        await services.oneDriveLibrary.fix(info, to: OneDriveLibrary.Fix(imdb: result.metaID, name: result.title, poster: result.poster, year: result.year))
        reload()
        await loadSagas()
    }

    /// La vista de carpetas.
    public func listing(_ path: String) async throws -> (folders: [OneDriveFolder], videos: [OneDriveFile]) {
        try await services.oneDriveLibrary.listing(path.isEmpty ? folder : path)
    }

    /// Un video de la vista de carpetas, tal cual (aunque no tenga ficha).
    public func playRequest(file: OneDriveFile) async throws -> PlayRequest {
        let url = try await services.oneDriveLibrary.url(of: file)
        return PlayRequest(kind: "movie", metaID: "file:\(file.id)", videoID: "file:\(file.id)", originalTitle: file.info.title, displayTitle: file.info.title, localFile: url)
    }
}
