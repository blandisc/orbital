import SwiftUI
import OrbitalCore
import OrbitalModels

/// Canales (Inicio, docs/producto/inicio-benchmark/): tus series siempre al aire, como la tele. Cada canal enseña la imagen
/// y el nombre del capítulo que está pasando (no el arte de la serie), con su barra que avanza sola; cuando termina, entra
/// otro al azar. Tocas uno y entras justo donde va. «Añadir canal», al final de la fila, abre la hoja para elegir tus canales (los tuyos, unas sugeridas
/// y un buscador). Solo series: con «Películas» en la barra, no se pinta.
struct HomeChannels: View {
    let model: ChannelsModel
    /// I9 · «Un Simpson al azar» (la dona), junto a «Elegir canales»: también es tele que siempre está al aire.
    var simpsons: (() -> Void)?
    var simpsonsZoom: Namespace.ID?
    @Environment(AppEnvironment.self) private var env
    @Environment(\.titleName) private var titleName
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var choosing = false
    /// Si la fila se ve en Inicio: abajo de la portada no se ve al abrir, y el acercamiento de cada tarjeta gastaba ~18 % de
    /// CPU sin que nadie lo viera (auditoría del 31 oct 2026, R3).
    @State private var onScreen = false
    /// El ancho de cada canal (en la Mac crece con el renglón: `DS.HomeChannels.width(count:)`).
    private var cardWidth: CGFloat { DS.Fold.cardWidth(perHalf: 2) ?? DS.HomeChannels.width(count: model.channels.count) }   // el Duo abierto: dos por mitad

    var body: some View {
        let _ = model.track()
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            HStack(alignment: .sectionTitle) {
                DSSectionHead(title: Text("Canales"), eyebrow: Text("Siempre hay un episodio al aire"))
                Spacer(minLength: DS.Space.s2)
                if let simpsons, let simpsonsZoom {
                    DSIconButton(asset: "Glyphs/donut", label: "Un Simpson al azar", size: .selector, action: simpsons)
                        .help(Text("Un Simpson al azar"))   // con el puntero, dice qué hace
                        .matchedTransitionSource(id: "simpsons", in: simpsonsZoom)   // la tele sale de la dona
                        .alignmentGuide(.sectionTitle) { $0[VerticalAlignment.center] }
                        .accessibilityIdentifier("home-random-simpsons")
                }
                // Sin «+» aquí: «Añadir canal» al final de la fila ya lo hace (Fernando, 22 nov 2026: «tienes dos botones»).
            }
            .padding(.horizontal, DS.Space.gutter)
            // Cada medio minuto se vuelve a calcular qué va al aire y cuánto lleva (es una cuenta: no pide nada a la red).
            TimelineView(.periodic(from: .now, by: DS.HomeChannels.tick)) { context in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: DS.Space.s2) {
                        // En el Duo abierto, dos por mitad y el pliegue entre tarjeta y tarjeta (`DS.Fold.pause`).
                        let airing = model.channels.compactMap { channel in channel.onAir(at: context.date).map { (channel, $0) } }
                        ForEach(Array(airing.enumerated()), id: \.element.0.id) { i, pair in
                            card(pair.0, pair.1).padding(.trailing, DS.Fold.pause(after: i, perHalf: 2))
                        }
                        addCard
                    }
                    .scrollTargetLayout()
                }
                .rowEdge(.bleeds)   // lo que crece al picarlo (o al dejarlo apretado) no se corta en la orilla del listón
                .contentMargins(.horizontal, DS.Space.gutter, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .pagingArrows()   // C4: ‹ › con el puntero
            }
        }
        .onScrollVisibilityChange(threshold: DS.HomeChannels.visibleShare) { onScreen = $0 }
        .task { await model.load() }
        // Las imágenes de lo que va al aire en todos los canales, de antemano: los de la derecha ya no llegan vacíos al
        // deslizar (la tira es perezosa y cada tarjeta pedía su imagen hasta que aparecía).
        .task(id: model.channels.map(\.id)) {
            let now = Date()
            ImagePipeline.shared.prefetchPosters(model.channels.compactMap { channel in
                channel.onAir(at: now).map { $0.episode.still.isEmpty ? channel.background : $0.episode.still }
            })
        }
        .appSheet(isPresented: $choosing, onDismiss: { Task { await model.load() } }) { ChannelsSheet(model: model) }
    }

    /// El nombre de la serie en el idioma de la app («The Simpsons» en inglés); los que vienen de la búsqueda, tal cual.
    /// El nombre del canal por la misma puerta que el resto de la app («La Oficina», no «The Office»; revisión 2).
    private func name(_ pick: ChannelsModel.Pick) -> String {
        titleName(Strings.tr(pick.title, language: env.services.appSettings.uiLanguage), id: pick.id, kind: "series")
    }

    private func label(_ episode: ChannelSchedule.Episode) -> String {
        Strings.episode(season: episode.season, episode: episode.episode, language: env.services.appSettings.uiLanguage)
    }

    private func card(_ channel: ChannelsModel.Channel, _ air: ChannelSchedule.OnAir) -> some View {
        let still = air.episode.still.isEmpty ? channel.background : air.episode.still
        return Button {
            // Lo que va al aire en este momento (no en el último tic, que puede ser de hace medio minuto).
            guard let now = channel.onAir(at: Date()) else { return }
            Task {
                await env.play(kind: "series", metaID: channel.id, videoID: now.episode.videoID, title: name(channel.pick),
                               originalTitle: channel.originalTitle, episodeLabel: label(now.episode), poster: channel.pick.poster, at: now.elapsed,
                               offTheRecord: true)   // V2: no desordena tu serie; a medias, se retoma
            }
        } label: {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                ZStack(alignment: .bottomLeading) {
                    PosterView(url: still, title: name(channel.pick), aspect: DS.Poster.stillAspect, fallback: channel.background)
                        // La imagen sale de golpe en cuanto llega: sin esto heredaba la animación de 14 s del acercamiento y
                        // aparecía despacio, fundiéndose desde adentro (31 oct 2026).
                        .transaction { $0.animation = nil }
                        // El «cachito»: la imagen del capítulo se acerca despacio, como si estuviera pasando.
                        .modifier(ChannelDrift(running: !reduceMotion && onScreen && scenePhase == .active))
                    ArtVeil(at: DS.HomeChannels.veilStart)
                    // Sobre la imagen, solo el nombre del capítulo; la serie y el dato van abajo, como en Seguir viendo
                    // (Fernando, 2 nov 2026, D6: antes era al revés).
                    if !air.episode.name.isEmpty {
                        // R4: si el nombre se quedó en otro idioma (no hay traducción), lo dice, discreto.
                        VStack(alignment: .leading, spacing: 0) {
                            if let code = air.episode.nameLanguage { DSLanguageMark(code: code, uiLanguage: env.services.appSettings.uiLanguage) }
                            Text(verbatim: air.episode.name).recipe(.cardTitle).lineLimit(1)
                        }
                        .onArt()
                        .padding(.horizontal, DS.Space.s2).padding(.bottom, DS.Space.s4)
                    }
                    DSProgress(fraction: air.progress).padding(.horizontal, DS.Space.s2).padding(.bottom, DS.Space.s2)
                }
                .overlay(alignment: .topLeading) {
                    TitleLogo(url: DisplayTitle.logoFits(source: channel.pick.title, shown: name(channel.pick)) ? channel.logo : nil, title: name(channel.pick))   // PU2-A
                        .frame(maxWidth: DS.HomeChannels.logoWidth, maxHeight: DS.HomeChannels.logoHeight, alignment: .topLeading)
                        .padding(DS.Space.s2).onArt()
                }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous))
                // La serie arriba y el capítulo con lo que queda abajo, igual que una tarjeta de Seguir viendo (`StillCard`).
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    Text(verbatim: name(channel.pick)).recipe(.cardTitle).lineLimit(1)
                    DataLine(parts: progressFact(season: air.episode.season, episode: air.episode.episode, leftMinutes: air.minutesLeft,
                                                 language: env.language).components(separatedBy: " · "))
                }
            }
            .frame(width: cardWidth)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Entra justo donde va"))
    }

    private var addCard: some View {
        // Sin la caja gris (Fernando, 17 nov 2026: «quítale la cajita esta gris de atrás»): un círculo con el + en turquesa y su
        // nombre debajo, al centro del alto de los canales.
        Button { choosing = true } label: {
            DSAddTile(label: "Añadir canal")
                .frame(width: DS.HomeChannels.addWidth, height: cardWidth / DS.Poster.stillAspect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home-channels-add")
    }
}

/// Elegir tus canales: los tuyos (tocar uno lo quita), unas sugeridas y un buscador para añadir cualquier serie.
struct ChannelsSheet: View {
    @Environment(\.titleName) var titleName
    let model: ChannelsModel
    @State private var query = ""
    /// La búsqueda va en camino (no se dice «No encontré…» antes de tiempo).
    @State private var searching = false
    /// Tus canales como estaban al abrir: el que quitas se queda en su lugar con «+» hasta que cierres, para volver a ponerlo
    /// (antes desaparecía y, si no era de los sugeridos, solo regresaba buscándolo; revisión del 28 nov 2026).
    @State private var opened: [ChannelsModel.Pick]?
    @Environment(\.dismiss) private var dismiss
    @Environment(AppEnvironment.self) private var env

    /// El nombre del canal por la misma puerta que el resto de la app («La Oficina», no «The Office»; revisión 2).
    private func name(_ pick: ChannelsModel.Pick) -> String {
        titleName(Strings.tr(pick.title, language: env.services.appSettings.uiLanguage), id: pick.id, kind: "series")
    }

    var body: some View {
        let _ = model.track()
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Layout.betweenSections) {
                    if query.trimmingCharacters(in: .whitespaces).count >= ChannelsModel.minQuery {
                        results
                    } else {
                        // La nota va pegada a los pósters de arriba (antes tenía el aire de una sección y quedaba suelta).
                        section(Text("Tus canales"), yours, note: suggested.isEmpty)
                        if !suggested.isEmpty { section(Text("Te sugerimos"), suggested, note: true) }
                        if env.services.settingsEntries.simpsons { simpsonsSeasons }
                    }
                }
                .padding(DS.Space.gutter)
            }
            .dsInlineTitle("Tus canales")
            .onAppear { if opened == nil { opened = model.picks } }
            .scrollEdgeEffectStyle(.hard, for: .top)   // el buscador flota: lo de debajo se tapa, no se ve a través
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Busca una serie para añadirla"))
            .task(id: query) {
                searching = true
                // Cada tecla cancela la espera anterior: solo se busca cuando dejas de escribir. Una búsqueda cancelada no apaga
                // la ruedita de la nueva (antes salía «No encontré» con el texto nuevo antes de buscarlo).
                guard (try? await Task.sleep(for: DS.HomeChannels.searchDelay)) != nil else { return }
                await model.search(query)
                if !Task.isCancelled { searching = false }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    /// De qué temporadas sale la dona (antes en Ajustes; revisión del 11 nov: vive con la dona, junto a los canales).
    private var simpsonsSeasons: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            DSSectionHead(title: Text("Un Simpson al azar"), level: .section)
            NavigationLink { SimpsonsSeasonsPage() } label: {
                HStack(spacing: DS.Space.s2) {
                    SettingsRow(title: "Temporadas", symbol: DS.Symbol.simpsonsDonut, tint: DS.ListTint.bookmark,
                                value: SimpsonsSeasonsSection.summary(env.services.appSettings.simpsonsSeasons), custom: true)
                    Image(systemName: "chevron.right").font(DS.TextRecipe.footnote.font).foregroundStyle(DS.textFaint)
                }
                .padding(DS.Space.s2)
                .dsCard()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("channels-simpsons-seasons")
        }
    }

    /// Los de al abrir (prendidos o ya quitados) y luego los que agregaste.
    private var yours: [ChannelsModel.Pick] {
        guard let opened else { return model.picks }
        return opened + model.picks.filter { pick in !opened.contains { $0.id == pick.id } }
    }

    /// Las sugerencias sin las que ya salen arriba (un sugerido que quitaste se queda arriba con «+», no sale dos veces).
    private var suggested: [ChannelsModel.Pick] { model.suggestions.filter { s in !yours.contains { $0.id == s.id } } }

    private func section(_ title: Text, _ picks: [ChannelsModel.Pick], note: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            DSSectionHead(title: title, level: .section)
            LazyVGrid(columns: DS.Fold.grid(DS.HomeChannels.gridColumns, spacing: DS.Space.s2, alignment: nil), spacing: DS.Space.s2) {
                ForEach(picks) { pick in
                    // Se carga al momento: si no puede ser canal (sin estrenar, sin red), lo dice aquí mismo.
                    Button { model.toggle(pick); Task { await model.load() } } label: {
                        PosterView(url: pick.poster, title: titleName(pick.title, id: pick.id, kind: "series"))
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: model.isChannel(pick.id) ? "checkmark.circle.fill" : "plus.circle.fill")
                                    .font(DS.TextRecipe.cardTitle.font).symbolRenderingMode(.palette)
                                    .foregroundStyle(DS.onPrimary, DS.primary)
                                    .padding(DS.Space.s1)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: name(pick)))
                    .accessibilityValue(model.isChannel(pick.id) ? Text("Es canal") : Text("No es canal"))
                    .accessibilityIdentifier("channel-pick-\(pick.id)")
                }
            }
            ForEach(picks.filter { model.isChannel($0.id) && model.missing[$0.id] != nil }) { pick in
                switch model.missing[pick.id] {
                case .notAired: Text("«\(name(pick))» aún no tiene episodios: su canal sale cuando estrene.").recipe(.footnote, color: DS.textMuted)
                default: Text("Sin conexión: el canal de «\(name(pick))» sale cuando vuelva la red.").recipe(.footnote, color: DS.textMuted)
                }
            }
            if note {
                Text("Cada canal pasa episodios al azar de esa serie, todo el día. Toca uno y entras justo donde va.")
                    .recipe(.footnote, color: DS.textMuted)
            }
        }
    }

    @ViewBuilder private var results: some View {
        if searching && model.results.isEmpty {
            DSLoadingState()
        } else if model.searchFailed {
            Text("No pude buscar: revisa tu conexión.").recipe(.footnote, color: DS.textMuted)
        } else if model.results.isEmpty {
            Text("No encontré «\(query)». Prueba con otro nombre.").recipe(.footnote, color: DS.textMuted)
        } else {
            VStack(spacing: DS.Space.s2) {
                ForEach(model.results) { pick in
                    let on = model.isChannel(pick.id)
                    // Todo el renglón es el botón; a la derecha, un ícono (no una pastilla de texto): + para añadir, ✓ si ya es canal.
                    Button { model.toggle(pick) } label: {
                        HStack(spacing: DS.Space.s2) {
                            PosterView(url: pick.poster, title: titleName(pick.title, id: pick.id, kind: "series")).frame(width: DS.HomeChannels.resultPoster)
                            Text(verbatim: name(pick)).recipe(.cardTitle).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer(minLength: DS.Space.s2)
                            Image(systemName: on ? "checkmark.circle.fill" : "plus.circle")
                                .font(DS.TextRecipe.section.font)
                                .foregroundStyle(on ? DS.success : DS.text)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(on ? Text("Quitar \(name(pick)) de tus canales") : Text("Añadir \(name(pick)) a tus canales"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("channel-\(pick.id)")
                }
            }
        }
    }
}

/// El acercamiento lento de la imagen del capítulo: de 1 a `driftScale` y de regreso, con entrada y salida suaves, en vueltas
/// de `drift` segundos. Lo pinta un reloj a 30 cuadros (antes un `phaseAnimator`, que va a 120 en ProMotion: el paso es de
/// décimas de punto y no se nota) y solo mientras la tarjeta se ve; quieta, vuelve a su tamaño.
private struct ChannelDrift: ViewModifier {
    let running: Bool
    @State private var visible = false
    @State private var start = Date()
    @TabHidden private var tabHidden   // Inicio escondido en la baraja de la Mac: quieto

    func body(content: Content) -> some View {
        #if DEBUG
        let on = running && visible && !tabHidden && ThisDevice.ambientMotion && !MacSelfCheck.off.contains("drift")
        #else
        let on = running && visible && !tabHidden && ThisDevice.ambientMotion
        #endif
        TimelineView(.animation(minimumInterval: DS.HomeChannels.driftFrame, paused: !on)) { context in
            content.scaleEffect(on ? Self.scale(after: context.date.timeIntervalSince(start)) : 1)
        }
        .onScrollVisibilityChange(threshold: DS.HomeChannels.visibleShare) { visible = $0 }
        .onChange(of: on) { _, now in if now { start = Date() } }
    }

    /// Ida y vuelta: sube en `drift` segundos y baja en otros tantos (como un `easeInOut` que se repite).
    static func scale(after elapsed: TimeInterval) -> CGFloat {
        let lap = DS.HomeChannels.drift
        let t = elapsed.truncatingRemainder(dividingBy: lap * 2) / lap
        let p = t <= 1 ? t : 2 - t
        return 1 + (DS.HomeChannels.driftScale - 1) * CGFloat(0.5 - 0.5 * cos(.pi * p))
    }
}
