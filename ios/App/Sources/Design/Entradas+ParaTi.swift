import SwiftUI
import OrbitalCore

// Entradas de Para ti (EN1 y EN8, plan del motor de recomendación, 3 dic 2026). Las reglas comunes, en `Entradas.swift`.

/// EN1: póster grande. «Nuevo» con el listón de la esquina (NV-A, Fernando, 3 dic 2026: el de siempre, igual que la TV).
struct EntradaPoster: View {
    let title: String
    let poster: String?
    var isNew = false
    var width: CGFloat = DS.Entrada.posterLarge

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            PosterView(url: poster, title: title).accessibilityHidden(true)
                .overlay(alignment: .topLeading) { if isNew { DSCornerRibbon(text: "Nuevo") } }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                .entradaEdge()
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(verbatim: title).recipe(.label).lineLimit(1)
            }
        }
        .frame(width: width)
        .accessibilityElement(children: .combine)
    }
}

/// EN8 en el Móvil (BM-1): la película enfocada grande arriba en 16:9 con su logo (tocarla abre su ficha); abajo, los seis
/// pósters chicos para pasar con el pulgar. El fondo es esa película borrosa y oscura (sin color agregado). Una por pantalla.
struct AtmosphereBand: View {
    let items: [Suggestion]
    let eyebrow: Text
    let title: Text
    var selection: Binding<Int>? = nil
    @State private var localIndex = 0
    private var index: Int {
        get { selection?.wrappedValue ?? localIndex }
        nonmutating set { if let selection { selection.wrappedValue = newValue } else { localIndex = newValue } }
    }
    @Environment(\.titleName) private var titleName
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let shown = Array(items.prefix(DS.Entrada.bandCount))
        if let current = shown.indices.contains(index) ? shown[index] : shown.first {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                DSSectionHead(title: title, eyebrow: eyebrow)
                if shown.count == 1 {
                    hero(current)
                } else if sizeClass == .regular {
                    HStack(alignment: .top, spacing: DS.Space.s4) {
                        swipeableHero(current, count: shown.count)
                        // Un ancho fijo (no medido contra el contenedor: dentro de la lista perezosa eso se volvía a acomodar sin
                        // parar y colgaba la app).
                        let side = (WindowMetrics.column.width - 2 * DS.Space.gutter) * DS.Entrada.bandSideShare
                        let columns = CGFloat(DS.Entrada.bandSideColumns)
                        Grid(horizontalSpacing: DS.Space.s2, verticalSpacing: DS.Space.s4) {
                            ForEach(Array(stride(from: 0, to: shown.count, by: DS.Entrada.bandSideColumns)), id: \.self) { start in
                                GridRow { thumbs(shown, from: start, count: DS.Entrada.bandSideColumns) }
                            }
                        }
                        .frame(width: (side + DS.Space.s2) * min(columns, CGFloat(shown.count)) / columns - DS.Space.s2)
                        .frame(width: side)
                    }
                } else {
                    swipeableHero(current, count: shown.count)
                    // Seis portadas llenan el ancho. Con dos o tres, conservar una escala de miniatura.
                    HStack(spacing: DS.Space.s2) { thumbs(shown, from: 0, count: shown.count) }
                        .frame(maxWidth: CGFloat(shown.count) * DS.Entrada.bandThumbCap + CGFloat(shown.count - 1) * DS.Space.s2)
                        .frame(maxWidth: .infinity)
                        .padding(.top, DS.Entrada.bandLift)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Space.gutter)
            .padding(.vertical, selection == nil ? DS.Entrada.bandFadeRoom : DS.Space.s2)   // FR-A: el aire donde se desvanece, sin tapar el contenido
            .onArt()   // la banda siempre es oscura: letras claras también con la app en claro
            .background {
                // La atmósfera: la misma película, borrosa y oscura. El velo es suave y lo pone la pieza del velo.
                ZStack {
                    PosterView(url: current.wide, title: "", aspect: nil, decorative: true).blur(radius: DS.Entrada.bandBlur)
                    ArtVeil(kind: .full, strength: .deep)
                }
                .clipped()
                // FR-A (Fernando, 3 dic 2026): la orilla de arriba y la de abajo se desvanecen en la página, como bajar a una
                // sala de cine; antes era un bloque de orillas duras que partía la página en dos.
                .verticalFade(DS.Entrada.bandFade)
                .accessibilityHidden(true)
            }
            .animation(DS.Motion.spring(reduceMotion), value: index)
            .dsFeedback(.selection, trigger: index)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("atmosphere-band")
        }
    }

    /// Deslizar el arte grande pasa entre las seis (lo natural en el iPhone).
    private func swipeableHero(_ current: Suggestion, count: Int) -> some View {
        hero(current)
            .simultaneousGesture(DragGesture(minimumDistance: DS.Space.s6).onEnded { g in
                guard abs(g.translation.width) > abs(g.translation.height) else { return }
                index = g.translation.width < 0 ? min(count - 1, index + 1) : max(0, index - 1)
            })
    }

    private func thumbs(_ shown: [Suggestion], from start: Int, count: Int) -> some View {
        ForEach(Array(shown.enumerated()).dropFirst(start).prefix(count), id: \.element.id) { i, s in
            Button { index = i } label: {
                // EN-1A (7 dic 2026, como la TV): la elegida sube con sombra y las demás bajan; sin aro.
                PosterView(url: s.poster, title: titleName(s.title, id: s.imdb, kind: s.kind)).accessibilityHidden(true)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                    .entradaEdge(radius: DS.Radius.card)
                    .opacity(i == index ? 1 : DS.Entrada.bandDim)
                    .shadow(DS.Elevation.medium.color(i == index ? DS.scrim : .clear))
                    .offset(y: i == index ? -DS.Entrada.bandLift : 0)
            }
            .buttonStyle(DSPressStyle(media: true))
            .accessibilityLabel(Text(verbatim: titleName(s.title, id: s.imdb, kind: s.kind)))
            .accessibilityIdentifier("band-thumb-\(i)")
            .accessibilityAddTraits(i == index ? .isSelected : [])
        }
    }

    private var sceneAspect: CGFloat {
        guard selection != nil, sizeClass != .regular else { return DS.Poster.stillAspect }
        let space = WindowMetrics.column
        let available = (space.width - 2 * DS.Space.gutter) / max(1, space.height * DS.Entrada.bandHeightShare)
        return min(DS.Entrada.bandShortAspect, max(DS.Poster.stillAspect, available))
    }

    private func hero(_ s: Suggestion) -> some View {
        let name = titleName(s.title, id: s.imdb, kind: s.kind)
        // Solo el arte, grande y a todo lo ancho (Fernando, 4 dic 2026: sin «Ver ahora» y sin el marco doble; tocarlo abre su
        // ficha, donde está «Ver»).
        return TitleNavigationLink(route: s.route) {
            ZStack(alignment: .bottomLeading) {
                // A sangre y al tamaño del arte ancho (Fer, 15 dic 2026: se veía borroso y descuadrado). Antes se bajaba al
                // tamaño de un póster chico (200 pt, para un arte de ~370) y llevaba su propio marco redondo y su orilla dentro
                // del marco de la banda: dos esquinas que no coincidían.
                PosterView(url: s.wide, title: name, aspect: sceneAspect, bleed: true, maxPoints: DS.Image.bleed, fallback: s.poster, previewFallback: true)
                    .accessibilityHidden(true)
                ArtVeil(kind: .bottom, at: 0.5, strength: .soft)
                // Solo el logo, grande y centrado abajo (Fernando, 7 dic 2026: sin año ni duración; antes iba chico a la izquierda
                // con «2021 · 23 min»). Mide una parte del arte, así crece con él en el Duo abierto y el iPad.
                GeometryReader { geo in
                    SceneMark(item: s, name: name).id(s.imdb + name)
                        .frame(maxWidth: geo.size.width * DS.Entrada.bandLogoWidthShare,
                               maxHeight: geo.size.height * DS.Entrada.bandLogoHeightShare, alignment: .bottom)
                        .onArt()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                .onArt()   // sin logo, el nombre va claro sobre el arte
                .padding(DS.Space.s4)
            }
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sheet, style: .continuous))
            .entradaEdge(radius: DS.Radius.sheet)
            .id(s.id)
            .transition(.opacity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityIdentifier("band-hero")
    }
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
