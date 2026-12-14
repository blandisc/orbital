import SwiftUI
import OrbitalCore
import OrbitalModels

/// Lo que lleva «Audio y subtítulos» (`SubtitleDock`), sacado del modelo del reproductor: los idiomas con su versión, el
/// tiempo, el tamaño, el audio y la versión del video; y sus dos listas (todas las versiones de un idioma y las pistas de
/// audio). (Parte de `PlayerScreen`, separada por responsabilidad.)
extension PlayerScreen {
    func subtitleDockView(_ model: PlayerModel) -> some View {
        let settings = env.services.appSettings
        let ui = settings.uiLanguage
        let tr = { (k: String) in Strings.tr(k, language: ui) }
        let locale = Locale(identifier: ui)
        let name = { (code: String) in locale.localizedString(forLanguageCode: code)?.capitalized(with: locale) ?? code }
        let on = currentSubtitleCode(model).flatMap { $0 == "CC" ? nil : $0 }
        let off = model.snapshot.selectedSubtitle == nil
        // SI-A: «Solo carteles» con su nombre (antes «Español · forzados · 2 de 4», que confundía). Puestos, ningún idioma lleva ✓.
        let home = SubtitleLanguage.code(ui) ?? "es"
        let playing = on.flatMap { code in model.subtitleVersions(language: code).first { $0.id == model.selectedVersionID } }
        let signsOn = !off && playing.map(isSignsOnly) == true
        let signs = signsOn ? playing : signsVersion(model, language: home)
        let full = { (code: String) in model.subtitleVersions(language: code).filter { !isSignsOnly($0) } }
        var codes = ["es", "en"]
        if let on, !codes.contains(on) { codes.append(on) }
        // Sin conexión: también los idiomas que sí hay (los del video y los guardados con la descarga), y los que no, apagados.
        let offline = model.subtitlesOffline
        if offline { codes += model.subtitleLanguages.map(\.code).filter { !codes.contains($0) }.prefix(DS.PlayerPanel.offlineExtraLanguages) }
        var choices = [SubtitleDock.LanguagePick(id: "", name: tr("Apagados"), selected: off)]
        choices += codes.map { code in
            let unavailable = offline && !model.hasSubtitles(language: code)
            let count = full(code).count
            let searching = count == 0 && model.searchingSubtitles && !offline
            // La segunda línea dice cuántas hay o por qué no hay (no solo tachado). Junto a «Solo carteles», «Completos».
            var detail = unavailable ? tr("Sin conexión") : count == 1 ? tr("1 versión") : count > 1 ? String(format: tr("%lld versiones"), count)
                : searching ? tr("Buscando en internet…") : tr("No hay para este video")
            if signs?.language == code, count > 0 { detail = "\(tr("Completos")) · \(detail)" }
            return SubtitleDock.LanguagePick(id: code, name: name(code), selected: !off && !signsOn && on == code, detail: detail, searching: searching, unavailable: unavailable)
        }
        let versions = signsOn ? [] : on.map(full) ?? []
        let at = versions.firstIndex { $0.id == model.selectedVersionID }
        // Por qué está ahí, sin prometer de más: «Hecho para tu copia» es por el nombre de la copia (el mismo grupo), no una
        // huella confirmada. «Del video» ya lo dice el nombre.
        let version: SubtitleDock.Version? = off ? nil : signsOn ? playing.map { _ in SubtitleDock.Version(title: tr("Solo carteles"), reason: nil, index: 0, count: 1) }
            : at.map { i in
            let v = versions[i]
            let reason: String? = v.match >= 2 ? tr("Hecho para tu copia") : v.match == 1 ? tr("Misma versión") : v.fromVideo ? nil
                : v.downloads.flatMap { SubtitleVersionRow.downloads($0, language: ui) }
            return SubtitleDock.Version(title: dockVersionTitle(v, index: i), reason: reason, index: i, count: versions.count)
        }
        func step(_ d: Int) {
            guard !versions.isEmpty else { return }
            let next = at.map { (($0 + d) % versions.count + versions.count) % versions.count } ?? 0
            Task { await model.selectVersion(versions[next]) }
        }
        let sizes = AppSettings.subtitleSizes
        let sizeAt = sizes.firstIndex(of: settings.subtitleSize) ?? 1
        let sizeNames = ["Pequeño", "Normal", "Grande", "Muy grande"].map(tr)
        func setSize(_ i: Int) { env.services.settings.update { $0.subtitleSize = sizes[i] } }
        let audio = dockAudioTracks(model)
        let heardTrack = audio.tracks.first { $0.selected } ?? audio.tracks.first
        let heardCode = model.snapshot.audioTracks.first { $0.id == model.shownAudio }.flatMap(TrackChooser.audioCode)
        let heard = SubtitleDock.Summary(value: heardTrack?.title ?? tr("Del video"),
                                         detail: audio.tracks.count == 1 || audio.tracks.isEmpty
                                            ? (audio.others.isEmpty ? tr("Una sola pista") : tr("Hay otro idioma en otra versión"))
                                            : String(format: tr("%lld pistas"), audio.tracks.count))
        // Lo que lees, y por qué: con el audio ya en el idioma de los carteles, lo dice («Tu audio ya va en español»).
        let read: SubtitleDock.Summary = off ? .init(value: tr("Apagados"), detail: tr("Sin subtítulos"))
            : signsOn ? .init(value: tr("Solo carteles"), detail: playing.map { v in
                SubtitleLanguage.code(heardCode) == v.language ? String(format: tr("Tu audio ya va en %@"), name(v.language).lowercased(with: locale)) : name(v.language) })
            : .init(value: on.map { LanguageFlags.flagged(name($0), $0) } ?? tr("Subtítulos"),
                    detail: version.map { LanguageFlags.withoutFlags($0.title) } ?? tr("Cargando subtítulos"))
        let close = { model.confirmInSync(); withAnimation(DS.Motion.base(reduceMotion)) { dockState.subtitleDock = false; dockState.dockPage = .media } }
        return SubtitleDock(
            choices: choices,
            pick: { code in Task { if code.isEmpty { await model.selectSubtitle(nil) } else { await pickFullSubtitles(code, model, versions: full(code)) } } },
            otherLanguage: { dockState.dockLanguages = true },
            offlineNote: offline ? tr(current.localFile != nil ? "Sin conexión: solo los subtítulos del video y los guardados con la descarga." : "Sin conexión: solo los subtítulos del video.") : nil,
            version: version, loading: !off && !signsOn && (at == nil || model.loadingSubtitle), step: step,
            allVersions: { dockState.dockVersions = true },
            heard: heard, read: read,
            signs: signs.map { v in SubtitleDock.Signs(selected: signsOn, detail: signsOn || v.language == home ? tr("Lo que se dice o se lee en otro idioma") : name(v.language),
                                                         pick: { Task { await model.selectVersion(v) } }) },
            audio: audio.tracks.map { SubtitleDock.AudioPick(id: $0.id, title: $0.title, selected: $0.selected) }
                + audio.others.map { SubtitleDock.AudioPick(id: $0.id, title: $0.title, detail: $0.detail, other: true) },
            pickAudio: { a in
                guard let n = Int(a.id) else { return }
                if a.other { pickSource(n, model, language: audio.others.first { $0.id == a.id }?.code) } else { Task { await model.selectAudio(n) } }
            },
            delay: holder.engine.drawsSubtitles ? model.subtitleDelay : nil, restored: model.restoredDelay != nil,
            autoAdjusted: model.autoAdjusted, listenAgain: holder.engine.drawsSubtitles && model.autoSync == .unsure ? { model.listenAgain() } : nil,
            listening: model.autoSyncRetrying ? model.autoSyncProgress : nil,
            nudge: { model.nudgeSubtitles(by: $0) }, resetDelay: { model.resetSubtitleDelay() },
            // Un subtítulo de imagen (PGS) no trae frases: la vista de sincronizar lo dice y deja Antes/Después.
            sync: holder.engine.drawsSubtitles ? { withAnimation(DS.Motion.base(reduceMotion)) { startSync(model) } } : nil,
            sizeName: sizeNames[sizeAt],
            smaller: sizeAt > 0 ? { setSize(sizeAt - 1) } : nil, larger: sizeAt < sizes.count - 1 ? { setSize(sizeAt + 1) } : nil,
            videoVersion: videoVersionText(model),
            openVersion: model.sourceChoices.count > 1 ? { withAnimation(DS.Motion.base(reduceMotion)) { dockState.dockPage = .version } } : nil,
            done: close, language: ui,
            tabs: landscape ? AnyView(dockTabs) : nil,
            help: AnyView(LessonHelpButton(lesson: "idioma", step: 3, label: "¿Cómo cambio el idioma?")),
            onNeed: { need in
                guard !landscape, !dockPinned, dockState.dockPage == .media, dockState.dockNeed != need else { return }
                withAnimation(DS.Motion.base(reduceMotion)) { dockState.dockNeed = need }
            })
    }

    /// Tocar un idioma pone sus subtítulos completos (la mejor versión que no sea de solo carteles). Si no hay, como siempre:
    /// los busca, y si tampoco, lo dice.
    func pickFullSubtitles(_ code: String, _ model: PlayerModel, versions: [SubtitleVersion]) async {
        if let best = versions.first { await model.selectVersion(best) } else { await pickSubtitleLanguage(code, model) }
    }

    /// SI-A: una versión de solo carteles (forzados): lo que se dice o se lee en otro idioma.
    func isSignsOnly(_ v: SubtitleVersion) -> Bool { versionKind(v)?.symbol == DS.Symbol.forcedSubtitles }

    /// Los carteles de ese idioma que trae el video (o la descarga), aunque la lista de versiones los esconda; nil si no hay.
    func signsVersion(_ model: PlayerModel, language: String) -> SubtitleVersion? {
        if let saved = model.subtitleVersions(language: language).first(where: isSignsOnly) { return saved }
        return model.snapshot.subtitleTracks
            .first { SubtitleLanguage.code($0.language) == language && Self.isSignsTrack($0) }
            .map { SubtitleVersion(origin: .embedded($0), language: language, match: 0) }
    }

    /// Una pista del video de solo carteles: marcada como forzada, o con el nombre que lo dice.
    static func isSignsTrack(_ track: MediaTrack) -> Bool {
        track.isForced || (track.title ?? "").range(of: #"forc|forz|sign|song|carteles"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// En horizontal: «Audio y subtítulos · Versión» arriba del panel, en el lugar del título (con «Listo» a la derecha).
    var dockTabs: some View {
        DSTextTabs(options: [.init(id: false, title: Text("Audio y subtítulos")), .init(id: true, title: Text("Versión"))],
                   selection: Binding(get: { dockState.dockPage == .version },
                                      set: { v in withAnimation(DS.Motion.base(reduceMotion)) { dockState.dockPage = v ? .version : .media } }))
    }

    /// Las pistas de audio de este archivo (sin repetir idioma) y los idiomas que solo trae otra versión (sin cine ni
    /// tráileres, la más parecida a la tuya y diciendo a qué va).
    func dockAudioTracks(_ model: PlayerModel) -> (tracks: [AudioChoice], others: [AudioChoice]) {
        let ui = env.services.appSettings.uiLanguage
        var seen = Set<String>()
        let tracks: [AudioChoice] = model.snapshot.audioTracks.filter { $0.kind == .audio }.compactMap { t in
            let code = TrackChooser.audioCode(t) ?? "t\(t.id)"
            guard seen.insert(code).inserted else { return nil }
            let title = TrackChooser.audioCode(t).map { LanguageFlags.flagged(Streams.versionLanguageName($0, in: ui), $0) } ?? TrackChooser.label(t, locale: Locale(identifier: ui), technical: false)
            return AudioChoice(id: String(t.id), title: title, selected: model.shownAudio == t.id)   // la que tocaste, ya (el motor tarda en ponerla)
        }
        let others: [AudioChoice] = model.otherVersionAudio(excluding: seen).prefix(DS.PlayerPanel.otherVersionsShown).map { o in
            let speed = Strings.tr(o.instant ? "en la nube" : "Todavía no está en la nube", language: ui)
            let detail = [o.sure ? nil : Strings.tr("se supone", language: ui), o.quality.isEmpty ? nil : o.quality, speed].compactMap { $0 }.joined(separator: " · ")
            let title = LanguageFlags.flagged(o.code == "es" ? VersionText.spanish(ui) : Streams.versionLanguageName(o.code, in: ui), o.code)
            return AudioChoice(id: String(o.sourceIndex), title: title, selected: false, detail: detail, code: o.code)
        }
        return (tracks, others)
    }

    /// Una pista de audio, o un idioma que solo trae otra versión (`detail`: a qué va, «1080p · en la nube»).
    struct AudioChoice: Identifiable { let id: String; let title: String; let selected: Bool; var detail: String?; var code: String? }

    /// Todas las versiones del idioma puesto: la recomendada primero, «Del video», las que ya probaste marcadas y la
    /// traducción automática al final (así las ordena `SubtitleVersions.ranked`). Renglones con ✓, como el panel.
    func subtitleVersionsSheet(_ model: PlayerModel) -> some View {
        let uiLanguage = env.services.appSettings.uiLanguage
        let code = currentSubtitleCode(model).flatMap { $0 == "CC" ? nil : $0 } ?? "es"
        let versions = model.subtitleVersions(language: code)
        let locale = Locale(identifier: uiLanguage)
        let name = LanguageFlags.flagged(locale.localizedString(forLanguageCode: code)?.capitalized(with: locale) ?? code, code)
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    if versions.isEmpty {
                        Text(model.searchingSubtitles ? "Buscando versiones en internet…" : model.subtitlesOffline ? "Sin conexión: no hay subtítulos guardados en este idioma." : "No hay subtítulos en este idioma.").recipe(.footnote)
                    } else {
                        VersionGroup(inset: DSListRow.textInset) {
                            ForEach(Array(versions.enumerated()), id: \.element.id) { index, version in
                                let selected = model.selectedVersionID == version.id
                                // «Ya probaste» vive aquí, en el renglón de la que probaste (antes también suelto en el panel).
                                let tried = model.triedVersionIDs.contains(version.id) && !selected
                                SubtitleVersionRow(title: dockVersionTitle(version, index: index, withKind: false) + (index == 0 ? " · " + Strings.tr("Recomendada", language: uiLanguage) : ""),
                                                   selected: selected, matchesCopy: version.match >= 2, downloads: version.downloads,
                                                   loading: version.option.map { model.addedSubtitleURLs.contains($0.url) && model.addedTracks[$0.url] == nil } ?? false,
                                                   detail: tried ? "\(Strings.tr("Ya la probaste", language: uiLanguage)) · \(version.name ?? "")" : version.name,
                                                   kind: versionKind(version), language: uiLanguage) {
                                    Task { await model.selectVersion(version) }
                                }
                            }
                        }
                    }
                }
                .padding(DS.Space.gutter)
            }
            .fittedScrollSheet()
            // El título de una hoja no dibuja imágenes: sin la bandera de «español» en vez de un cuadro roto.
            .navigationTitle(Text(verbatim: LanguageFlags.plain(String(format: Strings.tr("%@ · %lld versiones", language: uiLanguage), name, versions.count))))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirm) { Button("Listo") { dockState.dockVersions = false } } }
        }
        .presentationBackgroundInteraction(.enabled)
    }

    /// Para sordos o forzados: el ícono y la palabra que lo dicen en la segunda línea (sin filtro nuevo).
    func versionKind(_ v: SubtitleVersion) -> (symbol: String, word: String)? {
        let tr = { (k: String) in Strings.tr(k, language: env.services.appSettings.uiLanguage) }
        if let saved = v.saved {
            return saved.hearingImpaired ? (DS.Symbol.hearingImpaired, tr("Para sordos")) : saved.foreignOnly ? (DS.Symbol.forcedSubtitles, tr("Forzados")) : nil
        }
        switch v.origin {
        case .embedded(let track) where SubtitleFilter.hides(track):
            return Self.isSignsTrack(track) ? (DS.Symbol.forcedSubtitles, tr("Forzados")) : (DS.Symbol.hearingImpaired, tr("Para sordos"))
        case .internet(let option) where option.hearingImpaired: return (DS.Symbol.hearingImpaired, tr("Para sordos"))
        case .internet(let option) where option.foreignOnly: return (DS.Symbol.forcedSubtitles, tr("Forzados"))
        default: return nil
        }
    }

    /// «1080p · copia de internet», «Del video» o «Versión 3». Con `withKind`, dice también si es para sordos o forzados (en
    /// el panel, donde no va el ícono); en la lista de versiones eso va en su segunda línea, con su ícono.
    func dockVersionTitle(_ v: SubtitleVersion, index: Int, withKind: Bool = true) -> String {
        let tr = { (k: String) in Strings.tr(k, language: env.services.appSettings.uiLanguage) }
        let res = v.name.flatMap { n in n.range(of: #"(2160|1080|720|480)[pi]"#, options: [.regularExpression, .caseInsensitive]).map { String(n[$0]).lowercased() } }
        let named = [res, VersionText.copyWords(v.traits.source, env.services.appSettings.uiLanguage)].compactMap { $0 }.joined(separator: " · ")
        let kind = withKind ? versionKind(v).map { $0.word.lowercased() } : nil
        // Guardado con la descarga: «Español 2 · OpenSubtitles · para sordos» (la copia va debajo, en la hoja de versiones).
        if let saved = v.saved {
            let locale = Locale(identifier: env.services.appSettings.uiLanguage)
            let language = LanguageFlags.flagged(locale.localizedString(forLanguageCode: v.language)?.capitalized(with: locale) ?? v.language, v.language)
            return ["\(language) \(v.savedNumber ?? index + 1)", saved.source, kind].compactMap { $0 }.joined(separator: " · ")
        }
        // Una pista del video de las que se esconden (venía puesta): dice cuál es.
        if case .embedded(let track) = v.origin, SubtitleFilter.hides(track) { return [tr("Del video"), kind].compactMap { $0 }.joined(separator: " · ") }
        return v.fromVideo ? tr("Del video") : (named.isEmpty ? String(format: tr("Subtítulo %lld"), index + 1) : named)
    }
}
