import Foundation

/// Una pista de audio o de subtítulos del archivo que se reproduce.
public struct MediaTrack: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable { case audio, subtitle }
    public var id: Int
    public var kind: Kind
    public var language: String?       // «spa», «es-419», «eng»…
    public var title: String?
    public var codec: String?          // «AC3», «EAC3», «PGS»…
    public var channels: String?       // «5.1»
    public var isDefault = false
    public var isForced = false
    /// Comentarios (del director, del reparto): el contenedor lo marca. No se eligen solos.
    public var isCommentary = false
    public init(id: Int, kind: Kind, language: String? = nil, title: String? = nil, codec: String? = nil, channels: String? = nil, isDefault: Bool = false, isForced: Bool = false,
                isCommentary: Bool = false) {
        self.id = id; self.kind = kind; self.language = language; self.title = title; self.codec = codec; self.channels = channels
        self.isDefault = isDefault; self.isForced = isForced; self.isCommentary = isCommentary
    }
    /// Audio descriptivo o de comentarios (por la marca del contenedor o por su nombre): no es el audio de la película.
    public var isExtraAudio: Bool {
        if isCommentary { return true }
        let name = (title ?? "").lowercased()
        return ["comment", "comentario", "descriptiv", "description", "audiodescrip", "audio descrip"].contains { name.contains($0) }
    }
}

/// Qué subtítulos quieres (los mismos tres modos que Orbital).
public enum SubtitleMode: Sendable, Equatable {
    case off
    /// Solo los forzados (carteles y diálogos en otro idioma) en el idioma del audio.
    case forced
    case language(String)

    public init(settings: String, onlyForced: Bool) {
        if onlyForced { self = .forced } else if settings.isEmpty { self = .off } else { self = .language(settings) }
    }
}

/// Elige pista de audio y de subtítulos como lo hace `playback.py` con las opciones `alang`/`slang` de mpv.
public enum TrackChooser {
    /// Los códigos con que un archivo etiqueta un idioma («es» → es, spa, Spanish, es-419…).
    public static func codes(_ language: String) -> [String] {
        ["en": ["en", "eng", "english"], "es": ["es", "spa", "spanish", "es-419", "es-mx", "es-es", "español", "latino", "castellano", "lat"]][language] ?? [language.lowercased()]
    }

    public static func matches(_ track: MediaTrack, _ language: String) -> Bool {
        let lang = (track.language ?? "").lowercased().replacingOccurrences(of: "_", with: "-")   // AVPlayer entrega «es_MX»
        guard !lang.isEmpty else { return false }
        // Y cualquier otro código del mismo idioma («jpn» y «ja», «yue»…), con la única forma de saberlo del reproductor.
        if codes(language).contains(where: { lang == $0 || lang.hasPrefix($0 + "-") }) { return true }
        guard let mine = SubtitleLanguage.code(lang) else { return false }
        return mine == SubtitleLanguage.code(language)
    }

    /// El audio en tu idioma; si no hay, el que viene marcado por defecto; si no, el primero.
    public static func audio(_ tracks: [MediaTrack], language: String, latin: Bool = false, castilian: Bool = false) -> MediaTrack? {
        // El audio de la película antes que el descriptivo o los comentarios (si solo hay de esos, se usan).
        let all = tracks.filter { $0.kind == .audio }
        let main = all.filter { !$0.isExtraAudio }
        let audios = main.isEmpty ? all : main
        let mine = audios.filter { matches($0, language) }
        if castilian, language == "es", let spain = mine.first(where: isCastilian) ?? mine.first(where: { !isLatinSpanish($0) }) { return spain }
        // Español latino: de las de español, la latina (etiqueta es-419/es-MX o «Latino» en su nombre) antes que la de España.
        if latin, language == "es", let latino = mine.first(where: isLatinSpanish) ?? mine.first(where: { !isCastilian($0) }) { return latino }
        return mine.first ?? audios.first(where: \.isDefault) ?? audios.first
    }

    /// El audio guardado de «Continuar» que vale en este episodio (revisiones 9 y 10, 14 dic 2026):
    /// - el que pusiste tú (`chosen == true`) y el de este mismo episodio, siempre;
    /// - sin marca (`nil`: lo guardado antes de la marca y lo que manda la TV), como antes: sí pasa;
    /// - el que sonó sin que lo tocaras (`chosen == false`) pasa solo si es el idioma del título (el de «Desde aquí» o el último
    ///   que tocaste) o el idioma original de la obra (B, 14 dic 2026: una serie en inglés que sonó en inglés sigue en inglés);
    /// - en otro episodio, el español que no elegiste y no es tu variante (castellano y tú latino) no pasa: manda la tuya.
    public static func resumeAudio(_ saved: ResumeChoice.Track?, titleAudio: String, spanish: String = "", original: String? = nil,
                                   sameEpisode: Bool) -> ResumeChoice.Track? {
        guard let saved, !saved.off else { return nil }
        if saved.chosen == true || sameEpisode { return saved }
        let language = TitlePreferences.versionLanguage(saved.language) ?? SubtitleLanguage.code(saved.language)
        if saved.chosen == false {
            let known = [titleAudio, original].compactMap { $0.flatMap { TitlePreferences.versionLanguage($0) ?? SubtitleLanguage.code($0) } }
            guard let language, known.contains(language) else { return nil }
        }
        let variant = audioCode(MediaTrack(id: -1, kind: .audio, language: saved.language, title: saved.title))
        if let variant, ["es-419", "es-ES"].contains(variant), !spanish.isEmpty, variant != spanish { return nil }
        return saved
    }

    /// El idioma de una pista como lo usan las versiones: «es-419», «es-ES», «es» (no dice cuál), «en», «ja»…; nil si no dice.
    public static func audioCode(_ t: MediaTrack) -> String? {
        if isLatinSpanish(t) { return "es-419" }
        if isCastilian(t) { return "es-ES" }
        let lang = (t.language ?? "").lowercased().replacingOccurrences(of: "_", with: "-")
        guard !lang.isEmpty, !["und", "mul", "zxx", "mis"].contains(lang) else { return nil }
        let base = String(lang.split(separator: "-").first ?? "")
        let three: [String: String] = ["eng": "en", "spa": "es", "jpn": "ja", "fre": "fr", "fra": "fr", "ger": "de", "deu": "de", "ita": "it",
                                       "por": "pt", "rus": "ru", "kor": "ko", "chi": "zh", "zho": "zh", "hin": "hi", "pol": "pl", "tur": "tr",
                                       "ukr": "uk", "dut": "nl", "nld": "nl", "cze": "cs", "ces": "cs", "hun": "hu", "gre": "el", "ell": "el"]
        // Los que no están en la tabla («yue», «ara», «swe»…), como los reconoce SubtitleLanguage: un idioma real no se pierde.
        return three[base] ?? (base.count == 2 ? base : SubtitleLanguage.code(base))
    }

    static func isLatinSpanish(_ t: MediaTrack) -> Bool {
        let lang = (t.language ?? "").lowercased().replacingOccurrences(of: "_", with: "-")
        let name = (t.title ?? "").lowercased()
        return ["es-419", "es-mx", "es-la", "lat", "latino"].contains(lang) || ["latino", "latin", "latam", "méxico", "mexico", "lat."].contains { name.contains($0) }
    }

    static func isCastilian(_ t: MediaTrack) -> Bool {
        let lang = (t.language ?? "").lowercased().replacingOccurrences(of: "_", with: "-")
        let name = (t.title ?? "").lowercased()
        return lang == "es-es" || ["castellano", "castilian", "españa", "spain", "european"].contains { name.contains($0) }
    }

    /// Subtítulos recordados («Continuar», la versión que elegiste en el título): con el audio en su mismo idioma, o en el tuyo
    /// (`home`), vuelven solo si tú los pusiste con ese mismo audio; con otro audio, siempre. Lo que puso el motor o la regla
    /// (`chosen` falso) no cuenta como tuyo (11 y 13 dic 2026: Los Simpson en latino arrancaban con subtítulos en español).
    public static func keepsResumeSubtitle(subtitle: String?, savedAudio: String?, nowAudio: String?, chosen: Bool, home: String = "es") -> Bool {
        guard let sub = SubtitleLanguage.code(subtitle), let now = SubtitleLanguage.code(nowAudio) else { return true }
        let wantsNone = sub == now || modeFor(.language(sub), audioLanguage: now, home: home) == .forced
        guard wantsNone else { return true }
        return chosen && SubtitleLanguage.code(savedAudio) == now
    }

    /// Con el audio en tu idioma (`home`), los subtítulos completos sobran: solo los forzados (carteles y lo que se dice en
    /// otro idioma). En la TV (`player/tracks.py`, `_audio_needs_no_subtitles`) también en el de los subtítulos: pendiente.
    public static func modeFor(_ mode: SubtitleMode, audioLanguage: String, home: String) -> SubtitleMode {
        guard case .language = mode else { return mode }
        func base(_ code: String) -> String {
            let raw = code.lowercased().replacingOccurrences(of: "_", with: "-")
            if let known = ["es", "en"].first(where: { codes($0).contains(raw) }) { return known }
            return raw.split(separator: "-").first.map(String.init) ?? ""
        }
        let heard = base(audioLanguage)
        // Solo el idioma de la app: lo que suena en el idioma que pediste para subtítulos sí los lleva (Fernando, 29 nov 2026:
        // con subtítulos en inglés, una serie en inglés salía solo con los forzados y los tuvo que poner a mano).
        return !heard.isEmpty && heard == base(home) ? .forced : mode
    }

    /// Los idiomas de subtítulos que se le piden al motor antes de abrir (los enciende él solo, desde el primer cuadro). La
    /// misma regla que después (`modeFor`, `keepsResumeSubtitle`): con el audio en tu idioma no va ninguno completo, salvo
    /// los que tú pusiste con ese mismo audio. Antes iban siempre los de Ajustes y el motor ya los traía puestos cuando la
    /// regla decidía «solo carteles» (Fer, 13 dic 2026: «por qué me pones español con subtítulos en español como default»).
    public static func subtitlesAtLoad(resumed: String?, resumedAudio: String?, chosen: Bool, setting: String, onlyForced: Bool, audio: String?, home: String) -> [String] {
        var out: [String] = []
        if let resumed, !resumed.isEmpty, keepsResumeSubtitle(subtitle: resumed, savedAudio: resumedAudio, nowAudio: audio, chosen: chosen, home: home) { out.append(resumed) }
        let rule = modeFor(SubtitleMode(settings: setting, onlyForced: onlyForced), audioLanguage: audio ?? "", home: home)
        if case .language(let lang) = rule, !out.contains(lang) { out.append(lang) }
        return out
    }

    /// Los subtítulos según el modo; nil = sin subtítulos.
    public static func subtitle(_ tracks: [MediaTrack], mode: SubtitleMode, audioLanguage: String) -> MediaTrack? {
        let subs = tracks.filter { $0.kind == .subtitle }
        switch mode {
        case .off: return nil
        case .forced: return subs.first { $0.isForced && matches($0, audioLanguage) }
        case .language(let lang):
            let inLanguage = subs.filter { matches($0, lang) }
            // Completos antes que forzados: los forzados solo traen los carteles.
            if let full = inLanguage.first(where: { !$0.isForced }) ?? inLanguage.first { return full }
            // Sin los tuyos: solo los carteles (forzados) del idioma del audio. Antes caía en la pista «por defecto» de otro idioma
            // (inglés con todo en español) y entonces ya no se buscaba tu idioma en internet.
            return subs.first { $0.isForced && matches($0, audioLanguage) }
        }
    }

    /// Las pistas de audio tienen idioma y ninguna es el tuyo (sin etiquetas no se sabe: no avisa).
    public static func wrongAudio(_ tracks: [MediaTrack], language: String) -> Bool {
        let tagged = tracks.filter { $0.kind == .audio }.compactMap { $0.language?.lowercased() }.filter { !$0.isEmpty && $0 != "und" && $0 != "mul" }
        return !tagged.isEmpty && !tracks.filter({ $0.kind == .audio }).contains { matches($0, language) }
    }

    /// «Español · AC3 5.1»: nombre legible de una pista (los idiomas, con el nombre del idioma de la app).
    public static func label(_ track: MediaTrack, locale: Locale = Locale(identifier: "es"), technical: Bool = true) -> String {
        var parts: [String] = []
        let english = locale.identifier.hasPrefix("en")
        // Los motores ponen «Track 1 (aac)» cuando el archivo no dice nada: eso no ayuda a elegir.
        let title = track.title.flatMap { t -> String? in
            let trimmed = t.trimmingCharacters(in: .whitespaces)
            let generic = [#"^(track|pista|stream)\s*\d+"#, #"^[a-z]{2,3}(\s*\(\w+\))?$"#]   // «Track 1 (aac)», «ENG (srt)»
            return trimmed.isEmpty || generic.contains(where: { trimmed.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }) ? nil : trimmed
        }
        if let lang = track.language, !lang.isEmpty, lang.lowercased() != "und" {
            let short = lang.split(separator: "-").first.map(String.init) ?? lang
            let iso = ["spa": "es", "eng": "en", "fre": "fr", "fra": "fr", "ger": "de", "deu": "de", "ita": "it", "por": "pt", "jpn": "ja", "kor": "ko", "rus": "ru", "zho": "zh", "chi": "zh"][short.lowercased()] ?? short
            let name = locale.localizedString(forLanguageCode: iso)?.capitalizedFirst ?? lang
            parts.append(lang.lowercased().hasPrefix("es-419") ? "\(name) latino" : name)
            // El título del archivo distingue dos pistas del mismo idioma («Comentarios», «SDH»), si dice algo más que el idioma.
            let names = [name, Locale(identifier: "en").localizedString(forLanguageCode: iso), Locale(identifier: iso).localizedString(forLanguageCode: iso), short]
                .compactMap { $0?.lowercased() }
            if let title, !names.contains(title.lowercased()) { parts.append(title) }
        } else if let title { parts.append(title) }
        else if track.kind == .audio {
            // Sin idioma ni nombre: «Audio 2 (AAC)» (no «Pista 2 · AAC», que parece un dato técnico más).
            let tech = Self.technical(track)
            parts.append(technical && !tech.isEmpty ? "Audio \(track.id + 1) (\(tech))" : "Audio \(track.id + 1)")
            if track.isForced { parts.append(english ? "forced" : "forzados") }
            return parts.joined(separator: " · ")
        }
        else { parts.append(english ? "Track \(track.id + 1)" : "Pista \(track.id + 1)") }
        let tech = Self.technical(track)
        if technical, !tech.isEmpty { parts.append(tech) }
        if track.isForced { parts.append(english ? "forced" : "forzados") }
        return parts.joined(separator: " · ")
    }
}

extension TrackChooser {
    /// El formato de una pista («AC3 5.1»), aparte del nombre (el panel lo pone en gris debajo).
    public static func technical(_ track: MediaTrack) -> String {
        [track.codec?.uppercased(), track.channels].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
