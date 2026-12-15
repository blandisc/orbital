import Foundation
import OrbitalCore

/// Las pistas del video (audio y subtítulos del archivo), las elegidas y recordadas por título, y los subtítulos que se buscan
/// en internet. El estado guardado sigue en `PlayerModel`; aquí vive lo que se hace con él.
extension PlayerModel {
    /// Las pistas reales de esta versión: quedan «comprobadas» (la próxima vez se sabe su idioma sin adivinar).
    private func rememberCheckedAudio(_ s: EngineSnapshot) {
        guard let source, titlePrefs.rememberChecked(key: source.key, codes: Self.realAudio(s.audioTracks, source: source), family: source.binge,
                                                       pack: source.torrent?.hash) else { return }
        let finder = finder
        Task { await finder.forgetSorted() }
    }

    /// Lo que trae esta versión no es lo que quieres (inglés y castellano, y quieres latino) y otra versión sí lo trae seguro:
    /// se ofrece cambiar a esa, en el mismo segundo.
    /// Las pistas de audio de un archivo como idiomas de versión. Una pista «spa» sin nombre no dice si es latino o castellano:
    /// si el nombre de la versión sí lo dice, se queda esa variante (comprobar no puede empeorar el dato).
    static func realAudio(_ tracks: [MediaTrack], source: Source?) -> [String] {
        let variant = source?.audio.first { $0.base == "es" && $0.code != "es" && $0.evidence.solid }?.code
        var codes: [String] = []
        // Los idiomas de la película: el descriptivo y los comentarios no cuentan (si solo hay de esos, sí).
        let audio = tracks.filter { $0.kind == .audio }
        let main = audio.filter { !$0.isExtraAudio }
        for track in main.isEmpty ? audio : main {
            guard var code = TrackChooser.audioCode(track) else { continue }
            if code == "es", let variant { code = variant }
            if !codes.contains(code) { codes.append(code) }
        }
        return codes
    }

    func offerVersionInYourLanguage(_ s: EngineSnapshot, prefs: Preferences) {
        guard let current = source, let request else { return }
        // La elegiste tú en «Elegir versión»: no se te ofrece otra.
        if playingYourPick { return }
        let have = Self.realAudio(s.audioTracks, source: current)
        let want = prefs.wanted
        guard !have.isEmpty, !have.contains(where: { $0 == want || (want.count == 2 && $0.hasPrefix(want)) }) else { return }
        // Quieres latino y la pista dice solo «español»: no se sabe si es latino. Se dice la duda, sin botón (LA1, Fernando,
        // 16 nov 2026): «No trae latino» afirmaba lo que la pista no dice.
        if want == "es-419", have.contains("es") { notice = .spanishUnspecified; return }
        // Ni una que ya falló, ni una que ya se comprobó en otro idioma, ni una de cine, un tráiler u otra película.
        let better = sourceChoices.first { choice in
            guard choice.index != current.index, choice.playbackURL != nil, !failedSources.contains(choice.key),
                  !choice.tags.contains("CAM"), !choice.tags.contains("Tráiler"), !choice.tags.contains(Streams.otherTitleTag), !choice.tags.contains(Streams.otherEpisodeTag) else { return false }
            if let checked = titlePrefs.checkedAudio(choice.key) { return checked.contains { $0.code == want } }
            return choice.audio.contains { $0.code == want && $0.evidence.solid }
        }
        guard let better else { return }
        var unique: [String] = []
        for code in have where !unique.contains(code) { unique.append(code) }
        notice = .otherVersionHasYourLanguage(language: want, have: unique, sourceIndex: better.index)
    }

    /// Elegiste la versión en un idioma (el renglón «Inglés», «Solo este episodio»): suena ese aunque «Continuar» recuerde otro;
    /// los subtítulos con que lo dejaste se quedan.
    func applyPickedAudio(_ s: EngineSnapshot) async {
        guard let only = request?.audioLanguage, let base = SubtitleLanguage.code(only),
              let track = TrackChooser.audio(s.audioTracks, language: base, latin: only == "es-419", castilian: only == "es-ES"),
              SubtitleLanguage.code(track.language) == base else { return }
        await engine.selectAudio(track.id)
    }

    func applyTracksOnce(_ s: EngineSnapshot) async {
        guard !tracksApplied, !s.audioTracks.isEmpty || !s.subtitleTracks.isEmpty, let request else { return }
        tracksApplied = true
        let mine = generation   // puede terminar después: si ya es otro video (u otra fuente), no se le toca
        let ticket = subtitleTicket   // si tocas unos subtítulos mientras se decide (o se busca en internet), ganan los tuyos
        rememberCheckedAudio(s)
        // «Continuar» de este mismo episodio (aquí o desde la TV): exactamente las pistas con que lo dejaste, antes que lo
        // elegido en este aparato o «apagados en este título» (Fernando, 25 nov 2026: «mismo idioma, mismos subtítulos»).
        if let exact = titlePrefs.resumeChoice(metaID: request.metaID, videoID: request.videoID), exact.subtitle != nil,
           await applyResumeTracks(exact, s, sameEpisode: true).kept {
            guard mine == generation else { return }
            await applyPickedAudio(s)
            Self.note("subtítulos: como lo dejaste en este episodio (\(exact.subtitle?.off == true ? "apagados" : exact.subtitle?.language ?? "sin idioma"))")
            return
        }
        guard mine == generation else { return }
        // Apagados en este título: eso gana a todo lo recordado.
        let subtitlesOff = titlePrefs.languages(for: request.metaID, settings: settings.value, onCellular: onCellular()).subtitles.isEmpty
        // El audio que va a sonar con la regla (con él se decide si la versión que elegiste en el título sigue valiendo).
        let langs = heardLanguages(s.audioTracks) ?? titlePrefs.languages(for: request.metaID, settings: settings.value, onCellular: onCellular())
        var audio = TrackChooser.audio(s.audioTracks, language: langs.prefs.audio, latin: langs.prefs.spanish == "es-419", castilian: langs.prefs.spanish == "es-ES")
        // El idioma de la pista que va a sonar (japonés, francés…, no solo español e inglés); tu idioma solo si la pista no lo dice.
        var willSound = sounds(audio)
        // La versión que elegiste en este título: el subtítulo más parecido (gana a «Continuar» y a la regla).
        let picked = subtitlesOff ? false : await applyRememberedPick(s, heard: willSound)
        guard mine == generation else { return }
        let youTouched = !picked && (ticket != subtitleTicket || subtitleChosenByYou)
        // «Continuar»: las mismas pistas con que lo dejaste; lo que no se encuentre, con la regla de siempre.
        // También en el siguiente episodio de la serie (antes solo en el mismo episodio exacto).
        // El audio que «Continuar» ya puso se queda aunque los subtítulos los decida la regla (el siguiente episodio en cantonés
        // no vuelve al doblaje, 14 dic 2026); con ese audio decide la regla.
        var resumedAudio = false
        if !picked, !youTouched, let choice = titlePrefs.lastChoice(metaID: request.metaID) {
            let resumed = await applyResumeTracks(choice, s)
            if resumed.kept {
                await applyPickedAudio(s)
                Self.note("subtítulos: como lo dejaste (\(choice.subtitle?.off == true ? "apagados" : choice.subtitle?.language ?? "sin idioma")) · \(s.subtitleTracks.count) en el video")
                return
            }
            if let track = resumed.audio { audio = track; willSound = sounds(track); resumedAudio = true }
        }
        if !resumedAudio, let audio, audio.id != s.selectedAudio { await engine.selectAudio(audio.id) }
        // El de la última vez que pusiste tú volvió por la regla: sigue siendo tuyo para el siguiente episodio.
        if let last = titlePrefs.lastChoice(metaID: request.metaID)?.audio, last.chosen == true,
           SubtitleLanguage.code(last.language) == SubtitleLanguage.code(audio?.language) { audioChosenByYou = true }
        // Sin «No está en tu idioma» (Fernando, 6 nov: confundía; salía aunque tú hubieras escogido ese idioma). Si otra
        // versión trae tu idioma, lo dice `offerVersionInYourLanguage`.
        offerVersionInYourLanguage(s, prefs: langs.prefs)
        let audioLanguage = willSound
        if picked { Self.note("subtítulos: los que elegiste en este título"); return }
        var mode: SubtitleMode = settings.value.onlyForcedSubtitles ? .forced : SubtitleMode(settings: langs.subtitles, onlyForced: false)
        // Lo que suena ya está en tu idioma (o en el de los subtítulos): solo los carteles, como en la TV (26 nov 2026: una
        // película en español arrancaba con subtítulos).
        mode = TrackChooser.modeFor(mode, audioLanguage: audioLanguage, home: settings.value.uiLanguage)
        var sub = TrackChooser.subtitle(s.subtitleTracks, mode: mode, audioLanguage: audioLanguage)
        knownSubtitleIDs = Set(s.subtitleTracks.map(\.id))
        // Apagados, pero el audio es de otro idioma (ni el tuyo ni inglés): los carteles en tu idioma, si el video los trae.
        if sub == nil, case .off = mode, settings.value.forcedForForeignAudio, let yours = SubtitleLanguage.code(settings.value.uiLanguage),
           let heard = SubtitleLanguage.code(audioLanguage), heard != yours, heard != "en" {
            sub = s.subtitleTracks.first { $0.isForced && TrackChooser.matches($0, yours) }
        }
        guard mine == generation else { return }
        // En la bitácora (21 nov 2026: «no cargó los subtítulos» y no había cómo saber qué se decidió).
        Self.note("subtítulos: \(mode) · audio \(audioLanguage) · del video: \(sub?.language ?? "ninguno") de \(s.subtitleTracks.count)")
        // Sin subtítulos según la regla: se apagan aunque el motor diga que no hay nada (los enciende solo al abrir, y también al
        // rearmar el video si nadie le dijo nada). Antes se quedaban y el español sonaba con subtítulos en español (13 dic 2026).
        if ticket != subtitleTicket || subtitleChosenByYou { Self.note("subtítulos: los tocaste mientras se decidía; se quedan los tuyos"); return }
        if let sub { await engine.selectSubtitle(sub.id) } else { await engine.selectSubtitle(nil) }   // siempre: así el motor ya no los pone solo
        // El video no trae tu idioma (a lo más los carteles del audio): se busca en internet aunque haya puesto los carteles.
        if case .language(let language) = mode, !(sub.map { TrackChooser.matches($0, language) } ?? false),
           !(audio.map { TrackChooser.matches($0, language) } ?? false) {
            // El video no trae subtítulos en tu idioma: se piden a tus complementos (OpenSubtitles…) o a la descarga.
            await addExternalSubtitle(language: language)
        }
    }

    /// Las pistas guardadas, si están en este video. true si los subtítulos quedaron como los dejaste (el audio, si se
    /// encuentra, también); false para elegir con la regla de siempre.
    /// `sameEpisode`: «Continuar» de este mismo episodio (de este aparato o de la TV, que aún no dice si los pusiste tú): ahí los
    /// subtítulos completos sin marca se respetan. En otro episodio solo vuelven los que pusiste tú (14 dic 2026).
    /// Los idiomas con que el reproductor elige la pista de este título, los mismos para el modelo y para la órbita del panel
    /// (`PlayerScreen.heardPrefs`): los del título; el audio con que lo dejaste (también desde el segundo 0, el siguiente
    /// episodio o «Ver de nuevo»), solo si este archivo lo trae (si no, tu idioma: 14 dic 2026); y la versión que pediste en un
    /// idioma, que gana. Sin pistas todavía (antes de abrir), el de la última vez cuenta. nil sin video.
    public func heardLanguages(_ tracks: [MediaTrack]) -> (prefs: Preferences, subtitles: String)? {
        guard let request else { return nil }
        var langs = titlePrefs.languages(for: request.metaID, settings: settings.value, onCellular: onCellular())
        // Lo seguías viendo en otro idioma (inglés, japonés…): ese es tu idioma para este título (Fernando, 6 nov).
        // Solo cuenta si lo pusiste tú o es el idioma del título (`resumeAudio`), y si el archivo lo trae entre las pistas que
        // elegiría `TrackChooser.audio` (sin el descriptivo ni los comentarios, salvo que solo haya de esos).
        let all = tracks.filter { $0.kind == .audio }
        let main = all.filter { !$0.isExtraAudio }
        let audio = main.isEmpty ? all : main
        let lastChoice = titlePrefs.lastChoice(metaID: request.metaID)
        if let last = SubtitleLanguage.code(TrackChooser.resumeAudio(lastChoice?.audio, titleAudio: langs.prefs.audio, spanish: langs.prefs.spanish,
                                                                     original: resumeOriginal(request.metaID), sameEpisode: lastChoice?.videoID == request.videoID)?.language),
           last != langs.prefs.audio, audio.isEmpty || audio.contains(where: { TrackChooser.matches($0, last) }) {
            langs.prefs.audio = last
            if last != "es" { langs.prefs.spanish = "" }
        }
        // Elegiste la versión en un idioma (el renglón «Inglés» de una dual, «Solo este episodio»): suena ese, no el de la serie.
        if let only = request.audioLanguage, let base = SubtitleLanguage.code(only) {
            langs.prefs.audio = base
            if only == "es-419" || only == "es-ES" { langs.prefs.spanish = only }
        }
        return langs
    }

    /// Los idiomas para la órbita del panel: los mismos que el reproductor, con el audio como lo conocen las versiones («yue» →
    /// «zh»); el reproductor sigue eligiendo la pista con el de la pista.
    public func heardVersionPreferences() -> Preferences? {
        guard var prefs = heardLanguages(snapshot.audioTracks)?.prefs else { return nil }
        prefs.audio = TitlePreferences.versionLanguage(prefs.audio) ?? prefs.audio
        return prefs
    }

    /// Lo que suena con esta pista: su idioma o, si no lo dice («und»), el que pediste y si no el de Ajustes. Es el único
    /// respaldo del reproductor para una pista sin idioma: al abrir, en «Continuar» y al cambiarla a mano (14 dic 2026).
    func sounds(_ track: MediaTrack?) -> String {
        SubtitleLanguage.code(track?.language) ?? SubtitleLanguage.code(request?.audioLanguage) ?? SubtitleLanguage.code(settings.value.audio)
            ?? settings.value.audio
    }

    /// `kept`: los subtítulos quedaron como los dejaste. `audio`: la pista de audio que se puso (para que la regla no la cambie).
    private func applyResumeTracks(_ choice: ResumeChoice, _ s: EngineSnapshot, sameEpisode: Bool = false) async -> (kept: Bool, audio: MediaTrack?) {
        // La misma pista (idioma y nombre); si en este archivo se llama distinto (otro episodio, otra fuente), la del mismo idioma.
        func find(_ tracks: [MediaTrack], _ saved: ResumeChoice.Track) -> MediaTrack? {
            tracks.first { $0.language == saved.language && $0.title == saved.title }
                ?? tracks.first { SubtitleLanguage.code($0.language) != nil && SubtitleLanguage.code($0.language) == SubtitleLanguage.code(saved.language) && !$0.isForced }
        }
        // El audio, por idioma y variante (latino ≠ castellano): la TV y el iPhone nombran distinto las pistas, y «la primera en
        // español» solía ser la de España. Si lo guardado no dice cuál español y hay varios, manda tu regla de siempre.
        func findAudio(_ tracks: [MediaTrack], _ saved: ResumeChoice.Track) -> MediaTrack? {
            if let exact = tracks.first(where: { $0.language == saved.language && $0.title == saved.title }) { return exact }
            guard let want = TrackChooser.audioCode(MediaTrack(id: -1, kind: .audio, language: saved.language, title: saved.title)) else { return nil }
            let same = tracks.filter { TrackChooser.audioCode($0) == want }
            // El audio de la película antes que el descriptivo o los comentarios del mismo idioma.
            if !same.isEmpty { return same.first { !$0.isExtraAudio } ?? same.first }
            let spanish = tracks.filter { TrackChooser.audioCode($0)?.hasPrefix("es") == true }
            let main = spanish.filter { !$0.isExtraAudio }
            guard want == "es", (main.isEmpty ? spanish : main).count == 1 else { return nil }
            return (main.isEmpty ? spanish : main).first
        }
        // Lo que va a sonar: la pista elegida o, si no dice su idioma, el que pediste (el de la versión o tu regla).
        var nowAudio: String?
        var resumed: MediaTrack?   // solo el audio que se encontró de lo guardado (no el de tu regla)
        // «Solo este episodio» en un idioma (el renglón «Español»): ese suena, no el guardado; con él se decide.
        if let only = request?.audioLanguage, let base = SubtitleLanguage.code(only),
           let track = TrackChooser.audio(s.audioTracks, language: base, latin: only == "es-419", castilian: only == "es-ES"),
           SubtitleLanguage.code(track.language) == base {
            if track.id != s.selectedAudio { await engine.selectAudio(track.id) }
            nowAudio = sounds(track)
        } else if let request, case let title = titlePrefs.languages(for: request.metaID, settings: settings.value, onCellular: onCellular()).prefs,
                  let audio = TrackChooser.resumeAudio(choice.audio, titleAudio: title.audio, spanish: title.spanish, original: resumeOriginal(request.metaID),
                                                       sameEpisode: sameEpisode || choice.videoID == request.videoID),
                  let track = findAudio(s.audioTracks, audio) {
            if track.id != s.selectedAudio { await engine.selectAudio(track.id) }
            nowAudio = sounds(track); resumed = track
            if audio.chosen == true { audioChosenByYou = true }   // el que pusiste tú sigue siendo tuyo en el siguiente
        } else if let prefs = heardLanguages(s.audioTracks)?.prefs {
            // Los mismos idiomas que la regla, y la pista vuelve como puesta: el audio no se cambia dos veces (revisión 8).
            let track = TrackChooser.audio(s.audioTracks, language: prefs.audio, latin: prefs.spanish == "es-419", castilian: prefs.spanish == "es-ES")
            if let track, track.id != s.selectedAudio { await engine.selectAudio(track.id) }
            nowAudio = sounds(track); resumed = track
        }
        guard let sub = choice.subtitle else { return (false, resumed) }
        // Lo que decidió la regla (no tú) no viaja: «apagados» nunca, y en otro episodio nada (los carteles de un episodio en
        // latino no pasan al siguiente en inglés). Con otro audio decide la regla otra vez (14 dic 2026).
        let yours = sub.chosen == true
        if !yours && (sub.off || !sameEpisode) { return (false, resumed) }
        // Carteles que elegiste: los decide solo `signsFit` (abajo), no la regla de los completos, que con un audio guardado sin
        // idioma nunca los dejaba volver (revisión de b670ad429, punto 1).
        let yourSigns = yours && !sub.off && find(s.subtitleTracks, sub).map(SubtitleFilter.isSigns) == true
        // Guardados con otro audio, o los puso el motor, y ahora suena su mismo idioma (o el tuyo): decide la regla.
        if !sub.off, !yourSigns, !TrackChooser.keepsResumeSubtitle(subtitle: sub.language, savedAudio: choice.audio?.language, nowAudio: nowAudio,
                                                       chosen: sub.chosen == true, home: settings.value.uiLanguage) {
            Self.note("subtítulos: los guardados (\(sub.language ?? "?")) no eran tuyos para este audio; suena \(nowAudio ?? "?")")
            return (false, resumed)
        }
        knownSubtitleIDs = Set(s.subtitleTracks.map(\.id))
        if sub.off { await engine.selectSubtitle(nil); subtitleChosenByYou = yours; return (true, resumed) }
        if let track = find(s.subtitleTracks, sub) {
            if !yours && track.isForced { return (false, resumed) }   // carteles sin marca: los decide la regla
            // Carteles que elegiste: solo vuelven con el mismo audio (con otro, no dicen lo que se oye; decide la regla).
            if SubtitleFilter.isSigns(track), !SubtitleFilter.signsFit(savedAudio: choice.audio?.language, heard: nowAudio,
                                                                                  signs: track.language, home: settings.value.uiLanguage) { return (false, resumed) }
            await engine.selectSubtitle(track.id); subtitleChosenByYou = yours; return (true, resumed)
        }
        // Este archivo no los trae (otra fuente, o venían de la TV): los mismos de su complemento, o los de ese idioma.
        if let text = sub.url, let url = URL(string: text), url.scheme == "https" || url.scheme == "http" {
            addedExternalSubtitle = true; addedSubtitleTicket = subtitleTicket
            await engine.addSubtitle(url: url, language: sub.language)
            if subtitleDelay == 0 { startAutoSync(url: url, ticket: subtitleTicket) }   // SU-A
            subtitleChosenByYou = yours
            return (true, resumed)
        }
        if let language = SubtitleLanguage.code(sub.language) { await addExternalSubtitle(language: language); subtitleChosenByYou = yours; return (true, resumed) }
        return (false, resumed)
    }

    /// El idioma original de la obra: el de la fuente o, desde una descarga o tu OneDrive, el que guardó el episodio anterior.
    func workOriginal(_ metaID: String) -> String? { source?.originalLanguage ?? titlePrefs.lastChoice(metaID: metaID)?.original }

    /// El original para `resumeAudio`: solo si el título no tiene audio recordado o lo recordado es ese mismo idioma (un título
    /// guardado en latino no se pasa al inglés original porque un episodio sonó en inglés sin que lo tocaras; revisión 11).
    func resumeOriginal(_ metaID: String) -> String? {
        guard let original = workOriginal(metaID) else { return nil }
        guard let remembered = titlePrefs.remembered()[metaID]?.audio else { return original }
        return TitlePreferences.versionLanguage(remembered) == TitlePreferences.versionLanguage(original) ? original : nil
    }

    /// La fuente y las pistas que tienes puestas ahora: para «Continuar» y para pasarlas a la TV («Ver en la TV»).
    public func currentChoice() -> ResumeChoice? {
        guard let request else { return nil }
        func pick(_ tracks: [MediaTrack], _ selected: Int?) -> ResumeChoice.Track? {
            guard !tracks.isEmpty else { return nil }
            guard let selected, let t = tracks.first(where: { $0.id == selected }) else { return ResumeChoice.Track(off: true) }
            return ResumeChoice.Track(language: t.language, title: t.title)
        }
        var subtitle = pick(snapshot.subtitleTracks, snapshot.selectedSubtitle)
        if subtitleChosenByYou { subtitle?.chosen = true }
        var audio = pick(snapshot.audioTracks, snapshot.selectedAudio).flatMap { $0.off ? nil : $0 }
        audio?.chosen = audioChosenByYou   // explícito: `false` es «no lo tocaste»; nil queda para lo de antes y lo de la TV
        return ResumeChoice(videoID: request.videoID, source: source?.key, audio: audio,
                            subtitle: subtitle, binge: source?.binge, original: workOriginal(request.metaID), sourceChosen: playingYourPick)
    }

    /// Ya se sabe la duración: se va al punto que dio Trakt (una vez). El aviso de «Viendo» a Trakt sale ya con ese avance.
    func seekToPendingResume(_ s: EngineSnapshot) async {
        guard pendingResumeFraction != nil || pendingResumeSeconds != nil, s.duration > 0 else { return }
        let target = pendingResumeFraction.map { $0 * s.duration } ?? pendingResumeSeconds ?? 0   // el punto exacto (D6-A)
        pendingResumeFraction = nil; pendingResumeSeconds = nil
        guard target > 5, abs(target - s.position) > 5 else { return }
        if !playbackSettled { startupPosition = target }   // los 2 s de arranque se cuentan desde donde va a seguir
        await engine.seek(to: target)
        snapshot.position = target
    }

    /// El segundo que se guarda en Stremio y Trakt. Si el motor se cayó a 0 sin que lo pidieras (al volver del PiP con la
    /// pantalla gris, 4 nov), se guarda donde ibas: un 0 te sacaba la película de «Seguir viendo».
    nonisolated static func positionToSave(_ position: Double, lastGood: Double) -> Double {
        position < 5 && lastGood > PlaybackRules.rememberChoiceAfter ? lastGood : position
    }

    /// Con qué lo dejaste en el último aparato donde lo viste (la TV, el iPad, la Mac): la misma fuente y las mismas pistas.
    /// Se pregunta a tu Orbital al abrir y se espera antes de elegir fuente y pistas (`resumeSync`).
    func askOtherDevices(_ request: PlayRequest) {
        let prefs = titlePrefs, metaID = request.metaID
        resumeSync = Task { await prefs.syncResume(want: [metaID], timeout: PlaybackRules.resumeSyncTimeout) }
    }

    /// Junto a «dónde ibas»: la fuente y las pistas que tienes puestas (para «Continuar»).
    /// `anyTime`: al cambiar de versión o de episodio, aunque no haya pasado el primer minuto (si ya se pusieron las pistas).
    /// `going`: la versión a la que te cambias (se guarda esa, con tus pistas; no la que dejas). Un canal o la ruleta
    /// (`offTheRecord`) no son el «Continuar» del título: no se guardan.
    func rememberChoice(anyTime: Bool = false, going: Source? = nil) {
        guard let request, !request.offTheRecord,
              anyTime ? tracksApplied && !snapshot.subtitleTracks.isEmpty : snapshot.position >= PlaybackRules.rememberChoiceAfter,
              var choice = currentChoice() else { return }
        if let going { choice.source = going.key; choice.binge = going.binge; choice.sourceChosen = request.sourceKey == going.key }
        titlePrefs.remember(metaID: request.metaID, choice: choice)
    }

    /// Cambiaste el audio y el video no trae subtítulos en tu idioma: se buscan en internet aunque ya se hayan buscado al abrir.
    func addExternalSubtitleForAudioChange(language: String) async {
        addedExternalSubtitle = false
        await addExternalSubtitle(language: language)
    }

    private func addExternalSubtitle(language: String) async {
        guard let request, !addedExternalSubtitle else { return }
        addedExternalSubtitle = true
        let ticket = subtitleTicket, mine = generation   // si eliges otro (o cambia el video) mientras se busca, gana lo tuyo
        var url = request.localSubtitles.first { $0.lastPathComponent.hasPrefix(language) }
        // También para una descarga (si hay red): con la huella del archivo, el subtítulo de esa copia exacta.
        if url == nil {
            let file = request.localFile.flatMap(FileFingerprint.of)
            url = await finder.subtitles(kind: request.kind, videoID: request.videoID, language: language, file: file).first
        }
        guard let url, let real = await finder.playableSubtitle(url) else { return Self.note("subtítulos de internet en \(language): ninguno") }
        guard ticket == subtitleTicket, mine == generation else { return }
        Self.note("subtítulos de internet en \(language): \(url.host ?? "archivo")")
        pendingSubtitleURL = url; addedSubtitleTicket = ticket; await engine.addSubtitle(url: real, language: language)
        // SU-A: solo uno bajado de internet (no el guardado con la descarga).
        if url.scheme == "https" || url.scheme == "http", subtitleDelay == 0 { startAutoSync(url: real, ticket: ticket) }
    }

    public func loadScares() async {
        guard let r = request, r.kind == "movie", r.metaID.hasPrefix("tt") else { scares = nil; return }
        let id = r.metaID
        let found = await findScareMap(id, r.originalTitle)
        guard request?.metaID == id else { return }
        scares = found
    }

    /// Busca en internet. La búsqueda es del modelo, no de la vista que la pidió: antes corría en el `.task` del panel y
    /// cerrarlo la cancelaba, la búsqueda cancelada se tomaba como «no hay nada» y ya no se volvía a buscar en ese video.
    /// Si ya hay una en camino, se espera esa (antes se salía al momento y elegir un idioma no hacía nada).
    public func searchSubtitles() async {
        if let running = searchTask { return await running.value }
        let task = Task { await self.runSubtitleSearch() }
        searchTask = task
        await task.value
        if searchTask == task { searchTask = nil }
    }

    private func runSubtitleSearch() async {
        guard let request, !searchingSubtitles else { return }
        let mine = generation
        searchingSubtitles = true
        defer { searchingSubtitles = false }
        // La huella de tu copia (la descarga, o el video en línea con dos pedidos chicos): lo hecho para ella va primero.
        var file = request.localFile.flatMap(FileFingerprint.of)
        if file == nil, let url = source?.playbackURL, !url.isFileURL { file = await finder.fingerprint(of: url) }
        guard generation == mine else { return }
        let search = await finder.subtitleSearch(kind: request.kind, videoID: request.videoID, file: file)
        guard generation == mine else { return }   // ya es otro video: no se le cuelgan los de este
        // Nada (o sin red): se queda el botón para volver a intentar, con el aviso.
        let found = search ?? []
        foundSubtitles = found.isEmpty ? nil : found
        subtitleSearchFailed = found.isEmpty
        subtitlesOffline = search == nil
    }

    /// Hay subtítulos de ese idioma para poner ya (del video, guardados con la descarga o encontrados en internet).
    public func hasSubtitles(language: String) -> Bool { !subtitleVersions(language: language).isEmpty }

    /// El motor ya sumó el subtítulo externo: se activa.
    func selectNewSubtitleIfAny(_ s: EngineSnapshot) async {
        guard addedExternalSubtitle else { return }
        let new = s.subtitleTracks.filter { !knownSubtitleIDs.contains($0.id) }
        if let track = new.first {
            knownSubtitleIDs.insert(track.id)
            // El que se sumó de internet ya es esta pista: en la lista sale como «de internet», no «del video».
            if let url = pendingSubtitleURL { addedTracks[url] = track.id; pendingSubtitleURL = nil }
            // Elegiste otro (o los apagaste) después de pedir este: queda en la lista, pero no se pone encima del tuyo.
            guard addedSubtitleTicket == subtitleTicket else { return }
            await engine.selectSubtitle(track.id)
        }
    }
}
