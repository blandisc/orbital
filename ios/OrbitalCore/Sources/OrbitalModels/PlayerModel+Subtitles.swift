import Foundation
import OrbitalCore

/// «Subtítulos» del panel: las versiones por idioma (las del archivo, las de internet y las que ya agregaste), elegir, recorrer,
/// apagar y prender, y el audio. El estado guardado sigue en `PlayerModel`; aquí vive lo que se hace con él.
extension PlayerModel {
    /// Se está bajando un subtítulo de internet para ponerlo (el botón de subtítulos enseña que carga).
    /// Solo el que pediste al último: si elegiste otro (o los apagaste) mientras llegaba, el botón ya no carga.
    public var loadingSubtitle: Bool { pendingSubtitleURL != nil && addedSubtitleTicket == subtitleTicket }

    /// El nombre de tu copia (la fuente o el archivo descargado): con él se ve qué subtítulo le va.
    public var currentRelease: String? {
        if let r = source?.release, !r.isEmpty { return r }
        return request?.localFile?.lastPathComponent
    }

    /// Las pistas que de verdad vienen en el video (sin las que se sumaron de internet).
    private var videoTracks: [MediaTrack] {
        let added = Set(addedTracks.values)
        return snapshot.subtitleTracks.filter { !added.contains($0.id) }
    }

    public var subtitleLanguages: [(code: String, count: Int)] {
        SubtitleVersions.languages(tracks: videoTracks, found: foundSubtitles ?? [])
    }

    public func subtitleVersions(language: String) -> [SubtitleVersion] {
        SubtitleVersions.ranked(language: language, tracks: videoTracks, found: foundSubtitles ?? [], release: currentRelease, playing: snapshot.selectedSubtitle,
                                saved: savedByTrack)
    }

    /// Los subtítulos guardados con la descarga, por el nombre de su pista en el motor («es-3»).
    private var savedByTrack: [String: SavedSubtitle] {
        Dictionary((request?.savedSubtitles ?? []).map { ($0.trackName, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// La versión puesta ahora (su `id`), o nil sin subtítulos.
    public var selectedVersionID: String? {
        guard let id = snapshot.selectedSubtitle else { return nil }
        if let url = addedTracks.first(where: { $0.value == id })?.key { return url.absoluteString }
        return "track-\(id)"
    }

    /// SI-A: las versiones completas de un idioma (sin las de solo carteles).
    public func fullSubtitleVersions(language: String) -> [SubtitleVersion] {
        SubtitleFilter.full(subtitleVersions(language: language))
    }

    /// SI-A: los carteles de ese idioma (del video, de la descarga o de internet), aunque la lista los esconda; nil si no hay.
    public func signsVersion(language: String) -> SubtitleVersion? {
        if let listed = subtitleVersions(language: language).first(where: \.signsOnly) { return listed }
        return snapshot.subtitleTracks
            .first { SubtitleLanguage.code($0.language) == language && SubtitleFilter.isSigns($0) }
            .map { SubtitleVersion(origin: .embedded($0), language: language, match: 0) }
    }

    /// SI-A: tocar un idioma pone sus subtítulos completos, nunca los carteles. Si no hay todavía, se buscan; si tampoco,
    /// false (y no se toca nada: quien llama avisa).
    public func chooseFullLanguage(_ language: String) async -> Bool {
        var versions = fullSubtitleVersions(language: language)
        if versions.isEmpty {
            subtitleTicket += 1
            let ticket = subtitleTicket
            if foundSubtitles == nil { await searchSubtitles() }
            guard ticket == subtitleTicket else { return true }   // mientras buscaba elegiste otro: ese gana
            versions = fullSubtitleVersions(language: language)
        }
        guard let best = versions.first else { return false }
        await selectVersion(best)
        return true
    }

    /// Busca en internet una sola vez por video (sin tocar «Buscar»).
    public func ensureSubtitleSearch() async {
        guard foundSubtitles == nil, !subtitleSearchFailed else { return }
        await searchSubtitles()
    }

    /// Pone esa versión: la del video al momento; la de internet se baja, se suma y se activa (sin pausar).
    public func selectVersion(_ version: SubtitleVersion, trying: Bool = false) async {
        userTouched()
        subtitleChosenByYou = true
        stopBriefSubtitles()
        if let current = selectedVersionID, current != version.id { triedVersionIDs.insert(current) }
        askInSync = true
        if trying { tryingSubtitles = version.language }
        subtitleTicket += 1
        let ticket = subtitleTicket
        await apply(version)
        guard ticket == subtitleTicket else { return }   // ya elegiste otra mientras llegaba esta
        rememberVersion(version)
    }

    /// Lo que elijas se recuerda al momento para ese título (serie o película), sin tener que tocar «Este va bien».
    private func rememberVersion(_ version: SubtitleVersion) {
        guard let request else { return }
        titlePrefs.remember(metaID: request.metaID, subtitleTrack: version.language)
        subtitlePicks?.remember(metaID: request.metaID, SubtitlePick(version, audio: playingAudioLanguage))
    }

    /// El idioma del audio que suena (con él se guarda la versión que elegiste).
    var playingAudioLanguage: String? { snapshot.audioTracks.first { $0.id == snapshot.selectedAudio }?.language }

    func apply(_ version: SubtitleVersion) async {
        stopAutoSync()   // SU-A: lo que oía era del subtítulo anterior
        // El ajuste de tiempo que ya le habías dado a esta versión (o ninguno).
        let saved = request.flatMap { subtitleOffsets?.offset(metaID: $0.metaID, versionID: offsetKey(version.id)) } ?? 0
        subtitleDelay = saved
        restoredDelay = saved == 0 ? nil : saved
        offsetVersionID = version.id
        switch version.origin {
        case .embedded(let track): await engine.selectSubtitle(track.id)
        case .internet(let option):
            if let id = addedTracks[option.url] {
                await engine.selectSubtitle(id)
                if saved == 0, let file = autoSyncFiles[option.url] { startAutoSync(url: file, ticket: subtitleTicket) }   // SU-A: al volver a ponerlo
                return
            }
            let ticket = subtitleTicket, mine = generation
            // La carga se ve al tocar (antes, nada hasta que contestaba OpenSubtitles).
            pendingSubtitleURL = option.url; addedSubtitleTicket = ticket
            addedSubtitleURLs.insert(option.url)
            // Uno de la API de OpenSubtitles se pide ahora (gasta cuota): si no se puede (sin cuenta o sin cuota), se dice.
            let real: URL
            do { real = try await finder.resolveSubtitle(option.url) } catch { dropPendingSubtitle(option.url); notice = .openSubtitles("\(error)"); return }
            // Mientras llegaba elegiste otro, lo apagaste o cambió el video: no se pone encima de lo tuyo.
            guard ticket == subtitleTicket, mine == generation else { return dropPendingSubtitle(option.url) }
            knownSubtitleIDs = Set(snapshot.subtitleTracks.map(\.id))
            addedExternalSubtitle = true
            pendingSubtitleURL = option.url
            await engine.addSubtitle(url: real, language: option.language)
            // SU-A: uno de internet se pone a tiempo solo (si no tenías ya tu ajuste para él: tu sincronía manda).
            autoSyncFiles[option.url] = real
            if saved == 0 { startAutoSync(url: real, ticket: ticket) }
        }
    }

    /// Uno de internet que ya no se va a poner: sin su carga.
    private func dropPendingSubtitle(_ url: URL) {
        if pendingSubtitleURL == url { pendingSubtitleURL = nil }
        if addedTracks[url] == nil { addedSubtitleURLs.remove(url) }
    }

    /// Mantener presionado el botón: apaga los subtítulos o los vuelve a prender (lo que tenías, lo que elegiste en este
    /// título o lo mejor de tus idiomas). Devuelve la versión puesta; nil si quedaron apagados (o no hay ninguna).
    @discardableResult
    public func toggleSubtitles(languages: [String]) async -> SubtitleVersion? {
        userTouched(); stopBriefSubtitles()
        if snapshot.selectedSubtitle != nil {
            versionBeforeOff = allSubtitleVersions.first { $0.id == selectedVersionID } ?? versionBeforeOff
            await selectSubtitle(nil)
            return nil
        }
        if let back = versionBeforeOff, subtitleVersions(language: back.language).contains(where: { $0.id == back.id }) {
            await selectVersion(back); return back
        }
        if let request, let pick = subtitlePicks?.pick(metaID: request.metaID), pick.signsFit(heard: playingAudioLanguage, home: settings.value.uiLanguage),
           let best = pick.signs == true ? signsVersion(language: pick.language) : pick.best(in: fullSubtitleVersions(language: pick.language)) {
            await selectVersion(best); return best
        }
        let language = languages.first { !subtitleVersions(language: $0).isEmpty } ?? languages.first
        guard let language else { return nil }
        return await chooseLanguage(language) ? allSubtitleVersions.first { $0.id == selectedVersionID } : nil
    }

    /// Tocar un idioma en la hoja: pone ya su mejor versión (antes había que tocar también una versión). Si el video no lo
    /// trae, lo busca en internet primero. false si no hay ninguna.
    @discardableResult
    public func chooseLanguage(_ language: String) async -> Bool {
        var versions = subtitleVersions(language: language)
        if versions.isEmpty {
            subtitleTicket += 1
            let ticket = subtitleTicket
            // Lo pediste tú: se busca aunque la anterior no haya encontrado nada (o se espera la que va en camino).
            if foundSubtitles == nil { await searchSubtitles() }
            // Mientras buscaba elegiste otro: ese gana (no es «no hay», así que tampoco se avisa).
            guard ticket == subtitleTicket else { return true }
            versions = subtitleVersions(language: language)
        }
        guard let best = versions.first else { return false }
        await selectVersion(best)
        return true
    }

    /// Todas las versiones de todos los idiomas que hay ahora (para encontrar la puesta).
    var allSubtitleVersions: [SubtitleVersion] { subtitleLanguages.flatMap { subtitleVersions(language: $0.code) } }

    /// «Este va bien»: cierra la tira y, en una serie, recuerda idioma y copia para el siguiente episodio.
    public func confirmSubtitle() {
        defer { tryingSubtitles = nil }
        guard let request, let language = tryingSubtitles,
              let version = subtitleVersions(language: language).first(where: { $0.id == selectedVersionID }) else { return }
        subtitlePicks?.remember(metaID: request.metaID, SubtitlePick(version, audio: playingAudioLanguage))
    }

    /// Al empezar un episodio: lo de «Este va bien» de la serie. true si se puso un subtítulo.
    /// `heard`: el audio que va a sonar. Si suena en el idioma de esa versión (o en el tuyo) y no la elegiste con ese audio, no
    /// se pone: decide la regla (13 dic 2026: la elegiste viendo en inglés y el episodio en latino salía con subtítulos).
    func applyRememberedPick(_ s: EngineSnapshot, heard: String?) async -> Bool {
        guard let request, let pick = subtitlePicks?.pick(metaID: request.metaID) else { return false }
        // Los carteles los decide solo `signsFit` (abajo): la regla de los completos pide el mismo audio etiquetado y con uno
        // guardado sin idioma nunca los dejaba volver (revisión de b670ad429, punto 1).
        guard pick.signs == true || TrackChooser.keepsResumeSubtitle(subtitle: pick.language, savedAudio: pick.audio, nowAudio: heard,
                                                                     chosen: true, home: settings.value.uiLanguage) else {
            Self.note("subtítulos: la versión que elegiste (\(pick.language)) era para otro audio; suena \(heard ?? "?")")
            return false
        }
        knownSubtitleIDs = Set(s.subtitleTracks.map(\.id))
        // SI-A: elegiste «Solo carteles»: vuelven los carteles de ese idioma (la lista los esconde si no están puestos), no los
        // completos. Si este episodio no los trae, decide la regla.
        if pick.signs == true {
            guard pick.signsFit(heard: heard, home: settings.value.uiLanguage) else {
                Self.note("subtítulos: los carteles que elegiste eran para otro audio; suena \(heard ?? "?")")
                return false
            }
            guard let signs = signsVersion(language: pick.language) else { return false }
            await apply(signs)
            subtitleChosenByYou = true
            return true
        }
        let ticket = subtitleTicket   // si tocas otros mientras se busca, ganan los tuyos (14 dic 2026)
        let embedded = fullSubtitleVersions(language: pick.language)
        // Una pista del video igual a la elegida, o el video no trae ese idioma: se busca también en internet.
        let exact = embedded.first { (pick.name != nil && $0.name == pick.name) || (pick.group != nil && $0.traits.group == pick.group) }
        if exact == nil && (pick.group != nil || pick.name != nil || embedded.isEmpty) { await ensureSubtitleSearch() }
        guard ticket == subtitleTicket, request.videoID == self.request?.videoID, let best = pick.best(in: fullSubtitleVersions(language: pick.language)) else { return false }
        await apply(best)
        subtitleChosenByYou = true
        return true
    }

    // `selectAudio` vive en `PlayerModel+Switching.swift`.

    public func selectSubtitle(_ id: Int?) async {
        userTouched(); stopBriefSubtitles()
        subtitleChosenByYou = true
        subtitleTicket += 1   // uno de internet que venía en camino ya no se pone encima
        await engine.selectSubtitle(id)
        guard let request else { return }
        if let id {
            // Una pista sin etiqueta de idioma no se recuerda (y desde luego no apaga los subtítulos de la serie).
            if let track = snapshot.subtitleTracks.first(where: { $0.id == id }), let language = track.language, !language.isEmpty {
                titlePrefs.remember(metaID: request.metaID, subtitleTrack: language)
            }
        } else {
            titlePrefs.remember(metaID: request.metaID, subtitleTrack: "")
            subtitlePicks?.forget(metaID: request.metaID)
        }
    }
}
