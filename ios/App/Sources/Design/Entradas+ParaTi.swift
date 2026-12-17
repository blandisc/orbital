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
    var detail: Text? = nil
    @State private var localIndex = 0
    private var index: Int {
        get { selection?.wrappedValue ?? localIndex }
        nonmutating set { if let selection { selection.wrappedValue = newValue } else { localIndex = newValue } }
    }
    @Environment(\.titleName) private var titleName
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var type
    @AccessibilityFocusState(for: .voiceOver) private var heroFocused: Bool

    var body: some View {
        let shown = Array(items.prefix(DS.Entrada.bandCount))
        if let current = shown.indices.contains(index) ? shown[index] : shown.first {
            VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
                DSSectionHead(title: title, eyebrow: eyebrow)
                if shown.count == 1 {
                    hero(current)
                    heroDetail
                } else if selection != nil {
                    VStack(alignment: .leading, spacing: DS.Layout.insideHeading) {
                        swipeableHero(current, count: shown.count)
                        heroDetail
                    }
                    alternatives(shown)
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

    @ViewBuilder private var heroDetail: some View {
        if let detail { detail.recipe(.data, color: DS.onArtSecondary) }
    }

    private func alternatives(_ shown: [Suggestion]) -> some View {
        let others = Array(shown.enumerated()).filter { $0.offset != index }
        return VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            Text("Otras sugerencias").recipe(.cardTitle).accessibilityAddTraits(.isHeader)
            let approach = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Space.s2))
                : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Space.s2))
            approach { alternativeButtons(others) }
        }
    }

    private func alternativeButtons(_ choices: [(offset: Int, element: Suggestion)]) -> some View {
        ForEach(choices, id: \.element.id) { option in
            let item = option.element
            let name = titleName(item.title, id: item.imdb, kind: item.kind)
            Button {
                index = option.offset
                Task { @MainActor in
                    await Task.yield()
                    heroFocused = true
                }
            } label: {
                Group {
                    if type.isAccessibilitySize {
                        HStack(spacing: DS.Space.s2) {
                            alternativeArt(item, name: name).frame(width: DS.Size.touchTarget * 2)
                            Text(verbatim: name).recipe(.footnote).multilineTextAlignment(.leading)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: DS.Layout.insideHeading) {
                            alternativeArt(item, name: name)
                            Text(verbatim: name).recipe(.footnote).lineLimit(2, reservesSpace: true)
                                .multilineTextAlignment(.leading)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DSPressStyle(media: true))
            .accessibilityIdentifier("band-thumb-\(option.offset)")
        }
    }

    private func alternativeArt(_ item: Suggestion, name: String) -> some View {
        PosterView(url: item.wide, title: name, aspect: DS.Poster.stillAspect, fallback: item.poster)
            .accessibilityHidden(true)
    }

    /// Deslizar el arte grande pasa entre las sugerencias (lo natural en el iPhone).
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
        .accessibilityFocused($heroFocused)
    }
}
