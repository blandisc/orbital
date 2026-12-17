import SwiftUI
import OrbitalCore
import OrbitalModels

/// M1 usa la misma banda, los gestos y la ficha de siempre. La tabla solo añade vínculos editoriales.
struct JourneyBand: View {
    let model: ParaTiModel
    let reveal: () -> Void
    let fallback: [Suggestion]
    let eyebrow: Text
    @Environment(AppEnvironment.self) private var env
    @Environment(\.titleName) private var titleName
    @Environment(\.dynamicTypeSize) private var type
    @State private var comparing = false
    @State private var sceneVisible = false
    private var session: ExplorationSession { model.exploration }
    static let labels: [Motor.Theme] = {
        guard let url = Bundle.main.url(forResource: "caminos", withExtension: "json") else { return [] }
        do { return try JSONDecoder().decode([Motor.Theme].self, from: Data(contentsOf: url)) }
        catch { Log.swallowed(error, where: "caminos.json"); return [] }
    }()

    private func label(_ key: String, in j: Motor.Journey) -> Text {
        Self.reason(key, in: j, language: env.language)
    }

    static func reason(_ key: String, in j: Motor.Journey, language: String) -> Text {
        if let t = j.themes[key] { return Text(verbatim: language == "en" ? t.en : t.es) }
        return CanonNames.title(String(key.split(separator: ":").last ?? ""))
    }

    var body: some View {
        let _ = model.track()
        Group {
            if let j = session.journey, let s = j.scene, let current = j.titles[s.focus] {
                let comparingNow = comparing && !session.finalists.isEmpty
                let items = comparingNow ? session.finalists : s.ids.compactMap { j.titles[$0] }
                let binding = Binding<Int>(get: { s.index }, set: { session.journey?.select($0) })
                if comparingNow {
                    VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                        HStack {
                            DSSectionHead(title: Text("Finalistas"), count: items.count, eyebrow: Text("Comparar"))
                            Spacer()
                            DSIconButton(symbol: "xmark", label: "Volver al recorrido", size: .selector, steady: true) {
                                comparing = false
                            }
                            .accessibilityIdentifier("journey-return")
                        }
                        finalistRows(items)
                    }
                    .padding(DS.Space.gutter)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        AtmosphereBand(items: items, eyebrow: Text("Para ti"), title: label(s.topic, in: j), selection: binding)
                            .onChange(of: [s.topic] + s.ids) { _, _ in
                                if sceneVisible { model.shownInJourney(s.ids, topic: s.topic) }
                            }
                            .onDisappear { sceneVisible = false }
                            .onScrollVisibilityChange(threshold: DS.ParaTiB.coverVisibleFrom) { visible in
                                sceneVisible = visible
                                if visible {
                                    if env.ui.ratingReminderHeight > 0 { env.ui.ratingTuckRequest += 1 }
                                    model.shownInJourney(items.map(\.imdb), topic: s.topic)
                                }
                            }
                        VStack(alignment: .leading, spacing: DS.Space.s4) {
                            controls(j, current)
                            if let line = JourneyReason.text(current, language: env.language) {
                                Text(verbatim: line).recipe(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            paths(j)
                        }
                        .padding(.horizontal, DS.Space.gutter)
                    }
                }
            } else if session.journey?.canUndo == true {
                Button("Deshacer") { model.skipDiscovery(undo: true) }.dsSecondaryButton().padding(.horizontal, DS.Space.gutter)
            } else if fallback.count == DS.Entrada.bandCount {
                AtmosphereBand(items: fallback, eyebrow: eyebrow, title: Text("Para esta noche"))
                    .onScrollVisibilityChange(threshold: DS.ParaTiB.coverVisibleFrom) { visible in
                        if visible { model.noteShown("band", ids: fallback.map(\.imdb)) }
                    }
            }
        }
        .onChange(of: session.journey?.scene?.ids) { before, after in
            if before != nil, after != nil { recenter() }
        }
        .onChange(of: comparing) { recenter() }
        .onChange(of: session.revision) { comparing = false }
    }

    private func finalistRows(_ items: [Suggestion]) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            HStack(spacing: DS.Space.s4) {
                TitleNavigationLink(route: item.route) {
                    HStack(spacing: DS.Space.s4) {
                        PosterView(url: item.poster, title: titleName(item.title, id: item.imdb, kind: item.kind))
                            .frame(width: DS.Poster.nowPlayingWidth).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: DS.Space.s1) {
                            Text(verbatim: titleName(item.title, id: item.imdb, kind: item.kind)).recipe(.cardTitle)
                            facts(item)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "chevron.forward").foregroundStyle(DS.textMuted)
                    }
                    .contentShape(Rectangle())
                }.buttonStyle(DSPressStyle())
                DSIconButton(symbol: "minus", label: "Quitar de finalistas", size: .selector, steady: true) {
                    session.journey?.removeFinalist(item.motorID)
                    if session.finalists.isEmpty { comparing = false }
                }
                .accessibilityIdentifier("journey-remove-\(index)")
            }
        }
    }

    private func recenter() {
        if env.ui.ratingReminderHeight > 0 { env.ui.ratingTuckRequest += 1 }
        Task { @MainActor in
            await Task.yield()
            reveal()
        }
    }

    private func facts(_ item: Suggestion) -> some View {
        Text(verbatim: factStrings(item, language: env.language).first ?? "").recipe(.data, color: DS.textMuted)
    }

    private func controls(_ j: Motor.Journey, _ item: Suggestion) -> some View {
        let pinned = j.finalists.contains(item.motorID)
        return HStack(spacing: DS.Space.s2) {
            if j.path.count > 1 {
                DSIconButton(symbol: "chevron.backward", label: "Volver al recorrido", size: .selector, steady: true) { session.journey?.back() }
                    .accessibilityIdentifier("journey-back")
            }
            DSIconButton(asset: "Discovery/" + (pinned ? "finalist-on" : "finalist"),
                         label: pinned ? "Quitar de finalistas" : "Añadir a finalistas", size: .selector, steady: true) { session.journey?.toggleFinalist() }
                .disabled(!pinned && session.finalists.count >= 3).accessibilityIdentifier("journey-pin")
            if !session.finalists.isEmpty {
                Button { comparing = true } label: {
                    HStack(spacing: DS.Space.s2) {
                        Text("Comparar").font(DS.TextRecipe.cardTitle.font)
                        Text(verbatim: String(session.finalists.count)).font(DS.TextRecipe.data.font).monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .frame(minHeight: DS.Space.s6)
                }.dsPrimaryButton(size: .regular).accessibilityIdentifier("journey-compare")
            } else { facts(item) }
            Spacer(minLength: 0)
            DSIconButton(asset: "Discovery/" + "orbit-mix", label: "Otra selección", size: .selector, steady: true) { session.journey?.reshuffle() }
                .accessibilityIdentifier("journey-mix")
            DSMoreMenu(selector: true) {
                Button("Hoy no", systemImage: "clock") { model.skipDiscovery() }
                if j.canUndo { Button("Deshacer", systemImage: "arrow.uturn.backward") { model.skipDiscovery(undo: true) } }
                SuggestionActions(suggestion: item) { x in Task { await model.dismiss(x) } }
            }.accessibilityIdentifier("journey-more")
        }
    }

    @ViewBuilder private func paths(_ j: Motor.Journey) -> some View {
        let choices = j.branches()
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: DS.Space.s4)) : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Space.s4))
        if choices.isEmpty {
            Button("Mosaico") { model.mode = .mosaic }.dsSecondaryButton()
        } else {
            layout {
                ForEach(Array(choices.enumerated()), id: \.element.imdb) { index, choice in
                    if let item = j.titles[choice.imdb], let topic = choice.topic {
                        Button { session.journey?.follow(choice) } label: {
                            VStack(alignment: .leading, spacing: DS.Space.s1) {
                                PosterView(url: item.wide.isEmpty ? item.poster : item.wide, title: titleName(item.title, id: item.imdb, kind: item.kind), aspect: DS.Poster.stillAspect, bleed: true, fallback: item.poster)
                                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                                    .accessibilityHidden(true)
                                    .overlay(alignment: .bottomLeading) {
                                        SceneMark(item: item, name: titleName(item.title, id: item.imdb, kind: item.kind))
                                            .frame(maxWidth: DS.ExploreCover.feature, maxHeight: DS.Size.touchTarget, alignment: .bottomLeading)
                                            .padding(DS.Space.s2).accessibilityHidden(true)
                                    }
                                HStack(spacing: DS.Space.s1) {
                                    label(topic, in: j).recipe(.data, color: DS.accent)
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right").foregroundStyle(DS.accent).accessibilityHidden(true)
                                }
                            }
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(DSPressStyle(media: true))
                        .accessibilityLabel(Text(verbatim: titleName(item.title, id: item.imdb, kind: item.kind)))
                        .accessibilityValue(label(topic, in: j))
                        .accessibilityIdentifier("journey-path-\(index)")
                    }
                }
            }
        }
    }
}

/// Los mismos destinos en el menú del mosaico y debajo de la ficha. Un toque solo abre la ficha.
struct JourneyLinks: View {
    let anchor: String
    var menu = false
    var open: ((TitleRoute) -> Void)? = nil
    @Environment(AppEnvironment.self) private var appEnv: AppEnvironment?
    private var app: AppEnvironment { appEnv ?? .shared }
    @Environment(\.titleName) private var titleName

    @ViewBuilder private func destinations(_ j: Motor.Journey, choices: [Motor.Choice]) -> some View {
        ForEach(choices, id: \.imdb) { choice in
            if let target = j.titles[choice.imdb], let tag = choice.topic {
                let name = titleName(target.title, id: target.imdb, kind: target.kind)
                let reason = JourneyBand.reason(tag, in: j, language: app.language)
                if let open {
                    Button { open(target.route) } label: { Text(verbatim: name); reason }
                } else {
                    TitleNavigationLink(route: target.route) {
                        HStack(spacing: DS.Space.s4) {
                            PosterView(url: target.poster, title: name).frame(width: DS.ExploreCover.height)
                                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: DS.Space.s1) {
                                reason.recipe(.data, color: DS.accent)
                                Text(verbatim: name).recipe(.cardTitle)
                            }
                            Spacer()
                            Image(systemName: "chevron.forward").foregroundStyle(DS.textMuted)
                        }
                        .multilineTextAlignment(.leading)
                        .contentShape(Rectangle())
                    }.buttonStyle(DSPressStyle())
                }
            }
        }
    }

    var body: some View {
        let session = app.paraTi.model.exploration
        if let j = session.journey, j.topics[anchor] != nil {
            let choices = j.branches(from: anchor)
            if !choices.isEmpty {
                if menu { destinations(j, choices: choices) }
                else {
                    VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                        DSSectionHead(title: Text("Seguir una pista"))
                        destinations(j, choices: choices)
                    }
                }
            }
        }
    }
}

/// Motivos revisados. Sin una línea editorial se conservan el tema y los datos del título.
private enum JourneyReason {
    static func text(_ s: Suggestion, language: String) -> String? {
        guard let line = notes[s.motorID] else { return nil }
        return Strings.tr(line, language: language)
    }

    private static let notes = [
        "tt2543164": "Una lingüista intenta descifrar el idioma de los visitantes.",
        "tt0118884": "Una astrónoma busca pruebas de vida entre el ruido de las estrellas.",
        "tt6803046": "Una operadora y un locutor siguen una frecuencia extraña durante una noche.",
        "tt5753856": "Una desaparición conecta a varias generaciones del mismo pueblo.",
        "tt0112471": "Dos desconocidos tienen hasta el amanecer para recorrer Viena.",
        "tt0816692": "Para un padre que viaja al espacio, cada hora lejos de casa tiene un precio.",
        "tt1392190": "Una fuga por el desierto contada casi por completo en movimiento.",
        "tt0120382": "Un hombre empieza a desconfiar de la perfección de su pueblo.",
        "tt9484998": "Dos invitados a una boda se quedan atrapados en el mismo día.",
        "tt0107048": "Un meteorólogo revive el mismo día en un pueblo que quiere dejar atrás.",
        "tt1631867": "Cada vez que la batalla comienza otra vez, un soldado aprende algo nuevo.",
        "tt0335266": "Dos viajeros encuentran compañía en un hotel de Tokio.",
        "tt0046250": "Una princesa se escapa de su agenda oficial durante un día en Roma.",
        "tt14452776": "Un chef vuelve a Chicago para hacerse cargo del negocio familiar.",
        "tt11280740": "Los empleados de una oficina dejan sus recuerdos personales en el ascensor.",
        "tt0068646": "Una familia se enfrenta al costo de heredar el poder."
    ]
}

/// La obra enfocada puede llegar de Trakt sin rótulo local. Consultar solo esa ficha, nunca las miniaturas.
struct SceneMark: View {
    let item: Suggestion
    let name: String
    @Environment(\.titleName) private var titleName
    @Environment(AppEnvironment.self) private var env
    @State private var graphic: UIImage?
    @State private var brighten = false
    @State private var showPoster = false

    private var asset: String? {
        guard item.imdb == "tt0816692", Artwork.sameLetters(name, "Interestelar") else { return nil }
        return "interestelar"
    }

    var body: some View {
        Group {
            if let asset {
                Image(decorative: "Discovery/" + asset).resizable().scaledToFit()
            } else if let graphic {
                Image(uiImage: graphic).resizable().scaledToFit().brightness(brighten ? 1 : 0)
            } else if showPoster {
                PosterView(url: item.poster, title: name, whole: true, decorative: true)
                    .frame(width: DS.Poster.nowPlayingWidth).accessibilityHidden(true)
            } else { Color.clear }
        }
        .shadow(DS.Elevation.medium)
        .accessibilityLabel(Text(verbatim: name))
        .task(id: item.logo) {
            guard asset == nil else { return }
            showPoster = false
            let supplied = titleName.logo(item.logo, for: item.title, id: item.imdb, kind: item.kind)
            if await render(supplied) { return }
            if env.services.tmdb.configured, item.imdb.hasPrefix("tt"), !Task.isCancelled {
                do {
                    if let details = try await env.services.tmdb.find(imdb: item.imdb, kind: item.kind),
                       details.imdb == item.imdb, !Task.isCancelled {
                        let local = titleName.logo(details.localLogo, for: details.title, id: item.imdb, kind: item.kind)
                        if local != supplied, await render(local) { return }
                    }
                } catch { if !Task.isCancelled { Log.swallowed(error, where: "SceneMark") } }
            }
            // Solo en una escena sin nombre impreso: el arte original antes que repetir el título en letra.
            let original = Artwork.logoURL(metaID: item.imdb)
            if original != supplied, await render(original) { return }
            if !Task.isCancelled { showPoster = true }
        }
    }

    private func render(_ address: String?) async -> Bool {
        guard !Task.isCancelled, let address, let url = URL(string: address) else { return false }
        let image: UIImage?
        if let cached = LogoTrim.cached(url) { image = cached } else { image = await LogoTrim.load(url) }
        guard let image, !Task.isCancelled else { return false }
        let dark = await LogoTone.isDark(url)
        guard !Task.isCancelled else { return false }
        brighten = dark
        graphic = image
        return true
    }
}
