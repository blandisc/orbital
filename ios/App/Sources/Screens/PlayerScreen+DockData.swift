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
        let signsOn = !off && playing?.signsOnly == true
        let signs = signsOn ? playing : model.signsVersion(language: home)
        let full = { (code: String) in model.fullSubtitleVersions(language: code) }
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
        let (heard, read) = dockSummaries(model)
        let close = { model.confirmInSync(); withAnimation(DS.Motion.base(reduceMotion)) { dockState.subtitleDock = false; dockState.dockPage = .media } }
        return SubtitleDock(
            choices: choices,
            pick: { code in Task { if code.isEmpty { await model.selectSubtitle(nil) } else { await pickFullSubtitles(code, model) } } },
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
            openVersion: dockHasVersions(model) ? { withAnimation(DS.Motion.base(reduceMotion)) { dockState.dockPage = .version } } : nil,
            done: close, language: ui,
            side: Binding(get: { dockState.dockSide }, set: { dockState.dockSide = $0 }),
            tabs: landscape || dockHasVersions(model) ? AnyView(dockTabs(model)) : nil,
            help: AnyView(LessonHelpButton(lesson: "idioma", step: 3, label: "¿Cómo cambio el idioma?")),
            onNeed: { need in
                guard !landscape, !dockPinned, dockState.dockPage == .media, dockState.dockNeed != need else { return }
                withAnimation(DS.Motion.base(reduceMotion)) { dockState.dockNeed = need }
            })
    }

    /// Tocar un idioma pone sus subtítulos completos, nunca los de solo carteles (SI-A). Si no hay, los busca; si tampoco,
    /// lo dice y no toca nada (antes volvía a poner los carteles sin avisar).
    func pickFullSubtitles(_ code: String, _ model: PlayerModel) async {
        guard !(await model.chooseFullLanguage(code)) else { return }
        let ui = env.services.appSettings.uiLanguage
        let name = Locale(identifier: ui).localizedString(forLanguageCode: code)?.capitalized ?? code
        await toast(String(format: Strings.tr(model.subtitlesOffline ? "Sin conexión: no hay subtítulos en %@ en esta descarga" : "No encontré subtítulos en %@", language: ui), name))
    }

    /// Lo que va bajo las pestañas «Audio» y «Subtítulos» (y lo que VoiceOver dice de ellas), en la tarjeta y en la página
    /// «Versión». Lo que lees y, solo si explica algo, por qué: con el audio ya en el idioma de los carteles, «Tu audio ya va
    /// en español» (en gris al final de la lista). Con un idioma puesto o apagados no hay porqué: el renglón ya dice su versión.
    func dockSummaries(_ model: PlayerModel) -> (heard: SubtitleDock.Summary, read: SubtitleDock.Summary) {
        let ui = env.services.appSettings.uiLanguage
        let tr = { (k: String) in Strings.tr(k, language: ui) }
        let locale = Locale(identifier: ui)
        let on = currentSubtitleCode(model).flatMap { $0 == "CC" ? nil : $0 }
        let off = model.snapshot.selectedSubtitle == nil
        let playing = on.flatMap { code in model.subtitleVersions(language: code).first { $0.id == model.selectedVersionID } }
        let signsOn = !off && playing?.signsOnly == true
        let audio = dockAudioTracks(model)
        let heardTrack = audio.tracks.first { $0.selected } ?? audio.tracks.first
        let heardCode = model.snapshot.audioTracks.first { $0.id == model.shownAudio }.flatMap(TrackChooser.audioCode)
        let heard = SubtitleDock.Summary(value: heardTrack?.title ?? tr("Del video"))
        let read: SubtitleDock.Summary = off ? .init(value: tr("Apagados"))
            : signsOn ? .init(value: tr("Solo carteles"), detail: playing.flatMap { v in
                SubtitleLanguage.code(heardCode) == v.language ? String(format: tr("Tu audio ya va en %@"), SubtitleLanguage.nameInSentence(v.language, ui: ui)) : nil })
            : .init(value: on.map { LanguageFlags.flagged(locale.localizedString(forLanguageCode: $0)?.capitalized(with: locale) ?? $0, $0) } ?? tr("Subtítulos"))
        return (heard, read)
    }

    /// «Versión» tiene algo que enseñar: otra fuente a la cual cambiar, o la de tu idioma para pedir (o por qué no se puede).
    /// La misma condición del círculo «Versión» (revisión de 70e2a953b, punto 2: «No está en latino al instante · Versión» la
    /// abría con una sola fuente y la barra no tenía su pestaña).
    func dockHasVersions(_ model: PlayerModel) -> Bool {
        model.sourceChoices.count > 1 || model.yoursToRequest != nil || model.yoursRefused != nil
    }

    /// En horizontal (OL-A): una sola barra «Audio | Subtítulos | Versión» arriba del panel, con «?» y «Listo» a la derecha
    /// (`DockTopBar`); sin pestañas dentro de pestañas. La misma en la página «Versión», para volver, con lo puesto para
    /// VoiceOver. Sin otra versión, sin la pestaña «Versión» (revisión de 2ab239464, punto 2).
    func dockTabs(_ model: PlayerModel) -> some View {
        let (heard, read) = dockSummaries(model)
        var tabs: [DockTabs.Tab] = [.init(id: .heard, label: "Audio", detail: heard.value, identifier: "subtitle-dock-heard"),
                                    .init(id: .read, label: "Subtítulos", detail: read.value, why: read.detail, identifier: "subtitle-dock-read")]
        // Abierta en «Versión», su pestaña siempre está (con la raya y VoiceOver marcándola), aunque ya no haya otra.
        if dockHasVersions(model) || dockState.dockPage == .version { tabs.append(.init(id: .version, label: "Versión", identifier: "subtitle-dock-version-tab")) }
        return DockTabs(tabs: tabs,
                 selection: Binding(get: { dockState.dockPage == .version ? .version : dockState.dockSide == .heard ? .heard : .read },
                                    set: { tab in
                                        dockState.dockPage = tab == .version ? .version : .media
                                        if tab != .version { dockState.dockSide = tab == .heard ? .heard : .read }
                                    }),
                 showsDetail: false)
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
        let versions = model.fullSubtitleVersions(language: code)   // sin los carteles (SI-A): el conteo cuadra con el panel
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
            return SubtitleFilter.isSigns(track) ? (DS.Symbol.forcedSubtitles, tr("Forzados")) : (DS.Symbol.hearingImpaired, tr("Para sordos"))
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
