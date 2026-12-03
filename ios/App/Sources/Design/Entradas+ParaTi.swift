import SwiftUI
import OrbitalCore

// Entradas de Para ti (EN1 y EN8, plan del motor de recomendación, 3 dic 2026). Las reglas comunes, en `Entradas.swift`.

/// EN1: póster grande. «Nuevo» con el listón de la esquina (NV-A, Fernando, 3 dic 2026: el de siempre, igual que la TV); enfocado, «Termina a las…» (películas: una serie no termina hoy).
struct EntradaPoster: View {
    let title: String
    let poster: String?
    var isNew = false
    var runtime: Int?
    var focused = false
    var width: CGFloat = DS.Entrada.posterLarge
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            PosterView(url: poster, title: title).accessibilityHidden(true)
                .overlay(alignment: .topLeading) { if isNew { DSCornerRibbon(text: "Nuevo") } }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                .entradaEdge()
                .entradaFocus(focused)
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(verbatim: title).recipe(.label).lineLimit(1)
                if let runtime, focused { EndsAt(minutes: runtime).transition(DS.Motion.appear(reduceMotion)) }
            }
        }
        .frame(width: width)
        .animation(DS.Motion.base(reduceMotion), value: focused)
        .accessibilityElement(children: .combine)
    }
}

/// EN8 en el Móvil (BM-1): la película enfocada grande arriba en 16:9 con su logo, «Ver» y «Termina a las…»; abajo, los cinco
/// pósters chicos para pasar con el pulgar. El fondo es esa película borrosa y oscura (sin color agregado). Una por pantalla.
struct AtmosphereBand: View {
    let items: [Suggestion]
    let eyebrow: Text
    let title: Text
    /// «Ver» de una película (una serie abre su ficha).
    let watch: (Suggestion) -> Void
    @State private var index = 0
    @Environment(\.titleName) private var titleName
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shown = Array(items.prefix(DS.Entrada.bandCount))
        if let current = shown.indices.contains(index) ? shown[index] : shown.first {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                DSSectionHead(title: title, eyebrow: eyebrow)
                hero(current)
                HStack(spacing: DS.Space.s2) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, s in
                        Button { index = i } label: {
                            PosterView(url: s.poster, title: titleName(s.title, id: s.imdb, kind: s.kind)).accessibilityHidden(true)
                                .frame(width: DS.Entrada.bandPoster)
                                .entradaEdge()
                                .entradaFocus(i == index)
                                .opacity(i == index ? 1 : DS.Opacity.dimmed)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: titleName(s.title, id: s.imdb, kind: s.kind)))
                        .accessibilityAddTraits(i == index ? .isSelected : [])
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Space.gutter)
            .padding(.vertical, DS.Entrada.bandFadeRoom)   // FR-A: el aire donde se desvanece, sin tapar el contenido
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
            .animation(DS.Motion.base(reduceMotion), value: index)
            .dsFeedback(.selection, trigger: index)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("atmosphere-band")
        }
    }

    private var watchLabel: some View { Label { Text("Ver") } icon: { Image(systemName: "play.fill") } }

    private func hero(_ s: Suggestion) -> some View {
        let name = titleName(s.title, id: s.imdb, kind: s.kind)
        return VStack(alignment: .leading, spacing: DS.Space.s2) {
            TitleNavigationLink(route: s.route) {
                ZStack(alignment: .bottomLeading) {
                    PosterView(url: s.wide, title: name, aspect: DS.Poster.stillAspect, fallback: s.poster).accessibilityHidden(true)
                    ArtVeil(kind: .bottom, at: 0.5, strength: .soft)
                    TitleLogo(url: titleName.logo(s.logo, for: s.title, id: s.imdb, kind: s.kind), title: name)
                        .frame(maxWidth: DS.Entrada.landscapeWidth * DS.Entrada.logoWidthShare, maxHeight: DS.Entrada.logoHeight, alignment: .bottomLeading)
                        .onArt()   // sin logo, el nombre va claro sobre el arte
                        .padding(DS.Space.s2)
                }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                .entradaEdge()
                .id(s.id)
                .transition(.opacity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: name))
            HStack(spacing: DS.Space.s2) {
                Group {
                    if s.kind == "movie" { Button { watch(s) } label: { watchLabel } }
                    else { TitleNavigationLink(route: s.route) { watchLabel } }
                }
                .dsPrimaryButton().dsControlSize(.small)
                .accessibilityIdentifier("band-watch")
                if s.kind == "movie", let runtime = s.runtime { EndsAt(minutes: runtime, onArt: true) }
            }
        }
    }
}

/// EN5: «Llega pronto». El arte limpio con un sello de vidrio (el día y la cuenta atrás) y, abajo, «Avísame» con campana;
/// si ya lo pediste, «Te aviso ese día» en turquesa.
struct ComingSoonEntry: View {
    let release: UpcomingRelease
    let reminded: Bool
    let toggle: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.titleName) private var titleName
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let language = locale.language.languageCode?.identifier ?? "es"
        let days = release.daysLeft()
        let name = titleName(release.title, id: nil, kind: "movie")
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            PosterView(url: release.backdrop, title: name, aspect: DS.Poster.stillAspect, fallback: release.poster).accessibilityHidden(true)
                .overlay(alignment: .topLeading) {
                    VStack(spacing: 0) {
                        Text(verbatim: Strings.date(release.date, .dayMonthShort, language: language)).recipe(.badge, color: DS.text).lineLimit(1)
                        NumberUnit(number: "\(days)", unit: Strings.tr(days == 1 ? "día" : "días", language: language))
                    }
                    .frame(minWidth: DS.Entrada.stampWidth)
                    .padding(DS.Space.s2)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                    .padding(DS.Space.s2)
                }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous))
                .entradaEdge()
            Text(verbatim: name).recipe(.label).lineLimit(1)
            Button(action: toggle) {
                Label { reminded ? Text("Te aviso ese día") : Text("Avísame") } icon: { Image(systemName: reminded ? "bell.fill" : "bell") }
                    .recipe(.label, color: reminded ? DS.eyebrow : DS.text)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(maxWidth: .infinity, minHeight: DS.Size.touchTarget, alignment: .leading)
                    .contentShape(Rectangle())   // todo el renglón se toca, no solo las letras
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("coming-remind")
        }
        .frame(width: DS.Entrada.comingWidth)
        .animation(DS.Motion.base(reduceMotion), value: reminded)
    }
}
