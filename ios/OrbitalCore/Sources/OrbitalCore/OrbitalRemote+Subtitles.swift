import Foundation

/// «Buscar más subtítulos» desde el control (Fernando, 30 nov 2026: SB1-A · SB2-B · SB3-A): la lista completa de subtítulos que
/// tiene la TV para lo que se ve (los del video y los de internet), ya ordenada por ella. `/api/companion/subtitles`, con la
/// llave del aparato; capacidad `subtitle_choices`. Los textos (`notice`, `message`, `delay_label`) llegan armados por la TV y se
/// muestran tal cual, para que el iPhone y la TV digan lo mismo.
extension OrbitalRemote {
    public struct SubtitleChoices: Sendable, Equatable {
        public struct Candidate: Sendable, Equatable, Identifiable {
            public var id: String
            /// Viene con el video (`true`) o de internet.
            public var fromVideo: Bool
            public var lang: String?
            /// El idioma en palabras («Español»); nil si la TV no lo sabe.
            public var language: String?
            public var label: String
            /// La copia para la que se hizo («Dune.2021.WEB-DL-NTb»).
            public var release: String?
            /// «Coincide con tu copia», «Hecho para tu copia», «Misma versión» o nada.
            public var badge: String?
            public var downloads: Int?
            public var sdh: Bool, forced: Bool, selected: Bool, bad: Bool
            /// Va en «Más opciones» (para sordos, forzados, los que no quedaron y otros idiomas).
            public var more: Bool

            public init(id: String, fromVideo: Bool = false, lang: String? = nil, language: String? = nil, label: String = "", release: String? = nil,
                        badge: String? = nil, downloads: Int? = nil, sdh: Bool = false, forced: Bool = false, selected: Bool = false,
                        bad: Bool = false, more: Bool = false) {
                self.id = id; self.fromVideo = fromVideo; self.lang = lang; self.language = language; self.label = label; self.release = release
                self.badge = badge; self.downloads = downloads; self.sdh = sdh; self.forced = forced; self.selected = selected; self.bad = bad
                self.more = more
            }

            /// El nombre del renglón: el idioma; si la TV no lo sabe, la etiqueta.
            public var title: String { language ?? label.components(separatedBy: " · ").first ?? label }

            static func parse(_ json: JSON) -> Candidate? {
                guard let id = json["id"]?.nonEmptyString else { return nil }
                return Candidate(id: id, fromVideo: json["origin"]?.string == "video", lang: json["lang"]?.nonEmptyString,
                                 language: json["language"]?.nonEmptyString, label: json["label"]?.string ?? "",
                                 release: json["release"]?.nonEmptyString, badge: json["badge"]?.nonEmptyString, downloads: json["downloads"]?.intValue,
                                 sdh: json["sdh"]?.bool ?? false, forced: json["forced"]?.bool ?? false, selected: json["selected"]?.bool ?? false,
                                 bad: json["bad"]?.bool ?? false, more: json["more"]?.bool ?? false)
            }
        }

        public var language: String, languageName: String
        /// La búsqueda por internet falló (sin red o el buscador no contestó): solo hay los del video.
        public var offline: Bool
        /// Aviso cuando no hay ninguno en tu idioma («No hay en español; hay en inglés»).
        public var notice: String?
        /// Lo que pasó con la última acción («No hay más en español»).
        public var message: String?
        /// El puesto («no»: sin subtítulos).
        public var selected: String
        public var delay: Double, delayLabel: String
        public var candidates: [Candidate]

        public init(language: String = "es", languageName: String = "Español", offline: Bool = false, notice: String? = nil, message: String? = nil,
                    selected: String = "no", delay: Double = 0, delayLabel: String = "A tiempo", candidates: [Candidate] = []) {
            self.language = language; self.languageName = languageName; self.offline = offline; self.notice = notice; self.message = message
            self.selected = selected; self.delay = delay; self.delayLabel = delayLabel; self.candidates = candidates
        }

        static func parse(_ json: JSON?) -> SubtitleChoices? {
            guard let json, json["candidates"]?.array != nil else { return nil }
            return SubtitleChoices(language: json["language"]?.string ?? "es", languageName: json["language_name"]?.nonEmptyString ?? "",
                                   offline: json["offline"]?.bool ?? false, notice: json["notice"]?.nonEmptyString,
                                   message: json["message"]?.nonEmptyString, selected: json["selected"]?.nonEmptyString ?? "no",
                                   delay: json["delay"]?.doubleValue ?? 0, delayLabel: json["delay_label"]?.nonEmptyString ?? "A tiempo",
                                   candidates: (json["candidates"]?.array ?? []).compactMap(Candidate.parse))
        }

        /// Los de tu idioma, en el orden de la TV.
        public var mine: [Candidate] { candidates.filter { !$0.more } }
        /// «Más opciones»: para sordos, forzados, los que no quedaron y otros idiomas.
        public var others: [Candidate] { candidates.filter(\.more) }
        public var current: Candidate? { candidates.first { $0.id == selected } ?? candidates.first(where: \.selected) }

        /// Los que salen en la hoja (SB2-B): los mejores `count` de tu idioma (si no hay, lo mejor que hay) y, siempre, el puesto.
        public func top(_ count: Int) -> [Candidate] {
            var list = Array((mine.isEmpty ? others.filter { !$0.bad } : mine).prefix(count))
            if let current, !list.contains(where: { $0.id == current.id }) { list.insert(current, at: 0) }
            return list
        }

        /// «Más opciones» agrupado por idioma, en el orden de la TV (tu idioma primero).
        public var othersByLanguage: [(language: String, items: [Candidate])] {
            var groups: [(language: String, items: [Candidate])] = []
            for c in others {
                let name = c.language ?? c.title
                if let i = groups.firstIndex(where: { $0.language == name }) { groups[i].items.append(c) } else { groups.append((name, [c])) }
            }
            // Tu idioma primero (sordos y forzados); los demás, en el orden de la TV.
            return groups.filter { $0.language == languageName } + groups.filter { $0.language != languageName }
        }
    }

    /// La lista de la TV. La primera vez por video la TV busca en internet: puede tardar.
    public func subtitles() async throws -> SubtitleChoices {
        try Self.choices(try await send("api/companion/subtitles", method: "GET", body: nil, timeout: 45))
    }

    /// `apply` (con `id`; «no» los quita), `reject` («Este no quedó»), `delay` (con `delta`: ±0.5, o 0 para volver a tiempo) o
    /// `search`. Poner uno lo baja en ese momento: lo normal es 1–3 s, pero la primera vez puede tardar hasta un minuto.
    public func subtitles(action: String, id: String? = nil, delta: Double? = nil) async throws -> SubtitleChoices {
        var body: [String: JSON] = ["action": .string(action)]
        if let id { body["id"] = .string(id) }
        if let delta { body["delta"] = .double(delta) }
        let wait: TimeInterval = action == "apply" || action == "reject" || action == "search" ? 60 : 15
        return try Self.choices(try await send("api/companion/subtitles", method: "POST", body: JSON.object(body).serialized(), timeout: wait))
    }

    private static func choices(_ json: JSON?) throws -> SubtitleChoices {
        guard let list = SubtitleChoices.parse(json) else { throw Failure.refused("Tu TV contestó algo que no entiendo.") }
        return list
    }
}
