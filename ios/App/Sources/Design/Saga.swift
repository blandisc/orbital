import SwiftUI
import OrbitalCore
import OrbitalModels

/// SG-A «Para terminar» (Fernando, 7 dic 2026, la «Saga A» de la TV): la saga es una fila como cualquiera, sin caja ni marco.
/// Arriba, la frase en turquesa como porqué («Solo te falta una») y el nombre de la saga, con un ▶ redondo que pone la que
/// sigue. Los pósters van limpios (nada encima); las vistas se apagan con su propio color (`DS.Entrada.artDim`, no gris) y la
/// que sigue no lleva filo. Debajo de cada uno, solo su nombre propio sin año (`Saga.partName`), y entre póster y nombre su paso
/// de la línea (`SagaStep`). Con 2 o 3 partes llenan el ancho; con 4 o más se desliza y abre con la que sigue a la vista. En el Duo
/// abierto caben todas, y arriba va el arte de la que sigue con «Ver la que sigue» (ahí el ▶ del título sobra).
struct SagaRow: View {
    let saga: Saga
    var open: (SagaPart) -> Void
    var play: (SagaPart) -> Void
    var markWatched: (SagaPart) -> Void = { _ in }
    var dismiss: () -> Void = {}
    /// El Duo abierto: todas sin deslizar y el arte de la que sigue arriba.
    var wide = false
    @Environment(\.titleName) private var titleName

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Layout.titleToContent) {
            HStack(alignment: .bottom, spacing: DS.Space.s4) {
                DSSectionHead(title: Text(verbatim: Saga.cleanName(saga.name)), eyebrow: Self.phrase(saga))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !wide { playButton }
            }
            .padding(.horizontal, DS.Space.gutter)
            if wide { SagaNextHero(part: saga.next, name: name(saga.next), play: { play(saga.next) }).padding(.horizontal, DS.Space.gutter) }
            posters
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-saga")
    }

    private var playButton: some View {
        Button { play(saga.next) } label: {
            Image(systemName: "play.fill").font(DS.TextRecipe.labelLarge.font)
                .foregroundStyle(DS.onSolidPrimary)
                .frame(width: DS.Size.touchTarget, height: DS.Size.touchTarget)
                .background(Circle().fill(DS.solidPrimary))
        }
        .buttonStyle(DSPressStyle())
        .accessibilityLabel(Text("Ver la que sigue: \(name(saga.next))"))
        .accessibilityIdentifier("saga-play")
    }

    @ViewBuilder private var posters: some View {
        let parts = saga.parts
        if wide || parts.count <= DS.Entrada.sagaFillMax {
            // Llenan el ancho, cada una hasta `sagaPart` (con dos, a media pantalla la saga quedaba más alta que la pantalla).
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                HStack(alignment: .top, spacing: DS.Space.s2) {
                    ForEach(parts) { part($0).frame(maxWidth: wide ? .infinity : DS.Entrada.sagaPart) }
                }
            }
            .padding(.horizontal, DS.Space.gutter)
        } else {
            ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    HStack(alignment: .top, spacing: DS.Space.s2) {
                        ForEach(parts) { part($0).frame(width: DS.Entrada.sagaPartScroll).id($0.id) }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, DS.Space.gutter)
            }
            .pagingArrows()
            .rowEdge(.bleeds)
            .onAppear { proxy.scrollTo(scrollStart, anchor: .leading) }
            }
        }
    }

    /// Abre con la que sigue a la vista: la de antes asoma a la izquierda (se entiende que hay más).
    private var scrollStart: String {
        guard let i = saga.parts.firstIndex(where: { $0.id == saga.next.id }) else { return saga.next.id }
        return saga.parts[max(0, i - 1)].id
    }

    private func part(_ p: SagaPart) -> some View {
        Button { open(p) } label: {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                PosterView(url: String(format: ForYou.metahubPoster, p.imdb), title: name(p)).accessibilityHidden(true)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
                    .entradaEdge(radius: DS.Radius.card)
                    .opacity(p.watched ? DS.Entrada.artDim : 1)   // apagada con su propio color, no gris
                // El paso vive en la columna de su póster: cae centrado bajo él en cualquier ancho y con cualquier número de partes.
                SagaStep(parts: saga.parts, index: saga.parts.firstIndex(where: { $0.id == p.id }) ?? 0, next: saga.next)
                Text(verbatim: Saga.partName(name(p), saga: saga.name))
                    .recipe(.caption, color: p.watched ? DS.textMuted : DS.text)
                    // RF-1 (11 dic 2026): con un renglón «Beetlejuice, el Sup…» se cortaba; dos renglones reservados para que
                    // los nombres de una saga queden a la misma altura.
                    .lineLimit(2, reservesSpace: true)
            }
        }
        .buttonStyle(DSPressStyle())
        .contextMenu {
            Button("Ver la que sigue", systemImage: "play.fill") { play(saga.next) }
            Button("Abrir ficha", systemImage: "info.circle") { open(p) }
            if !p.watched { Button("Marcar como vista", systemImage: "checkmark.circle") { markWatched(p) } }
            Button("Ya no me interesa la saga", systemImage: "hand.thumbsdown", role: .destructive) { dismiss() }
        }
        .accessibilityLabel(p.watched ? Text("\(name(p)), vista") : p.id == saga.next.id ? Text("\(name(p)), la que sigue") : Text(verbatim: name(p)))
        .accessibilityIdentifier(p.id == saga.next.id ? "saga-next" : "saga-part")
    }

    static func phrase(_ saga: Saga) -> Text {
        switch saga.phrase {
        case .stoppedAtFirst: Text("Te quedaste en la primera")
        case .oneLeft: Text("Solo te falta una")
        case .left(let n): Text("Te faltan \(n)")
        }
    }

    private func name(_ p: SagaPart) -> String { titleName(p.title, id: p.imdb, kind: "movie") }
}

/// Un paso de la línea bajo la saga: ✓ turquesa relleno = vista, ▶ en anillo turquesa = la que sigue, círculo vacío = faltan;
/// la línea va turquesa hasta donde llevas. Va dentro de la columna de su póster (centrado bajo él por construcción) y su tramo
/// de línea cruza medio hueco a cada lado, así los tramos se unen de centro a centro y la línea mide lo que la fila de pósters.
/// Antes se dibujaba aparte con anchos calculados y los puntos no caían bajo sus pósters (Fernando, 7 dic 2026, Duo abierto).
struct SagaStep: View {
    let parts: [SagaPart]
    let index: Int
    let next: SagaPart
    /// El hueco entre pósters (el `spacing` de la fila).
    var gap: CGFloat = DS.Space.s2
    var body: some View {
        // Hasta dónde llevas: la que sigue (o la última vista, si la que sigue va antes).
        let reached = parts.lastIndex(where: { $0.id == next.id || $0.watched }) ?? 0
        HStack(spacing: 0) {
            segment(index > 0, fresh: index <= reached).padding(.leading, -gap / 2)
            dot(parts[index])
            segment(index < parts.count - 1, fresh: index < reached).padding(.trailing, -gap / 2)
        }
        .frame(maxWidth: .infinity, minHeight: DS.Entrada.stepDot, maxHeight: DS.Entrada.stepDot)
        .accessibilityHidden(true)
    }

    private func segment(_ shown: Bool, fresh: Bool) -> some View {
        Rectangle().fill(shown ? (fresh ? DS.fresh : DS.text.opacity(DS.Entrada.stepTrackOpacity)) : .clear)
            .frame(maxWidth: .infinity, maxHeight: DS.Entrada.stepLine)
    }

    @ViewBuilder private func dot(_ p: SagaPart) -> some View {
        let d = DS.Entrada.stepDot
        if p.watched {
            Image(systemName: "checkmark").font(DS.TextRecipe.badge.font).foregroundStyle(DS.onSolidPrimary)
                .frame(width: d, height: d).background(Circle().fill(DS.fresh))
        } else if p.id == next.id {
            Image(systemName: "play.fill").font(DS.TextRecipe.badge.font).foregroundStyle(DS.fresh)
                .frame(width: d, height: d).background(Circle().fill(DS.bg))
                .overlay(Circle().strokeBorder(DS.fresh, lineWidth: DS.Entrada.stepLine))
        } else {
            Circle().strokeBorder(DS.text.opacity(DS.Entrada.stepTrackOpacity), lineWidth: DS.Entrada.stepLine)
                .background(Circle().fill(DS.bg)).frame(width: d, height: d)
        }
    }
}

/// En el Duo abierto: arriba de la saga, el arte de la que sigue con su logo, su dato y «Ver la que sigue».
struct SagaNextHero: View {
    let part: SagaPart
    let name: String
    let play: () -> Void
    @Environment(\.titleName) private var titleName
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            PosterView(url: String(format: ForYou.metahubBackground, part.imdb), title: name, aspect: DS.Poster.stillAspect,
                       fallback: String(format: ForYou.metahubPoster, part.imdb)).accessibilityHidden(true)
            ArtVeil(kind: .bottom, at: 0.4, strength: .soft)
            HStack(alignment: .bottom, spacing: DS.Space.s4) {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    TitleLogo(url: Artwork.logoURL(metaID: part.imdb, says: part.englishTitle, shown: name,
                                                  local: Artwork.sameLetters(name, part.title) ? part.localLogo : nil), title: name)  // metahub si dice tu nombre; si no, el de TMDB en tu idioma
                        .frame(maxWidth: DS.Entrada.landscapeWidth * DS.Entrada.logoWidthShare, maxHeight: DS.Entrada.logoHeight, alignment: .bottomLeading)
                        .onArt()
                    if let data = Self.data(part) { Text(verbatim: data).recipe(.data, color: DS.text) }
                }
                Spacer(minLength: 0)
                Button(action: play) { Label("Ver la que sigue", systemImage: "play.fill") }
                    .dsPrimaryButton(shape: .capsule)
                    .accessibilityIdentifier("saga-play")
            }
            .onArt()
            .padding(DS.Space.s4)
        }
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sheet, style: .continuous))
        .entradaEdge(radius: DS.Radius.sheet)
    }

    static func data(_ p: SagaPart) -> String? { yearAndRuntime(p.year, p.runtime) }
}
